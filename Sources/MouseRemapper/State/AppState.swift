import AppKit
import Combine
import Foundation
import ServiceManagement

enum LearnPurpose: Equatable {
    case newMapping(profileID: UUID)
    case assignMapping(profileID: UUID, mappingID: UUID)
    case gestureHold(profileID: UUID, gestureID: UUID)
}

/// Central app state. Owns the store, profile tracker, input pipeline, and actions.
/// UI-facing mutations always go through `mutateConfig` so they persist + hot-reload cleanly.
/// (Not @MainActor: the input coordinator's closures run on tap/HID threads and hop here.)
final class AppState: ObservableObject {
    @Published private(set) var config: AppConfig
    @Published private(set) var frontmostBundleID: String?
    @Published private(set) var frontmostAppName: String?
    @Published private(set) var learningPurpose: LearnPurpose?
    @Published private(set) var detectedButtons: [DetectedButton] = []
    @Published private(set) var lastLearnedButtonID: String?
    @Published var launchAtLogin = false
    @Published private(set) var launchAtLoginMessage: String = ""

    let store: ConfigStore
    let profileManager = ProfileManager()
    let permissions = PermissionsManager()
    private let coordinator = InputCoordinator()
    private let actionEngine = ActionEngine()
    private let eventTap: EventTapController
    private let hidListener: HIDListener
    private var cancellables: Set<AnyCancellable> = []
    private var permissionPollTimer: Timer?
    private var wasAllGranted = false

    var isLearning: Bool { learningPurpose != nil }

