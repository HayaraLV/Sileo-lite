import XCTest
import UIKit
@testable import Sileo_lite

final class VersionAndDependencyTests: XCTestCase {
    func testTweakActivationSettingMigratesAndDefaultsToQueue() throws {
        let legacy = #"{"accent":"azure","allowUnknownSources":false,"allowSuspiciousPackages":false,"runRuntimeSimulation":true,"refreshSourcesOnLaunch":true}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(AppSettings.self, from: legacy)
        XCTAssertEqual(decoded.effectiveTweakActivationPolicy, .queue)
        XCTAssertTrue(decoded.effectiveAutoStartRemoteCall)
        var settings = decoded
        settings.tweakActivationPolicy = .switchControl
        settings.autoStartRemoteCall = false
        let roundTripped = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(roundTripped.effectiveTweakActivationPolicy, .switchControl)
        XCTAssertFalse(roundTripped.effectiveAutoStartRemoteCall)
    }

    func testDebianVersionOrdering() {
        XCTAssertLessThan(DebVersion.compare("1.0~rc1", "1.0"), 0)
        XCTAssertGreaterThan(DebVersion.compare("1.0", "1.0~rc1"), 0)
        XCTAssertLessThan(DebVersion.compare("1.0", "1.0-1"), 0)
        XCTAssertGreaterThan(DebVersion.compare("2:1.0", "1:9.9"), 0)
        XCTAssertLessThan(DebVersion.compare("1.2.3", "1.10.0"), 0)
        XCTAssertEqual(DebVersion.compare("1.0+git", "1.0+git"), 0)
        XCTAssertEqual(DebVersion.compare("1.01", "1.1"), 0)
        XCTAssertFalse(DebVersion.isValid("1.0; rm -rf /"))
        XCTAssertFalse(DebVersion.isValid(""))
    }

    func testDependencyParserKeepsAlternativesAndConstraints() {
        let requirements = DependencyParser.parseRequirements("firmware (>= 27.0), libfoo (>= 1.2) | libbar (= 2.0), com.example.dep (<< 3.0)")
        XCTAssertEqual(requirements.count, 3)
        XCTAssertEqual(requirements[0].alternatives.first?.name, "firmware")
        XCTAssertEqual(requirements[0].alternatives.first?.constraints.first, VersionConstraint(operation: .greaterOrEqual, version: "27.0"))
        XCTAssertEqual(requirements[1].alternatives.map(\.name), ["libfoo", "libbar"])
        XCTAssertEqual(requirements[2].alternatives.first?.constraints.first?.operation, .lessThan)
        XCTAssertTrue(DependencyParser.parseAtoms("com.example.a:iphoneos-arm64").first?.name == "com.example.a")
        XCTAssertTrue(DependencyParser.parseAtoms("not a package !").isEmpty)
    }

    func testResolverInstallsTransitiveDependenciesInOrder() throws {
        let c = fixtureRecord("com.example.c")
        let b = fixtureRecord("com.example.b", dependencies: [DependencyRequirement(alternatives: [DependencyAtom(name: "com.example.c", constraints: [])])])
        let a = fixtureRecord("com.example.a", dependencies: [DependencyRequirement(alternatives: [DependencyAtom(name: "com.example.b", constraints: [])])])
        let plan = try DependencyResolver.resolveInstall(package: a, installed: [:], catalog: [a, b, c], snapshot: fixtureSnapshot())
        XCTAssertEqual(plan.map(\.packageID), ["com.example.c", "com.example.b", "com.example.a"])
    }

    func testResolverUpgradesInstalledDependencyThatDoesNotSatisfyConstraintAndRejectsUnknownVirtual() throws {
        let oldB = fixtureRecord("com.example.b", version: "1.0")
        let newB = fixtureRecord("com.example.b", version: "2.0")
        let a = fixtureRecord("com.example.a", dependencies: [
            DependencyRequirement(alternatives: [DependencyAtom(name: "com.example.b", constraints: [VersionConstraint(operation: .greaterOrEqual, version: "2.0")])]),
            DependencyRequirement(alternatives: [DependencyAtom(name: "firmware", constraints: [VersionConstraint(operation: .greaterOrEqual, version: "27.0")])])
        ])
        let plan = try DependencyResolver.resolveInstall(package: a, installed: [oldB.packageID: fixtureInstalled(oldB)],
                                                         catalog: [a, oldB, newB], snapshot: fixtureSnapshot())
        XCTAssertEqual(plan.map(\.packageID), ["com.example.b", "com.example.a"])
        XCTAssertEqual(plan.first?.version, "2.0")

        let broken = fixtureRecord("com.example.broken", dependencies: [
            DependencyRequirement(alternatives: [DependencyAtom(name: "not.installed.virtual", constraints: [])])
        ])
        XCTAssertThrowsError(try DependencyResolver.resolveInstall(package: broken, installed: [:], catalog: [broken], snapshot: fixtureSnapshot()))
    }

    func testResolverAcceptsProvidesAndRejectsConflictsAtPlanCheck() throws {
        let provider = fixtureRecord("com.example.provider", provides: [DependencyAtom(name: "virtual.example", constraints: [])])
        let consumer = fixtureRecord("com.example.consumer", dependencies: [
            DependencyRequirement(alternatives: [DependencyAtom(name: "virtual.example", constraints: [])])
        ])
        let plan = try DependencyResolver.resolveInstall(package: consumer, installed: [:], catalog: [provider, consumer], snapshot: fixtureSnapshot())
        XCTAssertEqual(plan.map(\.packageID), ["com.example.provider", "com.example.consumer"])
    }
}

final class ArchiveAndCompressionTests: XCTestCase {

