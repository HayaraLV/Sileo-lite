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
          var controllerClass = r_class("SBApplicationController");
          var controller = controllerClass === "0x0" ? "0x0" : r_msg2_main(controllerClass, "sharedInstance", "0x0", "0x0", "0x0", "0x0");
          var bundle = r_nsstr("com.apple.Preferences");
          var app = controller !== "0x0" && r_responds(controller, "applicationWithBundleIdentifier:")
            ? r_msg2_main(controller, "applicationWithBundleIdentifier:", bundle, "0x0", "0x0", "0x0") : "0x0";
          var uiClass = r_class("UIApplication");
          var ui = uiClass === "0x0" ? "0x0" : r_msg2_main(uiClass, "sharedApplication", "0x0", "0x0", "0x0", "0x0");
          var out = [];
          out.push("controllerClass=" + controllerClass);
          out.push("controller=" + controller);
          out.push("app=" + app);
          out.push("app.launch=" + (app !== "0x0" && r_responds(app, "launch")));
          out.push("app.launchURL=" + (app !== "0x0" && r_responds(app, "launchWithURL:options:")));
          out.push("uiClass=" + uiClass);
          out.push("ui=" + ui);
          out.push("openURL=" + (ui !== "0x0" && r_responds(ui, "openURL:")));
          out.push("openURL2=" + (ui !== "0x0" && r_responds(ui, "openURL:options:completionHandler:")));
          out.push("nsurlClass=" + r_class("NSURL"));
          out.push("workspaceClass=" + r_class("SBWorkspace"));
          out.push("springBoardClass=" + r_class("SpringBoard"));
          log("DEMO_PROBE " + out.join(" "));
          r_msg2_main(bundle, "release", "0x0", "0x0", "0x0", "0x0");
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
        XCTAssertTrue(captured.contains(where: { $0.contains("openURL=true") || $0.contains("app.launch=true") }),
                      "SpringBoard did not expose a known application-opening selector:\n\(captured.joined(separator: "\n"))")

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.stop { continuation.resume() }
        }
        await remote.disconnect(keepEngine: true)
    }

    @MainActor
    func testLiveOpenURLThroughSpringBoard() async throws {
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
          var applicationClass = r_class("UIApplication");
          var urlClass = r_class("NSURL");
          var lockState = "unknown";
          var lockClass = r_class("SBLockScreenManager");
          var lockManager = lockClass === "0x0" ? "0x0" : r_msg2_main(lockClass, "sharedInstance", "0x0", "0x0", "0x0", "0x0");
          if (lockManager !== "0x0" && r_responds(lockManager, "isUILocked")) {
            lockState = r_msg2_main(lockManager, "isUILocked", "0x0", "0x0", "0x0", "0x0");
          }
          var application = applicationClass === "0x0" ? "0x0"
            : r_msg2_main(applicationClass, "sharedApplication", "0x0", "0x0", "0x0", "0x0");
          var string = r_nsstr("https://github.com/HayaraLV/Sileo-lite");
          var url = string === "0x0" || urlClass === "0x0" ? "0x0"
            : r_msg2_main(urlClass, "URLWithString:", string, "0x0", "0x0", "0x0");
          var options = r_msg2_main(r_class("NSDictionary"), "dictionary", "0x0", "0x0", "0x0", "0x0");
          if (application !== "0x0" && url !== "0x0" && options !== "0x0") {
            r_msg2_main(application, "openURL:options:completionHandler:", url, options, "0x0", "0x0");
          }
          log("LIVE_OPENURL2_CALLED locked=" + lockState);
          if (string !== "0x0") r_msg2_main(string, "release", "0x0", "0x0", "0x0", "0x0");
        })();
        """

        let logs = LiveLogBox()
        let engine = JSTweakEngine(label: "live-openurl-demo-test")
        engine.setLogHandler { message in
            logs.append(message)
            AppLog.shared.log(.info, .runtime, "[LiveOpenURL] \(message)")
        }
        let runOK: Bool = await withCheckedContinuation { continuation in
            engine.run(script: script, name: "SafariDemo", values: [:]) { ok in
                continuation.resume(returning: ok)
            }
        }
        let captured = logs.snapshot()
        XCTAssertTrue(runOK, "JavaScriptCore rejected the live openURL script")
        let proof = captured.last(where: { $0.contains("LIVE_OPENURL2_CALLED") })
        XCTAssertNotNil(proof, "openURL call was not logged:\n\(captured.joined(separator: "\n"))")
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.stop { continuation.resume() }
        }
        await remote.disconnect(keepEngine: true)
    }
}