    init() {
        store = ConfigStore()
        config = store.snapshot()
        eventTap = EventTapController(coordinator: coordinator)
        hidListener = HIDListener(coordinator: coordinator)

        coordinator.configProvider = { [store] in store.snapshot() }
        coordinator.bundleIDProvider = { [weak self] in self?.profileManager.currentBundleID }
        coordinator.actionExecutor = { [actionEngine] action in actionEngine.execute(action) }
        coordinator.onDetected = { [weak self] id, label in
            DispatchQueue.main.async { self?.recordDetected(buttonID: id, label: label) }
        }
        coordinator.onLearned = { [weak self] id, label in
            DispatchQueue.main.async { self?.completeLearn(buttonID: id, label: label) }
        }

        profileManager.onChange = { [weak self] bundleID, appName in
            DispatchQueue.main.async { [weak self] in
                self?.frontmostBundleID = bundleID
                self?.frontmostAppName = appName
            }
        }
        store.onExternalChange = { [weak self] newConfig in
            DispatchQueue.main.async { self?.config = newConfig }
        }

        // When permissions are granted while the app is already running (the usual
        // onboarding flow), the event tap / HID manager created at launch failed.
        // Restart the pipeline as soon as both become granted so no manual relaunch
        // is needed.
        wasAllGranted = permissions.allGranted
        permissions.$accessibilityGranted
            .combineLatest(permissions.$inputMonitoringGranted)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] accessibility, inputMonitoring in
                guard let self else { return }
                let all = accessibility && inputMonitoring
                if all && !self.wasAllGranted {
                    self.restartInputPipeline()
                }
                self.wasAllGranted = all
            }
            .store(in: &cancellables)

        refreshLaunchAtLogin()
    }

    func start() {
        eventTap.start()
        hidListener.start()
        profileManager.start()
        permissions.refresh()
        // Permission grants happen in System Settings while we are backgrounded;
        // poll so the UI (and the auto-restart above) notices without a relaunch.
        permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.permissions.refresh()
        }
    }

    /// Quit and start a fresh process. macOS applies some TCC grants (notably Input
    /// Monitoring) only to processes started after the grant, so relaunching is the
    /// reliable recovery when permissions were toggled while we were running.
    func relaunchApp() {
        let path = Bundle.main.bundleURL.path
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-n", path] // -n forces a new instance, not a reopen of this one
        do {
            try process.run()
        } catch {
            logError("AppState: relaunch via open failed: \(error.localizedDescription)")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NSApp.terminate(nil)
        }
    }

    private func restartInputPipeline() {
        logInfo("AppState: permissions granted — restarting event tap and HID listener")
        eventTap.stop()
        hidListener.stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.eventTap.start()
            self?.hidListener.start()
        }
    }

    var inputRunning: Bool { eventTap.isRunning || hidListener.isRunning }

    // MARK: - Config mutation helpers

    func mutateConfig(_ mutate: (inout AppConfig) -> Void) {
        store.update(mutate)
        config = store.snapshot()
    }

    func setEnabled(_ value: Bool) {
        mutateConfig { $0.enabled = value }
    }

    func activeProfile() -> AppProfile {
        config.profile(for: frontmostBundleID)
    }

    func activeProfileID() -> UUID { activeProfile().id }

    func profile(withID id: UUID) -> AppProfile {
        config.profiles.first(where: { $0.id == id }) ?? activeProfile()
    }

    // Button mappings

    @discardableResult
    func addButtonMapping(profileID: UUID, buttonID: String, label: String, action: MouseAction?) -> UUID {
        let mapping = ButtonMapping(buttonID: buttonID, buttonLabel: label, action: action, enabled: true)
        mutateConfig { cfg in
            guard let pi = cfg.profiles.firstIndex(where: { $0.id == profileID }) else { return }
            cfg.profiles[pi].mappings.append(mapping)
        }
        return mapping.id
    }

    func updateButtonMapping(profileID: UUID, _ mapping: ButtonMapping) {
        mutateConfig { cfg in
            guard let pi = cfg.profiles.firstIndex(where: { $0.id == profileID }),
                  let mi = cfg.profiles[pi].mappings.firstIndex(where: { $0.id == mapping.id }) else { return }
            cfg.profiles[pi].mappings[mi] = mapping
        }
    }

    func deleteButtonMapping(profileID: UUID, mappingID: UUID) {
        mutateConfig { cfg in
            guard let pi = cfg.profiles.firstIndex(where: { $0.id == profileID }) else { return }
            cfg.profiles[pi].mappings.removeAll { $0.id == mappingID }
        }
        if case .assignMapping(_, let id) = learningPurpose, id == mappingID { cancelLearn() }
    }

    // Gestures

    @discardableResult
    func addGesture(profileID: UUID) -> UUID {
        let gesture = GestureMapping(direction: .right, action: .switchSpaceRight, threshold: 60, enabled: true)
        mutateConfig { cfg in
            guard let pi = cfg.profiles.firstIndex(where: { $0.id == profileID }) else { return }
            cfg.profiles[pi].gestures.append(gesture)
        }
        return gesture.id
    }

    func updateGesture(profileID: UUID, _ gesture: GestureMapping) {
        mutateConfig { cfg in
            guard let pi = cfg.profiles.firstIndex(where: { $0.id == profileID }),
                  let gi = cfg.profiles[pi].gestures.firstIndex(where: { $0.id == gesture.id }) else { return }
            cfg.profiles[pi].gestures[gi] = gesture
        }
    }

    func deleteGesture(profileID: UUID, gestureID: UUID) {
        mutateConfig { cfg in
            guard let pi = cfg.profiles.firstIndex(where: { $0.id == profileID }) else { return }
            cfg.profiles[pi].gestures.removeAll { $0.id == gestureID }
        }
        if case .gestureHold(_, let id) = learningPurpose, id == gestureID { cancelLearn() }
    }

    // Profiles

    func setDefaultProfile(id: UUID) {
        mutateConfig { cfg in
            for i in cfg.profiles.indices { cfg.profiles[i].isDefault = (cfg.profiles[i].id == id) }
        }
    }

    /// Creates a per-app profile for the frontmost app, seeded with a copy of the default profile's mappings.
    @discardableResult
    func addProfileForFrontmost() -> Bool {
        guard let bundleID = frontmostBundleID,
              !config.profiles.contains(where: { $0.bundleID == bundleID }) else { return false }
        let name = frontmostAppName ?? bundleID
        let copiedMappings = config.defaultProfile.mappings.map { m in
            ButtonMapping(buttonID: m.buttonID, buttonLabel: m.buttonLabel, action: m.action, enabled: m.enabled)
        }
        let copiedGestures = config.defaultProfile.gestures.map { g in
            GestureMapping(holdButtonID: g.holdButtonID, holdButtonLabel: g.holdButtonLabel,
                           direction: g.direction, action: g.action, threshold: g.threshold, enabled: g.enabled)
        }
        mutateConfig { cfg in
            cfg.profiles.append(AppProfile(name: name, bundleID: bundleID, isDefault: false,
                                           mappings: copiedMappings, gestures: copiedGestures))
        }
        return true
    }

    func renameProfile(id: UUID, name: String) {
        mutateConfig { cfg in
            guard let pi = cfg.profiles.firstIndex(where: { $0.id == id }) else { return }
            cfg.profiles[pi].name = name
        }
    }

    func deleteProfile(id: UUID) {
        mutateConfig { cfg in
            guard cfg.profiles.count > 1,
                  let target = cfg.profiles.first(where: { $0.id == id }),
                  !target.isDefault else { return }
            cfg.profiles.removeAll { $0.id == id }
        }
    }

    // MARK: - Learn mode

    func beginLearn(_ purpose: LearnPurpose) {
        learningPurpose = purpose
        coordinator.setLearning(true)
    }

    func cancelLearn() {
        learningPurpose = nil
        coordinator.setLearning(false)
    }

    private func recordDetected(buttonID: String, label: String) {
        if !detectedButtons.contains(where: { $0.buttonID == buttonID }) {
            detectedButtons.append(DetectedButton(buttonID: buttonID, label: label))
        }
    }

    private func completeLearn(buttonID: String, label: String) {
        guard let purpose = learningPurpose else { return }
        learningPurpose = nil
        coordinator.setLearning(false)
        lastLearnedButtonID = buttonID
        recordDetected(buttonID: buttonID, label: label)

        switch purpose {
        case .newMapping(let profileID):
            // Default new buttons to Mission Control-ish usefulness; the user picks the real action.
            addButtonMapping(profileID: profileID, buttonID: buttonID, label: label, action: .missionControl)
        case .assignMapping(let profileID, let mappingID):
            mutateConfig { cfg in
                guard let pi = cfg.profiles.firstIndex(where: { $0.id == profileID }),
                      let mi = cfg.profiles[pi].mappings.firstIndex(where: { $0.id == mappingID }) else { return }
                cfg.profiles[pi].mappings[mi].buttonID = buttonID
                cfg.profiles[pi].mappings[mi].buttonLabel = label
            }
        case .gestureHold(let profileID, let gestureID):
            mutateConfig { cfg in
                guard let pi = cfg.profiles.firstIndex(where: { $0.id == profileID }),
                      let gi = cfg.profiles[pi].gestures.firstIndex(where: { $0.id == gestureID }) else { return }
                cfg.profiles[pi].gestures[gi].holdButtonID = buttonID
                cfg.profiles[pi].gestures[gi].holdButtonLabel = label
            }
        }
    }

    // MARK: - Launch at login (SMAppService; requires running from an app bundle)

    func refreshLaunchAtLogin() {
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    func setLaunchAtLogin(_ value: Bool) {
        do {
            if value {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginMessage = ""
            mutateConfig { $0.launchAtLogin = value }
        } catch {
            launchAtLoginMessage = "Launch at login failed: \(error.localizedDescription) (The app must run from an app bundle in /Applications for this to work.)"
            logError("AppState: SMAppService failed: \(error.localizedDescription)")
        }
        refreshLaunchAtLogin()
    }

    // MARK: - Import / export

    func importConfig() {
        let panel = NSOpenPanel()
        panel.title = "Import Mouse Remapper config"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.importFrom(url)
            config = store.snapshot()
        } catch {
            presentError("Import failed: \(error.localizedDescription)")
        }
    }

    func exportConfig() {
        let panel = NSSavePanel()
        panel.title = "Export Mouse Remapper config"
        panel.nameFieldStringValue = "mouse-remapper-config.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.export(to: url)
        } catch {
            presentError("Export failed: \(error.localizedDescription)")
        }
    }

    func openConfigFolder() {
        NSWorkspace.shared.open(store.configDirectoryURL)
    }

    private func presentError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Mouse Remapper"
        alert.informativeText = message
        alert.alertStyle = .warning
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