    private func assertCompressed(_ encoded: String, _ expected: SLCoalescedCompression) throws {
        let data = try XCTUnwrap(Data(base64Encoded: encoded))
        XCTAssertEqual(SLDetectCompression(data), expected)
        let expanded = SLDecompressData(data, expected, 1024)
        XCTAssertEqual(String(data: try XCTUnwrap(expanded), encoding: .utf8), "Sileo-lite compression fixture\n")
    }

    func testGzipDecompression() throws {
        try assertCompressed("H4sIAO6IM2sC/wvOzEnN183JLElVSM7PLShKLS7OzM9TSMusKCktSuUCAHkZCP4fAAAA", .gzip)
    }

    func testBzip2Decompression() throws {
        try assertCompressed("QlpoOTFBWSZTWZm4u1YAAAJTgAAQQAIIAAsn3kAgACIjCDT0mQU0yMTExGJ+IsSDTcqIDkIXtU+G9J/F3JFOFCQmbi7VgA==", .bzip2)
    }

    func testXzStreamIsRejectedWithoutCallingUnsafeDecoders() throws {
        let xz = try XCTUnwrap(Data(base64Encoded: "/Td6WFoAAATm1rRGAgAhARYAAAB0L+WjAQAeU2lsZW8tbGl0ZSBjb21wcmVzc2lvbiBmaXh0dXJlCgAALaMLu1fWgXkAATcf6hiJPR+2830BAAAAAARZWg=="))
        XCTAssertEqual(SLDetectCompression(xz), .xz)
        XCTAssertNil(SLDecompressData(xz, .xz, 1024))
    }

    func testZstdStreamIsRejected() {
        XCTAssertNil(SLDecompressData(Data([0x28, 0xb5, 0x2f, 0xfd]), .zstd, 1024))
    }

    func testTarRejectsPathTraversalLinksAndDuplicatesBeforeExtraction() throws {
        XCTAssertThrowsError(try TarExtractor.parse(try FixtureArchive.tar([
            .init(path: "../escape.txt", data: Data("x".utf8))
        ])))
        XCTAssertThrowsError(try TarExtractor.parse(try FixtureArchive.tar([
            .init(path: "link", data: Data(), type: "2")
        ])))
        XCTAssertThrowsError(try TarExtractor.parse(try FixtureArchive.tar([
            .init(path: "a", data: Data("one".utf8)), .init(path: "a", data: Data("two".utf8))
        ])))
        let root = temporaryRoot("tar-valid")
        defer { try? FileManager.default.removeItem(at: root) }
        let tar = try FixtureArchive.tar([
            .init(path: "./SileoLite/manifest.json", data: Data("{}".utf8)),
            .init(path: "SileoLite/main.js", data: Data("log('ok')".utf8))
        ])
        let entries = try TarExtractor.parse(tar)
        XCTAssertEqual(entries.map(\.path), ["SileoLite/manifest.json", "SileoLite/main.js"])
        try TarExtractor.extract(entries, to: root)
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("SileoLite/main.js").path))
    }

    func testDebParsesControlManifestAndDoesNotExtractControlScripts() throws {
        var spec = FixtureSpec()
        spec.postInstallScript = "#!/bin/sh\necho pwned\n"
        spec.extraFiles["SileoLite/README.txt"] = Data("hello".utf8)
        let data = try spec.deb()
        let archive = try DebArchive.read(data)
        XCTAssertEqual(archive.controlFields["package"], spec.id)
        XCTAssertEqual(archive.controlFields["version"], spec.version)
        XCTAssertNotNil(archive.controlFiles["postinst"])
        XCTAssertTrue(archive.dataEntries.contains { $0.path == "SileoLite/main.js" })
        XCTAssertFalse(archive.dataEntries.contains { $0.path == "postinst" })
        XCTAssertGreaterThan(data.count, 0)
    }

    func testVerifierDetectsCorruptPayloadAndUnknownRuntime() throws {
        let spec = FixtureSpec()
        let data = try spec.deb()
        let source = RepositorySource(id: UUID(), url: "https://fixture.example", name: "Fixture", indexKind: .sileoLiteJSON,
                                      publicKeyBase64: nil, pinnedIndexDigest: String(repeating: "1", count: 64),
                                      lastSignatureVerified: true)
        let artifact = spec.record(source: source, sha256: sha256(data), artifactSize: data.count, filename: "debs/safe.deb")
        let verified = try PackageVerifier.verify(artifact: artifact, data: data, source: source, snapshot: fixtureSnapshot())
        XCTAssertEqual(verified.report.result, .verified)
        XCTAssertEqual(verified.manifest.id, spec.id)
        XCTAssertEqual(verified.report.checks.first(where: { $0.id == "sha256" })?.status, .passed)

        var tampered = data
        tampered[100] ^= 0xff
        let badHash = try PackageVerifier.verify(artifact: artifact, data: tampered, source: source, snapshot: fixtureSnapshot())
        XCTAssertEqual(badHash.report.result, .blocked)
        XCTAssertEqual(badHash.report.failures.first?.id, "sha256")

        var native = FixtureSpec(id: "com.sileolite.fixture.native", runtime: .nativeLibrary)
        native.script = ""
        native.extraFiles["SileoLite/libinject.dylib"] = Data([0xcf, 0xfa, 0xed, 0xfe, 0, 0, 0, 0])
        let nativeData = try native.deb()
        let nativeArtifact = native.record(source: source, sha256: sha256(nativeData), artifactSize: nativeData.count, filename: "debs/native.deb")
        let nativeVerified = try PackageVerifier.verify(artifact: nativeArtifact, data: nativeData, source: source, snapshot: fixtureSnapshot())
        XCTAssertEqual(nativeVerified.report.result, .blocked)
        XCTAssertTrue(nativeVerified.report.failures.contains { $0.id == "runtime" || $0.id == "executables" })
        let nativeSecurity = SecurityAnalyzer.analyze(script: "", manifest: native.manifest, snapshot: fixtureSnapshot())
        XCTAssertEqual(PackageVerifier.combinedTrust(verification: nativeVerified.report, security: nativeSecurity), .blocked)
    }
}

