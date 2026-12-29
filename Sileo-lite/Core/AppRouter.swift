import SwiftUI
import Combine

enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case home, explore, installed, sources, system
    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: return "Home"
        case .explore: return "Explore"
        case .installed: return "Installed"
        case .sources: return "Sources"
        case .system: return "System"
        }
    }
    var icon: String {
        switch self {
        case .home: return "sparkles.rectangle.stack"
        case .explore: return "safari"
        case .installed: return "shippingbox"
        case .sources: return "dot.radiowaves.left.and.right"
        case .system: return "waveform.path.ecg.rectangle"
        }
    }
    var selectedIcon: String {
        switch self {
        case .home: return "sparkles.rectangle.stack.fill"
        case .explore: return "safari.fill"
        case .installed: return "shippingbox.fill"
        case .sources: return "dot.radiowaves.left.and.right"
        case .system: return "waveform.path.ecg.rectangle.fill"
        }
    }
}

enum SystemSection: String, CaseIterable, Identifiable, Sendable {
    case diagnostics = "Diagnostics"
    case logs = "Logs"
    var id: String { rawValue }
}

@MainActor
final class AppRouter: ObservableObject {
    @Published var selectedTab: AppTab = .home
    @Published var showAddSource = false
    @Published var showQueue = false
    @Published var showRespringConfirmation = false
    @Published var systemSection: SystemSection = .diagnostics
    @Published var exploreSearchFocused = false

    func openSystem(_ section: SystemSection) {
        systemSection = section
        selectedTab = .system
    }
}
