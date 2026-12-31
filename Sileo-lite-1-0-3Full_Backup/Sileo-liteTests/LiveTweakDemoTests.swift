import XCTest
import UIKit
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
        await remote.teardownForLifecycle(reason: "live test")
    }

    /// Opens Safari, which backgrounds the test host. Keep this method
    /// alphabetically last among the live opt-in tests so later tests never
    /// initialize kernel/RemoteCall while the test process is backgrounded.
    @MainActor
    func testLiveZOpenURLThroughSpringBoard() async throws {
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
        await remote.teardownForLifecycle(reason: "live test")
    }

    /// Exercises the exact methods used by the app delegate when iOS
    /// backgrounds/foregrounds Sileo-lite. The kernel carrier must survive a
    /// background cycle while RemoteCall is destroyed and reattached.
    @MainActor
    func testLiveBackgroundCycleKeepsKernelAndRestoresRemoteCall() async throws {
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

        await AppModel.shared.handleAppDidEnterBackground()
        XCTAssertEqual(kernel.state, .ready)
        XCTAssertEqual(remote.state, .disconnected)
        XCTAssertTrue(laramgr.shared.dsready)
        AppLog.shared.log(.info, .runtime, "[LiveLifecycle] background teardown confirmed")

        await AppModel.shared.handleAppDidBecomeActive()
        XCTAssertEqual(kernel.state, .ready)
        XCTAssertEqual(remote.state, .connected)
        XCTAssertTrue(laramgr.shared.dsready)
        AppLog.shared.log(.info, .runtime, "[LiveLifecycle] foreground RemoteCall confirmed")

        await remote.teardownForLifecycle(reason: "live lifecycle test")
    }

    /// Runs the same bridge/cleanup sequence as the bundled Gravity tweak:
    /// JavaScriptCore → native Gravity Lite → real SpringBoard physics.
    @MainActor
    func testLiveGravityAppliesAndRestoresThroughJSBridge() async throws {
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
          var applied = sileo_gravity_apply({
            mode: "tilt",
            strength: 1.0,
            bounce: 0.35
          });
          log("LIVE_GRAVITY_APPLY=" + applied);
          if (applied) {
            on_cleanup(function() {
              log("LIVE_GRAVITY_STOP=" + sileo_gravity_stop());
            });
          }
        })();
        """
        let logs = LiveLogBox()
        let engine = JSTweakEngine(label: "live-gravity-test")
        engine.setLogHandler { message in
            logs.append(message)
            AppLog.shared.log(.info, .runtime, "[LiveGravity] \(message)")
        }
        let runOK: Bool = await withCheckedContinuation { continuation in
            engine.run(script: script, name: "GravityDemo", values: [:]) { ok in
                continuation.resume(returning: ok)
            }
        }
        XCTAssertTrue(runOK, "JavaScriptCore rejected the Gravity test script")
        XCTAssertTrue(logs.snapshot().contains(where: { $0.contains("LIVE_GRAVITY_APPLY=true") }),
                      "Gravity did not apply:\n\(logs.snapshot().joined(separator: "\n"))")
        try await Task.sleep(nanoseconds: 3_000_000_000)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.stop { continuation.resume() }
        }
        XCTAssertTrue(logs.snapshot().contains(where: { $0.contains("LIVE_GRAVITY_STOP=true") }),
                      "Gravity cleanup did not run:\n\(logs.snapshot().joined(separator: "\n"))")
        await remote.teardownForLifecycle(reason: "live gravity test")
    }

    @MainActor
    func testLiveGravityAndAniTimePendingCleanupAfterBackground() async throws {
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

        let gravity = SileoLiteVisualTweaks.gravityApply(mode: "tilt", strength: 1.0, bounce: 0.35)
        XCTAssertTrue(gravity.0, "Gravity did not apply: \(gravity.1)")
        let aniTime = SileoLiteVisualTweaks.aniTimeApply(
            animated: false, height: 92, offset: 0, tintHex: nil, seconds: false)
        XCTAssertTrue(aniTime.0, "AniTime did not apply: \(aniTime.1)")

        await remote.suspendForBackground()
        XCTAssertEqual(remote.state, .disconnected)
        let offlineGravity = SileoLiteVisualTweaks.gravityStop()
        XCTAssertFalse(offlineGravity.0, "Offline Gravity cleanup should be deferred")
        let offlineAniTime = SileoLiteVisualTweaks.aniTimeStop()
        XCTAssertFalse(offlineAniTime.0, "Offline AniTime cleanup should be deferred")

        let shouldReconnect = await remote.resumeAfterBackgroundIfNeeded()
        XCTAssertTrue(shouldReconnect)
        let reconnected = await remote.connect()
        XCTAssertTrue(reconnected, "RemoteCall did not reattach: \(remote.lastError ?? "unknown error")")
        let gravityCleanup = SileoLiteVisualTweaks.flushPendingGravityCleanup()
        XCTAssertTrue(gravityCleanup.0, "Gravity deferred cleanup failed: \(gravityCleanup.1)")
        let aniTimeCleanup = SileoLiteVisualTweaks.flushPendingAniTimeCleanup()
        XCTAssertTrue(aniTimeCleanup.0, "AniTime deferred cleanup failed: \(aniTimeCleanup.1)")
        await remote.teardownForLifecycle(reason: "live gravity/anitime pending cleanup test")
    }

    /// Starts a real RemoteCall initialization and immediately suspends the
    /// carrier. The bridge must wait for the in-flight attach before suspending
    /// and then attach cleanly after foreground. This is the rapid lifecycle
    /// race that previously left the session permanently failed.
    @MainActor
    func testLiveSuspendDuringConnectKeepsNextSessionHealthy() async throws {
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
        await remote.disconnect(keepEngine: true)
        let connectTask = Task { await remote.connect() }
        var sawInitializing = false
        for _ in 0..<100 {
            if remote.state == .initializing { sawInitializing = true; break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(sawInitializing, "RemoteCall connect never reached initializing")
        await remote.suspendForBackground()
        _ = await connectTask.value
        XCTAssertEqual(remote.state, .disconnected)
        let shouldReconnect = await remote.resumeAfterBackgroundIfNeeded()
        XCTAssertTrue(shouldReconnect)
        let reconnected = await remote.connect()
        XCTAssertTrue(reconnected, "RemoteCall did not reattach after the connect/suspend race: \(remote.lastError ?? "unknown error")")
        await remote.teardownForLifecycle(reason: "live connect/suspend race test")
    }

    @MainActor
    func testLiveStatusClockStatusBarColorsAndIslandGlowApplyAndRestore() async throws {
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

        let clock = SileoLiteVisualTweaks.statusClockApply(format: "HH:mm:ss")
        XCTAssertTrue(clock.0, "Status Clock did not apply: \(clock.1)")
        let colors = SileoLiteVisualTweaks.statusBarColorsApply(
            wifi: "#39D5FF", cellular: "#A783FF", network: "#FFB755", battery: "#4BDF88")
        XCTAssertTrue(colors.0, "Status Bar Colors did not apply: \(colors.1)")
        let glow = SileoLiteVisualTweaks.islandGlowApply(
            color: "#AF52DE", radius: 18, opacity: 0.8, keepVisible: true)
        XCTAssertTrue(glow.0, "Island Glow did not apply: \(glow.1)")
        try await Task.sleep(nanoseconds: 1_000_000_000)

        let clockStop = SileoLiteVisualTweaks.statusClockStop()
        XCTAssertTrue(clockStop.0, "Status Clock did not restore: \(clockStop.1)")
        let colorsStop = SileoLiteVisualTweaks.statusBarColorsStop()
        XCTAssertTrue(colorsStop.0, "Status Bar Colors did not restore: \(colorsStop.1)")
        let glowStop = SileoLiteVisualTweaks.islandGlowStop()
        XCTAssertTrue(glowStop.0, "Island Glow did not restore: \(glowStop.1)")
        await remote.teardownForLifecycle(reason: "live status bar/island test")
    }

    @MainActor
    func testLiveIconShapesSquareAndCustomMask() async throws {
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

        let square = SileoLiteVisualTweaks.iconShapesApply(shape: 3)
        XCTAssertTrue(square.0, "Square mask did not apply: \(square.1)")
        XCTAssertTrue(square.1.contains("Square"), "Unexpected square reply: \(square.1)")
        XCTAssertTrue(SileoLiteVisualTweaks.iconShapesStop().0)

        let source = FileManager.default.temporaryDirectory
            .appendingPathComponent("live-icon-mask-\(UUID().uuidString).png")
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96), format: format)
        let mask = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 18, y: 18, width: 60, height: 60))
        }
        try XCTUnwrap(mask.pngData()).write(to: source)
        let storedPath = try SileoImageStorage.importPNG(
            from: source, packageID: "com.sileolite.live.shapes", key: "customMask")
        defer {
            if let storedURL = SileoImageStorage.fileURL(for: storedPath) {
                try? FileManager.default.removeItem(at: storedURL)
            }
            try? FileManager.default.removeItem(at: source)
        }
        let custom = SileoLiteVisualTweaks.iconShapesApply(shape: 4, customMaskPath: storedPath)
        XCTAssertTrue(custom.0, "Custom mask did not apply: \(custom.1)")
        XCTAssertTrue(custom.1.contains("Custom"), "Unexpected custom mask reply: \(custom.1)")
        XCTAssertTrue(SileoLiteVisualTweaks.iconShapesStop().0)
        await remote.teardownForLifecycle(reason: "live icon-shape custom mask test")
    }

    /// Runs the AniTime package through the same JavaScriptCore/native bridge
    /// path. The lock-screen-only overlay stays hidden while the app is in the
    /// foreground, but the native session and cleanup are real.
    @MainActor
    func testLiveAniTimeAppliesAndRestoresThroughJSBridge() async throws {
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
          var applied = sileo_anitime_apply({
            animated: false,
            height: 92,
            offset: 0,
            tint: "",
            seconds: false
          });
          log("LIVE_ANITIME_APPLY=" + applied);
          if (applied) {
            on_cleanup(function() {
              log("LIVE_ANITIME_STOP=" + sileo_anitime_stop());
            });
          }
        })();
        """
        let logs = LiveLogBox()
        let engine = JSTweakEngine(label: "live-anitime-test")
        engine.setLogHandler { message in
            logs.append(message)
            AppLog.shared.log(.info, .runtime, "[LiveAniTime] \(message)")
        }
        let runOK: Bool = await withCheckedContinuation { continuation in
            engine.run(script: script, name: "AniTimeDemo", values: [:]) { ok in
                continuation.resume(returning: ok)
            }
        }
        XCTAssertTrue(runOK, "JavaScriptCore rejected the AniTime test script")
        XCTAssertTrue(logs.snapshot().contains(where: { $0.contains("LIVE_ANITIME_APPLY=true") }),
                      "AniTime did not apply:\n\(logs.snapshot().joined(separator: "\n"))")
        try await Task.sleep(nanoseconds: 1_000_000_000)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.stop { continuation.resume() }
        }
        XCTAssertTrue(logs.snapshot().contains(where: { $0.contains("LIVE_ANITIME_STOP=true") }),
                      "AniTime cleanup did not run:\n\(logs.snapshot().joined(separator: "\n"))")
        await remote.teardownForLifecycle(reason: "live anitime test")
    }

    /// Exercises the custom-PNG path of Orbit through the real JS bridge. The
    /// image is normalized by SileoImageStorage and then transferred to
    /// SpringBoard; the native view keeps the configured 64 pt frame.
    @MainActor
    func testLiveOrbitAcceptsCustomPNGThroughJSBridge() async throws {
        guard ProcessInfo.processInfo.environment["SILEO_LIVE_TWEAK_DEMO"] == "1" else {
            throw XCTSkip("Set SILEO_LIVE_TWEAK_DEMO=1 to run the live device demo")
        }
        let source = FileManager.default.temporaryDirectory
            .appendingPathComponent("live-orbit-\(UUID().uuidString).png")
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 48), format: format)
        let sourceImage = renderer.image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 96, height: 48))
        }
        try XCTUnwrap(sourceImage.pngData()).write(to: source)
        let storedPath = try SileoImageStorage.importPNG(
            from: source, packageID: "com.sileolite.live.orbit", key: "customPNG")
        defer {
            if let storedURL = SileoImageStorage.fileURL(for: storedPath) {
                try? FileManager.default.removeItem(at: storedURL)
            }
            try? FileManager.default.removeItem(at: source)
        }
        XCTAssertTrue(SileoImageStorage.data(for: storedPath)?.isEmpty == false)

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
          var applied = sileo_icon_orbit_apply({
            speed: 8.0,
            size: 64.0,
            range: 0.9,
            customPNG: "\(storedPath)"
          });
          log("LIVE_ORBIT_CUSTOM_APPLY=" + applied);
          if (applied) {
            on_cleanup(function() {
              log("LIVE_ORBIT_CUSTOM_STOP=" + sileo_icon_orbit_stop());
            });
          }
        })();
        """
        let logs = LiveLogBox()
        let engine = JSTweakEngine(label: "live-orbit-custom-test")
        engine.setLogHandler { message in
            logs.append(message)
            AppLog.shared.log(.info, .runtime, "[LiveOrbitCustom] \(message)")
        }
        let runOK: Bool = await withCheckedContinuation { continuation in
            engine.run(script: script, name: "OrbitCustomPNGDemo", values: [:]) { ok in
                continuation.resume(returning: ok)
            }
        }
        XCTAssertTrue(runOK, "JavaScriptCore rejected the Orbit custom-PNG test script")
        XCTAssertTrue(logs.snapshot().contains(where: { $0.contains("LIVE_ORBIT_CUSTOM_APPLY=true") }),
                      "Orbit did not accept the custom PNG:\n\(logs.snapshot().joined(separator: "\n"))")
        try await Task.sleep(nanoseconds: 1_000_000_000)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.stop { continuation.resume() }
        }
        XCTAssertTrue(logs.snapshot().contains(where: { $0.contains("LIVE_ORBIT_CUSTOM_STOP=true") }),
                      "Orbit custom-PNG cleanup did not run:\n\(logs.snapshot().joined(separator: "\n"))")
        await remote.teardownForLifecycle(reason: "live orbit custom png test")
    }

    /// Destructive opt-in check of the original repeat path: prepare a live
    /// kernel/RemoteCall session, tear it down through the confirmed respring
    /// path, and show the real lara WebKit pressure payload. xcodebuild may
    /// lose its runner connection if SpringBoard actually restarts; the device
    /// log and systemCrashLogs are authoritative for that run.
    @MainActor
    func testLiveRespringTearsDownBeforeShowingPayload() async throws {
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

        let ok = await AppModel.shared.performConfirmedRespring()
        XCTAssertTrue(ok)
        XCTAssertNil(laramgr.shared.sbProc)
        XCTAssertFalse(laramgr.shared.dsready)
        AppLog.shared.log(.warning, .runtime, "[LiveRespring] teardown complete; showing WebKit payload")

        guard let root = (UIApplication.shared.delegate as? SileoLiteAppDelegate)?.window?.rootViewController else {
            XCTFail("Test host has no root view controller to present the respring payload")
            return
        }
        let payload = SileoRespringViewController()
        payload.modalPresentationStyle = .fullScreen
        root.present(payload, animated: false)
        try await Task.sleep(nanoseconds: 15_000_000_000)
        AppLog.shared.log(.warning, .runtime, "[LiveRespring] payload observation window ended")
        if payload.presentingViewController != nil {
            root.dismiss(animated: false)
        }
    }

    /// Opt-in live checks for the other native visual effects ported from
    /// Larp-iOS. Each effect is applied from JavaScriptCore, then removed by
    /// its own `on_cleanup` handler before the next one is attempted.
    @MainActor
    func testLiveSnowIconShapesBounceAndCylinderApplyAndRestore() async throws {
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

        let checks: [(name: String, apply: String, stop: String)] = [
            ("Snow",
             "var applied = sileo_snow_apply({density: 20, size: 5, speed: 60, fillScreen: false}); log('LIVE_SNOW_APPLY=' + applied); if (applied) on_cleanup(function(){ log('LIVE_SNOW_STOP=' + sileo_snow_stop()); });",
             "LIVE_SNOW_STOP=true"),
            ("IconShapes",
             "var applied = sileo_icon_shapes_apply({shape: 0}); log('LIVE_SHAPES_APPLY=' + applied); if (applied) on_cleanup(function(){ log('LIVE_SHAPES_STOP=' + sileo_icon_shapes_stop()); });",
             "LIVE_SHAPES_STOP=true"),
            ("IconBounce",
             "var applied = sileo_icon_bounce_apply({lift: 12}); log('LIVE_BOUNCE_APPLY=' + applied); if (applied) on_cleanup(function(){ log('LIVE_BOUNCE_STOP=' + sileo_icon_bounce_stop()); });",
             "LIVE_BOUNCE_STOP=true"),
            ("Cylinder",
             "var applied = sileo_cylinder_apply({rotation: 90, reverse: false}); log('LIVE_CYLINDER_APPLY=' + applied); if (applied) on_cleanup(function(){ log('LIVE_CYLINDER_STOP=' + sileo_cylinder_stop()); });",
             "LIVE_CYLINDER_STOP=true"),
            ("SileoOrbit",
             "var applied = sileo_icon_orbit_apply({speed: 4.0, size: 64, range: 0.9}); log('LIVE_ORBIT_APPLY=' + applied); if (applied) on_cleanup(function(){ log('LIVE_ORBIT_STOP=' + sileo_icon_orbit_stop()); });",
             "LIVE_ORBIT_STOP=true")
        ]

        for check in checks {
            let logs = LiveLogBox()
            let engine = JSTweakEngine(label: "live-visual-\(check.name)")
            engine.setLogHandler { message in
                logs.append(message)
                AppLog.shared.log(.info, .runtime, "[LiveVisual:\(check.name)] \(message)")
            }
            let runOK: Bool = await withCheckedContinuation { continuation in
                engine.run(script: check.apply, name: check.name, values: [:]) { ok in
                    continuation.resume(returning: ok)
                }
            }
            XCTAssertTrue(runOK, "JavaScriptCore rejected \(check.name)")
            XCTAssertTrue(logs.snapshot().contains(where: { $0.contains("APPLY=true") }),
                          "\(check.name) did not apply:\n\(logs.snapshot().joined(separator: "\n"))")
            try await Task.sleep(nanoseconds: 1_500_000_000)
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                engine.stop { continuation.resume() }
            }
            XCTAssertTrue(logs.snapshot().contains(where: { $0.contains(check.stop) }),
                          "\(check.name) cleanup did not run:\n\(logs.snapshot().joined(separator: "\n"))")
            AppLog.shared.log(.info, .runtime, "[LiveVisual] \(check.name) apply/cleanup confirmed")
        }
        await remote.teardownForLifecycle(reason: "live visuals test")
    }

    /// The visible effect must survive the app's RemoteCall/kernel-carrier
    /// suspension, otherwise the effects disappear as soon as the user goes to
    /// the Home Screen. This test suspends the bridge without running cleanup,
    /// verifies both JS cleanup markers did not fire, reconnects, then stops
    /// Gravity and Sileo Orbit through their own on_cleanup handlers.
    @MainActor
    func testLiveVisualEffectSurvivesRemoteCallSuspension() async throws {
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

        let logs = LiveLogBox()
        let engine = JSTweakEngine(label: "live-background-visual")
        engine.setLogHandler { message in
            logs.append(message)
            AppLog.shared.log(.info, .runtime, "[LiveBackgroundVisual] \(message)")
        }
        let script = """
        var applied = sileo_gravity_apply({ mode: "shake", strength: 1.0, bounce: 0.35 });
        log("LIVE_BG_GRAVITY_APPLY=" + applied);
        if (applied) on_cleanup(function(){ log("LIVE_BG_GRAVITY_STOP=" + sileo_gravity_stop()); });
        var orbit = sileo_icon_orbit_apply({ speed: 5.0, size: 64, range: 0.9 });
        log("LIVE_BG_ORBIT_APPLY=" + orbit);
        if (orbit) on_cleanup(function(){ log("LIVE_BG_ORBIT_STOP=" + sileo_icon_orbit_stop()); });
        """
        let runOK: Bool = await withCheckedContinuation { continuation in
            engine.run(script: script, name: "BackgroundVisuals", values: [:]) { ok in
                continuation.resume(returning: ok)
            }
        }
        XCTAssertTrue(runOK)
        XCTAssertTrue(logs.snapshot().contains(where: { $0.contains("LIVE_BG_GRAVITY_APPLY=true") }))
        XCTAssertTrue(logs.snapshot().contains(where: { $0.contains("LIVE_BG_ORBIT_APPLY=true") }))

        await remote.suspendForBackground()
        XCTAssertEqual(remote.state, .disconnected)
        try await Task.sleep(nanoseconds: 2_000_000_000)
        XCTAssertFalse(logs.snapshot().contains(where: { $0.contains("LIVE_BG_GRAVITY_STOP") }),
                       "Background suspension must not remove the visible Gravity effect")
        XCTAssertFalse(logs.snapshot().contains(where: { $0.contains("LIVE_BG_ORBIT_STOP") }),
                       "Background suspension must not remove the visible Sileo Orbit effect")
        AppLog.shared.log(.info, .runtime, "[LiveBackgroundVisual] Gravity and Sileo Orbit survived RemoteCall suspension")

        // Simulate the real bug: the switch is turned off while RemoteCall is
        // still detached. Cleanup must be remembered and completed when the
        // next real session is available (instead of silently losing it).
        let offlineOrbitStop = SileoLiteVisualTweaks.sileoOrbitStop()
        XCTAssertFalse(offlineOrbitStop.0, "Offline cleanup cannot reach SpringBoard yet")

        let shouldReconnect = await remote.resumeAfterBackgroundIfNeeded()
        XCTAssertTrue(shouldReconnect)
        let reconnected = await remote.connect()
        XCTAssertTrue(reconnected, "RemoteCall did not reattach: \(remote.lastError ?? "unknown error")")
        let pendingCleanup = SileoLiteVisualTweaks.flushPendingOrbitCleanup()
        XCTAssertTrue(pendingCleanup.0, "Deferred Orbit cleanup failed: \(pendingCleanup.1)")
        XCTAssertTrue(pendingCleanup.1.contains("removed"), "Unexpected Orbit cleanup reply: \(pendingCleanup.1)")
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.stop { continuation.resume() }
        }
        XCTAssertTrue(logs.snapshot().contains(where: { $0.contains("LIVE_BG_GRAVITY_STOP=true") }),
                      "Foreground cleanup did not remove Gravity:\n\(logs.snapshot().joined(separator: "\n"))")
        XCTAssertTrue(logs.snapshot().contains(where: { $0.contains("LIVE_BG_ORBIT_STOP=true") }),
                      "Foreground cleanup did not remove Sileo Orbit:\n\(logs.snapshot().joined(separator: "\n"))")
        await remote.teardownForLifecycle(reason: "live background visual test")
    }
}