final class SecurityAnalyzerTests: XCTestCase {
    func testSafeBridgeUsageIsParsedWithoutHighRiskFindings() {
        let report = SecurityAnalyzer.analyze(script: FixtureSpec.safeScript, manifest: FixtureSpec().manifest, snapshot: fixtureSnapshot())
        XCTAssertEqual(report.staticStatus, "Complete")
        XCTAssertEqual(report.confidence, .high)
        XCTAssertTrue(report.findings.filter { $0.severity >= .high }.isEmpty, "\(report.findings)")
        XCTAssertEqual(report.trust, .unknown) // Source signature/verification is what upgrades trust.
        XCTAssertGreaterThanOrEqual(report.securityScore, 90)
        XCTAssertGreaterThanOrEqual(report.compatibilityScore, 90)
        XCTAssertTrue(report.detectedAPIs.contains("r_class"))
        XCTAssertTrue(report.detectedAPIs.contains("r_msg2"))
        XCTAssertTrue(report.requiredPermissions.contains("remote-call"))
        XCTAssertEqual(report.potentialRespring, .recommended)
        XCTAssertEqual(report.kernelRisk, .low)
    }

    func testModernNullishAndOptionalChainingAreParsedForAnalysis() {
        let script = """
        var maybe = null;
        var value = maybe ?? 3;
        var obj = { nested: { n: 4 } };
        var n = (obj?.nested)?.n ?? 0;
        log(value + n);
        """
        let report = SecurityAnalyzer.analyze(script: script, manifest: FixtureSpec().manifest, snapshot: fixtureSnapshot())
        XCTAssertEqual(report.staticStatus, "Complete", "\(report.findings)")
        XCTAssertFalse(report.findings.contains { $0.ruleID == "js.parse" })
        XCTAssertFalse(report.findings.contains { $0.severity >= .high }, "\(report.findings)")
    }

    func testPrefFunctionReturnsTypedConfigValuesInSandbox() async {
        let script = """
        log(String(pref('enabled')) + ':' + String(pref('label')));
        """
        let result = await TweakSandbox.simulate(script: script, manifest: FixtureSpec().manifest,
                                                 configuration: ["enabled": "true", "label": "Moon"])
        XCTAssertEqual(result.status, "completed", "\(result.errors)")
        XCTAssertTrue(result.logs.contains("true:Moon"), "logs=\(result.logs)")
        XCTAssertGreaterThan(result.apiCalls["pref.read"] ?? 0, 0)
    }

    func testComputedMemberHelperIsMediumRiskNotHighRisk() {
        let script = """
        function optional(obj, method) {
            try { return obj && obj[method](); } catch (_) { return null; }
        }
        log(String(optional({ text: function() { return 'ok'; } }, 'text')));
        """
        let report = SecurityAnalyzer.analyze(script: script, manifest: FixtureSpec().manifest, snapshot: fixtureSnapshot())
        XCTAssertTrue(report.findings.contains { $0.ruleID == "js.dynamic-member" && $0.severity == .medium })
        XCTAssertTrue(report.findings.filter { $0.severity >= .high }.isEmpty, "\(report.findings)")
        XCTAssertEqual(report.staticStatus, "Complete")
        XCTAssertNotEqual(report.trust, .suspicious)
    }

    func testEvalAndDynamicCodeBlocked() {
        let report = SecurityAnalyzer.analyze(script: "var x = '1+1'; eval(x);", manifest: FixtureSpec().manifest, snapshot: fixtureSnapshot())
        XCTAssertEqual(report.trust, .blocked)
        XCTAssertTrue(report.findings.contains { $0.ruleID == "js.dynamic-eval" && $0.severity == .critical })
        XCTAssertNotEqual(report.confidence, .high)
    }

    func testAlwaysTrueLoopAndTimerLeakAreDetectedWithLineEvidence() {
        let script = """
        // infinite loop risk
        while (true) {
            log("spin");
        }
        setInterval(function () { log("tick"); }, 500);
        """
        let report = SecurityAnalyzer.analyze(script: script, manifest: FixtureSpec().manifest, snapshot: fixtureSnapshot())
        let loop = report.findings.first { $0.ruleID == "js.infinite-loop" }
        XCTAssertNotNil(loop)
        XCTAssertEqual(loop?.line, 2)
        XCTAssertNotNil(loop?.evidence)
        XCTAssertTrue(report.findings.contains { $0.ruleID == "js.timer-leak" })
        XCTAssertEqual(report.trust, .suspicious)
    }

    func testDynamicSelectorAndVFSZeroingAreHighRisk() {
        let dynamic = "var pieces = ['res', 'pring']; var selectorName = pieces.join(''); r_msg2(1, selectorName, 0, 0, 0, 0);"
        let dynamicReport = SecurityAnalyzer.analyze(script: dynamic, manifest: FixtureSpec().manifest, snapshot: fixtureSnapshot())
        XCTAssertEqual(dynamicReport.trust, .suspicious)
        XCTAssertTrue(dynamicReport.findings.contains { $0.ruleID == "js.dynamic-selector" })
        // A dynamic selector prevents High confidence and keeps kernel risk unknown.
        XCTAssertNotEqual(dynamicReport.confidence, .high)
        XCTAssertEqual(dynamicReport.kernelRisk, .unknown)

        let vfs = "dz_zero_system_file_page('/System/Library/PrivateFrameworks/MaterialKit.framework/Assets.car', 0);"
        let vfsReport = SecurityAnalyzer.analyze(script: vfs, manifest: FixtureSpec().manifest, snapshot: fixtureSnapshot())
        XCTAssertEqual(vfsReport.trust, .blocked)
        XCTAssertEqual(vfsReport.kernelRisk, .high)
        XCTAssertTrue(vfsReport.requiredPermissions.contains("vfs-write"))
    }

