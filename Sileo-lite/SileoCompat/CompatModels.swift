import UIKit
import Foundation
import Combine

// Sileo-lite's own compatibility models for the original Sileo UIKit screens.
// They contain no copied Sileo backend implementation: every value is derived
// from Sileo-lite's PackageRecord/InstalledPackage/RepositorySource state.

@inline(__always) func compatMain<T>(_ body: @MainActor () -> T) -> T {
    if Thread.isMainThread {
        return MainActor.assumeIsolated(body)
    }
    return DispatchQueue.main.sync { MainActor.assumeIsolated(body) }
}

struct Maintainer: Decodable, Hashable {
    let name: String?
    let email: String?
    let string: String?
    init(string: String?) {
        guard let input = string, !input.isEmpty else { name = nil; email = nil; self.string = nil; return }
        self.string = input
        if let open = input.firstIndex(of: "<"), let close = input.firstIndex(of: ">"), open < close {
            let n = String(input[..<open]).trimmingCharacters(in: .whitespaces)
            let e = String(input[input.index(after: open)..<close]).lowercased()
            self.name = n.isEmpty ? nil : n; self.email = e.isEmpty ? nil : e
        } else { self.name = input; self.email = nil }
    }
    init(from decoder: Decoder) throws {
        self.init(string: try? decoder.singleValueContainer().decode(String.self))
    }
}

enum pkgwant: String { case unknown, install, hold, deinstall, purge, sentinel }
enum pkgeflag: String { case ok, reinstreq }
enum pkgstatus: String { case notinstalled, configfiles, halfinstalled, unpacked, halfconfigured, triggersawaited, triggerspending, installed }
enum PackageTags: Int { case none = 0 }
enum Jailbreak: String { case other = "Sileo-lite", simulator = "Simulator" }
enum Bootstrap: String { case procursus = "Procursus", other_strap = "Sileo-lite" }
private struct JailbreakState {
    static let current: Jailbreak = .other
    static let bootstrap: Bootstrap = .other_strap
}
extension Jailbreak {
    static var sharedCurrent: Jailbreak { JailbreakState.current }
    static var current: Jailbreak { JailbreakState.current }
    static var bootstrap: Bootstrap { JailbreakState.bootstrap }
}

struct DPKGArchitecture {
    enum Architecture: String { case rootful = "iphoneos-arm", rootless = "iphoneos-arm64", intel = "darwin-amd64", applesilicon = "darwin-arm64" }
    let primary: Architecture
    let foreign: Set<Architecture>
    init(primary: Architecture = .rootless, foreign: Set<Architecture> = []) { self.primary = primary; self.foreign = foreign }
    func valid(arch: String?) -> Bool { guard let arch else { return false }; return arch == "all" || arch == primary.rawValue || foreign.contains { $0.rawValue == arch } }
}

final class Package: Hashable, Comparable {
    var package: String { packageID }
    var packageID: String
    var name: String?
    var version: String
    var architecture: String?
    var author: Maintainer?
    var maintainer: Maintainer?
    var section: String?
    var rawSection: String?
    var packageDescription: String?
    var legacyDepiction: URL?
    var depiction: URL?
    var icon: URL?
    var sourceFile: String?
    var source: URL?
    var isProvisional: Bool?
    var sourceFileURL: URL?
    var rawControl: [String: String]
    var rawData: Data?
    var essential: String?
    var commercial: Bool = false
    var installedSize: Int?
    var tags: PackageTags = .none
    var nativeDepiction: URL?
    var allVersionsInternal = [String: Package]()
    var allVersions: [Package] { allVersionsInternal.values.sorted { DebVersion.compare($0.version, $1.version) > 0 } }
    var fromStatusFile = false
    var wantInfo: pkgwant = .unknown
    var eFlag: pkgeflag = .ok
    var status: pkgstatus = .notinstalled
    var installDate: Date?
    var debPath: String?
    var filename: String?
    var size: String?
    var packageFileURL: URL?
    var userRead = false
    weak var _compatRepo: Repo?
    let recordSourceID: UUID?

