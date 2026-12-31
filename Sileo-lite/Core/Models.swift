import Foundation

// MARK: - Trust and risk

enum TrustLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case verified, trusted, unknown, suspicious, blocked
    var id: String { rawValue }
    var title: String {
        switch self {
        case .verified: return "Verified"
        case .trusted: return "Trusted"
        case .unknown: return "Unknown"
        case .suspicious: return "Suspicious"
        case .blocked: return "Blocked"
        }
    }
    var rank: Int {
        switch self {
        case .verified: return 4
        case .trusted: return 3
        case .unknown: return 2
        case .suspicious: return 1
        case .blocked: return 0
        }
    }
    static func leastTrusted(_ values: [TrustLevel]) -> TrustLevel {
        values.min(by: { $0.rank < $1.rank }) ?? .unknown
    }
}

enum FindingSeverity: String, Codable, CaseIterable, Comparable, Sendable {
    case info, low, medium, high, critical
    var rank: Int {
        switch self { case .info: return 0; case .low: return 1; case .medium: return 2; case .high: return 3; case .critical: return 4 }
    }
    static func < (lhs: FindingSeverity, rhs: FindingSeverity) -> Bool { lhs.rank < rhs.rank }
    var title: String { rawValue.capitalized }
}

enum AnalysisConfidence: String, Codable, Sendable {
    case high, medium, low, unknown
    var title: String { rawValue.capitalized }
}

enum KernelRisk: String, Codable, Sendable {
    case none, low, elevated, high, unknown
    var title: String { rawValue.capitalized }
}

enum RespringNeed: String, Codable, CaseIterable, Sendable {
    case none, recommended, required, rebootRequired, unknown
    var title: String {
        switch self {
        case .none: return "No Respring Required"
        case .recommended: return "Respring Recommended"
        case .required: return "Respring Required"
        case .rebootRequired: return "Reboot Required"
        case .unknown: return "Unknown"
        }
    }
}

struct SecurityFinding: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let severity: FindingSeverity
    let category: String
    let title: String
    let detail: String
    let evidence: String?
    let line: Int?
    let confidence: AnalysisConfidence
    let ruleID: String

    init(id: UUID = UUID(), severity: FindingSeverity, category: String, title: String,
         detail: String, evidence: String? = nil, line: Int? = nil,
         confidence: AnalysisConfidence = .high, ruleID: String) {
        self.id = id; self.severity = severity; self.category = category
        self.title = title; self.detail = detail; self.evidence = evidence
        self.line = line; self.confidence = confidence; self.ruleID = ruleID
    }
}

struct SandboxSimulationResult: Codable, Hashable, Sendable {
    var executed: Bool = false
    var status: String
    var errors: [String] = []
    var warnings: [String] = []
    var apiCalls: [String: Int] = [:]
    var logs: [String] = []
    var timersCreated: Int = 0
    var timersRemaining: Int = 0
    var durationMilliseconds: Int = 0
    var stepLimit: Int = 200_000
    var isolationNote: String = "Mock JavaScript APIs only. No RemoteCall, kernel, VFS, or system selectors were executed."
}

struct SecurityReport: Codable, Hashable, Sendable {
    var generatedAt: Date = Date()
    var trust: TrustLevel = .unknown
    var compatibilityScore: Int = 0
    var securityScore: Int = 0
    var findings: [SecurityFinding] = []
    var detectedAPIs: [String] = []
    var requiredPermissions: [String] = []
    var potentialRespring: RespringNeed = .unknown
    var kernelRisk: KernelRisk = .unknown
    var confidence: AnalysisConfidence = .unknown
    var staticStatus: String = "Not analyzed"
    var runtimeSimulation: SandboxSimulationResult?
    var trustRationale: String = ""
    var summary: String = ""

    var blockingFindings: [SecurityFinding] { findings.filter { $0.severity == .critical } }
    var highFindings: [SecurityFinding] { findings.filter { $0.severity == .high } }
}

// MARK: - Package metadata

struct VersionConstraint: Codable, Hashable, Sendable {
    enum Operation: String, Codable, Sendable {
        case lessThan = "<<"
        case lessOrEqual = "<="
        case equal = "="
        case greaterOrEqual = ">="
        case greaterThan = ">>"
    }
    let operation: Operation
    let version: String