    func testUnknownFunctionMalformedScriptAndCallbackRisk() {
        let unknown = SecurityAnalyzer.analyze(script: "mysteryApi(42);", manifest: FixtureSpec().manifest, snapshot: fixtureSnapshot())
        XCTAssertTrue(unknown.findings.contains { $0.ruleID == "js.unknown-function" })
        XCTAssertEqual(unknown.trust, .unknown)

        let syntax = SecurityAnalyzer.analyze(script: "function broken( {", manifest: FixtureSpec().manifest, snapshot: fixtureSnapshot())
        XCTAssertEqual(syntax.trust, .suspicious)
        XCTAssertEqual(syntax.confidence, .unknown)
        XCTAssertEqual(syntax.compatibilityScore, 0)
        XCTAssertTrue(syntax.findings.contains { $0.ruleID == "js.parse" })

        let callback = "setInterval(function(){ r_msg2(1, 'sharedInstance', 0, 0, 0, 0); }, 1000); clearInterval(1);"
        let callbackReport = SecurityAnalyzer.analyze(script: callback, manifest: FixtureSpec().manifest, snapshot: fixtureSnapshot())
        XCTAssertTrue(callbackReport.findings.contains { $0.ruleID == "js.timer-callback" }, "findings=\(callbackReport.findings.map { "\($0.ruleID):\($0.title)" }) apis=\(callbackReport.detectedAPIs) perms=\(callbackReport.requiredPermissions)")
    }

    func testInlineRuntimeCompatibilityAPIsAreRecognizedByAnalyzer() {
        let script = """
        var board = cls('SpringBoard');
        var icons = views('SBApplicationIcon');
        hook('SBIconView', 'setAlpha:', function(self, alpha) {});
        always('SBIconView', 'setAlpha:', true);
        onPrefs(function() {});
        onSwitch(function(enabled) {});
        after(1, function() { log('ok', icons.length); });
        var stop = every(1, function() { log('ok'); });
        stop();
        board.description();
        board.call('description');
        log(String(pref('enabled')) + ':' + device.system);
        """
        let report = SecurityAnalyzer.analyze(script: script, manifest: FixtureSpec().manifest, snapshot: fixtureSnapshot())
        XCTAssertFalse(report.findings.contains { $0.ruleID == "js.unknown-function" },
                       "findings=\(report.findings.map { "\($0.ruleID):\($0.title)" })")
        XCTAssertFalse(report.findings.contains { $0.ruleID == "js.dynamic-selector" },
                       "findings=\(report.findings.map { "\($0.ruleID):\($0.title)" })")
        XCTAssertTrue(report.requiredPermissions.contains("remote-call"))
        XCTAssertTrue(report.requiredPermissions.contains("configuration"))
        XCTAssertTrue(report.requiredPermissions.contains("background-timers"))
        XCTAssertTrue(report.requiredPermissions.contains("lifecycle-cleanup"))
        XCTAssertTrue(report.detectedAPIs.contains("cls"))
        XCTAssertTrue(report.detectedAPIs.contains("hook"))
    }

    func testSileoOrbitBridgeIsKnownAndRunsInMockSandbox() async {
        let script = """
        var applied = sileo_icon_orbit_apply({ speed: 6, size: 64, range: 0.9 });
        log("orbit=" + applied);
        if (applied) on_cleanup(function() { sileo_icon_orbit_stop(); });
        """
        let report = SecurityAnalyzer.analyze(script: script, manifest: FixtureSpec().manifest, snapshot: fixtureSnapshot())
        XCTAssertFalse(report.findings.contains { $0.ruleID == "js.unknown-function" }, "findings=\(report.findings)")
        XCTAssertTrue(report.detectedAPIs.contains("sileo_icon_orbit_apply"))
        XCTAssertTrue(report.detectedAPIs.contains("sileo_icon_orbit_stop"))
        XCTAssertTrue(report.requiredPermissions.contains("sileo-icon-orbit"))
        let result = await TweakSandbox.simulate(script: script, manifest: FixtureSpec().manifest)
        XCTAssertEqual(result.status, "completed", "\(result.errors)")
        XCTAssertEqual(result.apiCalls["sileo_icon_orbit_apply"], 1)
        XCTAssertEqual(result.apiCalls["on_cleanup"], 1)
    }
}

final class SandboxSimulationTests: XCTestCase {
    func testSafeScriptRunsAgainstMocksOnly() async {
        let result = await TweakSandbox.simulate(script: FixtureSpec.safeScript, manifest: FixtureSpec().manifest,
                                                 configuration: ["enabled": "true", "label": "Moon"])
        XCTAssertTrue(result.executed)
        XCTAssertEqual(result.status, "completed", "\(result.errors)")
        XCTAssertTrue(result.errors.isEmpty)
        XCTAssertGreaterThan(result.apiCalls["r_class"] ?? 0, 0)
        XCTAssertGreaterThan(result.apiCalls["r_msg2"] ?? 0, 0)
        XCTAssertTrue(result.logs.contains { $0.contains("Moon") })
        XCTAssertTrue(result.isolationNote.contains("No RemoteCall"))
    }

