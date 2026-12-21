import AppKit
import Foundation

/// Thin wrapper over UserDefaults so both SwiftUI (@AppStorage) and the store share keys.
enum Prefs {
    static let pollIntervalKey = "pollInterval"
    static let showNotificationsKey = "showNotifications"
    static let showCIKey = "showCIAndSubscribed"
    static let layoutKey = "layout"
    static let densityKey = "density"
    static let groupingKey = "grouping"
    static let appearanceKey = "appearance"
    static let lastClosedKey = "popoverLastClosedAt"

    static let pollChoices = [30, 60, 120, 300]

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            pollIntervalKey: 60,
            showNotificationsKey: true,
            showCIKey: false,
            layoutKey: ListLayout.tabs.rawValue,
            densityKey: RowDensity.comfortable.rawValue,
            groupingKey: Grouping.date.rawValue,
            appearanceKey: Appearance.system.rawValue,
        ])
    }

    static var pollInterval: Int {
        let v = UserDefaults.standard.integer(forKey: pollIntervalKey)
        return v > 0 ? v : 60
    }

    static var showNotifications: Bool {
        UserDefaults.standard.bool(forKey: showNotificationsKey)
    }

    static var showCIAndSubscribed: Bool {
        UserDefaults.standard.bool(forKey: showCIKey)
    }

    static var appearance: Appearance {
        Appearance(rawValue: UserDefaults.standard.string(forKey: appearanceKey) ?? "") ?? .system
    }
}

enum ListLayout: String, CaseIterable, Identifiable {
    case tabs, unified
    var id: String { rawValue }
    var title: String { self == .tabs ? "Tabs" : "Unified" }
}

enum RowDensity: String, CaseIterable, Identifiable {
    case comfortable, compact
    var id: String { rawValue }
    var title: String { self == .comfortable ? "Comfortable" : "Compact" }
}

enum Grouping: String, CaseIterable, Identifiable {
    case date, repo, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .date: return "Date"
        case .repo: return "Repo"
        case .none: return "None"
        }
    }
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}
