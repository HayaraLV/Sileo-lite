import Foundation
import Combine

enum TweakRuntimeState: Equatable, Sendable {
    case stopped
    case starting
    case running
    case failed(String)
    case unsupported(String)
    case storedOnly

    var title: String {
        switch self {
        case .stopped: return "Stopped"
        case .starting: return "Starting"
        case .running: return "Running"
        case .failed: return "Failed"
        case .unsupported: return "Unavailable"
        case .storedOnly: return "Stored locally"
        }
    }

    var isRunning: Bool { self == .running }
}

enum TweakRuntimeError: LocalizedError {
    case unsupported(String)
    case simulator
    case remoteNotConnected
    case entryPointMissing(String)
    case unreadableScript(String)
    case executionFailed(String)
    case actionOnly
    case targetStopped

    var errorDescription: String? {
        switch self {
        case .unsupported(let message): return message
        case .simulator: return "JavaScript tweaks execute through SpringBoard RemoteCall, which is available only in the arm64 device build"
        case .remoteNotConnected: return "Connect a live SpringBoard RemoteCall session before starting a tweak"
        case .entryPointMissing(let path): return "Installed entry point is missing: \(path)"
        case .unreadableScript(let reason): return "Cannot read the installed JavaScript: \(reason)"
        case .executionFailed(let reason): return "JavaScript runtime failed: \(reason)"
        case .actionOnly: return "This is a one-shot action. Use Run instead of enabling it."
        case .targetStopped: return "The package manager stopped this tweak"
        }
    }
}

/// Runtime supervisor. One real `JSTweakEngine` (lara's JavaScriptCore bridge
/// to SpringBoard RemoteCall) is kept per enabled persistent JS package.
/// One-shot actions use the same engine but release it immediately after the
/// script finishes, and never mark the package as enabled.
@MainActor
final class TweakRuntimeManager: ObservableObject {
    static let shared = TweakRuntimeManager()
    @Published private(set) var states: [String: TweakRuntimeState] = [:]

    #if !targetEnvironment(simulator)
    private var engines: [String: JSTweakEngine] = [:]
    #endif

    private init() {}

    func state(for packageID: String, manifest: TweakManifest) -> TweakRuntimeState {
        if manifest.activation == .action { return states[packageID] ?? .stopped }
        if let state = states[packageID] { return state }
        switch manifest.runtime {
        case .javascript: return .stopped
        case .resourceOnly, .configuration: return .storedOnly
        case .nativeLibrary, .springBoardExtension, .unknown: return .unsupported(manifest.runtime.installSupport)
        }
    }

    /// Starts (or restarts) a persistent JavaScript tweak.
    func start(_ package: InstalledPackage) async throws {
        guard package.manifest.runtime == .javascript else {
            if package.manifest.runtime.canInstall {
                states[package.packageID] = .storedOnly
                return
            }
            let message = package.manifest.runtime.installSupport
            states[package.packageID] = .unsupported(message)
            throw TweakRuntimeError.unsupported(message)
        }
        guard package.manifest.activation == .persistent else {
            throw TweakRuntimeError.actionOnly
        }
        let engine = try await makeEngine(package)
        #if !targetEnvironment(simulator)
        engines[package.packageID] = engine
        #endif
        states[package.packageID] = .running
        AppLog.shared.log(.success, .runtime, "Tweak enabled: \(package.name)",
                          detail: "Package \(package.packageID) \(package.version)")
    }