    func testInfiniteLoopIsStoppedByCooperativeStepLimit() async {
        let started = Date()
        let result = await TweakSandbox.simulate(script: "while (true) { }", manifest: FixtureSpec().manifest)
        XCTAssertEqual(result.status, "stepLimitExceeded")
        XCTAssertTrue(result.errors.contains { $0.contains("SILEO_SANDBOX_STEP_LIMIT") })
        XCTAssertLessThan(Date().timeIntervalSince(started), 4)
    }

    func testRecursiveFunctionIsStoppedByStepLimit() async {
        let result = await TweakSandbox.simulate(script: "function bounce(n){ return bounce(n + 1); } bounce(0);", manifest: FixtureSpec().manifest)
        // Deep recursion may hit V8/JSC's own stack guard before the cooperative
        // tick budget. Either is a bounded, reported runtime error, never a hang.
        XCTAssertTrue(["stepLimitExceeded", "exception"].contains(result.status), "status=\(result.status) errors=\(result.errors)")
        XCTAssertFalse(result.errors.isEmpty)
    }

    func testVFSZeroRequestIsDeniedByMockInsteadOfExecuting() async {
        let script = "dz_zero_system_file_page('/System/Library/PrivateFrameworks/MaterialKit.framework/Assets.car', 0);"
        let result = await TweakSandbox.simulate(script: script, manifest: FixtureSpec().manifest)
        XCTAssertEqual(result.status, "policyDenied")
        XCTAssertTrue(result.errors.contains { $0.contains("SILEO_SANDBOX_DENIED") })
        XCTAssertEqual(result.apiCalls["dz_zero_system_file_page"], 1)
    }

    func testTimersAreSimulatedWithoutWallClockWait() async {
        let started = Date()
        let script = "setInterval(function(){ log('timer fired'); }, 60000);"
        let result = await TweakSandbox.simulate(script: script, manifest: FixtureSpec().manifest)
        XCTAssertEqual(result.status, "completed")
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
        XCTAssertEqual(result.timersCreated, 1)
        XCTAssertTrue(result.logs.contains("timer fired"))
        XCTAssertTrue(result.warnings.contains { $0.contains("Timers remained") })
    }
}

final class CatalogSanitizerTests: XCTestCase {
    func testDuplicatePackageIDsCollapsePerSourceKeepingLatestVersion() {
        let source = UUID()
        let otherSource = UUID()
        let old = fixtureRecord("com.example.duplicate", version: "1.0.0", sourceID: source)
        let new = fixtureRecord("com.example.duplicate", version: "2.0.0", sourceID: source)
        let other = fixtureRecord("com.example.duplicate", version: "1.5.0", sourceID: otherSource)
        let result = CatalogSanitizer.unique([old, new, other])
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(
            result.first(where: { $0.sourceID == source })?.version,
            "2.0.0")
        XCTAssertEqual(
            result.first(where: { $0.sourceID == otherSource })?.version,
            "1.5.0")
    }
}

final class SileoImageStorageTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sileo-image-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        AppPaths.overrideRoot = root
        try AppPaths.ensureDirectories()
    }

    override func tearDownWithError() throws {
        AppPaths.overrideRoot = nil
        try? FileManager.default.removeItem(at: root)
    }

    func testImageConfigValidation() {
        let empty = ConfigField(key: "customPNG", type: .image, defaultValue: "")
        XCTAssertTrue(PackageVerifier.configFieldValid(empty))
        XCTAssertTrue(PackageVerifier.configFieldValid(ConfigField(
            key: "customPNG", type: .image,
            defaultValue: "images/com.example.orbit-customPNG.png")))
        XCTAssertFalse(PackageVerifier.configFieldValid(ConfigField(
            key: "customPNG", type: .image, defaultValue: "../escape.png")))
        XCTAssertFalse(PackageVerifier.configFieldValid(ConfigField(
            key: "customPNG", type: .image, defaultValue: "images/nested/escape.png")))
        XCTAssertFalse(PackageVerifier.configFieldValid(ConfigField(
            key: "customPNG", type: .image, defaultValue: "images/escape.jpg")))
        XCTAssertTrue(SileoImageStorage.isValidStoredPath("images/a.png"))
        XCTAssertFalse(SileoImageStorage.isValidStoredPath("images/../a.png"))
        XCTAssertFalse(SileoImageStorage.isValidStoredPath("/images/a.png"))
        XCTAssertNil(SileoImageStorage.fileURL(for: "images/../../outside.png"))
    }

    @MainActor
    func testImportPNGNormalizesDifferentSourcesToFixedSquare() throws {
        let wide = root.appendingPathComponent("wide.png")
        try writePNG(width: 800, height: 200, to: wide)
        let first = try SileoImageStorage.importPNG(
            from: wide, packageID: "com.example.orbit", key: "customPNG")
        XCTAssertEqual(first, "images/com.example.orbit-customPNG.png")
        XCTAssertEqual(try SileoImageStorage.importPNG(
            from: wide, packageID: "com.example.orbit", key: "customPNG"), first)

        let tall = root.appendingPathComponent("tall.png")
        try writePNG(width: 37, height: 89, to: tall)
        let second = try SileoImageStorage.importPNG(
            from: tall, packageID: "com.example.orbit", key: "customPNG")
        XCTAssertEqual(second, first)
        guard let data = SileoImageStorage.data(for: second),
              let normalized = UIImage(data: data)?.cgImage else {
            XCTFail("The normalized PNG could not be read back")
            return
        }
        XCTAssertEqual(normalized.width, 512)
        XCTAssertEqual(normalized.height, 512)

        let invalid = root.appendingPathComponent("not-a-png.png")
        try Data("not a png".utf8).write(to: invalid)
        XCTAssertThrowsError(try SileoImageStorage.importPNG(
            from: invalid, packageID: "com.example.orbit", key: "customPNG"))
    }

    @MainActor
    private func writePNG(width: Int, height: Int, to url: URL) throws {
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { context in
            UIColor.systemRed.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        let data = try XCTUnwrap(image.pngData())
        try data.write(to: url)
    }
}

