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
