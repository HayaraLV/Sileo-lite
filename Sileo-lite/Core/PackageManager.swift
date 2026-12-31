import Foundation
import CryptoKit

struct InstallPolicy: Codable, Hashable, Sendable {
    var allowUnknownSources: Bool = false
    var allowSuspiciousPackages: Bool = false
    var runRuntimeSimulation: Bool = true
}

// MARK: - Sileo-lite snapshots

struct SnapshotFile: Codable, Hashable, Sendable {
    let path: String
    let existed: Bool
    let sha256: String?
    let permissions: Int?
    let byteCount: Int?
}

struct SnapshotRecord: Codable, Identifiable, Sendable {
    let id: UUID
    let packageID: String
    let createdAt: Date
    let files: [SnapshotFile]
}

/// Crash-safe, permission-preserving backup of files before a future native
/// package edits them. Stage 1 only supports app-managed relative paths;
/// remote VFS/plist providers are layered on top in the next stage.
enum SnapshotManager {
    static func create(packageID: String, paths: [String]) throws -> SnapshotRecord {
        let fm = FileManager.default
        let id = UUID()
        let root = AppPaths.snapshotsRoot.appendingPathComponent(id.uuidString.lowercased(), isDirectory: true)
        let backupRoot = root.appendingPathComponent("files", isDirectory: true)
        try fm.createDirectory(at: backupRoot, withIntermediateDirectories: true)
        var records: [SnapshotFile] = []
        for path in paths {
            let url = try localFileURL(path)
            var isDirectory: ObjCBool = false
            let exists = fm.fileExists(atPath: url.path, isDirectory: &isDirectory)
            if exists, isDirectory.boolValue { throw SnapshotError.unsupported("directory snapshots are not supported: \(path)") }
            guard exists else {
                records.append(SnapshotFile(path: path, existed: false, sha256: nil, permissions: nil, byteCount: nil))
                continue
            }
            let data = try Data(contentsOf: url)
            let attrs = try fm.attributesOfItem(atPath: url.path)
            let permissions = (attrs[.posixPermissions] as? NSNumber)?.intValue
            try AppPaths.writeProtected(data, to: backupRoot.appendingPathComponent(SnapshotManager.safeName(path)))
            records.append(SnapshotFile(path: path, existed: true, sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(),
                                        permissions: permissions, byteCount: data.count))
        }
        let record = SnapshotRecord(id: id, packageID: packageID, createdAt: Date(), files: records)
        try AppPaths.writeProtected(JSONEncoder().encode(record), to: root.appendingPathComponent("manifest.json"))
        return record
    }

    static func restore(_ record: SnapshotRecord) throws {
        let fm = FileManager.default
        let backupRoot = AppPaths.snapshotsRoot.appendingPathComponent(record.id.uuidString.lowercased(), isDirectory: true)
            .appendingPathComponent("files", isDirectory: true)
        for item in record.files {
            let target = try localFileURL(item.path)
            if !item.existed {
                try? fm.removeItem(at: target)
                continue
            }
            let data = try Data(contentsOf: backupRoot.appendingPathComponent(SnapshotManager.safeName(item.path)))
            if let expected = item.sha256,
               SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() != expected {
                throw SnapshotError.unsupported("snapshot checksum mismatch for \(item.path)")
            }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: target, options: .atomic)
            if let permissions = item.permissions {
                try fm.setAttributes([.posixPermissions: permissions], ofItemAtPath: target.path)
            }
        }
    }

    private static func safeName(_ path: String) -> String {
        path.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
    }

    private static func localFileURL(_ relativePath: String) throws -> URL {
        guard !relativePath.isEmpty, !relativePath.hasPrefix("/"),
              !relativePath.split(separator: "/").contains("..") else {
            throw SnapshotError.unsupported("snapshot path must be a safe relative path")
        }
        let url = AppPaths.root.appendingPathComponent(relativePath).standardizedFileURL
        guard url.path.hasPrefix(AppPaths.root.standardizedFileURL.path + "/") else {
            throw SnapshotError.unsupported("snapshot path escapes the managed root")
        }
        return url
    }
}

enum SnapshotError: LocalizedError {
    case unsupported(String)
    var errorDescription: String? {
        switch self { case .unsupported(let message): return message }
    }
}

struct PackageInspection: Identifiable, Hashable, Sendable {
    let package: PackageRecord
    let verification: PackageVerificationReport
    let security: SecurityReport
    var id: String { package.id }
    var trust: TrustLevel { PackageVerifier.combinedTrust(verification: verification, security: security) }
}

