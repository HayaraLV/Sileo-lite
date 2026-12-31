import XCTest
@testable import Sileo_lite

final class JSTweakEngineTests: XCTestCase {
    /// No RemoteCall is needed for this lifecycle contract: `on_cleanup`
    /// handlers must run when the engine stops, while bridge calls are still
    /// allowed, so persistent visual tweaks can restore SpringBoard.
    func testJSTweakCleanupHandlerRunsOnStop() async {
        final class Box: @unchecked Sendable {
            private let lock = NSLock()
            private var lines: [String] = []
            func append(_ line: String) { lock.lock(); lines.append(line); lock.unlock() }
            func snapshot() -> [String] { lock.lock(); defer { lock.unlock() }; return lines }
        }
        let box = Box()
        let engine = JSTweakEngine(label: "cleanup-unit-test")
        engine.setLogHandler { box.append($0) }
        let script = """
        log("typeof=" + typeof on_cleanup);
        on_cleanup(function() { log("CLEANUP_RAN"); });
        """
        let runOK: Bool = await withCheckedContinuation { continuation in
            engine.run(script: script, name: "CleanupTest", values: [:]) { ok in
                continuation.resume(returning: ok)
            }
        }
        XCTAssertTrue(runOK)
        XCTAssertTrue(box.snapshot().contains(where: { $0.contains("typeof=function") }))
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.stop { continuation.resume() }
        }
        XCTAssertTrue(box.snapshot().contains(where: { $0.contains("CLEANUP_RAN") }),
                      "Cleanup callback did not run:\n\(box.snapshot().joined(separator: "\n"))")
    }
}

final class JSTweakRuntimeCompatibilityTests: XCTestCase {
    final class LogBox: @unchecked Sendable {
        private let lock = NSLock()
        private var lines: [String] = []
        func append(_ line: String) { lock.lock(); lines.append(line); lock.unlock() }
        func snapshot() -> [String] { lock.lock(); defer { lock.unlock() }; return lines }
    }