    var sourceRepo: Repo? { _compatRepo }
    var guid: String { "\(packageID)-\(version)" }
    var defaultIcon: UIImage { UIImage(systemName: "shippingbox.fill") ?? UIImage() }
    func hasIcon() -> Bool { icon != nil }

    init(record: PackageRecord?, installed: InstalledPackage?, repo: Repo?) {
        let id = record?.packageID ?? installed?.packageID ?? ""
        packageID = id; name = record?.name ?? installed?.name ?? id
        version = installed?.version ?? record?.version ?? "0"
        architecture = record?.architecture ?? "iphoneos-arm64"
        author = Maintainer(string: record?.author ?? installed?.manifest.author)
        maintainer = Maintainer(string: record?.maintainer)
        section = record?.section ?? "Other"; rawSection = section
        packageDescription = record?.details ?? record?.summary ?? installed?.manifest.summary
        legacyDepiction = record?.depictionURL.flatMap(URL.init(string:))
        depiction = record?.depictionURL.flatMap(URL.init(string:))
        icon = record?.iconURL.flatMap(URL.init(string:))
        sourceFile = record?.sourceURL ?? installed?.sourceURL
        source = (record?.sourceURL ?? installed?.sourceURL).flatMap(URL.init(string:))
        sourceFileURL = source
        isProvisional = false
        rawControl = [:]
        nativeDepiction = nil
        if let installed {
            installedSize = Int(installed.archiveSize)
        } else if let record, record.installedSize > 0 {
            installedSize = Int(record.installedSize)
        } else {
            installedSize = Int(record?.size ?? 0)
        }
        commercial = false
        status = installed == nil ? .notinstalled : .installed
        wantInfo = .unknown
        installDate = installed?.installedAt
        debPath = installed.map { AppPaths.packageDirectory(for: $0.packageID).path }
        filename = record?.downloadURL
        size = String(record?.size ?? installed?.archiveSize ?? 0)
        packageFileURL = record?.downloadURL.isEmpty == false ? URL(string: record!.downloadURL) : nil
        recordSourceID = record?.sourceID ?? installed?.sourceID
        _compatRepo = repo
        userRead = false
    }

    convenience init(package: String, version: String) {
        self.init(record: nil, installed: nil, repo: nil)
        self.packageID = package; self.name = package; self.version = version
    }

    convenience init(installed: InstalledPackage, repo: Repo?) {
        self.init(record: nil, installed: installed, repo: repo)
    }

    static func == (lhs: Package, rhs: Package) -> Bool { lhs.packageID == rhs.packageID && lhs.version == rhs.version }
    func hash(into hasher: inout Hasher) { hasher.combine(packageID); hasher.combine(version) }
    static func < (lhs: Package, rhs: Package) -> Bool { DebVersion.compare(lhs.version, rhs.version) < 0 }
}

