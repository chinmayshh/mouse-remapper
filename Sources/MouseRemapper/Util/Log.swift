import Foundation
import os.log

private let logger = Logger(subsystem: "com.mouseremapper.app", category: "MouseRemapper")

func logInfo(_ message: String) { logger.info("\(message, privacy: .public)") }
func logError(_ message: String) { logger.error("\(message, privacy: .public)") }
