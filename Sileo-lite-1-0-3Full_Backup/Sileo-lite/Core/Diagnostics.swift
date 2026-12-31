import Foundation
import Combine

enum DiagnosticLevel: String, Codable, Sendable {
    case ready, warning, failed, unavailable, informational
    var title: String {
        switch self {
        case .ready: return "Ready"
        case .warning: return "Attention"
        case .failed: return "Failed"
        case .unavailable: return "Unavailable"
        case .informational: return "Info"
        }
    }
}

struct DiagnosticCheck: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let title: String
    let subsystem: String
    let icon: String
    let level: DiagnosticLevel
    let summary: String
    let detail: String
}

struct DiagnosticSnapshot: Codable, Hashable, Sendable {
    var checks: [DiagnosticCheck] = []
    var generatedAt: Date = Date()
    var criticalFailures: Int { checks.filter { $0.level == .failed }.count }
    var attentionCount: Int { checks.filter { $0.level == .warning || $0.level == .unavailable }.count }
    var readyCount: Int { checks.filter { $0.level == .ready }.count }
}

@MainActor
final class DiagnosticsCenter: ObservableObject {
    static let shared = DiagnosticsCenter()
    @Published private(set) var snapshot = DiagnosticSnapshot()
    @Published private(set) var isRunning = false

    private init() {}