    /// Pushes updated configuration into an already running engine and invokes
    /// its `onPrefs` callbacks. Returns false when there is no running engine
    /// or the script did not register an `onPrefs` handler (the caller then
    /// falls back to a restart so the new values are applied).
    func updateConfiguration(_ package: InstalledPackage) async -> Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        guard let engine = engines[package.packageID] else { return false }
        let types = Dictionary(uniqueKeysWithValues: package.manifest.config.map { ($0.key, $0.type.rawValue) })
        return await withCheckedContinuation { continuation in
            engine.updatePreferences(values: package.configuration, types: types) { applied in
                continuation.resume(returning: applied)
            }
        }
        #endif
    }

    /// Update configuration with a timeout to prevent hanging. Falls back to
    /// restart if timeout expires.
    func updateConfigurationWithTimeout(_ package: InstalledPackage, timeout: TimeInterval = 10.0) async -> Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        guard let engine = engines[package.packageID] else { return false }
        let types = Dictionary(uniqueKeysWithValues: package.manifest.config.map { ($0.key, $0.type.rawValue) })
        return await withCheckedContinuation { continuation in
            let deadline = DispatchTime.now() + timeout
            engine.updatePreferences(values: package.configuration, types: types) { applied in
                continuation.resume(returning: applied)
            }
            Task {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                continuation.resume(returning: false)
            }
        }
        #endif
    }

    /// Runs a one-shot action exactly once. The engine, timers and JSContext
    /// are destroyed before this method returns; the package's `enabled` flag
    /// is intentionally untouched.
    func runOnce(_ package: InstalledPackage) async throws {
        guard package.manifest.runtime == .javascript else {
            throw TweakRuntimeError.unsupported(package.manifest.runtime.installSupport)
        }
        guard package.manifest.activation == .action else {
            throw TweakRuntimeError.unsupported("This tweak is persistent; use its toggle instead of Run.")
        }
        #if !targetEnvironment(simulator)
        if let existing = engines.removeValue(forKey: package.packageID) {
            await stopEngine(existing, packageID: package.packageID)
        }
        #endif
        let engine = try await makeEngine(package)
        states[package.packageID] = .running
        AppLog.shared.log(.info, .runtime, "Running one-shot action: \(package.name)")
        #if !targetEnvironment(simulator)
        await stopEngine(engine, packageID: package.packageID)
        #endif
        states[package.packageID] = .stopped
        AppLog.shared.log(.success, .runtime, "One-shot action finished: \(package.name)")
    }

    func stop(packageID: String, name: String? = nil) async {
        #if targetEnvironment(simulator)
        states[packageID] = .stopped
        #else
        // After a relaunch no engine exists for a previously enabled tweak.
        // Marking it stopped must not block on a RemoteCall reconnect: the
        // package's persisted enabled flag still has to be cleared so the
        // switch can turn off without enabling the tweak again first.
        guard let engine = engines.removeValue(forKey: packageID) else {
            states[packageID] = .stopped
            return
        }
        // Cleanup handlers call native bridges. After a background cycle the
        // first foreground reconnect can fail; stopping then used to release
        // the JS engine while leaving e.g. the Sileo Orbit window animating in
        // SpringBoard. Reattach before running cleanup when possible.
        if RemoteCallBridge.shared.state != .connected,
           KernelRWBridge.shared.state == .ready {
            if RemoteCallBridge.shared.state == .initializing {
                for _ in 0..<20 where RemoteCallBridge.shared.state == .initializing {
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
            for attempt in 0..<6 {
                if RemoteCallBridge.shared.state == .connected { break }
                if await RemoteCallBridge.shared.connect() {
                    AppLog.shared.log(.info, .runtime, "RemoteCall reattached for tweak cleanup")
                    break
                }
                guard attempt < 5 else { break }
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
        await stopEngine(engine, packageID: packageID)
        AppLog.shared.log(.info, .runtime, "Tweak stopped\(name.map { ": \($0)" } ?? "")")
        #endif
    }

    #if !targetEnvironment(simulator)
    /// Creates, validates and executes the real JavaScriptCore engine. The
    /// caller decides whether the returned engine stays installed (persistent)
    /// or is stopped immediately (one-shot action).
    private func makeEngine(_ package: InstalledPackage) async throws -> JSTweakEngine {
        guard RemoteCallBridge.shared.state == .connected, KernelRWBridge.shared.state == .ready else {
            states[package.packageID] = .failed(TweakRuntimeError.remoteNotConnected.localizedDescription)
            throw TweakRuntimeError.remoteNotConnected
        }
        guard let entry = package.manifest.entryPoint else {
            throw TweakRuntimeError.entryPointMissing("(manifest has no entryPoint)")
        }
        let root = AppPaths.packageDirectory(for: package.packageID).appendingPathComponent("contents", isDirectory: true).standardizedFileURL
        let scriptURL = root.appendingPathComponent(entry).standardizedFileURL
        guard scriptURL.path.hasPrefix(root.path + "/"), FileManager.default.fileExists(atPath: scriptURL.path) else {
            throw TweakRuntimeError.entryPointMissing(entry)
        }
        let script: String
        do {
            script = try String(contentsOf: scriptURL, encoding: .utf8)
        } catch {
            throw TweakRuntimeError.unreadableScript(error.localizedDescription)
        }
        if let existing = engines[package.packageID] {
            await stopEngine(existing, packageID: package.packageID)
        }
        states[package.packageID] = .starting
        let engine = JSTweakEngine(label: package.packageID)
        engine.setLogHandler { message in
            AppLog.shared.log(.info, .runtime, "[\(package.name)] \(message)")
        }
        let compiled = JSTweakParams.compile(script: script, values: package.configuration,
                                             fields: package.manifest.config)
        let types = Dictionary(uniqueKeysWithValues: package.manifest.config.map { ($0.key, $0.type.rawValue) })
        let succeeded: Bool = await withCheckedContinuation { continuation in
            engine.run(script: compiled.code, name: package.name, values: compiled.values, types: types) { ok in
                continuation.resume(returning: ok)
            }
        }
        guard succeeded else {
            engine.stop()
            states[package.packageID] = .failed("JavaScriptCore reported an execution error")
            throw TweakRuntimeError.executionFailed("JavaScriptCore reported an execution error; inspect Logs for the exception")
        }
        return engine
    }

    private func stopEngine(_ engine: JSTweakEngine, packageID: String) async {
        // A broken tweak or a stale SpringBoard RemoteCall can block its
        // on_cleanup handler forever. Bound the wait so one teardown cannot
        // keep a switch, a deletion or the language relaunch wedged. The
        // engine's own queue is retained by JSTweakEngine; the model now has
        // a hard upper bound and can report the failure.
        let gate = TweakStopGate()
        let timedOut = await gate.wait(timeout: 4.0) { completion in
            engine.stop(completion: completion)
        }
        if timedOut {
            AppLog.shared.log(.warning, .runtime,
                              "Tweak cleanup timed out after 4s; control released",
                              detail: packageID)
        }
        states[packageID] = .stopped
    }
    #else
    private func makeEngine(_ package: InstalledPackage) async throws -> JSTweakEngine {
        states[package.packageID] = .unsupported(TweakRuntimeError.simulator.localizedDescription)
        throw TweakRuntimeError.simulator
    }
    #endif

    func stopAll(enabled: [InstalledPackage], preservingBackgroundEffects: Bool = false) async {
        for package in enabled where package.enabled && package.manifest.activation == .persistent {
            if preservingBackgroundEffects, package.manifest.background == .persist {
                continue
            }
            await stop(packageID: package.packageID, name: package.name)
        }
    }

    /// Called after an explicit RemoteCall reconnection to restore persistent
    /// tweaks the user had previously enabled. One-shot actions are never
    /// replayed automatically. Failures stay visible per package.
    func restoreEnabledTweaks(_ installed: [InstalledPackage]) async {
        #if targetEnvironment(simulator)
        for package in installed where package.manifest.runtime == .javascript {
            states[package.packageID] = .unsupported(TweakRuntimeError.simulator.localizedDescription)
        }
        #else
        guard RemoteCallBridge.shared.state == .connected else { return }
        for package in installed
            where package.enabled
                && package.manifest.runtime == .javascript
                && package.manifest.activation == .persistent {
            if engines[package.packageID] != nil { continue }
            do { try await start(package) }
            catch {
                states[package.packageID] = .failed(error.localizedDescription)
                AppLog.shared.log(.error, .runtime, "Could not restore \(package.name)", detail: error.localizedDescription)
            }
        }
        #endif
    }

    func applyInstalledState(_ installed: [InstalledPackage]) {
        for package in installed {
            switch package.manifest.runtime {
            case .resourceOnly, .configuration:
                if states[package.packageID] == nil { states[package.packageID] = .storedOnly }
            case .nativeLibrary, .springBoardExtension, .unknown:
                states[package.packageID] = .unsupported(package.manifest.runtime.installSupport)
            case .javascript:
                if package.manifest.activation == .action {
                    if states[package.packageID] == nil { states[package.packageID] = .stopped }
                } else if !package.enabled && states[package.packageID] == nil {
                    states[package.packageID] = .stopped
                }
            }
        }
    }
}

/// Single-shot continuation used by `stopEngine`. Only the first signal wins:
/// either the engine's completion handler or the timeout resumes the waiter.
private final class TweakStopGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Bool, Never>?
    private var finished = false

    func wait(timeout: TimeInterval, start: (@escaping () -> Void) -> Void) async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            lock.lock()
            if finished {
                lock.unlock()
                continuation.resume(returning: false)
                return
            }
            self.continuation = continuation
            lock.unlock()
            start { [weak self] in self?.finish(timedOut: false) }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) { [weak self] in
                self?.finish(timedOut: true)
            }
        }
    }

    private func finish(timedOut: Bool) {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(returning: timedOut)
    }
}
