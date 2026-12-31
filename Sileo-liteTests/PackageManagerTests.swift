import XCTest
@testable import Sileo_lite

final class PackageManagerTests: XCTestCase {
    private var root: URL?

    override func setUp() {
        super.setUp()
        root = temporaryRoot("packages")
        AppPaths.overrideRoot = root
        MockURLProtocol.uninstall()
    }

    override func tearDown() {
        MockURLProtocol.uninstall()
        if let root { try? FileManager.default.removeItem(at: root) }
        AppPaths.overrideRoot = nil
        super.tearDown()
    }

    private func serveSignedRepository(specs: [FixtureSpec], artifacts: [String: Data]) async throws -> (source: RepositorySource, packages: [PackageRecord]) {
        var entries: [[String: Any]] = []
        for spec in specs {
            guard let artifact = artifacts[spec.id] else { throw FixtureError.invalidResponse }
            entries.append(spec.indexObject(filename: "debs/\(spec.id).deb", sha256: sha256(artifact), artifactSize: artifact.count))
        }
        let signed = try signedIndex(entries: entries)
        MockURLProtocol.install { request in
            guard let url = request.url else { throw FixtureError.invalidResponse }
            switch url.path {
            case "/repo/index.json": return (httpResponse(url), signed.index)
            case "/repo/index.json.sig": return (httpResponse(url), Data(signed.signature.utf8))
            default:
                let id = url.deletingPathExtension().lastPathComponent
                if url.path.hasPrefix("/repo/debs/"), let artifact = artifacts[id] {
                    return (httpResponse(url), artifact)
                }
                return (httpResponse(url, status: 404), Data())
            }
        }
        let manager = RepositoryManager(session: mockSession())
        let source = RepositorySource(url: "https://fixture.example/repo/index.json", indexKind: .sileoLiteJSON,
                                      publicKeyBase64: signed.publicKey)
        let refreshed = try await manager.refresh(source)
        return (refreshed.source, refreshed.packages)
    }

    private func actionsSource(_ source: RepositorySource) -> [UUID: RepositorySource] { [source.id: source] }

    func testInstallConfigureUpdateAndRemoveUseVerifiedAtomicTransactions() async throws {
        let marker = root!.appendingPathComponent("postinst-must-not-run")
        var spec = FixtureSpec()
        spec.postInstallScript = "#!/bin/sh\n/usr/bin/touch '\(marker.path)'\n"
        let artifact = try spec.deb()
        var (source, packages) = try await serveSignedRepository(specs: [spec], artifacts: [spec.id: artifact])
        let package = try XCTUnwrap(packages.first)
        let manager = PackageManager(session: mockSession())

        let inspection = try await manager.inspect(package, sources: actionsSource(source), snapshot: fixtureSnapshot())
        XCTAssertEqual(inspection.trust, .verified)
        XCTAssertEqual(inspection.security.staticStatus, "Complete")
        XCTAssertEqual(inspection.security.runtimeSimulation?.status, "completed")
        XCTAssertTrue(inspection.verification.checks.contains { $0.id == "sha256" && $0.status == .passed })
        XCTAssertTrue(inspection.verification.checks.contains { $0.id == "signature" && $0.status == .passed })

        let installOutcome = try await manager.execute(actions: [PackageAction(kind: .install, package: package)],
                                                       sources: actionsSource(source), catalog: packages,
                                                       snapshot: fixtureSnapshot(), policy: InstallPolicy())
        var installed = try XCTUnwrap(installOutcome.installed[spec.id])
        XCTAssertEqual(installed.version, "1.0.0")
        XCTAssertEqual(installed.configuration["enabled"], "true")
        XCTAssertEqual(installed.configuration["label"], "Aurora")
        XCTAssertEqual(installed.security.trust, .verified)
        let installedRoot = AppPaths.packageDirectory(for: spec.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: installedRoot.appendingPathComponent("contents/SileoLite/main.js").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path), "control.tar postinst must never execute")
        XCTAssertFalse(FileManager.default.fileExists(atPath: AppPaths.journalFile.path))

        installed = try await manager.setEnabled(true, packageID: spec.id).first!
        installed = try await manager.setConfiguration(["enabled": "true", "label": "Nebula"], packageID: spec.id).first!
        XCTAssertEqual(installed.configuration["label"], "Nebula")
        XCTAssertTrue(installed.enabled)

