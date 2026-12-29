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
    case targetStopped

    var errorDescription: String? {
        switch self {
        case .unsupported(let message): return message
        case .simulator: return "JavaScript tweaks execute through SpringBoard RemoteCall, which is available only in the arm64 device build"
        case .remoteNotConnected: return "Connect a live SpringBoard RemoteCall session before starting a tweak"
        case .entryPointMissing(let path): return "Installed entry point is missing: \(path)"
        case .unreadableScript(let reason): return "Cannot read the installed JavaScript: \(reason)"
        case .executionFailed(let reason): return "JavaScript runtime failed: \(reason)"
        case .targetStopped: return "The package manager stopped this tweak"
        }
    }
}

/// Runtime supervisor. One real `JSTweakEngine` (lara's JavaScriptCore bridge
/// to SpringBoard RemoteCall) is kept per installed JavaScript package.
@MainActor
final class TweakRuntimeManager: ObservableObject {
    static let shared = TweakRuntimeManager()
    @Published private(set) var states: [String: TweakRuntimeState] = [:]

    #if !targetEnvironment(simulator)
    private var engines: [String: JSTweakEngine] = [:]
    #endif

    private init() {}

    func state(for packageID: String, manifest: TweakManifest) -> TweakRuntimeState {
        if let state = states[packageID] { return state }
        switch manifest.runtime {
        case .javascript: return .stopped
        case .resourceOnly, .configuration: return .storedOnly
        case .nativeLibrary, .springBoardExtension, .unknown: return .unsupported(manifest.runtime.installSupport)
        }
    }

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
        #if targetEnvironment(simulator)
        states[package.packageID] = .unsupported(TweakRuntimeError.simulator.localizedDescription)
        throw TweakRuntimeError.simulator
        #else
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
        let compiled = JSTweakParams.compile(script: script, values: package.configuration)
        let succeeded: Bool = await withCheckedContinuation { continuation in
            engine.run(script: compiled.code, name: package.name, values: compiled.values) { ok in
                continuation.resume(returning: ok)
            }
        }
        guard succeeded else {
            engine.stop()
            states[package.packageID] = .failed("JavaScriptCore reported an execution error")
            throw TweakRuntimeError.executionFailed("JavaScriptCore reported an execution error; inspect Logs for the exception")
        }
        engines[package.packageID] = engine
        states[package.packageID] = .running
        AppLog.shared.log(.success, .runtime, "Tweak enabled: \(package.name)", detail: "Package \(package.packageID) \(package.version)")
        #endif
    }

    func stop(packageID: String, name: String? = nil) async {
        #if targetEnvironment(simulator)
        states[packageID] = .stopped
        #else
        guard let engine = engines.removeValue(forKey: packageID) else {
            states[packageID] = .stopped
            return
        }
        await stopEngine(engine, packageID: packageID)
        AppLog.shared.log(.info, .runtime, "Tweak stopped\(name.map { ": \($0)" } ?? "")")
        #endif
    }

    #if !targetEnvironment(simulator)
    private func stopEngine(_ engine: JSTweakEngine, packageID: String) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.stop {
                continuation.resume()
            }
        }
        states[packageID] = .stopped
    }
    #endif

    func stopAll(enabled: [InstalledPackage]) async {
        for package in enabled where package.enabled {
            await stop(packageID: package.packageID, name: package.name)
        }
    }

    /// Called after an explicit RemoteCall reconnection to restore tweaks the
    /// user had previously enabled. Failures stay visible per package.
    func restoreEnabledTweaks(_ installed: [InstalledPackage]) async {
        #if targetEnvironment(simulator)
        for package in installed where package.manifest.runtime == .javascript {
            states[package.packageID] = .unsupported(TweakRuntimeError.simulator.localizedDescription)
        }
        #else
        guard RemoteCallBridge.shared.state == .connected else { return }
        for package in installed where package.enabled && package.manifest.runtime == .javascript {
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
                if !package.enabled, states[package.packageID] == nil { states[package.packageID] = .stopped }
            }
        }
    }
}