    func allows(_ candidate: String) -> Bool {
        let comparison = DebVersion.compare(candidate, version)
        switch operation {
        case .lessThan: return comparison < 0
        case .lessOrEqual: return comparison <= 0
        case .equal: return comparison == 0
        case .greaterOrEqual: return comparison >= 0
        case .greaterThan: return comparison > 0
        }
    }

    var display: String { "\(operation.rawValue) \(version)" }
}

struct DependencyAtom: Codable, Hashable, Sendable {
    let name: String
    let constraints: [VersionConstraint]
    var display: String { constraints.isEmpty ? name : "\(name) (\(constraints.map(\.display).joined(separator: ", ")))" }
}

struct DependencyRequirement: Codable, Hashable, Sendable {
    let alternatives: [DependencyAtom]
    var display: String { alternatives.map(\.display).joined(separator: " | ") }
}

struct PackageRecord: Identifiable, Codable, Hashable, Sendable {
    let sourceID: UUID
    let sourceName: String
    let sourceURL: String
    let packageID: String
    let name: String
    let version: String
    let architecture: String
    let author: String
    let maintainer: String
    let summary: String
    let details: String
    let section: String
    let iconURL: String?
    let depictionURL: String?
    let homepage: String?
    let screenshots: [String]
    let changelog: String
    let downloadURL: String
    let size: Int64
    let installedSize: Int64
    let sha256: String
    let dependencies: [DependencyRequirement]
    let conflicts: [DependencyAtom]
    let provides: [DependencyAtom]
    let replaces: [DependencyAtom]
    let tags: [String]
    let minIOS: String?
    let maxIOS: String?
    let runtimeHint: String?
    let permissionHints: [String]
    let signatureHint: String?
    let publishedAt: Date?
    let popularity: Int?
    let indexedAt: Date
    /// Inline JavaScript supplied directly by a JSON repository entry (for
    /// example inline-script `packages[].script`). Never loaded from network.
    var inlineScript: String? = nil
    /// Configuration fields supplied by a JSON entry's declarative `prefs[]`.
    var inlineConfig: [ConfigField]? = nil

    var id: String { "\(sourceID.uuidString.lowercased())/\(packageID)" }
    var authorDisplayName: String { author.isEmpty ? (maintainer.isEmpty ? "Unknown developer" : maintainer) : author }

    /// Cyanide-style JSON feeds publish plain `.js` tweaks instead of `.deb`
    /// archives. Sileo-lite packages with a manifest still use a `.deb` URL.
    var isDirectJavaScript: Bool {
        let hint = (runtimeHint ?? "").lowercased()
        guard hint == TweakRuntimeKind.javascript.rawValue || hint == "js" else { return false }
        let ext = URL(string: downloadURL)?.pathExtension.lowercased() ?? ""
        return ext != "deb" && ext != "ldeb"
    }
}

// MARK: - Repository

enum RepositoryIndexKind: String, Codable, Sendable {
    case debianFlat
    case sileoLiteJSON
}

struct RepositorySource: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var url: String
    var name: String
    var indexKind: RepositoryIndexKind
    /// Optional Ed25519 trust anchor for Sileo-lite signed indexes. Space
    /// separated keys allow overlap while rotating repository keys.
    var publicKeyBase64: String?
    var pinnedIndexDigest: String?
    var lastSignatureVerified: Bool
    var lastRefresh: Date?
    var lastError: String?
    var packageCount: Int
    var indexChangedSincePin: Bool
    var enabled: Bool
    var isSystem: Bool

    init(id: UUID = UUID(), url: String, name: String = "", indexKind: RepositoryIndexKind = .debianFlat,
         publicKeyBase64: String? = nil, pinnedIndexDigest: String? = nil,
         lastSignatureVerified: Bool = false, lastRefresh: Date? = nil, lastError: String? = nil,
         packageCount: Int = 0, indexChangedSincePin: Bool = false, enabled: Bool = true, isSystem: Bool = false) {
        self.id = id; self.url = url; self.name = name; self.indexKind = indexKind
        self.publicKeyBase64 = publicKeyBase64; self.pinnedIndexDigest = pinnedIndexDigest
        self.lastSignatureVerified = lastSignatureVerified; self.lastRefresh = lastRefresh
        self.lastError = lastError; self.packageCount = packageCount
        self.indexChangedSincePin = indexChangedSincePin; self.enabled = enabled; self.isSystem = isSystem
    }

    var normalizedURL: String {
        var value = url.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasSuffix("/") { value.removeLast() }
        return value
    }
    var displayName: String { name.isEmpty ? (URL(string: normalizedURL)?.host ?? normalizedURL) : name }
    var isHTTPS: Bool { normalizedURL.lowercased().hasPrefix("https://") }
    var isLocalhost: Bool {
        guard let host = URL(string: normalizedURL)?.host?.lowercased() else { return false }
        return host == "localhost" || host == "127.0.0.1" || host == "::1"
    }
}