        // Publish a real update from the same signed repository and apply it.
        spec.version = "2.0.0"
        spec.script = FixtureSpec.safeScript + "\nlog('version two');\n"
        let updatedArtifact = try spec.deb()
        let updatedSigned = try signedIndex(entries: [spec.indexObject(filename: "debs/\(spec.id).deb", sha256: sha256(updatedArtifact), artifactSize: updatedArtifact.count)])
        MockURLProtocol.install { request in
            guard let url = request.url else { throw FixtureError.invalidResponse }
            switch url.path {
            case "/repo/index.json": return (httpResponse(url), updatedSigned.index)
            case "/repo/index.json.sig": return (httpResponse(url), Data(updatedSigned.signature.utf8))
            case "/repo/debs/\(spec.id).deb": return (httpResponse(url), updatedArtifact)
            default: return (httpResponse(url, status: 404), Data())
            }
        }
        let repository = RepositoryManager(session: mockSession())
        let updatedSource = RepositorySource(url: source.url, indexKind: .sileoLiteJSON,
                                             publicKeyBase64: updatedSigned.publicKey, pinnedIndexDigest: source.pinnedIndexDigest,
                                             lastSignatureVerified: true)
        let refreshed = try await repository.refresh(updatedSource)
        let updatedPackage = try XCTUnwrap(refreshed.packages.first)
        XCTAssertEqual(updatedPackage.version, "2.0.0")
        let updateOutcome = try await manager.execute(actions: [PackageAction(kind: .update, package: updatedPackage)],
                                                      sources: actionsSource(refreshed.source), catalog: refreshed.packages,
                                                      snapshot: fixtureSnapshot(), policy: InstallPolicy())
        let updatedInstalled = try XCTUnwrap(updateOutcome.installed[spec.id])
        XCTAssertEqual(updatedInstalled.version, "2.0.0")
        XCTAssertEqual(updatedInstalled.previousVersion, "1.0.0")
        XCTAssertEqual(updatedInstalled.configuration["label"], "Nebula")
        XCTAssertTrue(updatedInstalled.enabled)
        XCTAssertEqual(updateOutcome.history.first?.kind, .update)
        XCTAssertEqual(updateOutcome.history.first?.outcome, "Completed")

