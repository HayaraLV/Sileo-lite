import Foundation
import Combine
import UIKit

enum KernelRWState: Equatable, Sendable {
    case unsupported(String)
    case profileMissing
    case idle
    case initializing
    case ready
    case failed(String)

    var title: String {
        switch self {
        case .unsupported: return "Unsupported environment"
        case .profileMissing: return "Signed profile unavailable"
        case .idle: return "Not initialized"
        case .initializing: return "Initializing"
        case .ready: return "Ready"
        case .failed: return "Failed"
        }
    }
}

/// Thin, UI-facing bridge over lara's real libkrw backend (`ds_run`, `ds_*`,
/// `RemoteProfileUpdater`). There is no simulated availability: the simulator
/// reports unsupported and the device reports ready only after ds_run succeeds.
@MainActor
final class KernelRWBridge: ObservableObject {
    static let shared = KernelRWBridge()

    @Published private(set) var state: KernelRWState
    @Published private(set) var profileReady = false
    @Published private(set) var profileSigned = false
    @Published private(set) var machine = ""
    @Published private(set) var build = ""
    @Published private(set) var kernelBase: UInt64 = 0
    @Published private(set) var kernelSlide: UInt64 = 0
    @Published private(set) var progress: Double = 0
    @Published private(set) var statusMessage = ""
    @Published private(set) var errorMessage: String?
    @Published private(set) var refreshState: String = "Not checked"
    @Published private(set) var device = DeviceSnapshot.current()

    #if !targetEnvironment(simulator)
    private let engine = laramgr.shared
    private var cancellable: AnyCancellable?
    #endif

    private init() {
        #if targetEnvironment(simulator)
        state = .unsupported("The kernel exploit and SpringBoard RemoteCall are arm64 iOS 27 device mechanisms. This simulator target is for UI and package-transaction testing.")
        profileSigned = false
        machine = device.modelIdentifier
        #endif
        #if !targetEnvironment(simulator)
        state = laramgr.shared.dsready ? .ready : .idle
        profileReady = laramgr.shared.profileReady
        machine = laramgr.shared.machine
        build = laramgr.shared.build
        engine.onLog = { [weak self] message in
            guard let self else { return }
            AppLog.shared.log(.info, .kernel, message)
            self.syncFromEngine()
        }
        cancellable = engine.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.syncFromEngine() }
        }
        #endif
    }

    var isDeviceRuntime: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return true
        #endif
    }

    private func syncFromEngine() {
        #if !targetEnvironment(simulator)
        profileReady = engine.profileReady
        machine = engine.machine
        build = engine.build
        progress = engine.dsprogress
        statusMessage = engine.dsstatus
        kernelBase = engine.kernbase
        kernelSlide = engine.kernslide
        if engine.dsrunning {
            state = .initializing
        } else if engine.dsready {
            state = .ready
            profileSigned = engine.profileReady
            errorMessage = nil
        } else if engine.dsfailed {
            let message = engine.dsstatus.isEmpty ? "ds_run failed" : engine.dsstatus
            state = .failed(message)
            errorMessage = message
        } else if engine.profileReady {
            state = .idle
        } else if !engine.dsattempted {
            state = engine.profileReady ? .idle : .profileMissing
        }
        #endif
    }

    /// Fetches/revalidates the signed offsets profile and initializes lara's
    /// offsets table. This can perform network I/O when no valid cache exists.
    func prepareProfile() async {
        #if targetEnvironment(simulator)
        profileSigned = false
        refreshState = "Device runtime is unavailable in the simulator"
        #else
        let result = await Task.detached(priority: .utility) { () -> (Bool, String, String) in
            let ok = laramgr.shared.prepareProfile()
            return (ok, laramgr.shared.machine, laramgr.shared.build)
        }.value
        profileReady = result.0
        profileSigned = result.0
        machine = result.1
        build = result.2
        if result.0 {
            refreshState = "Signed profile loaded"
            if state == .profileMissing || state == .unsupported("") { state = .idle }
        } else {
            refreshState = "No signed profile for \(result.1) / \(result.2)"
            state = .profileMissing
        }
        syncFromEngine()
        #endif
    }

    /// Explicit profile refresh. It never replaces a valid cache with invalid or
    /// unsigned content because RemoteProfileUpdater verifies before applying.
    func refreshSignedProfile() async {
        #if targetEnvironment(simulator)
        refreshState = "Unavailable in simulator"
        #else
        refreshState = "Refreshing…"
        let result: (Bool, String) = await withCheckedContinuation { continuation in
            RemoteProfileUpdater.shared.refreshProfile { ok, status in
                continuation.resume(returning: (ok, status))
            }
        }
        refreshState = result.1.isEmpty ? (result.0 ? "Profile refreshed" : "Profile refresh failed") : result.1
        await prepareProfile()
        #endif
    }

    func initializeKernelRW() async {
        #if targetEnvironment(simulator)
        state = .unsupported("Kernel R/W is a real arm64 iOS 27 device mechanism and is disabled in this simulator build.")
        #else
        guard !engine.dsready, !engine.dsrunning else {
            syncFromEngine()
            return
        }
        if !engine.profileReady { await prepareProfile() }
        guard engine.profileReady else {
            state = .profileMissing
            errorMessage = "No signed offsets profile is available for this device/build."
            return
        }
        state = .initializing
        errorMessage = nil
        AppLog.shared.log(.info, .kernel, "Starting lara libkrw backend")
        let ok: Bool = await withCheckedContinuation { continuation in
            engine.run { success in continuation.resume(returning: success) }
        }
        syncFromEngine()
        if ok {
            state = .ready
            profileSigned = true
            AppLog.shared.log(.success, .kernel, "Kernel R/W initialized",
                              detail: String(format: "base=0x%llx slide=0x%llx", engine.kernbase, engine.kernslide))
        } else {
            let detail = engine.dsstatus.isEmpty ? "ds_run failed" : engine.dsstatus
            state = .failed(detail)
            errorMessage = detail
            AppLog.shared.log(.error, .kernel, "Kernel R/W initialization failed", detail: detail)
        }
        #endif
    }

    func refreshSnapshot() {
        device = DeviceSnapshot.current()
        #if !targetEnvironment(simulator)
        syncFromEngine()
        #else
        state = .unsupported("The kernel exploit and SpringBoard RemoteCall are arm64 iOS 27 device mechanisms. This simulator target is for UI and package-transaction testing.")
        #endif
    }
}