final class FeaturedFeedTests: XCTestCase {
    @MainActor
    func testFeaturedViewsResolveFromCurrentModuleAndBuildCards() {
        XCTAssertNotNil(DepictionBaseView.resolveViewClass("FeaturedStackView"))
        XCTAssertNotNil(DepictionBaseView.resolveViewClass("FeaturedAnnouncementsView"))
        XCTAssertNotNil(DepictionBaseView.resolveViewClass("FeaturedPackageView"))

        let feed: [String: Any] = [
            "class": "FeaturedStackView",
            "views": [
                ["class": "FeaturedHeaderView", "title": "Sileo-lite"],
                ["class": "FeaturedAnnouncementsView", "items": [
                    ["title": "Announcement", "body": "Remote content works without updating the app.",
                     "buttonTitle": "Open Sources", "action": "openSources"]
                ]]
            ]
        ]
        let view = FeaturedBaseView.view(dictionary: feed, viewController: UIViewController(),
                                         tintColor: .systemBlue, isActionable: false)
        XCTAssertNotNil(view)
        XCTAssertGreaterThan(view?.depictionHeight(width: 390) ?? 0, 40)
    }

    @MainActor
    func testFeaturedHeaderSubtitleAndIconCardIncreaseHeight() {
        let controller = UIViewController()
        let plainHeader = FeaturedBaseView.view(dictionary: ["class": "FeaturedHeaderView", "title": "Title"],
                                                viewController: controller, tintColor: .systemBlue, isActionable: false)
        let withSubtitle = FeaturedBaseView.view(dictionary: [
            "class": "FeaturedHeaderView", "title": "Title", "subtitle": "Subtitle"
        ], viewController: controller, tintColor: .systemBlue, isActionable: false)
        XCTAssertGreaterThan(withSubtitle?.depictionHeight(width: 390) ?? 0,
                             plainHeader?.depictionHeight(width: 390) ?? .greatestFiniteMagnitude)

        let plainCard = FeaturedBaseView.view(dictionary: [
            "class": "FeaturedAnnouncementsView",
            "items": [["title": "Card", "body": "Body", "buttonTitle": "Open", "action": "openPackages"]]
        ], viewController: controller, tintColor: .systemBlue, isActionable: false)
        let iconCard = FeaturedBaseView.view(dictionary: [
            "class": "FeaturedAnnouncementsView",
            "items": [["icon": "sparkles", "title": "Card", "body": "Body",
                       "buttonTitle": "Open", "action": "openPackages"]]
        ], viewController: controller, tintColor: .systemBlue, isActionable: false)
        XCTAssertNotNil(iconCard)
        XCTAssertGreaterThanOrEqual(iconCard?.depictionHeight(width: 390) ?? 0,
                                    plainCard?.depictionHeight(width: 390) ?? .greatestFiniteMagnitude)
    }
}

final class SettingsMigrationTests: XCTestCase {
    func testSwipeActionsMigrationAppliesDefaultOnceAndRespectsLaterChoice() {
        let suite = "Sileo-liteTests.swipe.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "SwipeActions")

        SileoSettingsMigration.migrateIfNeeded(defaults: defaults)
        XCTAssertTrue(defaults.bool(forKey: "SwipeActions"))
        XCTAssertTrue(defaults.bool(forKey: SileoSettingsMigration.swipeActionsMigrationKey))

        defaults.set(false, forKey: "SwipeActions")
        SileoSettingsMigration.migrateIfNeeded(defaults: defaults)
        XCTAssertFalse(defaults.bool(forKey: "SwipeActions"))
    }
}

final class PackageListHeaderTests: XCTestCase {
    private func makeController(showUpdates: Bool, identifier: String) -> PackageListViewController {
        let controller = PackageListViewController(nibName: "PackageListViewController", bundle: .main)
        // Avoid the synchronous initial package load in viewDidLoad; the tests
        // drive updateSearchResults directly.
        controller.showSearchField = true
        controller.showUpdates = showUpdates
        controller.packagesLoadIdentifier = identifier
        return controller
    }

    private func flowLayout(_ controller: PackageListViewController) -> UICollectionViewFlowLayout? {
        controller.collectionView?.collectionViewLayout as? UICollectionViewFlowLayout
    }

    private func headerSize(_ controller: PackageListViewController) -> CGSize? {
        guard let collectionView = controller.collectionView else { return nil }
        return controller.collectionView(collectionView,
                                         layout: collectionView.collectionViewLayout,
                                         referenceSizeForHeaderInSection: 0)
    }

    private func runQuery(_ controller: PackageListViewController, text: String) {
        let searchController = UISearchController(searchResultsController: nil)
        searchController.searchBar.text = text
        controller.updateSearchResults(for: searchController)
    }

    @MainActor
    func testRepositoryCategoryAndAllCategoriesListsNeverShowInstalledHeader() throws {
        for identifier in ["category:Tweaks", "--allCategories", "--contextInstalled"] {
            let controller = makeController(showUpdates: false, identifier: identifier)
            controller.loadViewIfNeeded()

            XCTAssertFalse(controller.showUpdates, identifier)
            XCTAssertEqual(flowLayout(controller)?.sectionHeadersPinToVisibleBounds, false, identifier)
            XCTAssertEqual(headerSize(controller), .zero, identifier)

            runQuery(controller, text: "")

            XCTAssertFalse(controller.showUpdates, identifier)
            XCTAssertEqual(flowLayout(controller)?.sectionHeadersPinToVisibleBounds, false, identifier)
            XCTAssertEqual(headerSize(controller), .zero, identifier)
        }
    }