        let removeOutcome = try await manager.execute(actions: [PackageAction(kind: .remove, package: updatedPackage)],
                                                      sources: actionsSource(refreshed.source), catalog: refreshed.packages,
                                                      snapshot: fixtureSnapshot(), policy: InstallPolicy())
        XCTAssertNil(removeOutcome.installed[spec.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: installedRoot.path))
        XCTAssertEqual(removeOutcome.history.first?.kind, .remove)
        XCTAssertEqual(removeOutcome.history.first?.outcome, "Completed")
        XCTAssertAggregateHistory(removeOutcome.history)
    }

    private func XCTAssertAggregateHistory(_ history: [OperationHistoryRecord], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertGreaterThanOrEqual(history.count, 3, file: file, line: line)
    }

    func testEnabledPersistsPerPackageAcrossRelaunch() async throws {
        var first = FixtureSpec(id: "com.sileolite.fixture.enabled.first", name: "First")
        first.config = []
        var second = FixtureSpec(id: "com.sileolite.fixture.enabled.second", name: "Second")
        second.config = []
        let firstDeb = try first.deb()
        let secondDeb = try second.deb()
        let (source, packages) = try await serveSignedRepository(
            specs: [first, second], artifacts: [first.id: firstDeb, second.id: secondDeb]
        )
        let firstPackage = try XCTUnwrap(packages.first { $0.packageID == first.id })
        let secondPackage = try XCTUnwrap(packages.first { $0.packageID == second.id })
        let manager = PackageManager(session: mockSession())
        _ = try await manager.execute(
            actions: [PackageAction(kind: .install, package: firstPackage),
                      PackageAction(kind: .install, package: secondPackage)],
            sources: actionsSource(source), catalog: packages,
            snapshot: fixtureSnapshot(), policy: InstallPolicy()
        )

        let afterEnable = try await manager.setEnabled(true, packageID: first.id)
        XCTAssertEqual(Set(afterEnable.filter(\.enabled).map(\.packageID)), [first.id])

        let relaunched = PackageManager(session: mockSession())
        let reloaded = await relaunched.installedSnapshot()
        XCTAssertEqual(reloaded.first { $0.packageID == first.id }?.enabled, true)
        XCTAssertEqual(reloaded.first { $0.packageID == second.id }?.enabled, false)

        _ = try await relaunched.setEnabled(false, packageID: first.id)
        let afterDisable = await PackageManager(session: mockSession()).installedSnapshot()
        XCTAssertEqual(afterDisable.first { $0.packageID == first.id }?.enabled, false)
        XCTAssertEqual(afterDisable.first { $0.packageID == second.id }?.enabled, false)
    }

    func testDependenciesAreTransactedTogether() async throws {
        let base = FixtureSpec(id: "com.sileolite.fixture.base", name: "Base Fixture", version: "1.0.0", config: [])
        var dependent = FixtureSpec(id: "com.sileolite.fixture.dependent", name: "Dependent Fixture", version: "1.0.0", config: [])
        dependent.dependencies = [DependencyRequirement(alternatives: [DependencyAtom(name: base.id, constraints: [VersionConstraint(operation: .greaterOrEqual, version: "1.0.0")])])]
        let baseDeb = try base.deb()
        let dependentDeb = try dependent.deb()
        let (source, packages) = try await serveSignedRepository(specs: [base, dependent], artifacts: [base.id: baseDeb, dependent.id: dependentDeb])
        let rootPackage = try XCTUnwrap(packages.first { $0.packageID == dependent.id })
        let manager = PackageManager(session: mockSession())
        let outcome = try await manager.execute(actions: [PackageAction(kind: .install, package: rootPackage)],
                                                sources: actionsSource(source), catalog: packages,
                                                snapshot: fixtureSnapshot(), policy: InstallPolicy())
        XCTAssertEqual(Set(outcome.installed.keys), [base.id, dependent.id])
        XCTAssertEqual(Set(outcome.changedPackageIDs), [base.id, dependent.id])
        XCTAssertEqual(outcome.history.first?.packageID, dependent.id)
        XCTAssertEqual(outcome.history.map(\.packageID), [dependent.id, base.id])
    }

    func testBadChecksumRejectsInstallationAndLeavesNoInstalledPackage() async throws {
        var spec = FixtureSpec(id: "com.sileolite.fixture.corrupt", name: "Corrupt Fixture", config: [])
        let good = try spec.deb()
        let bad = Data(good.reversed())
        let (source, packages) = try await serveSignedRepository(specs: [spec], artifacts: [spec.id: good])
        let package = try XCTUnwrap(packages.first)
        MockURLProtocol.install { request in
            guard let url = request.url else { throw FixtureError.invalidResponse }
            if url.path.hasSuffix("/repo/debs/\(spec.id).deb") { return (httpResponse(url), bad) }
            return (httpResponse(url, status: 404), Data())
        }
        let manager = PackageManager(session: mockSession())
        do {
            _ = try await manager.execute(actions: [PackageAction(kind: .install, package: package)],
                                          sources: actionsSource(source), catalog: packages,
                                          snapshot: fixtureSnapshot(), policy: InstallPolicy())
            XCTFail("Expected checksum failure")
        } catch {
            XCTAssertTrue(error.localizedDescription.lowercased().contains("sha-256") || error.localizedDescription.lowercased().contains("checksum"), "Unexpected error: \(error)")
        }
        let installed = await manager.installedSnapshot()
        XCTAssertTrue(installed.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: AppPaths.packageDirectory(for: spec.id).path))
        let history = await manager.historySnapshot()
        XCTAssertEqual(history.first?.outcome, "Failed")
        XCTAssertTrue(history.first?.detail?.isEmpty == false)
        // Clear cached bad bytes? It is not cached when its hash differs from the indexed content.
    }

    func testNativeRuntimeIsRejectedAndUnknownPolicyRequiresOverride() async throws {
        var native = FixtureSpec(id: "com.sileolite.fixture.native", runtime: .nativeLibrary, script: "", config: [])
        native.extraFiles["SileoLite/libbad.dylib"] = Data([0xcf, 0xfa, 0xed, 0xfe, 0, 0, 0, 0])
        let nativeDeb = try native.deb()
        var safe = FixtureSpec(id: "com.sileolite.fixture.unknown", version: "1.0.0", config: [])
        safe.script = "log('unknown source fixture');"
        let safeDeb = try safe.deb()
        let (source, packages) = try await serveSignedRepository(specs: [native, safe], artifacts: [native.id: nativeDeb, safe.id: safeDeb])
        let nativePackage = try XCTUnwrap(packages.first { $0.packageID == native.id })
        let safePackage = try XCTUnwrap(packages.first { $0.packageID == safe.id })
        let manager = PackageManager(session: mockSession())
        do {
            _ = try await manager.inspect(nativePackage, sources: actionsSource(source), snapshot: fixtureSnapshot())
            XCTFail("Native library runtime must not pass verification")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Runtime") || error.localizedDescription.contains("Executable"), "Unexpected error: \(error)")
        }

        // Make the source explicitly untrusted while keeping byte integrity.
        var unknownSource = source
        unknownSource.lastSignatureVerified = false
        unknownSource.pinnedIndexDigest = nil
        unknownSource.url = "http://127.0.0.1:1/repo"
        let untrustedInspection = try await manager.inspect(safePackage, sources: [unknownSource.id: unknownSource], snapshot: fixtureSnapshot())
        XCTAssertEqual(untrustedInspection.trust, .unknown)
        do {
            _ = try await manager.execute(actions: [PackageAction(kind: .install, package: safePackage)],
                                          sources: [source.id: unknownSource], catalog: packages,
                                          snapshot: fixtureSnapshot(), policy: InstallPolicy())
            XCTFail("Unknown trust must be refused without policy override")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Unknown"), "Unexpected error: \(error)")
        }
        let stillEmpty = await manager.installedSnapshot()
        XCTAssertTrue(stillEmpty.isEmpty)
        let outcome = try await manager.execute(actions: [PackageAction(kind: .install, package: safePackage)],
                                                sources: [source.id: unknownSource], catalog: packages,
                                                snapshot: fixtureSnapshot(), policy: InstallPolicy(allowUnknownSources: true))
        XCTAssertNotNil(outcome.installed[safe.id])
        XCTAssertEqual(outcome.installed[safe.id]?.security.trust, .unknown)
    }

    func testLocalDebImportRequiresConfirmationAndCanReplaceAnInstalledCopy() async throws {
        var spec = FixtureSpec(id: "com.sileolite.fixture.local", version: "1.0.0")
        spec.script = "log('local .deb install');"
        let artifact = try spec.deb()
        let manager = PackageManager(session: mockSession())

        let inspection = try await manager.inspectLocalDeb(data: artifact, snapshot: fixtureSnapshot())
        XCTAssertEqual(inspection.package.sourceID, LocalDebPackage.sourceID)
        XCTAssertEqual(inspection.package.sourceName, "Local .deb")
        XCTAssertEqual(inspection.package.sha256, sha256(artifact))
        XCTAssertEqual(inspection.trust, .unknown)
        XCTAssertTrue(inspection.verification.checks.contains { $0.id == "source" && $0.detail.contains("local .deb") })
        XCTAssertEqual(inspection.verification.checks.first { $0.id == "sha256" }?.status, .warning)

        let action = PackageAction(kind: .install, package: inspection.package)
        let localSources = [LocalDebPackage.sourceID: LocalDebPackage.source]
        do {
            _ = try await manager.execute(actions: [action], sources: localSources, catalog: [],
                                          snapshot: fixtureSnapshot(), policy: InstallPolicy(),
                                          localArtifacts: [spec.id: artifact], confirmedLocalImport: false)
            XCTFail("A local .deb must require explicit confirmation")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("confirmation"), "Unexpected error: \(error)")
        }
        let refusedState = await manager.installedSnapshot()
        XCTAssertTrue(refusedState.isEmpty)

        let outcome = try await manager.execute(actions: [action], sources: localSources, catalog: [],
                                                snapshot: fixtureSnapshot(), policy: InstallPolicy(),
                                                localArtifacts: [spec.id: artifact], confirmedLocalImport: true)
        XCTAssertEqual(outcome.installed[spec.id]?.version, "1.0.0")
        XCTAssertEqual(outcome.installed[spec.id]?.sourceID, LocalDebPackage.sourceID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: AppPaths.packageDirectory(for: spec.id).appendingPathComponent("contents/SileoLite/main.js").path))
        _ = try await manager.setConfiguration(["enabled": "true", "label": "Nebula"], packageID: spec.id)

        var next = FixtureSpec(id: spec.id, version: "1.1.0")
        next.script = spec.script
        let nextArtifact = try next.deb()
        let nextInspection = try await manager.inspectLocalDeb(data: nextArtifact, snapshot: fixtureSnapshot())
        let replacement = try await manager.execute(
            actions: [PackageAction(kind: .reinstall, package: nextInspection.package)],
            sources: localSources, catalog: [], snapshot: fixtureSnapshot(), policy: InstallPolicy(),
            localArtifacts: [next.id: nextArtifact], confirmedLocalImport: true
        )
        XCTAssertEqual(replacement.installed[spec.id]?.version, "1.1.0")
        XCTAssertEqual(replacement.installed[spec.id]?.configuration["label"], "Nebula")
    }

    func testLocalDebCanBringDependenciesAndSuspiciousPackagesNeedExplicitOverride() async throws {
        let base = FixtureSpec(id: "com.sileolite.fixture.local.base", version: "1.0.0", config: [])
        var root = FixtureSpec(id: "com.sileolite.fixture.local.root", version: "1.0.0", config: [])
        root.dependencies = [DependencyRequirement(alternatives: [DependencyAtom(name: base.id, constraints: [])])]
        let baseArtifact = try base.deb()
        let rootArtifact = try root.deb(includeControlDependencies: true)
        let (source, packages) = try await serveSignedRepository(specs: [base], artifacts: [base.id: baseArtifact])
        let manager = PackageManager(session: mockSession())
        let inspection = try await manager.inspectLocalDeb(data: rootArtifact, snapshot: fixtureSnapshot())
        XCTAssertEqual(inspection.package.dependencies.first?.alternatives.first?.name, base.id)
        var sources = [source.id: source]
        sources[LocalDebPackage.sourceID] = LocalDebPackage.source
        let outcome = try await manager.execute(
            actions: [PackageAction(kind: .install, package: inspection.package)],
            sources: sources, catalog: packages, snapshot: fixtureSnapshot(), policy: InstallPolicy(),
            localArtifacts: [root.id: rootArtifact], confirmedLocalImport: true
        )
        XCTAssertNotNil(outcome.installed[base.id])
        XCTAssertNotNil(outcome.installed[root.id])

        var risky = FixtureSpec(id: "com.sileolite.fixture.local.suspicious", version: "0.1.0", config: [])
        risky.script = "var parts=['res','pring']; var selectorName=parts.join(''); r_msg2(1, selectorName, 0, 0, 0, 0);\n"
        let riskyArtifact = try risky.deb()
        let riskyInspection = try await manager.inspectLocalDeb(data: riskyArtifact, snapshot: fixtureSnapshot())
        XCTAssertEqual(riskyInspection.trust, .suspicious)
        let riskyAction = PackageAction(kind: .install, package: riskyInspection.package)
        do {
            _ = try await manager.execute(actions: [riskyAction], sources: sources, catalog: packages,
                                          snapshot: fixtureSnapshot(), policy: InstallPolicy(),
                                          localArtifacts: [risky.id: riskyArtifact], confirmedLocalImport: true,
                                          allowLocalSuspiciousOverride: false)
            XCTFail("A suspicious local .deb needs an explicit unsafe override")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("confirmation"), "Unexpected error: \(error)")
        }
        let afterRefusal = await manager.installedSnapshot()
        XCTAssertNil(afterRefusal.first { $0.packageID == risky.id })
        let riskyOutcome = try await manager.execute(
            actions: [riskyAction], sources: sources, catalog: packages, snapshot: fixtureSnapshot(),
            policy: InstallPolicy(), localArtifacts: [risky.id: riskyArtifact], confirmedLocalImport: true,
            allowLocalSuspiciousOverride: true
        )
        XCTAssertNotNil(riskyOutcome.installed[risky.id])
    }

    func testLocalOrdinaryDebWithoutSileoLiteManifestIsAccepted() async throws {
        let controlTar = try FixtureArchive.tar([
            .init(path: "control", data: Data("Package: com.sileolite.fixture.ordinary\nVersion: 1.0.0\nArchitecture: iphoneos-arm64\nName: Ordinary Tweak\nDescription: Ordinary deb fixture\n".utf8))
        ])
        let script = """
        // @param: switch | enabled | Enabled | true
        // @param: slider | strength | Strength | 1.5 | 0-3
        log('ordinary deb');
        """
        let dataTar = try FixtureArchive.tar([
            .init(path: "Library/Application Support/Ordinary/main.js", data: Data(script.utf8))
        ])
        let deb = FixtureArchive.ar([
            ("debian-binary", Data("2.0\n".utf8)),
            ("control.tar", controlTar),
            ("data.tar", dataTar)
        ])
        let manager = PackageManager(session: mockSession())
        let inspection = try await manager.inspectLocalDeb(data: deb, snapshot: fixtureSnapshot())
        XCTAssertEqual(inspection.package.packageID, "com.sileolite.fixture.ordinary")
        XCTAssertEqual(inspection.package.name, "Ordinary Tweak")
        XCTAssertEqual(inspection.package.runtimeHint, "javascript")
        XCTAssertEqual(inspection.verification.manifest?.runtime, .javascript)
        XCTAssertEqual(inspection.verification.manifest?.entryPoint, "Library/Application Support/Ordinary/main.js")
        XCTAssertEqual(inspection.verification.manifest?.config.map(\.key), ["enabled", "strength"])
        XCTAssertTrue(inspection.verification.manifest?.config.allSatisfy { ($0.warning ?? "").contains("WARNING") } == true)
        XCTAssertTrue(inspection.verification.checks.contains { $0.id == "manifest" && $0.status == .warning })

        let outcome = try await manager.execute(
            actions: [PackageAction(kind: .install, package: inspection.package)],
            sources: [LocalDebPackage.sourceID: LocalDebPackage.source],
            catalog: [], snapshot: fixtureSnapshot(), policy: InstallPolicy(),
            localArtifacts: [inspection.package.packageID: deb], confirmedLocalImport: true
        )
        XCTAssertEqual(outcome.installed[inspection.package.packageID]?.manifest.config.count, 2)
    }

    func testCyanideTweakFeedParsesDirectJavaScriptAndInstallsWithParamWarnings() async throws {
        let script = """
        // @param: switch | enabled | Enabled | true
        // @param: text | label | Label | Aurora
        // @param: color | tint | Tint | #FFAA00
        // @param: slider | amount | Amount | 2 | 0-5
        // @param: number | count | Count | 3
        // @param: switch | badName! | Ignored | true
        log("direct js");
        """
        let feed: [String: Any] = [
            "repoName": "Cyanide Fixture Repo",
            "author": "Fixture Author",
            "tweaks": [[
                "id": "com.sileolite.fixture.cyanide",
                "name": "Cyanide Fixture Tweak",
                "description": "Direct JavaScript tweak",
                "version": "1.2.3",
                "scriptURL": "https://fixture.example/tweaks/cyanide.js"
            ]]
        ]
        let feedData = try JSONSerialization.data(withJSONObject: feed, options: [.sortedKeys])
        MockURLProtocol.install { request in
            guard let url = request.url else { throw FixtureError.invalidResponse }
            switch url.path {
            case "/repo/stable.json": return (httpResponse(url), feedData)
            case "/tweaks/cyanide.js": return (httpResponse(url), Data(script.utf8))
            default: return (httpResponse(url, status: 404), Data())
            }
        }
        let repoManager = RepositoryManager(session: mockSession())
        let refreshed = try await repoManager.refresh(
            RepositorySource(url: "https://fixture.example/repo/stable.json", indexKind: .sileoLiteJSON)
        )
        XCTAssertEqual(refreshed.source.name, "Cyanide Fixture Repo")
        let record = try XCTUnwrap(refreshed.packages.first)
        XCTAssertEqual(record.packageID, "com.sileolite.fixture.cyanide")
        XCTAssertEqual(record.author, "Fixture Author")
        XCTAssertEqual(record.runtimeHint, "javascript")
        XCTAssertTrue(record.isDirectJavaScript)
        XCTAssertEqual(record.downloadURL, "https://fixture.example/tweaks/cyanide.js")

        let manager = PackageManager(session: mockSession())
        let sources = [refreshed.source.id: refreshed.source]
        let inspection = try await manager.inspect(record, sources: sources, snapshot: fixtureSnapshot())
        XCTAssertEqual(inspection.verification.checks.first { $0.id == "sha256" }?.status, .warning)
        XCTAssertEqual(inspection.verification.manifest?.runtime, .javascript)
        XCTAssertEqual(inspection.verification.manifest?.entryPoint, "SileoLite/main.js")
        let fields = try XCTUnwrap(inspection.verification.manifest?.config)
        XCTAssertEqual(fields.map(\.key), ["enabled", "label", "tint", "amount", "count"])
        XCTAssertTrue(fields.allSatisfy { ($0.warning ?? "").contains("WARNING") })
        XCTAssertEqual(fields.first { $0.key == "enabled" }?.type, .toggle)
        XCTAssertEqual(fields.first { $0.key == "tint" }?.defaultValue, "#FFAA00")
        XCTAssertEqual(fields.first { $0.key == "amount" }?.maximum, 5)
        XCTAssertEqual(inspection.trust, .trusted)

        let outcome = try await manager.execute(
            actions: [PackageAction(kind: .install, package: record)],
            sources: sources, catalog: refreshed.packages, snapshot: fixtureSnapshot(), policy: InstallPolicy()
        )
        let installed = try XCTUnwrap(outcome.installed[record.packageID])
        XCTAssertEqual(installed.configuration["label"], "Aurora")
        XCTAssertEqual(installed.manifest.config.count, 5)
        XCTAssertTrue(FileManager.default.fileExists(atPath: AppPaths.packageDirectory(for: record.packageID).appendingPathComponent("contents/SileoLite/main.js").path))
        let updated = try await manager.setConfiguration(["enabled": "false", "count": "9"], packageID: record.packageID)
        XCTAssertEqual(updated.first { $0.packageID == record.packageID }?.configuration["count"], "9")
        XCTAssertTrue(updated.first { $0.packageID == record.packageID }?.manifest.config.allSatisfy { ($0.warning ?? "").contains("WARNING") } == true)
    }

    func testLocalJavaScriptImportUsesDirectJavaScriptPipelineAndRequiresConfirmation() async throws {
        let script = """
        // @param: switch | enabled | Enabled | true
        // @param: text | label | Label | Aurora
        log("local js");
        """
        let data = Data(script.utf8)
        let manager = PackageManager(session: mockSession())
        let inspection = try await manager.inspectLocalJS(data: data, filename: "My Local Tweak.js", snapshot: fixtureSnapshot())
        XCTAssertEqual(inspection.package.sourceID, LocalJSPackage.sourceID)
        XCTAssertEqual(inspection.package.sourceName, "Local .js")
        XCTAssertEqual(inspection.package.packageID, "com.sileolite.local.my-local-tweak")
        XCTAssertEqual(inspection.package.runtimeHint, "javascript")
        XCTAssertTrue(inspection.package.isDirectJavaScript)
        XCTAssertEqual(inspection.trust, .unknown)
        XCTAssertEqual(inspection.verification.manifest?.entryPoint, "SileoLite/main.js")
        XCTAssertEqual(inspection.verification.manifest?.config.map(\.key), ["enabled", "label"])
        XCTAssertTrue(inspection.verification.manifest?.config.allSatisfy { ($0.warning ?? "").contains("WARNING") } == true)
        XCTAssertTrue(inspection.verification.checks.contains { $0.id == "source" && $0.detail.contains("local .js") })
        XCTAssertTrue(inspection.verification.checks.contains { $0.id == "sha256" && $0.status == .warning })

        let action = PackageAction(kind: .install, package: inspection.package)
        let sources = [LocalJSPackage.sourceID: LocalJSPackage.source]
        do {
            _ = try await manager.execute(
                actions: [action], sources: sources, catalog: [], snapshot: fixtureSnapshot(),
                policy: InstallPolicy(), localArtifacts: [inspection.package.packageID: data],
                confirmedLocalImport: false
            )
            XCTFail("A local .js file must require explicit confirmation")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("confirmation"), "Unexpected error: \(error)")
        }
        let outcome = try await manager.execute(
            actions: [action], sources: sources, catalog: [], snapshot: fixtureSnapshot(),
            policy: InstallPolicy(), localArtifacts: [inspection.package.packageID: data],
            confirmedLocalImport: true
        )
        let installed = try XCTUnwrap(outcome.installed[inspection.package.packageID])
        XCTAssertEqual(installed.sourceID, LocalJSPackage.sourceID)
        XCTAssertEqual(installed.sourceName, "Local .js")
        XCTAssertEqual(installed.manifest.runtime, .javascript)
        XCTAssertEqual(installed.configuration["label"], "Aurora")
        XCTAssertTrue(FileManager.default.fileExists(atPath: AppPaths.packageDirectory(for: inspection.package.packageID)
            .appendingPathComponent("contents/SileoLite/main.js").path))
    }

    func testLocalJavaScriptImportRejectsEmptyAndOversizedScripts() async throws {
        let manager = PackageManager(session: mockSession())
        do {
            _ = try await manager.inspectLocalJS(data: Data(), filename: "Empty.js", snapshot: fixtureSnapshot())
            XCTFail("Empty local .js must be rejected")
        } catch {}
        let oversized = Data(repeating: 0x61, count: PackageVerifier.maximumCyanideScriptBytes + 1)
        do {
            _ = try await manager.inspectLocalJS(data: oversized, filename: "Huge.js", snapshot: fixtureSnapshot())
            XCTFail("Oversized local .js must be rejected")
        } catch {}
    }

    func testCyanideTweakFeedCapsAndRejectsInvalidEntries() throws {
        let source = RepositorySource(url: "https://fixture.example/repo/stable.json", indexKind: .sileoLiteJSON)
        var tweaks: [[String: Any]] = []
        for index in 0..<300 {
            tweaks.append([
                "id": "com.sileolite.fixture.cap\(index)",
                "name": "Cap \(index)",
                "version": "1.0.\(index)",
                "scriptURL": "https://fixture.example/t\(index).js"
            ])
        }
        tweaks.append(["id": "com.sileolite.fixture.http", "name": "HTTP", "version": "1.0.0", "scriptURL": "http://fixture.example/insecure.js"])
        let data = try JSONSerialization.data(withJSONObject: ["repoName": "Caps", "tweaks": tweaks])
        let parsed = try DebianIndexParser.parseJSONIndex(data, source: source)
        XCTAssertEqual(parsed.records.count, 256)
        XCTAssertTrue(parsed.isTweakFeed)
        XCTAssertNil(parsed.records.first { $0.packageID == "com.sileolite.fixture.http" })
    }

    func testAppBundleShipsNoTweakDebPackages() {
        let bundled = Bundle.main.urls(forResourcesWithExtension: "deb", subdirectory: nil) ?? []
        XCTAssertTrue(bundled.isEmpty,
                      "Tweaks must be installed only from the repository: \(bundled.map(\.lastPathComponent))")
    }

    func testLocalInstallAllowsUnrelatedQueueAndSupersedesOnlyMatchingActions() {
        XCTAssertTrue(SileoLocalPackageReviewController.installButtonEnabled(trust: .unknown, isApplying: false))
        XCTAssertTrue(SileoLocalPackageReviewController.installButtonEnabled(trust: .trusted, isApplying: false))
        XCTAssertFalse(SileoLocalPackageReviewController.installButtonEnabled(trust: .blocked, isApplying: false))
        XCTAssertFalse(SileoLocalPackageReviewController.installButtonEnabled(trust: .unknown, isApplying: true))

        let local = fixtureRecord("com.sileolite.fixture.localone")
        let other = fixtureRecord("com.sileolite.fixture.localtwo")
        let queue = [
            PackageAction(kind: .install, package: local),
            PackageAction(kind: .remove, package: other)
        ]
        let superseded = AppModel.queuedActionsSuperseded(by: [local.packageID], in: queue)
        XCTAssertEqual(superseded.map(\.package.packageID), [local.packageID])
        XCTAssertEqual(queue.count, 2, "The pure filter must not mutate unrelated pending actions")
    }

    func testInterruptedCommitIsRolledBackBeforeManagerIsAvailable() throws {
        let packageID = "com.sileolite.fixture.rollback"
        let transactionID = UUID()
        let current = AppPaths.packageDirectory(for: packageID)
        let txRoot = AppPaths.transactionRoot.appendingPathComponent(transactionID.uuidString.lowercased(), isDirectory: true)
        let backup = txRoot.appendingPathComponent("backup/\(packageID)", isDirectory: true)
        let staged = txRoot.appendingPathComponent("new/\(packageID)/contents", isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: current.appendingPathComponent("contents"), withIntermediateDirectories: true)
        try Data("new-version".utf8).write(to: current.appendingPathComponent("contents/version.txt"))
        try fm.createDirectory(at: backup.appendingPathComponent("contents"), withIntermediateDirectories: true)
        try Data("old-version".utf8).write(to: backup.appendingPathComponent("contents/version.txt"))
        try fm.createDirectory(at: staged, withIntermediateDirectories: true)
        try fm.removeItem(at: staged)
        let journal: [String: Any] = [
            "id": transactionID.uuidString,
            "createdAt": Date().timeIntervalSinceReferenceDate,
            "phase": "committing",
            "entries": [[
                "packageID": packageID, "action": "update", "oldVersion": "1.0.0", "newVersion": "2.0.0",
                "hasStaged": true
            ]]
        ]
        let journalData = try JSONSerialization.data(withJSONObject: journal, options: [.sortedKeys])
        try journalData.write(to: AppPaths.journalFile)

        // Actor initialization performs recovery synchronously before returning.
        _ = PackageManager(session: mockSession())

        let restored = try String(contentsOf: current.appendingPathComponent("contents/version.txt"), encoding: .utf8)
        XCTAssertEqual(restored, "old-version")
        XCTAssertFalse(fm.fileExists(atPath: AppPaths.journalFile.path))
        XCTAssertFalse(fm.fileExists(atPath: txRoot.path))
        XCTAssertFalse(fm.fileExists(atPath: backup.path))
    }
}
