import Foundation
import Combine

enum AccentChoice: String, Codable, CaseIterable, Identifiable, Sendable {
    case azure, iris, rose, amber
    var id: String { rawValue }
    var title: String {
        switch self {
        case .azure: return "Glacier"
        case .iris: return "Iris"
        case .rose: return "Orchid"
        case .amber: return "Ember"
        }
    }
}

struct AppSettings: Codable, Hashable, Sendable {
    var accent: AccentChoice = .azure
    var allowUnknownSources = false
    var allowSuspiciousPackages = false
    var runRuntimeSimulation = true
    var refreshSourcesOnLaunch = true
}

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()
    private static let key = "SileoLite.settings.v1"
    @Published var settings: AppSettings {
        didSet { save() }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = decoded
        } else {
            settings = AppSettings()
        }
    }

    var installPolicy: InstallPolicy {
        InstallPolicy(allowUnknownSources: settings.allowUnknownSources,
                      allowSuspiciousPackages: settings.allowSuspiciousPackages,
                      runRuntimeSimulation: settings.runRuntimeSimulation)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