final class Repo: Equatable {
    var isSecure = true
    var isLoaded = false
    var isIconLoaded = false
    var repoName = ""
    var repoDescription = ""
    var rawEntry = ""
    var rawURL = ""
    var uri: URL?
    var suite = "./"
    var components: [String] = []
    var entryFile = ""
    var repoIcon: UIImage?
    var startedRefresh = false
    var releaseProgress: CGFloat = 0
    var releaseGPGProgress: CGFloat = 0
    var packagesProgress: CGFloat = 0
    var packageDict: [String: Package] = [:]
    var packageArray: [Package] { Array(packageDict.values) }
    var packagesProvides = [Package]()
    var installed: [Package]?
    var compatSourceID: UUID?
    var isProtected = false
    var displayName: String { repoName.isEmpty ? rawURL : repoName }
    var url: URL? { URL(string: rawURL) }
    var repoURL: String { url?.absoluteString ?? rawURL }
    var displayURL: String {
        let urlStr = rawURL
        if urlStr.count > 20 {
            return String(urlStr.prefix(20)) + "…"
        }
        return urlStr
    }
    var primaryComponentURL: URL? { url }
    var isFlat: Bool { true }
    var totalProgress: CGFloat { startedRefresh ? 0.1 + ((releaseProgress + packagesProgress + releaseGPGProgress) / 3 * 0.9) : 0 }
    var releaseDict: [String: String]? { nil }
    var packagesExist: Bool { !packageDict.isEmpty }
    init(source: RepositorySource, packages: [PackageRecord]) {
        compatSourceID = source.id
        isProtected = source.isSystem
        repoName = source.displayName
        rawURL = source.normalizedURL
        rawEntry = source.normalizedURL
        entryFile = source.normalizedURL
        uri = URL(string: source.normalizedURL)
        isLoaded = source.lastRefresh != nil
        isSecure = source.isHTTPS
        repoDescription = source.lastError ?? ""
        for record in packages { if let p = PackageListManager.makePackage(record: record, installed: nil, repo: self) { packageDict[p.packageID] = p } }
        reloadInstalled()
    }
    func reloadInstalled() {
        // Do not go through PackageListManager.installedPackages here: that
        // getter calls RepoManager.repoList, which is still constructing this
        // Repo on a cache miss. That produced unbounded recursion and the
        // "Thread stack size exceeded" crash. Read the installed set directly.
        installed = packageArray.filter { pkg in
            compatMain { AppModel.shared.installedPackage(for: pkg.packageID) != nil }
        }
    }
    static func == (lhs: Repo, rhs: Repo) -> Bool { lhs.rawURL == rhs.rawURL }
}

final class ProvisionalPackage: Hashable {
    var package: String = ""
    var name: String?
    var version: String = ""
    var description: String?
    var author: Maintainer?
    var icon: URL?
    var defaultIcon: UIImage { UIImage(systemName: "shippingbox.fill") ?? UIImage() }
    var repository: Repo { Repo(source: RepositorySource(url: "https://canister.example/"), packages: []) }
    init() {}
    init(package: Package) { self.package = package.packageID; name = package.name; version = package.version; description = package.packageDescription; author = package.author; icon = package.icon }
    static func == (lhs: ProvisionalPackage, rhs: ProvisionalPackage) -> Bool { lhs.package == rhs.package && lhs.version == rhs.version }
    func hash(into hasher: inout Hasher) { hasher.combine(package); hasher.combine(version) }
}

final class DownloadPackage: Hashable {
    var package: Package
    var status: String? = nil
    init(package: Package) { self.package = package }
    static func == (lhs: DownloadPackage, rhs: DownloadPackage) -> Bool { lhs.package.packageID == rhs.package.packageID }
    func hash(into hasher: inout Hasher) { hasher.combine(package.packageID) }
}

final class Download {
    var package: Package
    var task: AnyObject?
    var backgroundTask: UIBackgroundTaskIdentifier?
    var progress: CGFloat = 0
    var failureReason: String?
    var totalBytesWritten: Int64 = 0
    var totalBytesExpectedToWrite: Int64 = 0
    var success = false; var queued = false; var completed = false; var started = false
    var message: String?
    init(package: Package) { self.package = package }
}

final class SafeSet<T: Hashable>: Sequence {
    var raw: [T] = []
    init() {}
    var isEmpty: Bool { raw.isEmpty }
    var count: Int { raw.count }
    func makeIterator() -> IndexingIterator<[T]> { raw.makeIterator() }
    func insert(_ value: T) { if !raw.contains(value) { raw.append(value) } }
    func remove(_ value: T) { raw.removeAll { $0 == value } }
    func removeAll() { raw.removeAll() }
    func contains(_ value: T) -> Bool { raw.contains(value) }
}

struct APTBrokenPackage: Decodable, Hashable {
    struct ConflictingPackage: Decodable, Hashable {
        enum Conflict: String, Decodable { case preDepends = "Pre-Depends", recommends = "Recommends", conflicts = "Conflicts", replaces = "Replaces", depends = "Depends" }
        let package: String
        let conflict: Conflict
    }
    let packageID: String
    let conflictingPackages: [ConflictingPackage]
    init(packageID: String, conflictingPackages: [ConflictingPackage] = []) { self.packageID = packageID; self.conflictingPackages = conflictingPackages }
}