enum PackageManagerError: LocalizedError {
    case invalidDownloadURL(String)
    case insecureDownload(String)
    case responseTooLarge
    case invalidResponse
    case sizeMismatch(expected: Int64, actual: Int)
    case verificationFailed(String)
    case policyBlocked(package: String, trust: TrustLevel, reason: String)
    case dependency(String)
    case transaction(String)
    case missingSource(UUID)
    case notInstalled(String)
    case contradictoryQueue(String)
    case removalBlocked(package: String, dependent: String, requirement: String)

    var errorDescription: String? {
        switch self {
        case .invalidDownloadURL(let value): return "Invalid package download URL: \(value)"
        case .insecureDownload(let value): return "Package downloads require HTTPS (HTTP only for localhost): \(value)"
        case .responseTooLarge: return "Package artifact exceeds the 96 MiB limit"
        case .invalidResponse: return "Package server did not return a valid HTTP response"
        case .sizeMismatch(let expected, let actual): return "Package size mismatch: index says \(expected) bytes, downloaded \(actual)"
        case .verificationFailed(let message): return "Package verification failed: \(message)"
        case .policyBlocked(let package, let trust, let reason): return "\(package) is \(trust.title): \(reason)"
        case .dependency(let message): return message
        case .transaction(let message): return "Transaction failed: \(message)"
        case .missingSource(let id): return "No repository metadata is available for source \(id.uuidString)"
        case .notInstalled(let id): return "\(id) is not installed"
        case .contradictoryQueue(let id): return "The queue contains contradictory actions for \(id)"
        case .removalBlocked(let package, let dependent, let requirement): return "Cannot remove \(package): \(dependent) depends on \(requirement)"
        }
    }
}

struct TransactionOutcome: Sendable {
    let installed: [String: InstalledPackage]
    let history: [OperationHistoryRecord]
    let transactionID: UUID
    let changedPackageIDs: [String]
}

private struct TransactionJournal: Codable {
    enum Phase: String, Codable { case planning, committing, committed }
    struct Entry: Codable {
        var packageID: String
        var action: PackageActionKind
        var oldVersion: String?
        var newVersion: String?
        var hasStaged: Bool
        var newRecord: InstalledPackage?
    }
    var id: UUID
    var createdAt: Date
    var phase: Phase
    var entries: [Entry]
}

private struct PreparedArtifact {
    let package: PackageRecord
    let data: Data
    let verification: PackageVerificationReport
    let security: SecurityReport
    let entries: [TarEntry]
}

