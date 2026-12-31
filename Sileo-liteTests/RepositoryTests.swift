import XCTest
import CryptoKit
@testable import Sileo_lite

final class RepositoryTests: XCTestCase {
    private var root: URL!

    override func setUp() {
        super.setUp()
        root = temporaryRoot("repository")
        AppPaths.overrideRoot = root
        MockURLProtocol.uninstall()
    }

    override func tearDown() {
        MockURLProtocol.uninstall()
        if let root { try? FileManager.default.removeItem(at: root) }
        AppPaths.overrideRoot = nil
        super.tearDown()
    }

    func testSignedJSONIndexRequiresPinnedEd25519SignatureAndParsesMetadata() async throws {
        var spec = FixtureSpec()
        spec.dependencies = [DependencyRequirement(alternatives: [DependencyAtom(name: "firmware", constraints: [VersionConstraint(operation: .greaterOrEqual, version: "26.0")])])]
        let artifact = try spec.deb()
        let entries = [spec.indexObject(filename: "debs/safe.deb", sha256: sha256(artifact), artifactSize: artifact.count)]
        let signed = try signedIndex(entries: entries)
        MockURLProtocol.install { request in
            switch request.url?.path {
            case "/repo/index.json": return (httpResponse(request.url!), signed.index)
            case "/repo/index.json.sig": return (httpResponse(request.url!), Data(signed.signature.utf8))
            default: return (httpResponse(request.url!, status: 404), Data())
            }
        }
        let manager = RepositoryManager(session: mockSession())
        let source = RepositorySource(url: "https://fixture.example/repo/index.json", indexKind: .sileoLiteJSON,
                                      publicKeyBase64: signed.publicKey)
        let result = try await manager.refresh(source)
        XCTAssertTrue(result.source.lastSignatureVerified)
        XCTAssertEqual(result.source.name, "Fixture Signed Repository")
        XCTAssertEqual(result.packages.count, 1)
        let package = try XCTUnwrap(result.packages.first)
        XCTAssertEqual(package.packageID, spec.id)
        XCTAssertEqual(package.downloadURL, "https://fixture.example/repo/debs/safe.deb")
        XCTAssertEqual(package.minIOS, "26.0")
        XCTAssertEqual(package.popularity, 77)
        XCTAssertEqual(package.dependencies.first?.alternatives.first?.name, "firmware")
        XCTAssertEqual(PackageVerifier.sourceTrust(result.source).0, .verified)
        let cached = await manager.loadCached(sourceID: result.source.id)
        XCTAssertEqual(cached.count, 1)

        // A different pinned key must reject the same signed body.
        let attacker = Curve25519.Signing.PrivateKey()
        let wrongKeySource = RepositorySource(url: source.url, indexKind: .sileoLiteJSON,
                                              publicKeyBase64: attacker.publicKey.rawRepresentation.base64EncodedString())
        do {
            _ = try await manager.refresh(wrongKeySource)
            XCTFail("Expected signature verification failure")
        } catch let error as RepositoryError {
            guard case .invalidSignature = error else { return XCTFail("Wrong error: \(error)") }
        }
    }

    func testCyanideTweaksJSONIndexResolvesRepoNameAndDirectScripts() async throws {
        let feed: [String: Any] = [
            "repoName": "Cyanide Repo",
            "author": "Repo Author",
            "tweaks": [
                ["id": "com.fixture.cyanide", "name": "Cyanide Tweak", "description": "JS tweak", "version": "", "scriptURL": "https://fixture.example/scripts/cyanide.js"],
                ["id": "bad id", "name": "Invalid", "scriptURL": "https://fixture.example/scripts/bad.js"]
            ]
        ]
        let body = try JSONSerialization.data(withJSONObject: feed, options: [.sortedKeys])
        MockURLProtocol.install { request in
            guard let url = request.url else { throw FixtureError.invalidResponse }
            if url.path == "/repo/stable.json" { return (httpResponse(url), body) }
            return (httpResponse(url, status: 404), Data())
        }
        let manager = RepositoryManager(session: mockSession())
        let result = try await manager.refresh(RepositorySource(url: "https://fixture.example/repo/stable.json"))
        XCTAssertEqual(result.source.name, "Cyanide Repo")
        XCTAssertEqual(result.source.indexKind, .sileoLiteJSON)
        XCTAssertEqual(result.packages.count, 1)
        let package = try XCTUnwrap(result.packages.first)
        XCTAssertEqual(package.packageID, "com.fixture.cyanide")
        XCTAssertEqual(package.author, "Repo Author")
        XCTAssertEqual(package.version, "0.0.0")
        XCTAssertEqual(package.runtimeHint, "javascript")
        XCTAssertEqual(package.downloadURL, "https://fixture.example/scripts/cyanide.js")
        XCTAssertTrue(package.sha256.isEmpty)
        XCTAssertTrue(package.isDirectJavaScript)
        XCTAssertEqual(result.source.packageCount, 1)
    }