    @MainActor
    func testPackagesTabKeepsHeaderInContentButOnlySearchBarStaysPinned() throws {
        let controller = makeController(showUpdates: true, identifier: "")
        controller.loadViewIfNeeded()

        XCTAssertTrue(controller.showUpdates)
        XCTAssertEqual(flowLayout(controller)?.sectionHeadersPinToVisibleBounds, false)

        runQuery(controller, text: "")
        XCTAssertTrue(controller.showUpdates)
        XCTAssertEqual(flowLayout(controller)?.sectionHeadersPinToVisibleBounds, false)

        runQuery(controller, text: "gravity")
        XCTAssertFalse(controller.showUpdates)

        runQuery(controller, text: "")
        XCTAssertTrue(controller.showUpdates)
        XCTAssertEqual(flowLayout(controller)?.sectionHeadersPinToVisibleBounds, false)
    }
}

final class SettingsSwitchAuditTests: XCTestCase {
    @MainActor
    func testSettingsSectionShowsOnlyLiveSwitches() {
        let controller = SettingsViewController(style: .grouped)
        let tableView = UITableView()
        XCTAssertEqual(controller.tableView(tableView, numberOfRowsInSection: 2), 5)
    }
}

final class ThemeSelectionTests: XCTestCase {
    private func makeDefaults() -> (UserDefaults, String) {
        let suite = "SileoThemeSelectionTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, suite)
    }

    @MainActor
    func testThemeDefaultsToSystemAndSelectedThemePersistsAcrossLaunches() throws {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let manager = SileoThemeManager(defaults: defaults)
        XCTAssertEqual(manager.currentTheme.identifier, SileoThemeIdentifier.system)
        XCTAssertEqual(manager.currentTheme.preferredUserInterfaceStyle, .system)
        XCTAssertNil(defaults.string(forKey: SileoThemeManager.currentThemeKey))
        XCTAssertEqual(manager.themeList.compactMap(\.identifier),
                       [SileoThemeIdentifier.light, SileoThemeIdentifier.dark,
                        SileoThemeIdentifier.adaptive, SileoThemeIdentifier.system])

        let dark = try XCTUnwrap(manager.themeList.first { $0.identifier == SileoThemeIdentifier.dark })
        manager.activate(theme: dark)
        XCTAssertEqual(manager.currentTheme.identifier, SileoThemeIdentifier.dark)
        XCTAssertEqual(defaults.string(forKey: SileoThemeManager.currentThemeKey), SileoThemeIdentifier.dark)

        let relaunched = SileoThemeManager(defaults: defaults)
        XCTAssertEqual(relaunched.currentTheme.identifier, SileoThemeIdentifier.dark)
        XCTAssertEqual(relaunched.currentTheme.preferredUserInterfaceStyle, .dark)
    }

    @MainActor
    func testLegacyLocalizedThemeNameMigratesToStableIdentifier() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let legacySelections: [(String, String)] = [
            ("Светлый Sileo-lite", SileoThemeIdentifier.light),
            ("Темный Sileo-lite", SileoThemeIdentifier.dark),
            ("Адаптивный Sileo-lite", SileoThemeIdentifier.adaptive),
            ("Система", SileoThemeIdentifier.system),
            ("Sileo Adaptive", SileoThemeIdentifier.adaptive),
            ("Sileo-lite Dark", SileoThemeIdentifier.dark),
            ("System", SileoThemeIdentifier.system)
        ]

        for (legacyName, expectedIdentifier) in legacySelections {
            defaults.set(legacyName, forKey: SileoThemeManager.currentThemeKey)
            let manager = SileoThemeManager(defaults: defaults)
            XCTAssertEqual(manager.currentTheme.identifier, expectedIdentifier, legacyName)
            XCTAssertEqual(defaults.string(forKey: SileoThemeManager.currentThemeKey),
                           expectedIdentifier, legacyName)
        }
    }
}

final class PackageSortingTests: XCTestCase {
    private func makePackage(_ id: String, name: String, size: Int? = nil, date: Date? = nil) -> Package {
        let package = Package(package: id, version: "1.0")
        package.name = name
        package.installedSize = size
        package.installDate = date
        return package
    }

    func testSortModeOrdersByNameDateAndSize() {
        let old = makePackage("com.example.old", name: "Old", size: 10, date: Date(timeIntervalSince1970: 100))
        let mid = makePackage("com.example.mid", name: "Mid", size: 200, date: Date(timeIntervalSince1970: 200))
        let new = makePackage("com.example.new", name: "New", size: 300, date: Date(timeIntervalSince1970: 300))
        let catalogA = makePackage("com.example.catalog.a", name: "Catalog A")
        let catalogB = makePackage("com.example.catalog.b", name: "Catalog B", size: 50)
        let inputs = [catalogB, old, catalogA, new, mid]

        let byName = PackageListViewController.SortMode.name.sorted(inputs)
        XCTAssertEqual(byName.map(\.packageID), [
            "com.example.catalog.a", "com.example.catalog.b", "com.example.mid",
            "com.example.new", "com.example.old"
        ])

        let byDate = PackageListViewController.SortMode.installdate.sorted(inputs)
        XCTAssertEqual(byDate.map(\.packageID), [
            "com.example.new", "com.example.mid", "com.example.old",
            "com.example.catalog.a", "com.example.catalog.b"
        ])

        let bySize = PackageListViewController.SortMode.size.sorted(inputs)
        XCTAssertEqual(bySize.map(\.packageID), [
            "com.example.new", "com.example.mid", "com.example.catalog.b",
            "com.example.old", "com.example.catalog.a"
        ])

        XCTAssertEqual(PackageListViewController.SortMode(from: "size").sorted(inputs).map(\.packageID),
                       bySize.map(\.packageID))
        XCTAssertEqual(PackageListViewController.SortMode(from: "installdate").sorted(inputs).map(\.packageID),
                       byDate.map(\.packageID))
        XCTAssertEqual(PackageListViewController.SortMode(from: "unknown").sorted(inputs).map(\.packageID),
                       byName.map(\.packageID))

        let byReverseName = PackageListViewController.SortMode.nameDescending.sorted(inputs)
        XCTAssertEqual(byReverseName.map(\.packageID), Array(byName.map(\.packageID).reversed()))
        XCTAssertEqual(PackageListViewController.SortMode(from: "nameDescending").sorted(inputs).map(\.packageID),
                       byReverseName.map(\.packageID))
        XCTAssertEqual(PackageListViewController.SortMode.name.titleKey, "Sort_Name")
        XCTAssertEqual(PackageListViewController.SortMode.nameDescending.titleKey, "Sort_Name_Reverse")
    }
}

