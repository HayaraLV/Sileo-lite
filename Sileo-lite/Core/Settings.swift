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

enum TweakActivationPolicy: String, Codable, CaseIterable, Sendable {
    case queue
    case switchControl

    var title: String {
        switch self {
        case .queue: return "Sileo install queue"
        case .switchControl: return "Package card switches"
        }
    }

    var detail: String {
        switch self {
        case .queue:
            return "Repository installs and updates go through the original Sileo queue. Persistent tweaks activate automatically after the transaction; manual switches still work."
        case .switchControl:
            return "Repository installs and updates apply immediately as before. Persistent tweaks start only when you use their switches."
        }
    }
}

struct AppSettings: Codable, Hashable, Sendable {
    var accent: AccentChoice = .azure
    var allowUnknownSources = false
    var allowSuspiciousPackages = false
    var runRuntimeSimulation = true
    var refreshSourcesOnLaunch = true
    /// Optional so settings written by older builds (without this key) still decode.
    /// The effective default is the original-style install queue.
    var tweakActivationPolicy: TweakActivationPolicy?
    /// Optional so older settings blobs decode; defaults to automatic startup
    /// of Kernel R/W + RemoteCall when Sileo-lite launches.
    var autoStartRemoteCall: Bool?

    var effectiveTweakActivationPolicy: TweakActivationPolicy {
        tweakActivationPolicy ?? .queue
    }

    var effectiveAutoStartRemoteCall: Bool {
        autoStartRemoteCall ?? true
    }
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