/// Transactional package manager. Installation is app-local: payloads are
/// extracted into the managed container, never into system directories. The
/// Debian-style metadata and archives are parsed by this module; no dpkg or
/// maintainer scripts are executed.
actor PackageManager {
    static let maximumArtifactBytes = 96 * 1024 * 1024
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let session: URLSession
    private var installed: [String: InstalledPackage]
    private var history: [OperationHistoryRecord]

    init(session: URLSession? = nil) {
        encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        decoder = JSONDecoder()
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 30
            configuration.timeoutIntervalForResource = 120
            configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            self.session = URLSession(configuration: configuration)
        }
        installed = Self.loadInstalled()
        history = Self.loadHistory()
        Self.removeOrphanStaging()
    }

    func installedSnapshot() -> [InstalledPackage] {
        installed.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func historySnapshot() -> [OperationHistoryRecord] { history }

    // MARK: - Inspection and download

    func inspect(_ package: PackageRecord, sources: [UUID: RepositorySource], snapshot: DeviceSnapshot, policy: InstallPolicy = InstallPolicy()) async throws -> PackageInspection {
        let data = try await download(package, expectedSize: package.size)
        return try await inspectDownloaded(package, data: data, sources: sources, snapshot: snapshot, policy: policy)
    }

    /// Inspects a `.deb` chosen by the user without any repository or network
    /// access. The resulting record is synthetic and always reports the local
    /// source as Unknown; signing identity is not invented for local files.
    func inspectLocalDeb(data: Data, snapshot: DeviceSnapshot, policy: InstallPolicy = InstallPolicy()) async throws -> PackageInspection {
        guard !data.isEmpty else { throw ArchiveError.corrupt("empty .deb file") }
        guard data.count <= Self.maximumArtifactBytes else { throw PackageManagerError.responseTooLarge }
        let package = try LocalDebPackage.makeRecord(from: data)
        let inspection = try await inspectDownloaded(
            package, data: data, sources: [LocalDebPackage.sourceID: LocalDebPackage.source],
            snapshot: snapshot, policy: policy
        )
        var security = inspection.security
        if inspection.trust == .unknown {
            security.trustRationale = "Imported from a local .deb. SHA-256, archive structure, manifest and static checks passed, but there is no repository signature, so the developer's identity is not verified."
        }
        return PackageInspection(package: inspection.package, verification: inspection.verification, security: security)
    }

    /// Inspects a user-selected `.js` file entirely from local bytes using the
    /// same direct-JavaScript verification and sandbox pipeline as repository
    /// tweaks. The local source always reports Unknown trust.
    func inspectLocalJS(data: Data, filename: String, snapshot: DeviceSnapshot, policy: InstallPolicy = InstallPolicy()) async throws -> PackageInspection {
        guard !data.isEmpty else { throw ArchiveError.corrupt("empty .js file") }
        guard data.count <= PackageVerifier.maximumCyanideScriptBytes else { throw PackageManagerError.responseTooLarge }
        let package = try LocalJSPackage.makeRecord(from: data, filename: filename)
        let inspection = try await inspectDownloaded(
            package, data: data, sources: [LocalJSPackage.sourceID: LocalJSPackage.source],
            snapshot: snapshot, policy: policy
        )
        var security = inspection.security
        if inspection.trust == .unknown {
            security.trustRationale = "Imported from a local .js file. SHA-256, UTF-8, static analysis and mocked sandbox checks passed, but there is no repository signature, so the developer's identity is not verified."
        }
        return PackageInspection(package: inspection.package, verification: inspection.verification, security: security)
    }

    private func download(_ package: PackageRecord, expectedSize: Int64) async throws -> Data {
        if let inline = package.inlineScript {
            guard !inline.isEmpty else { throw PackageManagerError.invalidDownloadURL(package.downloadURL) }
            let data = Data(inline.utf8)
            guard data.count <= PackageVerifier.maximumCyanideScriptBytes else { throw PackageManagerError.responseTooLarge }
            if expectedSize > 0, Int64(data.count) != expectedSize {
                throw PackageManagerError.sizeMismatch(expected: expectedSize, actual: data.count)
            }
            AppLog.shared.log(.debug, .package, "Using inline JavaScript from the JSON index for \(package.name)",
                              detail: "\(data.count) bytes")
            return data
        }
        guard let url = URL(string: package.downloadURL), let scheme = url.scheme?.lowercased(), let host = url.host else {
            throw PackageManagerError.invalidDownloadURL(package.downloadURL)
        }
        let local = host == "localhost" || host == "127.0.0.1"
        guard scheme == "https" || (scheme == "http" && local) else {
            throw PackageManagerError.insecureDownload(package.downloadURL)
        }
        let isDirectJavaScript = package.isDirectJavaScript
        let maximumBytes = isDirectJavaScript ? PackageVerifier.maximumCyanideScriptBytes : Self.maximumArtifactBytes
        if expectedSize > Int64(maximumBytes) { throw PackageManagerError.responseTooLarge }
        try AppPaths.ensureDirectories()
        let cached = AppPaths.downloadCache.appendingPathComponent(isDirectJavaScript ? "\(RepositoryManager.sha256Hex(package.downloadURL)).js" : "\(package.sha256).deb")
        if !isDirectJavaScript, !package.sha256.isEmpty,
           let data = try? Data(contentsOf: cached), await RepositoryManager.sha256(data) == package.sha256 {
            AppLog.shared.log(.debug, .package, "Using verified download cache for \(package.name)")
            return data
        }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse else { throw PackageManagerError.invalidResponse }
        guard http.statusCode == 200 else {
            throw NSError(domain: "Sileo-lite.Download", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: "Package server returned HTTP \(http.statusCode)"])
        }
        if let finalScheme = response.url?.scheme?.lowercased(), finalScheme != "https" {
            guard finalScheme == "http", local else { throw PackageManagerError.insecureDownload(response.url?.absoluteString ?? "") }
        }
        if let expected = http.expectedContentLength as Int64?, expected > Int64(maximumBytes) {
            throw PackageManagerError.responseTooLarge
        }
        guard data.count <= maximumBytes else { throw PackageManagerError.responseTooLarge }
        if expectedSize > 0, Int64(data.count) != expectedSize {
            throw PackageManagerError.sizeMismatch(expected: expectedSize, actual: data.count)
        }
        if !isDirectJavaScript && !package.sha256.isEmpty {
            try AppPaths.writeProtected(data, to: cached)
        }
        AppLog.shared.log(.debug, .package, "Downloaded \(package.name) \(package.version)",
                          detail: "\(data.count) bytes\(isDirectJavaScript ? " (direct JavaScript)" : "")")
        return data
    }

    private func inspectDownloaded(_ package: PackageRecord, data: Data, sources: [UUID: RepositorySource], snapshot: DeviceSnapshot, policy: InstallPolicy) async throws -> PackageInspection {
        guard let source = sources[package.sourceID] else { throw PackageManagerError.missingSource(package.sourceID) }
        let verified = try PackageVerifier.verify(artifact: package, data: data, source: source, snapshot: snapshot)
        if verified.report.result == .blocked {
            let messages = verified.report.failures.map { "\($0.title): \($0.detail)" }.joined(separator: "; ")
            throw PackageManagerError.verificationFailed(messages.isEmpty ? "blocked by verification report" : messages)
        }
        var security = SecurityAnalyzer.analyze(script: verified.script ?? "", manifest: verified.manifest, snapshot: snapshot)
        if verified.manifest.runtime != .javascript {
            security.findings.removeAll()
            security.detectedAPIs = []
            security.requiredPermissions = []
            security.potentialRespring = .none
            security.kernelRisk = .none
            security.confidence = .high
            security.staticStatus = "Not applicable (no JavaScript entry point)"
            security.compatibilityScore = 100
            security.securityScore = 100
            security.summary = verified.manifest.runtime.installSupport
        }
        if verified.manifest.runtime == .javascript, policy.runRuntimeSimulation, let script = verified.script {
            let simulation = await TweakSandbox.simulate(script: script, manifest: verified.manifest, configuration: nil)
            security.runtimeSimulation = simulation
            if simulation.status != "completed", !simulation.errors.isEmpty {
                security.findings.append(SecurityFinding(severity: .low, category: "Sandbox simulation", title: "Simulated execution did not complete cleanly", detail: simulation.errors.joined(separator: " | "), confidence: .medium, ruleID: "sandbox.runtime"))
            }
        }
        let trust = PackageVerifier.combinedTrust(verification: verified.report, security: security)
        security.trust = trust
        security.trustRationale = trustRationale(trust: trust, verification: verified.report, security: security)
        var report = verified.report
        report.result = trust
        return PackageInspection(package: package, verification: report, security: security)
    }

    private func trustRationale(trust: TrustLevel, verification: PackageVerificationReport, security: SecurityReport) -> String {
        switch trust {
        case .blocked:
            if let critical = security.blockingFindings.first { return "Blocked by static analysis: \(critical.title). \(critical.detail)" }
            return "Blocked by structural/cryptographic verification: \(verification.failures.first?.detail ?? "failed check")"
        case .suspicious:
            return "Static analysis found \(security.highFindings.count) high-severity risk pattern(s). Review the evidence; this is a risk assessment, not proof of malicious behavior."
        case .verified:
            return "Repository signature was cryptographically verified with a pinned Ed25519 key, the package SHA-256 matches the signed index, and no blocking static finding was detected."
        case .trusted:
            return "HTTPS index digest matched the previously pinned value and the package SHA-256 matches the index. The repository does not provide a verified signature, so origin trust is pin-based rather than cryptographically proven."
        case .unknown:
            if verification.result == .unknown { return "Package integrity was checked against the index, but the source identity is not signed/pinned or the analysis is incomplete." }
            return security.trustRationale
        }
    }

    // MARK: - Planning

    private func plan(actions: [PackageAction], sources: [UUID: RepositorySource], snapshot: DeviceSnapshot, catalog: [PackageRecord]) throws -> (removals: [String], installs: [PackageAction], finalState: [InstalledPackage]) {
        var seen: [String: PackageActionKind] = [:]
        for action in actions {
            if let existing = seen[action.package.packageID], existing != action.kind {
                throw PackageManagerError.contradictoryQueue(action.package.packageID)
            }
            seen[action.package.packageID] = action.kind
        }
        var removalIDs = Set(actions.filter { $0.kind == .remove }.map(\.package.packageID))
        var installIDs = Set(actions.filter { $0.kind != .remove }.map(\.package.packageID))
        removalIDs.subtract(installIDs)

        // Check reverse dependencies before removing anything.
        for id in removalIDs {
            guard installed[id] != nil else { throw PackageManagerError.notInstalled(id) }
            for (otherID, other) in installed where otherID != id && !removalIDs.contains(otherID) {
                for requirement in other.dependencies {
                    let providedByRemoved = requirement.alternatives.contains { atom in
                        atom.name == id || other.provides.contains { $0.name == atom.name }
                    }
                    guard providedByRemoved else { continue }
                    let alternativesStillPresent = requirement.alternatives.filter { atom in
                        atom.name != id && installed[atom.name] != nil && atom.name != otherID
                    }
                    if alternativesStillPresent.isEmpty {
                        throw PackageManagerError.removalBlocked(package: id, dependent: otherID, requirement: requirement.display)
                    }
                }
            }
        }

        var finalState: [String: InstalledPackage] = installed
        for id in removalIDs { finalState.removeValue(forKey: id) }
        var installOrder: [PackageAction] = []
        var queuedIDs = Set<String>()
        let queueOrder = actions.filter { $0.kind != .remove }.sorted { lhs, rhs in
            if lhs.kind == .update && rhs.kind != .update { return false }
            return lhs.requestedAt < rhs.requestedAt
        }
        for requested in queueOrder {
            guard let source = sources[requested.package.sourceID] else { throw PackageManagerError.missingSource(requested.package.sourceID) }
            _ = source
            let forceRoot = requested.kind == .update || requested.kind == .reinstall
            var plan: [PackageRecord]
            do {
                plan = try DependencyResolver.resolveInstall(package: requested.package, installed: finalState, catalog: catalog, snapshot: snapshot, forceIncludeRoot: forceRoot)
            } catch {
                throw PackageManagerError.dependency(error.localizedDescription)
            }
            for item in plan {
                if queuedIDs.contains(item.packageID) {
                    // Do not downgrade an already planned explicit action.
                    if requested.package.packageID != item.packageID { continue }
                }
                guard !removalIDs.contains(item.packageID) else {
                    throw PackageManagerError.contradictoryQueue(item.packageID)
                }
                let kind: PackageActionKind = installed[item.packageID] == nil ? .install : .update
                let action = PackageAction(id: requested.package.packageID == item.packageID ? requested.id : UUID(),
                                           kind: kind, package: item, requestedAt: requested.requestedAt,
                                           automaticDependency: requested.package.packageID != item.packageID,
                                           fromVersion: installed[item.packageID]?.version)
                installOrder.removeAll { $0.package.packageID == item.packageID }
                installOrder.append(action)
                queuedIDs.insert(item.packageID)
                // Keep previously installed packages in finalState so shared
                // dependencies are not planned twice. The full new record is
                // built during commit.
                if let old = finalState[item.packageID] { finalState[item.packageID] = old }
            }
        }

        // Conflicts are checked against the final set through both directions.
        var finalPackages: [String: PackageRecord] = [:]
        for item in installOrder { finalPackages[item.package.packageID] = item.package }
        for (id, pkg) in installed where !removalIDs.contains(id) {
            if finalPackages[id] == nil, let record = catalog.first(where: { $0.packageID == id }) { finalPackages[id] = record }
        }
        for (id, candidate) in finalPackages {
            for other in finalPackages.values where other.packageID != id {
                for conflict in candidate.conflicts {
                    if conflict.name == other.packageID && (conflict.constraints.isEmpty || conflict.constraints.allSatisfy({ $0.allows(other.version) })) {
                        throw PackageManagerError.dependency("\(candidate.packageID) conflicts with \(other.packageID) \(other.version)")
                    }
                }
            }
        }
        return (Array(removalIDs), installOrder, Array(finalState.values))
    }

    // MARK: - Execute

    func execute(actions: [PackageAction], sources: [UUID: RepositorySource], catalog: [PackageRecord], snapshot: DeviceSnapshot, policy: InstallPolicy,
                 localArtifacts: [String: Data] = [:], confirmedLocalImport: Bool = false,
                 allowLocalSuspiciousOverride: Bool = false) async throws -> TransactionOutcome {
        guard !actions.isEmpty else {
            return TransactionOutcome(installed: installed, history: history, transactionID: UUID(), changedPackageIDs: [])
        }
        let plan: (removals: [String], installs: [PackageAction], finalState: [InstalledPackage])
        do { plan = try self.plan(actions: actions, sources: sources, snapshot: snapshot, catalog: catalog) }
        catch let error as PackageManagerError { throw error }
        catch { throw PackageManagerError.dependency(error.localizedDescription) }

        // Download, verify and simulate everything before touching installed data.
        var prepared: [PreparedArtifact] = []
        AppLog.shared.log(.info, .transaction, "Preparing transaction", detail: "\(plan.removals.count) removal(s), \(plan.installs.count) install/update(s)")
        do {
            for action in plan.installs {
                let isLocalImport = LocalImportSource.isLocal(action.package.sourceID)
                let data: Data
                if isLocalImport {
                    guard let supplied = localArtifacts[action.package.packageID] else {
                        throw PackageManagerError.verificationFailed("Local file bytes are missing for \(action.package.name)")
                    }
                    guard !supplied.isEmpty, supplied.count <= Self.maximumArtifactBytes else {
                        throw PackageManagerError.responseTooLarge
                    }
                    data = supplied
                } else {
                    data = try await download(action.package, expectedSize: action.package.size)
                }
                let inspection = try await inspectDownloaded(action.package, data: data, sources: sources, snapshot: snapshot, policy: policy)
                try enforcePolicy(inspection, policy: policy, isLocalImport: isLocalImport,
                                  confirmedLocalImport: confirmedLocalImport,
                                  allowLocalSuspiciousOverride: allowLocalSuspiciousOverride)
                let verified = try PackageVerifier.verify(artifact: action.package, data: data, source: sources[action.package.sourceID]!, snapshot: snapshot)
                prepared.append(PreparedArtifact(package: action.package, data: data, verification: inspection.verification,
                                                 security: inspection.security, entries: verified.entries))
            }
        } catch {
            recordFailure(actions: actions, error: error)
            throw error
        }

        let transactionID = UUID()
        let txRoot = AppPaths.transactionRoot.appendingPathComponent(transactionID.uuidString.lowercased(), isDirectory: true)
        let newRoot = txRoot.appendingPathComponent("new", isDirectory: true)
        let backupRoot = txRoot.appendingPathComponent("backup", isDirectory: true)
        var journal = TransactionJournal(id: transactionID, createdAt: Date(), phase: .planning, entries: [])
        do {
            try AppPaths.ensureDirectories()
            try FileManager.default.createDirectory(at: newRoot, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: backupRoot, withIntermediateDirectories: true)
            try saveJournal(journal)
            for artifact in prepared {
                let id = artifact.package.packageID
                let target = newRoot.appendingPathComponent(id, isDirectory: true)
                if FileManager.default.fileExists(atPath: target.path) {
                    try FileManager.default.removeItem(at: target)
                }
                try TarExtractor.extract(artifact.entries, to: target.appendingPathComponent("contents", isDirectory: true))
                let timestamp = Date()
                let prior = installed[id]
                let oldConfig = prior?.configuration ?? [:]
                let config = Dictionary(uniqueKeysWithValues: artifact.verification.manifest?.config.map { field in
                    (field.key, oldConfig[field.key] ?? field.defaultValue)
                } ?? [])
                let manifest = artifact.verification.manifest ?? TweakManifest(id: id, name: id, version: artifact.package.version, author: "", summary: "", runtime: .unknown)
                let record = InstalledPackage(
                    packageID: id, name: artifact.package.name, version: artifact.package.version,
                    manifest: manifest, sourceID: artifact.package.sourceID, sourceName: artifact.package.sourceName,
                    sourceURL: artifact.package.sourceURL,
                    installedAt: prior?.installedAt ?? timestamp, updatedAt: timestamp,
                    archiveSHA256: artifact.verification.sha256, archiveSize: Int64(artifact.data.count),
                    files: artifact.entries.map(\.path),
                    provides: artifact.package.provides, conflicts: artifact.package.conflicts,
                    dependencies: artifact.package.dependencies,
                    verification: artifact.verification, security: artifact.security,
                    enabled: prior?.enabled ?? false, configuration: config,
                    respringAdvice: artifact.security.potentialRespring, previousVersion: prior?.version)
                journal.entries.append(.init(packageID: id, action: installed[id] == nil ? .install : .update,
                                             oldVersion: prior?.version, newVersion: artifact.package.version,
                                             hasStaged: true, newRecord: record))
            }
            for id in plan.removals {
                guard let prior = installed[id] else { continue }
                journal.entries.append(.init(packageID: id, action: .remove, oldVersion: prior.version, newVersion: nil,
                                             hasStaged: false, newRecord: nil))
            }
            // Write the intent before the first atomic directory move.
            journal.phase = .committing
            try saveJournal(journal)
            let fm = FileManager.default
            for entry in journal.entries {
                let current = AppPaths.packageDirectory(for: entry.packageID)
                let backup = backupRoot.appendingPathComponent(entry.packageID, isDirectory: true)
                if fm.fileExists(atPath: current.path) {
                    try fm.moveItem(at: current, to: backup)
                }
            }
            for entry in journal.entries where entry.hasStaged {
                let staged = newRoot.appendingPathComponent(entry.packageID, isDirectory: true)
                let current = AppPaths.packageDirectory(for: entry.packageID)
                guard fm.fileExists(atPath: staged.path) else { throw PackageManagerError.transaction("staged directory missing for \(entry.packageID)") }
                try fm.moveItem(at: staged, to: current)
            }
            journal.phase = .committed
            try saveJournal(journal)

            var next = installed
            for entry in journal.entries {
                if let record = entry.newRecord { next[entry.packageID] = record }
                else { next.removeValue(forKey: entry.packageID) }
            }
            installed = next
            try saveInstalled()
            appendHistory(for: journal)
            try? fm.removeItem(at: txRoot)
            try? fm.removeItem(at: AppPaths.journalFile)
            AppLog.shared.log(.success, .transaction, "Transaction committed",
                              detail: "\(plan.installs.count) installed/updated, \(plan.removals.count) removed; transaction \(transactionID.uuidString)")
            return TransactionOutcome(installed: installed, history: history, transactionID: transactionID,
                                      changedPackageIDs: journal.entries.map(\.packageID))
        } catch {
            AppLog.shared.log(.error, .transaction, "Transaction failed, rolling back", detail: error.localizedDescription)
            if journal.phase == .committing {
                Self.rollback(journal: journal)
            }
            installed = Self.loadInstalled()
            try? FileManager.default.removeItem(at: txRoot)
            try? FileManager.default.removeItem(at: AppPaths.journalFile)
            recordFailure(actions: actions, error: error)
            if let error = error as? PackageManagerError { throw error }
            throw PackageManagerError.transaction(error.localizedDescription)
        }
    }

    private func enforcePolicy(_ inspection: PackageInspection, policy: InstallPolicy, isLocalImport: Bool = false,
                               confirmedLocalImport: Bool = false, allowLocalSuspiciousOverride: Bool = false) throws {
        switch inspection.trust {
        case .blocked:
            throw PackageManagerError.policyBlocked(package: inspection.package.name, trust: .blocked,
                                                     reason: inspection.security.summary)
        case .suspicious:
            if isLocalImport {
                guard confirmedLocalImport, allowLocalSuspiciousOverride else {
                    throw PackageManagerError.policyBlocked(package: inspection.package.name, trust: .suspicious,
                                                             reason: "high-severity static risk findings require explicit local-import confirmation")
                }
                return
            }
            guard policy.allowSuspiciousPackages else {
                throw PackageManagerError.policyBlocked(package: inspection.package.name, trust: .suspicious,
                                                         reason: "high-severity static risk findings require explicit review override")
            }
        case .unknown:
            if isLocalImport {
                guard confirmedLocalImport else {
                    throw PackageManagerError.policyBlocked(package: inspection.package.name, trust: .unknown,
                                                             reason: "local imports require explicit confirmation")
                }
                return
            }
            guard policy.allowUnknownSources else {
                throw PackageManagerError.policyBlocked(package: inspection.package.name, trust: .unknown,
                                                         reason: "unverified source or incomplete analysis requires explicit confirmation")
            }
        case .verified, .trusted:
            break
        }
    }

    // MARK: - Runtime state updates

    func setEnabled(_ enabled: Bool, packageID: String) throws -> [InstalledPackage] {
        guard var record = installed[packageID] else { throw PackageManagerError.notInstalled(packageID) }
        record.enabled = enabled
        record.updatedAt = Date()
        installed[packageID] = record
        try saveInstalled()
        return installedSnapshot()
    }

    func setConfiguration(_ values: [String: String], packageID: String) throws -> [InstalledPackage] {
        guard var record = installed[packageID] else { throw PackageManagerError.notInstalled(packageID) }
        var filtered: [String: String] = [:]
        for field in record.manifest.config {
            let raw = values[field.key] ?? record.configuration[field.key] ?? field.defaultValue
            let candidate = ConfigField(key: field.key, title: field.title, type: field.type, defaultValue: raw,
                                        minimum: field.minimum, maximum: field.maximum, step: field.step, options: field.options)
            if PackageVerifier.configFieldValid(candidate) { filtered[field.key] = raw }
            else { filtered[field.key] = field.defaultValue }
        }
        record.configuration = filtered
        record.updatedAt = Date()
        installed[packageID] = record
        try saveInstalled()
        return installedSnapshot()
    }

    func resetConfiguration(packageID: String) throws -> [InstalledPackage] {
        guard let record = installed[packageID] else { throw PackageManagerError.notInstalled(packageID) }
        return try setConfiguration(Dictionary(uniqueKeysWithValues: record.manifest.config.map { ($0.key, $0.defaultValue) }), packageID: packageID)
    }

    // MARK: - Persistence and recovery

    private func saveJournal(_ journal: TransactionJournal) throws {
        let data = try encoder.encode(journal)
        try AppPaths.writeProtected(data, to: AppPaths.journalFile)
    }

    private func saveInstalled() throws {
        let data = try encoder.encode(installed.values.sorted { $0.packageID < $1.packageID })
        try AppPaths.writeProtected(data, to: AppPaths.installedFile)
    }

    private func appendHistory(for journal: TransactionJournal) {
        for entry in journal.entries {
            let record = OperationHistoryRecord(id: UUID(), date: Date(), kind: entry.action,
                                                packageID: entry.packageID,
                                                packageName: entry.newRecord?.name ?? installed[entry.packageID]?.name ?? entry.packageID,
                                                fromVersion: entry.oldVersion, toVersion: entry.newVersion,
                                                outcome: "Completed", detail: "Transaction \(journal.id.uuidString.prefix(8))")
            history.insert(record, at: 0)
        }
        if history.count > 500 { history.removeLast(history.count - 500) }
        if let data = try? encoder.encode(history) { try? AppPaths.writeProtected(data, to: AppPaths.historyFile) }
    }

    private func recordFailure(actions: [PackageAction], error: Error) {
        for action in actions {
            history.insert(OperationHistoryRecord(id: UUID(), date: Date(), kind: action.kind,
                                                  packageID: action.package.packageID, packageName: action.package.name,
                                                  fromVersion: action.fromVersion, toVersion: action.kind == .remove ? nil : action.package.version,
                                                  outcome: "Failed", detail: error.localizedDescription), at: 0)
        }
        if history.count > 500 { history.removeLast(history.count - 500) }
        if let data = try? encoder.encode(history) { try? AppPaths.writeProtected(data, to: AppPaths.historyFile) }
    }

    private static func loadInstalled() -> [String: InstalledPackage] {
        try? AppPaths.ensureDirectories()
        let decoder = JSONDecoder()
        if let data = try? Data(contentsOf: AppPaths.installedFile),
           let records = try? decoder.decode([InstalledPackage].self, from: data) {
            return Dictionary(uniqueKeysWithValues: records.map { ($0.packageID, $0) })
        }
        return [:]
    }

    private static func loadHistory() -> [OperationHistoryRecord] {
        guard let data = try? Data(contentsOf: AppPaths.historyFile),
              let records = try? JSONDecoder().decode([OperationHistoryRecord].self, from: data) else { return [] }
        return records
    }

    private static func saveInstalled(_ records: [String: InstalledPackage]) throws {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(records.values.sorted { $0.packageID < $1.packageID })
        try AppPaths.writeProtected(data, to: AppPaths.installedFile)
    }

    private static func rollback(journal: TransactionJournal) {
        let fm = FileManager.default
        let txRoot = AppPaths.transactionRoot.appendingPathComponent(journal.id.uuidString.lowercased(), isDirectory: true)
        let newRoot = txRoot.appendingPathComponent("new", isDirectory: true)
        let backupRoot = txRoot.appendingPathComponent("backup", isDirectory: true)
        for entry in journal.entries {
            let current = AppPaths.packageDirectory(for: entry.packageID)
            let backup = backupRoot.appendingPathComponent(entry.packageID, isDirectory: true)
            let staged = newRoot.appendingPathComponent(entry.packageID, isDirectory: true)
            do {
                if entry.hasStaged, fm.fileExists(atPath: current.path), !fm.fileExists(atPath: staged.path) {
                    try fm.createDirectory(at: newRoot, withIntermediateDirectories: true)
                    try fm.moveItem(at: current, to: staged)
                }
                if fm.fileExists(atPath: backup.path) {
                    if fm.fileExists(atPath: current.path) { try fm.removeItem(at: current) }
                    try fm.createDirectory(at: AppPaths.installedRoot, withIntermediateDirectories: true)
                    try fm.moveItem(at: backup, to: current)
                }
            } catch {
                AppLog.shared.log(.error, .transaction, "Rollback step failed for \(entry.packageID)", detail: error.localizedDescription)
            }
        }
    }

    /// Called synchronously on actor creation: reconciles an interrupted
    /// transaction before the UI can observe or modify installed state.
    private static func removeOrphanStaging() {
        try? AppPaths.ensureDirectories()
        let fm = FileManager.default
        guard let data = try? Data(contentsOf: AppPaths.journalFile),
              let journal = try? JSONDecoder().decode(TransactionJournal.self, from: data) else {
            // No journal means no committed directory moves were in progress.
            let txChildren = (try? fm.contentsOfDirectory(at: AppPaths.transactionRoot, includingPropertiesForKeys: nil)) ?? []
            for child in txChildren { try? fm.removeItem(at: child) }
            return
        }
        let txRoot = AppPaths.transactionRoot.appendingPathComponent(journal.id.uuidString.lowercased(), isDirectory: true)
        switch journal.phase {
        case .planning, .committing:
            if journal.phase == .committing { rollback(journal: journal) }
            AppLog.shared.log(.warning, .transaction, "Recovered interrupted transaction \(journal.id.uuidString.prefix(8))", detail: "Rolled back to the last committed package set")
        case .committed:
            var records = loadInstalled()
            let newRoot = txRoot.appendingPathComponent("new", isDirectory: true)
            for entry in journal.entries {
                if let record = entry.newRecord { records[entry.packageID] = record }
                else { records.removeValue(forKey: entry.packageID) }
                let current = AppPaths.packageDirectory(for: entry.packageID)
                let staged = newRoot.appendingPathComponent(entry.packageID, isDirectory: true)
                if !fm.fileExists(atPath: current.path), fm.fileExists(atPath: staged.path) {
                    try? fm.moveItem(at: staged, to: current)
                }
            }
            try? saveInstalled(records)
            AppLog.shared.log(.success, .transaction, "Completed durable commit of transaction \(journal.id.uuidString.prefix(8))")
        }
        try? fm.removeItem(at: txRoot)
        try? fm.removeItem(at: AppPaths.journalFile)
    }
}