// MARK: - Tweak manifest

enum TweakRuntimeKind: String, Codable, CaseIterable, Sendable {
    case javascript
    case resourceOnly = "resource"
    case configuration
    case nativeLibrary = "native-library"
    case springBoardExtension = "springboard-extension"
    case unknown

    var title: String {
        switch self {
        case .javascript: return "JavaScript"
        case .resourceOnly: return "App-local resources"
        case .configuration: return "App-local configuration"
        case .nativeLibrary: return "Native dynamic library"
        case .springBoardExtension: return "SpringBoard extension"
        case .unknown: return "Unknown"
        }
    }

    var installSupport: String {
        switch self {
        case .javascript:
            return "Runs in the existing JavaScriptCore runtime. System APIs are available only when a live SpringBoard RemoteCall session is attached."
        case .resourceOnly:
            return "Stored inside Sileo-lite's managed container. Resources are not injected into system processes."
        case .configuration:
            return "Stored as app-local configuration values. No system preference domain is modified."
        case .nativeLibrary, .springBoardExtension:
            return "Not supported for installation: no code-signing, injection, or SpringBoard extension loader is provided by the integrated runtime."
        case .unknown:
            return "Blocked: the package does not declare a runtime supported by Sileo-lite."
        }
    }

    var canInstall: Bool {
        switch self {
        case .javascript, .resourceOnly, .configuration: return true
        case .nativeLibrary, .springBoardExtension, .unknown: return false
        }
    }
}

enum ConfigFieldType: String, Codable, Sendable {
    case toggle, text, color, slider, number, picker, image
}

/// How Sileo-lite presents a JavaScript tweak in Runtime.
///
/// `persistent` keeps a running instance and exposes an on/off switch.
/// `action` runs the script once on demand (for example, opening a URL) and
/// never leaves an engine or an enabled flag behind.
enum TweakActivationMode: String, Codable, Sendable {
    case persistent
    case action
}

/// Declarative v2 package action type. Stage 1 records and validates the
/// declared type; patch execution is enabled only by the later native engines.
enum NativeTweakType: String, Codable, CaseIterable, Sendable {
    case plistPatch = "plist_patch"
    case vfsReplace = "vfs_replace"
    case kernelOffset = "kernel_offset"
    case ipaInject = "ipa_inject"

    var title: String {
        switch self {
        case .plistPatch: return "Property list patch"
        case .vfsReplace: return "File replacement"
        case .kernelOffset: return "Kernel data-only offset"
        case .ipaInject: return "IPA injection"
        }
    }
}

/// What happens when Sileo-lite goes to background.
///
/// `restore` stops the tweak and runs its cleanup hook. `persist` leaves the
/// native SpringBoard effect running so visual tweaks are visible on the Home
/// Screen; RemoteCall and the kernel carrier are still safely detached.
enum TweakBackgroundBehavior: String, Codable, Sendable {
    case restore
    case persist
}

struct ConfigField: Identifiable, Codable, Hashable, Sendable {
    let key: String
    let title: String
    let type: ConfigFieldType
    let defaultValue: String
    var minimum: Double?
    var maximum: Double?
    var step: Double?
    var options: [String]?
    /// Present when a field was inferred from a non-manifest source such as a
    /// Cyanide-style JavaScript `@param` comment. UI and docs must show it.
    var warning: String?

    var id: String { key }

    init(key: String, title: String? = nil, type: ConfigFieldType, defaultValue: String,
         minimum: Double? = nil, maximum: Double? = nil, step: Double? = nil, options: [String]? = nil,
         warning: String? = nil) {
        self.key = key; self.title = title ?? key; self.type = type; self.defaultValue = defaultValue
        self.minimum = minimum; self.maximum = maximum; self.step = step; self.options = options
        self.warning = warning
    }
}

