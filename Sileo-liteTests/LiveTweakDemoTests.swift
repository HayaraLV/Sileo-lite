import XCTest
@testable import Sileo_lite

private final class LiveLogBox: @unchecked Sendable {
    private let lock = NSLock()
    private var messages: [String] = []

    func append(_ message: String) {
        lock.lock(); messages.append(message); lock.unlock()
    }

    func snapshot() -> [String] {
        lock.lock(); defer { lock.unlock() }
        return messages
    }
}

/// Opt-in hardware checks. They are skipped in the normal suite and only run
/// with SILEO_LIVE_TWEAK_DEMO=1 in the test-runner environment.
final class LiveTweakDemoTests: XCTestCase {
    @MainActor
    func testLiveSpringBoardApplicationOpeningBindingsAreAvailable() async throws {
        guard ProcessInfo.processInfo.environment["SILEO_LIVE_TWEAK_DEMO"] == "1" else {
            throw XCTSkip("Set SILEO_LIVE_TWEAK_DEMO=1 to run the live device demo")
        }
        let kernel = KernelRWBridge.shared
        await kernel.initializeKernelRW()
        guard kernel.state == .ready else {
            XCTFail("Kernel R/W did not initialize: \(kernel.errorMessage ?? kernel.statusMessage)")
            return
        }
        let remote = RemoteCallBridge.shared
        let connected = await remote.connect()
        XCTAssertTrue(connected, "RemoteCall did not attach: \(remote.lastError ?? "unknown error")")
        guard connected else { return }

        let script = """
        (() => {
          var cls = r_class("LSApplicationWorkspace");
          var workspace = cls === "0x0" ? "0x0" : r_msg2_main(cls, "defaultWorkspace", "0x0", "0x0", "0x0", "0x0");
          var canOpen = workspace === "0x0" ? false : r_responds(workspace, "openApplicationWithBundleID:");
          log("DEMO_OPENAPP_PROBE class=" + cls + " workspace=" + workspace + " canOpen=" + canOpen);
        })();
        """

        let logs = LiveLogBox()
        let engine = JSTweakEngine(label: "live-tweak-demo-test")
        engine.setLogHandler { message in
            logs.append(message)
            AppLog.shared.log(.info, .runtime, "[LiveDemo] \(message)")
        }
        let runOK: Bool = await withCheckedContinuation { continuation in
            engine.run(script: script, name: "SpringBoardDemo", values: [:]) { ok in
                continuation.resume(returning: ok)
            }
        }
        XCTAssertTrue(runOK, "JavaScriptCore rejected the live probe script")
        let captured = logs.snapshot()
        XCTAssertTrue(captured.contains(where: { $0.contains("canOpen=true") }),
                      "SpringBoard did not expose the application-opening selector:\n\(captured.joined(separator: "\n"))")

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.stop { continuation.resume() }
        }
        await remote.disconnect(keepEngine: true)
    }
}
