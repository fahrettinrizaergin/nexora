import Foundation

/// Sol menüdeki ana bölümler.
enum SidebarItem: String, CaseIterable, Identifiable, Hashable {
    case dashboard
    case processManager
    case portManager
    case appUninstaller
    case systemCleaner

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: "Dashboard"
        case .processManager: "Process Manager"
        case .portManager: "Port Manager"
        case .appUninstaller: "App Uninstaller"
        case .systemCleaner: "System Cleaner"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: "gauge.with.dots.needle.50percent"
        case .processManager: "cpu"
        case .portManager: "network"
        case .appUninstaller: "xmark.bin"
        case .systemCleaner: "sparkles"
        }
    }
}