    func makeSnapshot(kernel: KernelRWBridge, remote: RemoteCallBridge, sources: [RepositorySource],
                      catalog: [PackageRecord], installed: [InstalledPackage], runtime: TweakRuntimeManager,
                      history: [OperationHistoryRecord], snapshot device: DeviceSnapshot,
                      settings: AppSettings, verifyRemote: Bool) async -> DiagnosticSnapshot {
        var checks: [DiagnosticCheck] = []
        func add(_ id: String, _ title: String, _ subsystem: String, _ icon: String,
                 _ level: DiagnosticLevel, _ summary: String, _ detail: String) {
            checks.append(DiagnosticCheck(id: id, title: title, subsystem: subsystem, icon: icon,
                                          level: level, summary: summary, detail: detail))
        }
        // Kernel R/W
        let kernelDetail: String
        let kernelLevel: DiagnosticLevel
        switch kernel.state {
        case .ready:
            kernelLevel = .ready
            kernelDetail = String(format: "libkrw ds_run succeeded. kernel_base=0x%llx kernel_slide=0x%llx", kernel.kernelBase, kernel.kernelSlide)
        case .unsupported(let message):
            kernelLevel = .unavailable; kernelDetail = message
        case .profileMissing:
            kernelLevel = .warning; kernelDetail = "No signed offsets profile for \(kernel.machine) / \(kernel.build). Profile sync is available in diagnostics."
        case .idle:
            kernelLevel = .informational; kernelDetail = "Signed profile loaded but the kernel exploit has not been initialized by the user."
        case .initializing:
            kernelLevel = .informational; kernelDetail = kernel.statusMessage.isEmpty ? "Initializing libkrw…" : kernel.statusMessage
        case .failed(let message):
            kernelLevel = .failed; kernelDetail = message
        }
        add("kernel", "Kernel R/W", "KernelRW", "memorychip", kernelLevel, kernel.state.title, kernelDetail)

        // RemoteCall
        var remoteLevel: DiagnosticLevel
        var remoteDetail: String
        switch remote.state {
        case .connected:
            remoteLevel = .ready
            remoteDetail = "SpringBoard pid \(remote.sessionPID). Requests \(remote.completedOperations) completed, \(remote.failedOperations) failed, \(remote.pendingOperations) queued."
            if verifyRemote {
                let ok = await remote.healthCheck()
                if ok {
                    remoteDetail += " Real getpid health check passed in \(remote.lastLatencyMilliseconds) ms."
                } else {
                    remoteLevel = .failed
                    remoteDetail += " Real getpid health check failed. Use Recover to drain and reconnect once."
                }
            }
        case .unsupported:
            remoteLevel = .unavailable
            remoteDetail = "SpringBoard RemoteCall is an arm64 iOS 27 device mechanism; it is not emulated in the simulator."
        case .disconnected:
            remoteLevel = .informational
            remoteDetail = "Kernel R/W ready status does not automatically attach RemoteCall. Connect explicitly."
        case .initializing:
            remoteLevel = .informational; remoteDetail = "Initializing RemoteCall handshake on SpringBoard…"
        case .failed(let message):
            remoteLevel = .failed; remoteDetail = message
        }
        add("remote", "RemoteCall", "RemoteCall", "point.3.connected.trianglepath.dotted", remoteLevel, remote.state.title, remoteDetail)

        // Runtime
        let jsInstalled = installed.filter { $0.manifest.runtime == .javascript }
        let runningCount = jsInstalled.filter { runtime.state(for: $0.packageID, manifest: $0.manifest).isRunning }.count
        let failedRuntimes = jsInstalled.filter {
            if case .failed = runtime.state(for: $0.packageID, manifest: $0.manifest) { return true }
            return false
        }
        add("runtime", "Tweak Runtime", "TweakRuntime", "bolt.fill",
            failedRuntimes.isEmpty ? (jsInstalled.isEmpty ? .informational : .ready) : .warning,
            jsInstalled.isEmpty ? "No JavaScript packages" : "\(runningCount) running of \(jsInstalled.count) installed",
            failedRuntimes.isEmpty ? "JavaScriptCore driver is connected to the live RemoteCall only when the user enables a JavaScript tweak. Native libraries and SpringBoard extensions are intentionally unsupported."
                : "Failed: \(failedRuntimes.map(\.name).joined(separator: ", "))")

        // Package installer / storage
        let storageOK = FileManager.default.isWritableFile(atPath: AppPaths.installedRoot.path)
        let integrityProblems = installed.filter { package in
            let root = AppPaths.packageDirectory(for: package.packageID).appendingPathComponent("contents", isDirectory: true)
            if package.manifest.runtime == .javascript {
                guard let entry = package.manifest.entryPoint else { return true }
                return !FileManager.default.fileExists(atPath: root.appendingPathComponent(entry).path)
            }
            return !FileManager.default.fileExists(atPath: root.path)
        }
        let successCount = history.filter { $0.outcome == "Completed" }.count
        let failureCount = history.filter { $0.outcome == "Failed" }.count
        add("installer", "Package Installer", "PackageInstaller", "shippingbox.fill",
            !storageOK ? .failed : (integrityProblems.isEmpty ? .ready : .warning),
            "\(installed.count) installed · \(successCount) committed · \(failureCount) failed",
            storageOK ? (integrityProblems.isEmpty ? "Atomic app-local installer storage is writable and every installed entry point is present. Payloads are never copied to system directories."
                                                        : "Missing payloads: \(integrityProblems.map(\.name).joined(separator: ", "))")
                      : "Application Support installer directory is not writable.")

        // Repository engine
        let activeSources = sources.filter(\.enabled)
        let brokenSources = activeSources.filter { $0.lastError != nil }
        let unsigned = activeSources.filter { !$0.lastSignatureVerified }
        add("repositories", "Repository Engine", "RepositoryEngine", "externaldrive.fill",
            activeSources.isEmpty ? .informational : (brokenSources.count == activeSources.count ? .failed : (brokenSources.isEmpty ? .ready : .warning)),
            activeSources.isEmpty ? "No repositories configured" : "\(activeSources.count) sources · \(catalog.count) records",
            activeSources.isEmpty ? "Add an HTTPS source to fetch real Packages or signed Sileo-lite JSON indexes."
                : "Refreshed: \(activeSources.filter { $0.lastRefresh != nil }.count)/\(activeSources.count). \(unsigned.count) source(s) without a verified repository signature. Errors: \(brokenSources.map { "\($0.displayName): \($0.lastError ?? "")" }.joined(separator: " | "))")

        // Sandbox
        add("sandbox", "Tweak Sandbox", "TweakSandbox", "lock.shield.fill", .ready,
            "Mocked JavaScriptCore context ready",
            "Static Esprima AST analysis runs on every JavaScript package; an isolated runtime simulation uses mocked APIs, cooperative step limits, and never binds RemoteCall, libkrw, VFS or file-system primitives. It is not an antivirus and does not predict kernel panics.")

        // Device / compatibility
        add("device", "Device & Compatibility", "Compatibility", "iphone.gen3", device.isSimulator ? .warning : .informational,
            "\(device.modelIdentifier) · iOS \(device.numericOSVersion) · \(device.architecture)",
            "Build SDK \(device.sdkVersion); product target iPhone 14 Pro (arm64) on iOS 27. lara's signed-profile backend documents iOS 27.0–27.2.1 coverage. \(device.isSimulator ? "This is a simulator build: kernel/Runtime behaviors are reported as unavailable, not as passing tests." : "Package compatibility is evaluated against the actual running iOS version.")")

        let newSnapshot = DiagnosticSnapshot(checks: checks, generatedAt: Date())
        snapshot = newSnapshot
        return newSnapshot
    }

    func update(_ newSnapshot: DiagnosticSnapshot) {
        snapshot = newSnapshot
    }
}