struct TweakManifest: Codable, Hashable, Sendable {
    let schemaVersion: Int
    let id: String
    let name: String
    let version: String
    let author: String
    let summary: String
    let runtime: TweakRuntimeKind
    let activation: TweakActivationMode
    let background: TweakBackgroundBehavior
    let entryPoint: String?
    let minIOS: String?
    let architectures: [String]
    let permissions: [String]
    let config: [ConfigField]
    // Sileo-lite declarative package manifest (schemaVersion 2).
    let nativeType: NativeTweakType?
    let maxIOS: String?
    let supportedChips: [String]
    let depends: [String]
    let conflicts: [String]
    let fileHashes: [String: String]

    enum CodingKeys: String, CodingKey {
        case schemaVersion, id, name, version, author, summary, description, runtime, activation, background
        case entryPoint, minIOS, architectures, permissions, config
        case minIOSSnake = "min_ios", maxIOS, maxIOSSnake = "max_ios"
        case supportedChips, supportedChipsSnake = "supported_chips"
        case nativeType = "type", depends, conflicts, fileHashes = "files"
    }

    init(schemaVersion: Int = 1, id: String, name: String, version: String, author: String,
         summary: String, runtime: TweakRuntimeKind, activation: TweakActivationMode = .persistent,
         background: TweakBackgroundBehavior = .restore,
         entryPoint: String? = nil,
         minIOS: String? = nil, architectures: [String] = ["iphoneos-arm64", "all"],
         permissions: [String] = [], config: [ConfigField] = [],
         nativeType: NativeTweakType? = nil, maxIOS: String? = nil,
         supportedChips: [String] = [], depends: [String] = [], conflicts: [String] = [],
         fileHashes: [String: String] = [:]) {
        self.schemaVersion = schemaVersion; self.id = id; self.name = name; self.version = version
        self.author = author; self.summary = summary; self.runtime = runtime
        self.activation = activation; self.background = background; self.entryPoint = entryPoint
        self.minIOS = minIOS; self.architectures = architectures; self.permissions = permissions; self.config = config
        self.nativeType = nativeType; self.maxIOS = maxIOS
        self.supportedChips = supportedChips; self.depends = depends
        self.conflicts = conflicts; self.fileHashes = fileHashes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        version = try c.decode(String.self, forKey: .version)
        author = try c.decodeIfPresent(String.self, forKey: .author) ?? ""
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
            ?? (try c.decodeIfPresent(String.self, forKey: .description)) ?? ""
        runtime = TweakRuntimeKind(rawValue: try c.decodeIfPresent(String.self, forKey: .runtime) ?? "unknown") ?? .unknown
        let activationRaw = try c.decodeIfPresent(String.self, forKey: .activation) ?? TweakActivationMode.persistent.rawValue
        activation = TweakActivationMode(rawValue: activationRaw) ?? .persistent
        let backgroundRaw = try c.decodeIfPresent(String.self, forKey: .background) ?? TweakBackgroundBehavior.restore.rawValue
        background = TweakBackgroundBehavior(rawValue: backgroundRaw) ?? .restore
        entryPoint = try c.decodeIfPresent(String.self, forKey: .entryPoint)
        minIOS = try c.decodeIfPresent(String.self, forKey: .minIOS)
            ?? (try c.decodeIfPresent(String.self, forKey: .minIOSSnake))
        maxIOS = try c.decodeIfPresent(String.self, forKey: .maxIOS)
            ?? (try c.decodeIfPresent(String.self, forKey: .maxIOSSnake))
        let typeRaw = try c.decodeIfPresent(String.self, forKey: .nativeType)
        nativeType = typeRaw.flatMap(NativeTweakType.init(rawValue:))
        supportedChips = try c.decodeIfPresent([String].self, forKey: .supportedChips)
            ?? (try c.decodeIfPresent([String].self, forKey: .supportedChipsSnake)) ?? []
        depends = try c.decodeIfPresent([String].self, forKey: .depends) ?? []
        conflicts = try c.decodeIfPresent([String].self, forKey: .conflicts) ?? []
        fileHashes = try c.decodeIfPresent([String: String].self, forKey: .fileHashes) ?? [:]
        architectures = try c.decodeIfPresent([String].self, forKey: .architectures) ?? ["iphoneos-arm64", "all"]
        permissions = try c.decodeIfPresent([String].self, forKey: .permissions) ?? []
        config = try c.decodeIfPresent([ConfigField].self, forKey: .config) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encode(id, forKey: .id); try c.encode(name, forKey: .name)
        try c.encode(version, forKey: .version); try c.encode(author, forKey: .author)
        try c.encode(summary, forKey: .summary); try c.encode(runtime, forKey: .runtime)
        try c.encode(activation, forKey: .activation)
        try c.encode(background, forKey: .background)
        try c.encodeIfPresent(entryPoint, forKey: .entryPoint)
        try c.encodeIfPresent(minIOS, forKey: .minIOS)
        try c.encodeIfPresent(maxIOS, forKey: .maxIOS)
        try c.encodeIfPresent(nativeType, forKey: .nativeType)
        try c.encode(supportedChips, forKey: .supportedChips)
        try c.encode(depends, forKey: .depends)
        try c.encode(conflicts, forKey: .conflicts)
        try c.encode(fileHashes, forKey: .fileHashes)
        try c.encode(architectures, forKey: .architectures)
        try c.encode(permissions, forKey: .permissions)
        try c.encode(config, forKey: .config)
    }
}