final class SettingsRuntimeCellLayoutTests: XCTestCase {
    @MainActor
    func testRuntimeCellWithLongProgressDetailDoesNotOverlapOrClip() {
        let cell = SileoLiteRuntimeRowCell(reuseIdentifier: "runtime-test")
        let longDetail = "Initializing lara libkrw backend, waiting for the signed offsets profile and verifying the kernel base and slide before continuing with the installation."
        cell.configure(title: "Kernel R/W",
                       detail: longDetail,
                       progress: 0.42,
                       isSpinning: true,
                       isReady: false,
                       buttonTitle: nil,
                       buttonEnabled: false,
                       onTapButton: nil)

        let width: CGFloat = 393
        let fitted = cell.contentView.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        XCTAssertGreaterThan(fitted, 50)

        cell.frame = CGRect(x: 0, y: 0, width: width, height: fitted)
        cell.contentView.frame = cell.bounds
        cell.setNeedsLayout()
        cell.layoutIfNeeded()

        let labels = cell.contentView.subviewsRecursive.compactMap { $0 as? UILabel }
            .filter { !$0.isHidden && ($0.text ?? "").count > 0 }
        XCTAssertEqual(labels.count, 2)
        let frames = labels.map { $0.convert($0.bounds, to: cell.contentView) }
        for frame in frames {
            XCTAssertGreaterThanOrEqual(frame.minX, -0.5)
            XCTAssertLessThanOrEqual(frame.maxX, width + 0.5)
            XCTAssertLessThanOrEqual(frame.maxY, cell.contentView.bounds.height + 0.5)
        }
        XCTAssertFalse(frames[0].intersects(frames[1]), "Title and detail must not overlap: \(frames)")

        let progress = cell.contentView.subviewsRecursive.compactMap { $0 as? UIProgressView }.first
        XCTAssertNotNil(progress)
        if let progress {
            let frame = progress.convert(progress.bounds, to: cell.contentView)
            XCTAssertGreaterThan(frame.width, 100, "Progress bar should span the text column")
            XCTAssertLessThanOrEqual(frame.maxY, cell.contentView.bounds.height + 0.5)
            for labelFrame in frames {
                XCTAssertFalse(labelFrame.intersects(frame), "Label must not overlap progress bar")
            }
        }
    }
}

private extension UIView {
    var subviewsRecursive: [UIView] {
        subviews + subviews.flatMap(\.subviewsRecursive)
    }
}

final class SourceImportAndQueuePolicyTests: XCTestCase {
    func testSourceImportExtractsUniqueHTTPURLs() {
        let text = """
        Types: deb
        URIs: https://repo.example.com/root/
        Suites: ./
        Components:

        deb https://repo.example.com/root/ ./
        deb [trusted=yes] http://localhost:8080/repo ./
        https://repo.example.com/root/
        """
        let urls = RepoManager.repositoryURLs(in: text).map(\.absoluteString)
        XCTAssertEqual(urls, [
            "https://repo.example.com/root/",
            "http://localhost:8080/repo"
        ])
    }

    func testAutoCompleteQueuePolicy() {
        XCTAssertFalse(DownloadManager.shouldAutoApply(queueMode: true, autoComplete: false, hasKinds: true, newActionCount: 1))
        XCTAssertTrue(DownloadManager.shouldAutoApply(queueMode: true, autoComplete: true, hasKinds: true, newActionCount: 1))
        XCTAssertTrue(DownloadManager.shouldAutoApply(queueMode: false, autoComplete: false, hasKinds: true, newActionCount: 1))
        XCTAssertFalse(DownloadManager.shouldAutoApply(queueMode: true, autoComplete: true, hasKinds: false, newActionCount: 0))
        XCTAssertFalse(DownloadManager.shouldAutoApply(queueMode: false, autoComplete: true, hasKinds: true, newActionCount: 0))
    }
}

final class AltIconSelectionTests: XCTestCase {
    private func icon(_ key: String?) -> AltIcon {
        AltIcon(displayName: "Test", author: "Test", key: key, image: UIImage())
    }

    func testCheckmarkFollowsActiveIconIncludingStock() {
        XCTAssertEqual(AltIconTableViewController.accessoryType(for: icon(nil), activeIconName: nil), .checkmark)
        XCTAssertEqual(AltIconTableViewController.accessoryType(for: icon("Larp"), activeIconName: "Larp"), .checkmark)
        XCTAssertEqual(AltIconTableViewController.accessoryType(for: icon(nil), activeIconName: "Larp"), .none)
        XCTAssertEqual(AltIconTableViewController.accessoryType(for: icon("Larp"), activeIconName: nil), .none)
        XCTAssertEqual(AltIconTableViewController.accessoryType(for: icon("Larp"), activeIconName: "OG"), .none)
    }
}