    func testCyanideTweaksJSONIndexRejectsOversizedFeed() async throws {
        var tweaks: [[String: Any]] = []
        for index in 0..<256 {
            tweaks.append([
                "id": "com.fixture.big\(index)",
                "name": "Big \(index)",
                "version": "1.0.0",
                "scriptURL": "https://fixture.example/\(String(repeating: "a", count: 2048))\(index).js"
            ])
        }
        let body = try JSONSerialization.data(withJSONObject: ["repoName": "Big", "tweaks": tweaks])
        XCTAssertGreaterThan(body.count, RepositoryManager.maximumCyanideRepoBytes)
        MockURLProtocol.install { request in
            guard let url = request.url else { throw FixtureError.invalidResponse }
            return (httpResponse(url), body)
        }
        do {
            _ = try await RepositoryManager(session: mockSession()).refresh(RepositorySource(url: "https://fixture.example/repo/stable.json"))
            XCTFail("Expected oversized Cyanide feed rejection")
        } catch let error as RepositoryError {
            guard case .responseTooLarge = error else { return XCTFail("Wrong error: \(error)") }
        }
    }

    func testInlineJSONScriptPackageParsesPrefsAndInstallsWithWarning() async throws {
        let script = """
        const label = pref('label') ?? 'Default';
        const count = Number(pref('amount') ?? 2);
        const on = pref('enabled') ?? false;
        log(label + count + (on ? '!' : ''));
        """
        let feed: [String: Any] = [
            "name": "Inline Tweak Repo",
            "description": "Inline script test source",
            "packages": [[
                "id": "com.fixture.inline",
                "name": "Inline Pref Tweak",
                "version": "1.2.3",
                "author": "Inline Author",
                "description": "Inline script with prefs",
                "script": script,
                "section": "Tweaks",
                "prefs": [
                    ["kind": "switch", "key": "enabled", "title": "Enabled", "default": 1],
                    ["kind": "slider", "key": "amount", "title": "Amount", "default": 2, "min": 0, "max": 5, "step": 1],
                    ["kind": "text", "key": "label", "title": "Label", "default": "Hello"],
                    ["kind": "note", "title": "Informational note without key"]
                ]
            ]]
        ]
        let body = try JSONSerialization.data(withJSONObject: feed, options: [.sortedKeys])
        MockURLProtocol.install { request in
            guard let url = request.url else { throw FixtureError.invalidResponse }
            if url.path == "/repo/stable.json" { return (httpResponse(url), body) }
            return (httpResponse(url, status: 404), Data())
        }
        let repoManager = RepositoryManager(session: mockSession())
        let refreshed = try await repoManager.refresh(RepositorySource(url: "https://fixture.example/repo/stable.json"))
        XCTAssertEqual(refreshed.source.name, "Inline Tweak Repo")
        XCTAssertEqual(refreshed.packages.count, 1)
        let package = try XCTUnwrap(refreshed.packages.first)
        XCTAssertEqual(package.packageID, "com.fixture.inline")
        XCTAssertEqual(package.runtimeHint, "javascript")
        XCTAssertTrue(package.isDirectJavaScript)
        XCTAssertEqual(package.inlineScript, script)
        XCTAssertEqual(package.inlineConfig?.map(\.key), ["enabled", "amount", "label"])
        XCTAssertTrue(package.inlineConfig?.allSatisfy { ($0.warning ?? "").contains("WARNING") } == true)
        XCTAssertEqual(package.inlineConfig?.first { $0.key == "enabled" }?.type, .toggle)
        XCTAssertEqual(package.inlineConfig?.first { $0.key == "enabled" }?.defaultValue, "true")
        XCTAssertEqual(package.inlineConfig?.first { $0.key == "amount" }?.maximum, 5)
        XCTAssertEqual(package.inlineConfig?.first { $0.key == "amount" }?.step, 1)
        XCTAssertTrue(package.downloadURL.contains("#inline-com.fixture.inline"))

        let manager = PackageManager(session: mockSession())
        let sources = [refreshed.source.id: refreshed.source]
        let inspection = try await manager.inspect(package, sources: sources, snapshot: fixtureSnapshot())
        XCTAssertEqual(inspection.trust, .trusted)
        XCTAssertEqual(inspection.verification.checks.first { $0.id == "sha256" }?.status, .warning)
        XCTAssertEqual(inspection.verification.checks.first { $0.id == "config" }?.detail.contains("WARNING"), true)
        XCTAssertEqual(inspection.verification.manifest?.config.count, 3)
        XCTAssertEqual(inspection.security.runtimeSimulation?.status, "completed", "\(inspection.security.runtimeSimulation?.errors ?? [])")
        XCTAssertTrue(inspection.security.detectedAPIs.contains("pref"))

        let outcome = try await manager.execute(
            actions: [PackageAction(kind: .install, package: package)],
            sources: sources, catalog: refreshed.packages, snapshot: fixtureSnapshot(), policy: InstallPolicy()
        )
        let installed = try XCTUnwrap(outcome.installed[package.packageID])
        XCTAssertEqual(installed.configuration["enabled"], "true")
        XCTAssertEqual(installed.configuration["amount"], "2")
        XCTAssertEqual(installed.configuration["label"], "Hello")
        XCTAssertTrue(installed.manifest.config.allSatisfy { ($0.warning ?? "").contains("WARNING") })
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: AppPaths.packageDirectory(for: package.packageID).appendingPathComponent("contents/SileoLite/main.js").path))
    }

    func testInlineTweakFeedRepinsChangedIndexAndInstallsComputedHelper() async throws {
        func makeBody(version: String, script: String) throws -> Data {
            let feed: [String: Any] = [
                "name": "Inline Lober-style Repo",
                "packages": [[
                    "id": "com.fixture.inline.repin",
                    "name": "Inline Repin Tweak",
                    "version": version,
                    "author": "Inline Author",
                    "description": "Inline script updated between refreshes",
                    "script": script,
                    "section": "Status Bar"
                ]]
            ]
            return try JSONSerialization.data(withJSONObject: feed, options: [.sortedKeys])
        }
        let scriptV1 = """
        function optional(obj, method) {
            try { return obj && obj[method](); } catch (_) { return null; }
        }
        log(String(optional({ text: function() { return 'ok'; } }, 'text')));
        """
        let scriptV2 = scriptV1 + "\nlog('v2');"
        var currentBody = try makeBody(version: "1.0.0", script: scriptV1)
        MockURLProtocol.install { request in
            guard let url = request.url else { throw FixtureError.invalidResponse }
            if url.path == "/repo/stable.json" { return (httpResponse(url), currentBody) }
            return (httpResponse(url, status: 404), Data())
        }
        let repoManager = RepositoryManager(session: mockSession())
        let first = try await repoManager.refresh(RepositorySource(url: "https://fixture.example/repo/stable.json"))
        XCTAssertFalse(first.source.indexChangedSincePin)
        XCTAssertEqual(PackageVerifier.sourceTrust(first.source).0, .trusted)
        let firstDigest = first.source.pinnedIndexDigest
        let firstBodyDigest = await RepositoryManager.sha256(currentBody)
        XCTAssertEqual(firstDigest, firstBodyDigest)

        // Inline-script feeds embed their package payload in the index, so a
        // republished feed is expected to receive a fresh pin just like the
        // built-in library instead of staying permanently Unknown.
        currentBody = try makeBody(version: "1.0.1", script: scriptV2)
        let second = try await repoManager.refresh(first.source)
        XCTAssertFalse(second.source.indexChangedSincePin)
        XCTAssertNil(second.source.lastError)
        let secondBodyDigest = await RepositoryManager.sha256(currentBody)
        XCTAssertEqual(second.source.pinnedIndexDigest, secondBodyDigest)
        XCTAssertNotEqual(second.source.pinnedIndexDigest, firstDigest)
        XCTAssertEqual(PackageVerifier.sourceTrust(second.source).0, .trusted)

        let package = try XCTUnwrap(second.packages.first)
        XCTAssertEqual(package.version, "1.0.1")
        let manager = PackageManager(session: mockSession())
        let sources = [second.source.id: second.source]
        let inspection = try await manager.inspect(package, sources: sources, snapshot: fixtureSnapshot())
        XCTAssertEqual(inspection.trust, .trusted)
        XCTAssertTrue(inspection.security.findings.contains { $0.ruleID == "js.dynamic-member" })
        XCTAssertTrue(inspection.security.findings.filter { $0.severity >= .high }.isEmpty)

        let outcome = try await manager.execute(
            actions: [PackageAction(kind: .install, package: package)],
            sources: sources, catalog: second.packages, snapshot: fixtureSnapshot(), policy: InstallPolicy()
        )
        XCTAssertEqual(outcome.changedPackageIDs, [package.packageID])
        XCTAssertNotNil(outcome.installed[package.packageID])
    }

    func testInlineJSONScriptRejectsOversizedScriptAndNonObjectPrefsSafely() throws {
        let source = RepositorySource(url: "https://fixture.example/repo/stable.json", indexKind: .sileoLiteJSON)
        let oversized = String(repeating: "a", count: PackageVerifier.maximumCyanideScriptBytes + 1)
        let feed: [String: Any] = ["name": "Bad", "packages": [[
            "id": "com.fixture.toobig", "name": "Too Big", "version": "1.0.0",
            "author": "A", "description": "d", "script": oversized, "prefs": "not-an-array"
        ]]]
        let data = try JSONSerialization.data(withJSONObject: feed)
        XCTAssertThrowsError(try DebianIndexParser.parseJSONIndex(data, source: source))
    }

    func testUnsignedDebianIndexIsPinnedAndLaterDigestChangeIsFlagged() async throws {
        let spec = FixtureSpec()
        let artifact = try spec.deb()
        func stanza(version: String, name: String) -> String {
            """
            Package: \(spec.id)
            Version: \(version)
            Architecture: iphoneos-arm64
            Name: \(name)
            Description: Fixture from live index
            Section: Tweaks
            Filename: debs/safe.deb
            Size: \(artifact.count)
            SHA256: \(sha256(artifact))
            Depends: firmware (>= 26.0)
            SileoLite-Runtime: javascript
            """
        }
        var body = Data((stanza(version: "1.0.0", name: "First Pin") + "\n").utf8)
        MockURLProtocol.install { request in
            switch request.url?.path {
            case "/repo/Packages.gz", "/repo/Packages.xz", "/repo/Packages.bz2":
                return (httpResponse(request.url!, status: 404), Data())
            case "/repo/Packages":
                return (httpResponse(request.url!), body)
            default:
                return (httpResponse(request.url!, status: 404), Data())
            }
        }
        let manager = RepositoryManager(session: mockSession())
        let firstSource = RepositorySource(url: "https://fixture.example/repo", indexKind: .debianFlat)
        let first = try await manager.refresh(firstSource)
        XCTAssertFalse(first.source.lastSignatureVerified)
        XCTAssertFalse(first.source.indexChangedSincePin)
        XCTAssertNotNil(first.source.pinnedIndexDigest)
        XCTAssertEqual(first.source.pinnedIndexDigest, sha256(body))
        XCTAssertEqual(PackageVerifier.sourceTrust(first.source).0, .trusted)
        let package = try XCTUnwrap(first.packages.first)
        XCTAssertEqual(package.name, "First Pin")
        XCTAssertEqual(package.downloadURL, "https://fixture.example/repo/debs/safe.deb")
        XCTAssertEqual(package.minIOS, "26.0")

        body = Data((stanza(version: "1.1.0", name: "Changed Pin") + "\n").utf8)
        let second = try await manager.refresh(first.source)
        XCTAssertTrue(second.source.indexChangedSincePin)
        XCTAssertNotNil(second.source.lastError)
        XCTAssertEqual(PackageVerifier.sourceTrust(second.source).0, .unknown)
        XCTAssertEqual(first.source.pinnedIndexDigest, sha256(Data((stanza(version: "1.0.0", name: "First Pin") + "\n").utf8)))

        // The bundled library is republished with each app release. Its
        // unsigned pin is refreshed instead of leaving the source permanently
        // flagged and hiding newly published tweaks.
        let builtInSource = RepositorySource(id: SileoLiteLibrary.builtInRepositoryID,
                                             url: "https://fixture.example/repo", indexKind: .debianFlat)
        let builtInFirst = try await manager.refresh(builtInSource)
        body = Data((stanza(version: "1.0.0", name: "Republished Library") + "\n").utf8)
        let builtInSecond = try await manager.refresh(builtInFirst.source)
        XCTAssertFalse(builtInSecond.source.indexChangedSincePin)
        XCTAssertNil(builtInSecond.source.lastError)
        XCTAssertEqual(builtInSecond.source.pinnedIndexDigest, sha256(body))
        XCTAssertEqual(PackageVerifier.sourceTrust(builtInSecond.source).0, .trusted)
    }

    func testGzipCompressedPackagesIndexIsDecompressed() async throws {
        let compressedBase64 = "H4sIAPWIM2sC/6WPzQ4BMRDH732KOXLYYrGHJiQbgoOIkLhXd5ZBP9J22Xh6XR7BnCaT/8dv9lLd5QUFKKt5TW1sPPLLmxw7oQ9kjYARz/mYlV5dKaLqBALIXa1BGzLpdTFhO6nTcZ1ssP8FsiUG5cnFb8TCaucxBKyATIUtRAyRreiB5uus8BwGXStPGztuynxaCJB/TmJwaKogoCavX9Ij9OYzyAs+7LNjKrfb9FF2aEykjuImn/IHzT6PqGH+FwEAAA=="
        let gzip = try XCTUnwrap(Data(base64Encoded: compressedBase64))
        MockURLProtocol.install { request in
            if request.url?.path == "/repo/Packages.gz" { return (httpResponse(request.url!), gzip) }
            return (httpResponse(request.url!, status: 404), Data())
        }
        let manager = RepositoryManager(session: mockSession())
        let result = try await manager.refresh(RepositorySource(url: "https://fixture.example/repo"))
        XCTAssertEqual(result.packages.first?.packageID, "com.fixture.gzip")
        XCTAssertEqual(result.packages.first?.name, "Gzip Package")
        XCTAssertEqual(result.packages.first?.version, "1.2.3")
        XCTAssertEqual(result.packages.first?.minIOS, "26.0")
    }

    func testRepositoryValidationRejectsInsecureAndMalformedKeys() {
        XCTAssertThrowsError(try RepositoryManager.validate(urlString: "http://example.com/repo", publicKey: nil))
        XCTAssertThrowsError(try RepositoryManager.validate(urlString: "file:///tmp/repo", publicKey: nil))
        XCTAssertNoThrow(try RepositoryManager.validate(urlString: "http://127.0.0.1:8080/repo", publicKey: nil))
        XCTAssertNoThrow(try RepositoryManager.validate(urlString: "https://example.com/repo/", publicKey: nil))
        XCTAssertThrowsError(try RepositoryManager.validate(urlString: "https://example.com/repo", publicKey: "not-a-key"))
    }

    func testFailedSyncReportsHTTPErrorAndKeepsNoSignatureClaim() async {
        MockURLProtocol.install { request in (httpResponse(request.url!, status: 503), Data()) }
        let manager = RepositoryManager(session: mockSession())
        do {
            _ = try await manager.refresh(RepositorySource(url: "https://fixture.example/offline"))
            XCTFail("Expected HTTP failure")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("503"), "Unexpected error: \(error)")
        }
    }

}
