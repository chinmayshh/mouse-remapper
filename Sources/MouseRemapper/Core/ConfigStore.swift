import Foundation

/// Loads/saves `~/Library/Application Support/MouseRemapper/config.json`,
/// watches the directory for external edits (hot reload), and supports import/export.
/// Thread-safe: the event-tap and HID threads read snapshots while the UI writes.
final class ConfigStore {
    static let appName = "MouseRemapper"

    static var configDirectoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(appName, isDirectory: true)
    }
    static var configFileURL: URL {
        configDirectoryURL.appendingPathComponent("config.json")
    }

    private let lock = NSLock()
    private var _config: AppConfig
    private var lastSavedData: Data?

    private var watchSource: DispatchSourceFileSystemObject?
    private var watchFD: Int32 = -1
    private let reloadQueue = DispatchQueue(label: "com.mouseremapper.configwatch")
    private var pendingReload: DispatchWorkItem?

    /// Called (on an arbitrary queue — hop to main yourself) when the file changed on disk externally.
    var onExternalChange: ((AppConfig) -> Void)?

    var configFileURL: URL { Self.configFileURL }
    var configDirectoryURL: URL { Self.configDirectoryURL }

    init() {
        let dir = Self.configDirectoryURL
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = Self.configFileURL

        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(AppConfig.self, from: data) {
            _config = Self.sanitized(decoded)
            lastSavedData = data
        } else {
            _config = AppConfig.seeded()
            saveLocked(_config)
        }
        startWatching()
    }

    deinit {
        watchSource?.cancel()
        if watchFD >= 0 { close(watchFD) }
    }

    // MARK: - Thread-safe access

    func snapshot() -> AppConfig {
        lock.lock(); defer { lock.unlock() }
        return _config
    }

    func update(_ mutate: (inout AppConfig) -> Void) {
        lock.lock()
        var copy = _config
        mutate(&copy)
        copy = Self.sanitized(copy)
        _config = copy
        saveLocked(copy)
        lock.unlock()
    }

    // MARK: - Import / export

    func export(to url: URL) throws {
        lock.lock(); let cfg = _config; lock.unlock()
        let data = try Self.encoder().encode(cfg)
        try data.write(to: url, options: .atomic)
    }

    func importFrom(_ url: URL) throws {
        let data = try Data(contentsOf: url)
        let decoded = try JSONDecoder().decode(AppConfig.self, from: data)
        lock.lock()
        _config = Self.sanitized(decoded)
        saveLocked(_config)
        lock.unlock()
    }

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    private static func sanitized(_ config: AppConfig) -> AppConfig {
        var c = config
        if c.profiles.isEmpty {
            c.profiles = [AppProfile(name: "Global (Default)", bundleID: nil, isDefault: true)]
        }
        if !c.profiles.contains(where: { $0.isDefault }) {
            c.profiles[0].isDefault = true
        }
        // Exactly one default.
        var seenDefault = false
        for i in c.profiles.indices {
            if c.profiles[i].isDefault {
                if seenDefault { c.profiles[i].isDefault = false }
                seenDefault = true
            }
        }
        return c
    }

    /// Caller must hold `lock` (or be in init before the object escapes).
    private func saveLocked(_ config: AppConfig) {
        do {
            let data = try Self.encoder().encode(config)
            lastSavedData = data
            try data.write(to: Self.configFileURL, options: .atomic)
        } catch {
            logError("ConfigStore: failed to save config: \(error.localizedDescription)")
        }
    }

    // MARK: - Hot reload (watch the directory; atomic writes replace the inode)

    private func startWatching() {
        let dirPath = Self.configDirectoryURL.path
        let fd = open(dirPath, O_EVTONLY)
        guard fd >= 0 else {
            logError("ConfigStore: could not open config dir for watching")
            return
        }
        watchFD = fd
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .extend],
            queue: reloadQueue
        )
        source.setEventHandler { [weak self] in self?.scheduleReload() }
        source.setCancelHandler { [weak self] in
            guard let self, self.watchFD >= 0 else { return }
            close(self.watchFD)
            self.watchFD = -1
        }
        source.resume()
        watchSource = source
    }

    private func scheduleReload() {
        pendingReload?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.reloadIfChangedOnDisk() }
        pendingReload = work
        reloadQueue.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func reloadIfChangedOnDisk() {
        guard let data = try? Data(contentsOf: Self.configFileURL) else { return }
        lock.lock()
        let unchanged = (data == lastSavedData)
        lock.unlock()
        guard !unchanged else { return }

        guard let decoded = try? JSONDecoder().decode(AppConfig.self, from: data) else {
            logError("ConfigStore: config on disk is not valid JSON — ignoring reload")
            return
        }
        let cleaned = Self.sanitized(decoded)
        lock.lock()
        _config = cleaned
        lastSavedData = data
        lock.unlock()
        onExternalChange?(cleaned)
    }
}