// MARK: - Verification

struct VerificationCheck: Identifiable, Codable, Hashable, Sendable {
    enum Status: String, Codable, Sendable { case passed, warning, failed, skipped }
    let id: String
    let title: String
    let status: Status
    let detail: String
}

struct PackageVerificationReport: Codable, Hashable, Sendable {
    var generatedAt: Date = Date()
    var packageID: String
    var version: String
    var sha256: String
    var archiveSize: Int64
    var manifest: TweakManifest?
    var checks: [VerificationCheck]
    var result: TrustLevel
    var signatureSummary: String
    var sourceSummary: String
    var manifestPath: String?

    var failures: [VerificationCheck] { checks.filter { $0.status == .failed } }
    var warnings: [VerificationCheck] { checks.filter { $0.status == .warning } }
}

// MARK: - Installed packages, operations, history

struct InstalledPackage: Identifiable, Codable, Hashable, Sendable {
    let packageID: String
    var name: String
    var version: String
    var manifest: TweakManifest
    var sourceID: UUID
    var sourceName: String
    var sourceURL: String
    var installedAt: Date
    var updatedAt: Date
    var archiveSHA256: String
    var archiveSize: Int64
    var files: [String]
    var provides: [DependencyAtom]
    var conflicts: [DependencyAtom]
    var dependencies: [DependencyRequirement]
    var verification: PackageVerificationReport
    var security: SecurityReport
    var enabled: Bool
    var configuration: [String: String]
    var respringAdvice: RespringNeed
    var previousVersion: String?

    var id: String { packageID }
    var installedSize: Int64 { verification.archiveSize }
}

enum PackageActionKind: String, Codable, CaseIterable, Sendable {
    case install, update, remove, reinstall
    var title: String { rawValue.capitalized }
}

struct PackageAction: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var kind: PackageActionKind
    var package: PackageRecord
    var requestedAt: Date
    var automaticDependency: Bool
    var fromVersion: String?

    init(id: UUID = UUID(), kind: PackageActionKind, package: PackageRecord,
         requestedAt: Date = Date(), automaticDependency: Bool = false, fromVersion: String? = nil) {
        self.id = id; self.kind = kind; self.package = package
        self.requestedAt = requestedAt; self.automaticDependency = automaticDependency; self.fromVersion = fromVersion
    }
}

struct OperationHistoryRecord: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let date: Date
    let kind: PackageActionKind
    let packageID: String
    let packageName: String
    let fromVersion: String?
    let toVersion: String?
    let outcome: String
    let detail: String?
}

struct PendingQueueItem: Identifiable, Codable, Hashable, Sendable {
    var id: UUID { action.id }
    var action: PackageAction
    var security: SecurityReport?
    var verification: PackageVerificationReport?
}

// MARK: - Downloaded artifact

struct DownloadedArtifact: Sendable {
    let package: PackageRecord
    let data: Data
    let fileURL: URL
}
