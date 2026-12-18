import Foundation
import os

/// Uygulama günlükleri için merkezi `Logger` tanımları.
enum Log {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.nexora.Nexora"

    static let app = Logger(subsystem: subsystem, category: "app")
    static let system = Logger(subsystem: subsystem, category: "system")
    static let process = Logger(subsystem: subsystem, category: "process")
    static let ports = Logger(subsystem: subsystem, category: "ports")
    static let files = Logger(subsystem: subsystem, category: "files")
    static let cleaner = Logger(subsystem: subsystem, category: "cleaner")
}