    func testPreludeExposesInlineCompatibilityAPIsAndTypedPrefs() async {
        let box = LogBox()
        let engine = JSTweakEngine(label: "compat-prelude-unit-test")
        engine.setLogHandler { box.append($0) }
        let script = """
        log([
          typeof cls, typeof views, typeof hook, typeof always,
          typeof onPrefs, typeof onSwitch, typeof whenGone,
          typeof after, typeof every, typeof device, device.system.length > 0
        ].join(','));
        log(String(pref('enabled')) + ':' + typeof pref('enabled'));
        log(String(pref('size')) + ':' + typeof pref('size'));
        log(String(pref('missing')));
        onSwitch(function(enabled) { log('SWITCH=' + enabled); });
        """
        let ok: Bool = await withCheckedContinuation { continuation in
            engine.run(script: script, name: "CompatPrelude",
                       values: ["enabled": "true", "size": "42"],
                       types: ["enabled": "toggle", "size": "slider"]) { continuation.resume(returning: $0) }
        }
        XCTAssertTrue(ok)
        let text = box.snapshot().joined(separator: "\n")
        XCTAssertTrue(text.contains("function,function,function,function,function,function,function,function,function,object,true"), text)
        XCTAssertTrue(text.contains("true:boolean"), text)
        XCTAssertTrue(text.contains("42:number"), text)
        XCTAssertTrue(text.contains("undefined"), text)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.stop { continuation.resume() }
        }
        XCTAssertTrue(box.snapshot().joined(separator: "\n").contains("SWITCH=false"),
                      box.snapshot().joined(separator: "\n"))
    }

    func testLivePreferencesInvokeOnPrefsWithoutRestart() async {
        let box = LogBox()
        let engine = JSTweakEngine(label: "compat-live-prefs-\(UUID().uuidString)")
        engine.setLogHandler { box.append($0) }
        let script = """
        var size = 42;
        log('INITIAL=' + pref('size') + ':' + size);
        onPrefs(function() { log('LIVE=' + pref('size') + ':' + typeof pref('size') + ':' + size); });
        """
        let ok: Bool = await withCheckedContinuation { continuation in
            engine.run(script: script, name: "LivePrefs",
                       values: ["size": "42"], types: ["size": "slider"]) { continuation.resume(returning: $0) }
        }
        XCTAssertTrue(ok)
        let applied: Bool = await withCheckedContinuation { continuation in
            engine.updatePreferences(values: ["size": "77"], types: ["size": "slider"]) {
                continuation.resume(returning: $0)
            }
        }
        XCTAssertTrue(applied)
        let text = box.snapshot().joined(separator: "\n")
        XCTAssertTrue(text.contains("INITIAL=42:42"), text)
        XCTAssertTrue(text.contains("LIVE=77:number:77"), text)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.stop { continuation.resume() }
        }
    }

    func testAfterAndEveryUseSecondsAndStopCallbacks() async {
        let box = LogBox()
        let fired = expectation(description: "timer callbacks")
        let runner = JSTweakEngine(label: "compat-timer-\(UUID().uuidString)")
        runner.setLogHandler { line in
            box.append(line)
            if line.contains("AFTER_DONE") { fired.fulfill() }
        }
        let script = """
        var ticks = 0;
        after(0.05, function() { log('AFTER_FIRED'); });
        var stop = every(0.05, function() {
          ticks += 1;
          log('EVERY_FIRED_' + ticks);
          if (ticks === 1) {
            stop();
          }
        });
        after(0.25, function() { log('AFTER_DONE'); });
        """
        let ok: Bool = await withCheckedContinuation { continuation in
            runner.run(script: script, name: "CompatTimers", values: [:]) { continuation.resume(returning: $0) }
        }
        XCTAssertTrue(ok)
        await fulfillment(of: [fired], timeout: 2.0)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            runner.stop { continuation.resume() }
        }
        let text = box.snapshot().joined(separator: "\n")
        XCTAssertTrue(text.contains("AFTER_FIRED"), text)
        XCTAssertTrue(text.contains("EVERY_FIRED_1"), text)
        XCTAssertFalse(text.contains("EVERY_FIRED_2"), text)
        XCTAssertTrue(text.contains("AFTER_DONE"), text)
    }

    func testSandboxMocksNewRuntimeAPIsAndRecordsCalls() async {
        let script = """
        var board = cls('SpringBoard');
        var frame = board.bounds();
        log('frame=' + frame.join(','));
        var direct = board.call('description');
        log('desc=' + String(direct));
        log('views=' + views('SBApplicationIcon').length);
        log('hook=' + hook('SBIconView', 'setAlpha:', function(self, alpha) {}));
        onPrefs(function(){});
        onSwitch(function(enabled){ log('sandbox-switch=' + enabled); });
        after(0.1, function(){ log('after-ok'); });
        var stop = every(0.1, function(){ log('every-ok'); });
        log('stop=' + typeof stop);
        log('dev=' + device.system);
        """
        let result = await TweakSandbox.simulate(script: script, manifest: FixtureSpec().manifest)
        XCTAssertEqual(result.status, "completed", "\(result.errors)")
        XCTAssertTrue(result.logs.contains("frame=0,0,100,100"), "\(result.logs)")
        XCTAssertGreaterThan(result.apiCalls["cls"] ?? 0, 0)
        XCTAssertGreaterThan(result.apiCalls["views"] ?? 0, 0)
        XCTAssertGreaterThan(result.apiCalls["hook"] ?? 0, 0)
        XCTAssertGreaterThan(result.apiCalls["onPrefs"] ?? 0, 0)
        XCTAssertGreaterThan(result.apiCalls["obj.bounds"] ?? 0, 0)
        XCTAssertTrue(result.logs.contains("after-ok"), "\(result.logs)")
        XCTAssertTrue(result.logs.contains("every-ok"), "\(result.logs)")
        XCTAssertTrue(result.logs.contains("stop=function"), "\(result.logs)")
        XCTAssertTrue(result.logs.contains("dev=27.0"), "\(result.logs)")
    }
}

final class ManifestActivationTests: XCTestCase {
    func testActivationDefaultsToPersistentAndDecodesAction() throws {
        let persistent = """
        {"id":"com.example.persistent","name":"Persistent","version":"1.0","runtime":"javascript"}
        """.data(using: .utf8)!
        let persistentManifest = try JSONDecoder().decode(TweakManifest.self, from: persistent)
        XCTAssertEqual(persistentManifest.activation, .persistent)
        XCTAssertEqual(persistentManifest.background, .restore)

        let action = """
        {"id":"com.example.action","name":"Action","version":"1.0","runtime":"javascript","activation":"action"}
        """.data(using: .utf8)!
        let actionManifest = try JSONDecoder().decode(TweakManifest.self, from: action)
        XCTAssertEqual(actionManifest.activation, .action)

        let background = """
        {"id":"com.example.visual","name":"Visual","version":"1.0","runtime":"javascript","activation":"persistent","background":"persist"}
        """.data(using: .utf8)!
        let backgroundManifest = try JSONDecoder().decode(TweakManifest.self, from: background)
        XCTAssertEqual(backgroundManifest.background, .persist)
    }

    func testColorAndSliderConfigurationFieldsDecode() throws {
        let json = """
        {
          "id":"com.example.colors","name":"Colors","version":"1.0","runtime":"javascript",
          "config":[
            {"key":"accent","title":"Accent colour","type":"color","defaultValue":"#72A7FF"},
            {"key":"intensity","title":"Intensity","type":"slider","defaultValue":"0.60","minimum":0,"maximum":1,"step":0.05}
          ]
        }
        """.data(using: .utf8)!
        let manifest = try JSONDecoder().decode(TweakManifest.self, from: json)
        XCTAssertEqual(manifest.config.map(\.type), [.color, .slider])
        XCTAssertEqual(manifest.config.first?.defaultValue, "#72A7FF")
        XCTAssertEqual(manifest.config.last?.step, 0.05)
    }
}
