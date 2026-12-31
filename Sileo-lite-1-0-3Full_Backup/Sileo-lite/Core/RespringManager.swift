import Foundation
import Combine

/// Central respring policy. Installing or updating a package never triggers a
/// respring by itself. If the user explicitly confirms, the real WebKit
/// payload from lara's `respring.swift` is presented after stopping tweaks and
/// releasing RemoteCall, matching the source project's cleanup order.
@MainActor
final class RespringManager: ObservableObject {
    static let shared = RespringManager()
    @Published private(set) var showRespring = false
    @Published private(set) var isPreparing = false
    @Published private(set) var statusMessage = ""

    private init() {}

    nonisolated static func recommendation(for manifest: TweakManifest, security: SecurityReport) -> RespringNeed {
        switch manifest.runtime {
        case .javascript:
            if security.potentialRespring == .none {
                // A script with no privileged selector can still register
                // timers or modify preferences. State is visible after reload.
                return security.requiredPermissions.contains("remote-call") ? .recommended : .none
            }
            return security.potentialRespring
        case .resourceOnly, .configuration:
            return .none
        case .nativeLibrary, .springBoardExtension, .unknown:
            return .unknown
        }
    }

    /// Requires explicit user action. Never called automatically by the
    /// package transaction or by the tweak runtime.
    @discardableResult
    func performUserConfirmedRespring(installed: [InstalledPackage]) async -> Bool {
        #if targetEnvironment(simulator)
        statusMessage = "Respring is disabled in the simulator. Device-only lara WebKit payload is not exercised here."
        AppLog.shared.log(.warning, .policy, statusMessage)
        return false
        #else
        guard !showRespring, !isPreparing else { return false }
        isPreparing = true
        statusMessage = "Stopping tweaks and releasing RemoteCall before respring…"
        AppLog.shared.log(.info, .policy, "User confirmed respring; preparing orderly teardown")
        await TweakRuntimeManager.shared.stopAll(enabled: installed)
        await RemoteCallBridge.shared.teardownForLifecycle(reason: "respring")
        isPreparing = false
        showRespring = true
        statusMessage = "Respring payload presented. Success depends on SpringBoard accepting the pressure mechanism from lara."
        AppLog.shared.log(.warning, .policy, "Presented lara's WebKit respring payload")
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard let self else { return }
            if self.showRespring {
                self.showRespring = false
                self.statusMessage = "Respring payload closed after 8 seconds without confirmation from SpringBoard."
                AppLog.shared.log(.warning, .policy, self.statusMessage)
            }
        }
        return true
        #endif
    }
}
