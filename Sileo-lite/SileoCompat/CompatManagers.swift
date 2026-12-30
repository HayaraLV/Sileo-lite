import UIKit
import Foundation
import Combine

// MARK: - Repositories

final class RepoManager {
    static let shared = RepoManager()
    static let progressNotification = Notification.Name("SileoRepoProgressNotification")
    enum RepoHashType: String, CaseIterable { case sha256, sha512, md5sum }
    private var cache: [String: Repo] = [:]
    init() {}
    private func sources() -> [RepositorySource] { compatMain { AppModel.shared.sources } }
    private func records() -> [PackageRecord] { compatMain { AppModel.shared.catalog } }
    var repoList: [Repo] {
        let src = sources(); let rec = records()
        let activeKeys = Set(src.map { $0.id.uuidString })
        cache = cache.filter { activeKeys.contains($0.key) }
        var result: [Repo] = []
        for s in src {
            let key = s.id.uuidString
            let record = rec.filter { $0.sourceID == s.id }
            if let existing = cache[key], existing.rawURL == s.normalizedURL {
                existing.repoName = s.displayName; existing.isLoaded = s.lastRefresh != nil
                existing.isProtected = s.isSystem
                existing.packageDict = Dictionary(
                    record.map { r in
                        (r.packageID, Package(record: r, installed: compatMain { AppModel.shared.installedPackage(for: r.packageID) }, repo: existing))
                    },
                    uniquingKeysWith: { _, latest in latest })
                result.append(existing); continue
            }
            let repo = Repo(source: s, packages: record)
            cache[key] = repo; result.append(repo)
        }
        return result
    }
    func repo(with url: URL) -> Repo? { repoList.first { $0.url?.absoluteString == url.absoluteString || $0.rawURL == url.absoluteString } }
    func repo(withSourceFile sourceFile: String) -> Repo? { repoList.first { $0.rawEntry == sourceFile || $0.rawURL == sourceFile } }
    func hasRepo(with url: URL?) -> Bool { guard let url else { return false }; return repoList.contains { $0.uri?.absoluteString == url.absoluteString || $0.rawURL == url.absoluteString } }
    func hasRepo(with url: String?) -> Bool { guard let url else { return false }; return repoList.contains { $0.rawURL == url || $0.rawEntry == url || $0.rawEntry.hasPrefix(url) } }
    func cacheFile(named name: String, for repo: Repo) -> URL { AppPaths.indexCache.appendingPathComponent("\(repo.compatSourceID?.uuidString.lowercased() ?? "unknown")-\(name)") }
    func update(_ repo: Repo) { if let id = repo.compatSourceID { Task { await AppModel.shared.refreshSource(id) } } }
    func update(_ repos: [Repo]) { for repo in repos { update(repo) } }

    /// Removes a source through AppModel and only reports success after the
    /// persisted source list actually changed. The previous fire-and-forget
    /// variant let the table delete a row while the model still contained it.
    @discardableResult
    func remove(repo: Repo) async -> Bool {
        guard let id = repo.compatSourceID else { return false }
        let existed = compatMain { AppModel.shared.sources.contains { $0.id == id } }
        guard existed else {
            cache.removeValue(forKey: id.uuidString)
            return true
        }
        await AppModel.shared.removeSource(id)
        let stillThere = compatMain { AppModel.shared.sources.contains { $0.id == id } }
        if !stillThere { cache.removeValue(forKey: id.uuidString) }
        return !stillThere
    }

    /// Adds a source through AppModel and returns the persisted Repo. The old
    /// implementation returned a temporary Repo with a random source ID while
    /// AppModel.addSource ran in the background, so the new row could not
    /// appear until the next launch.
    @discardableResult
    func addRepo(url: URL) async -> Repo? {
        let before = compatMain { Set(AppModel.shared.sources.map(\.id)) }
        let ok = await AppModel.shared.addSource(url: url.absoluteString)
        guard ok else { return nil }
        guard let sourceID = compatMain({ AppModel.shared.sources.first { !before.contains($0.id) }?.id }) else {
            return nil
        }
        return repoList.first { $0.compatSourceID == sourceID }
    }
    @discardableResult
    func addRepos(with urls: [URL]) async -> [Repo] {
        var added: [Repo] = []
        for url in urls {
            if let repo = await addRepo(url: url) { added.append(repo) }
        }
        return added
    }
    func checkUpdatesInBackground() { Task { await AppModel.shared.refreshAllSources() } }
    func update(force: Bool, forceReload: Bool, isBackground: Bool, repos: [Repo] = RepoManager.shared.repoList, completion: @escaping (Bool, NSAttributedString) -> Void) {
        Task { @MainActor in
            for repo in repos { if let id = repo.compatSourceID { await AppModel.shared.refreshSource(id) } }
            completion(false, NSAttributedString(string: ""))
            NotificationCenter.default.post(name: PackageListManager.reloadNotification, object: nil)
        }
    }

    static func repositoryURLs(in text: String) -> [URL] {
        var seen = Set<String>()
        var result: [URL] = []
        for token in text.components(separatedBy: .whitespacesAndNewlines) {
            guard let range = token.range(of: "https://") ?? token.range(of: "http://") else { continue }
            let value = String(token[range.lowerBound...])
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'<>),;"))
            guard !value.isEmpty, let url = URL(string: value) else { continue }
            let key = value.lowercased()
            if seen.insert(key).inserted { result.append(url) }
        }
        return result
    }

    /// Parses a sources/.list/plain-text file and adds every URL through the
    /// same validated AppModel path as manual additions.
    @discardableResult
    func importURLs(from url: URL) async -> [Repo] {
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        var added: [Repo] = []
        for candidate in Self.repositoryURLs(in: text) {
            if hasRepo(with: candidate) { continue }
            if let repo = await addRepo(url: candidate) { added.append(repo) }
        }
        return added
    }
    func writeListToFile() {}
}

// MARK: - Settings migrations

enum SileoSettingsMigration {
    static let swipeActionsMigrationKey = "SileoLite.swipeActionsDefault.v103"

    /// Older builds could persist `SwipeActions = false` even though swipe
    /// uninstall/reinstall should be available by default. Apply the default
    /// once, then keep respecting the user's switch.
    static func migrateIfNeeded(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: swipeActionsMigrationKey) else { return }
        defaults.set(true, forKey: "SwipeActions")
        defaults.set(true, forKey: swipeActionsMigrationKey)
    }
}

// MARK: - Packages

final class PackageListManager {
    static let shared = PackageListManager()
    static let reloadNotification = Notification.Name("SileoPackageListReloadNotification")
    static let stateChange = Notification.Name("SileoPackageStateChangeNotification")
    static let prefsNotification = Notification.Name("SileoPackagePrefsNotification")
    static let installChange = Notification.Name("SileoPackageInstallChangeNotification")
    private init() {}
    var isLoaded: Bool { true }
    var localPackages: [String: Package] { installedPackages }
    var installedPackages: [String: Package] {
        compatMain {
            let repos = RepoManager.shared.repoList
            return Dictionary(uniqueKeysWithValues: AppModel.shared.installed.map { p in
                let repo = repos.first { $0.compatSourceID == p.sourceID }
                return (p.packageID, Package(installed: p, repo: repo))
            })
        }
    }
    var allPackagesArray: [Package] {
        compatMain {
            let repos = RepoManager.shared.repoList
            var ids = Set(AppModel.shared.catalog.map(\.packageID))
            var list: [Package] = []
            for id in ids {
                guard let record = AppModel.shared.bestRecord(for: id) else { continue }
                let repo = repos.first { $0.compatSourceID == record.sourceID }
                let installed = AppModel.shared.installedPackage(for: id)
                let pkg = Package(record: record, installed: installed, repo: repo)
                for version in AppModel.shared.catalog where version.packageID == id { pkg.allVersionsInternal[version.version] = Package(record: version, installed: nil, repo: repo) }
                list.append(pkg)
            }
            for p in AppModel.shared.installed where !ids.contains(p.packageID) {
                list.append(Package(installed: p, repo: nil)); ids.insert(p.packageID)
            }
            return list
        }
    }
    static func makePackage(record: PackageRecord, installed: InstalledPackage?, repo: Repo?) -> Package? { Package(record: record, installed: installed, repo: repo) }
    func initWait() {}
    func installChange() { NotificationCenter.default.post(name: PackageListManager.reloadNotification, object: nil) }
    func repoInstallChange() { NotificationCenter.default.post(name: PackageListManager.reloadNotification, object: nil) }
    func availableUpdates() -> [(Package, Package?)] {
        compatMain {
            let repos = RepoManager.shared.repoList
            return AppModel.shared.installed.compactMap { old in
                guard let new = AppModel.shared.availableUpdate(for: old), let oldPkg = installedPackages[old.packageID] else { return nil }
                let newPkg = Package(record: new, installed: old, repo: repos.first { $0.compatSourceID == new.sourceID })
                return (newPkg, oldPkg)
            }
        }
    }
    class func humanReadableCategory(_ rawCategory: String?) -> String { rawCategory ?? "Other" }
    func packageList(identifier: String = "", search: String? = nil, sortPackages sort: Bool = false, repoContext: Repo? = nil, lookupTable: [String: [Package]]? = nil, packagePrepend: [Package]? = nil) -> [Package] {
        var list = allPackagesArray
        let id = identifier.trimmingCharacters(in: .whitespaces)
        if id == "--installed" { list = Array(installedPackages.values) }
        else if id == "--contextInstalled" { list = list.filter { $0.status == .installed && (repoContext == nil || $0.recordSourceID == repoContext?.compatSourceID) } }
        else if id == "--wishlist" { list = list.filter { WishListManager.shared.isPackageInWishList($0.packageID) } }
        else if id == "--allCategories" { if repoContext == nil { list = list.filter { $0.status != .installed } } }
        else if id.hasPrefix("category:") {
            let cat = String(id.dropFirst("category:".count))
            list = list.filter { ($0.section ?? "Other") == cat && (repoContext != nil || $0.status != .installed) }
        }
        else if id.hasPrefix("idents:") { let wanted = Set(id.dropFirst("idents:".count).split(separator: " ").map(String.init)); list = list.filter { wanted.contains($0.packageID) } }
        else if id.hasPrefix("author:") { let wanted = String(id.dropFirst("author:".count)); list = list.filter { $0.author?.email == wanted } }
        if let repoContext { list = list.filter { $0.recordSourceID == repoContext.compatSourceID } }
        if let search, !search.isEmpty { list = sortPackages(packages: list, search: search) }
        if sort { list.sort { ($0.name ?? "").localizedCaseInsensitiveCompare($1.name ?? "") == .orderedAscending } }
        return list
    }
    func sortPackages(packages: [Package], search: String?) -> [Package] {
        guard let search, !search.isEmpty else { return packages }
        let terms = search.lowercased().split(separator: " ").map(String.init)
        return packages.filter { p in
            let hay = [p.name ?? "", p.packageID, p.author?.name ?? "", p.packageDescription ?? "", p.section ?? ""].joined(separator: " ").lowercased()
            return terms.allSatisfy { hay.contains($0) }
        }
    }
    func newestPackage(identifier: String, repoContext: Repo?, packages: [Package]? = nil) -> Package? {
        let list = packages ?? allPackagesArray
        let matching = list.filter { $0.packageID == identifier && (repoContext == nil || $0.recordSourceID == repoContext?.compatSourceID) }
        return matching.max { DebVersion.compare($0.version, $1.version) < 0 }
    }
    func installedPackage(identifier: String) -> Package? { installedPackages[identifier] }
    func package(url: URL) -> Package? { allPackagesArray.first { $0.packageFileURL == url } }
    func packages(identifiers: [String], sorted: Bool, repoContext: Repo? = nil, packages: [Package]? = nil) -> [Package] {
        let list = packages ?? allPackagesArray
        let result = list.filter { identifiers.contains($0.packageID) }
        return sorted ? result.sorted { ($0.name ?? "").localizedCaseInsensitiveCompare($1.name ?? "") == .orderedAscending } : result
    }
    func package(identifier: String, version: String, packages: [Package]? = nil) -> Package? {
        let list = packages ?? allPackagesArray
        return list.first { $0.packageID == identifier && $0.version == version } ?? list.first { $0.packageID == identifier }?.allVersionsInternal[version]
    }
    func upgradeAll() { upgradeAll(completion: nil) }
    func upgradeAll(completion: (() -> Void)?) {
        Task { @MainActor in
            let manager = PackageListManager.shared
            let before = Set(AppModel.shared.queue.map(\.id))
            for new in manager.availableUpdates().map({ $0.0 }) {
                if let record = AppModel.shared.bestRecord(for: new.packageID) { try? AppModel.shared.enqueue(kind: .update, package: record) }
            }
            let added = AppModel.shared.queue.filter { !before.contains($0.id) }
            let queueMode = AppModel.shared.preferences.settings.effectiveTweakActivationPolicy == .queue
            let autoComplete = UserDefaults.standard.bool(forKey: "AutoComplete")
            if DownloadManager.shouldAutoApply(queueMode: queueMode,
                                               autoComplete: autoComplete,
                                               hasKinds: true,
                                               newActionCount: added.count) {
                if queueMode {
                    _ = await AppModel.shared.applyQueue()
                } else {
                    _ = await AppModel.shared.applyBuiltInQueueActions(kinds: [.update])
                }
                DownloadManager.shared.reloadData(recheckPackages: false)
                TabBarController.singleton?.updatePopup()
                completion?()
                return
            }
            if queueMode {
                DownloadManager.shared.reloadData()
                if DownloadManager.shared.operationCount() > 0 {
                    TabBarController.singleton?.presentPopup()
                }
                completion?()
                return
            }
            _ = await AppModel.shared.applyBuiltInQueueActions(kinds: [.update])
            completion?()
        }
    }
}

// MARK: - Downloads / install queue bridge

final class DownloadManager {
    static let shared = DownloadManager()
    static let lockStateChangeNotification = Notification.Name("SileoDownloadManagerLockStateChanged")
    static let aptQueue = DispatchQueue(label: "Sileo.AptQueue", qos: .userInitiated)
    static let queueKey = DispatchSpecificKey<Int>()
    static let queueContext = 50
    public var lockedForInstallation = false { didSet { NotificationCenter.default.post(name: DownloadManager.lockStateChangeNotification, object: nil) } }
    var totalProgress: CGFloat = 0
    var upgrades = SafeSet<DownloadPackage>()
    var installations = SafeSet<DownloadPackage>()
    var uninstallations = SafeSet<DownloadPackage>()
    var installdeps = SafeSet<DownloadPackage>()
    var uninstalldeps = SafeSet<DownloadPackage>()
    var errors = SafeSet<APTBrokenPackage>()
    var currentDownloads = 0
    public var queueStarted = false {
        didSet {
            // The stock download manager drove this transition via download
            // completion callbacks. Sileo-lite has no separate download phase:
            // queued AppModel actions are ready immediately, so reload the queue
            // screen as soon as the user confirms. Without this, Confirm only
            // set the flag and nothing entered the install phase.
            guard queueStarted else { return }
            AppLog.shared.log(.debug, .package, "Queue started; entering Sileo-lite install phase")
            DispatchQueue.main.async { [weak self] in
                self?.viewController.reloadData()
            }
        }
    }
    var downloads: [String: Download] = [:]
    var cachedFiles: [URL] = []
    lazy var viewController: DownloadsTableViewController = DownloadsTableViewController(nibName: "DownloadsTableViewController", bundle: nil)
    func installingPackages() -> Int { upgrades.count + installations.count + installdeps.count }
    func uninstallingPackages() -> Int { uninstallations.count + uninstalldeps.count }
    func operationCount() -> Int { installingPackages() + uninstallingPackages() }
    func downloadingPackages() -> Int { downloads.values.filter { !$0.completed }.count }
    func readyPackages() -> Int { downloads.values.filter { $0.progress >= 1 && $0.success }.count }
    func verifyComplete() -> Bool { true }
    func find(package: Package) -> DownloadManagerQueue {
        if upgrades.raw.contains(where: { $0.package.packageID == package.packageID }) { return .upgrades }
        if installations.raw.contains(where: { $0.package.packageID == package.packageID }) { return .installations }
        if uninstallations.raw.contains(where: { $0.package.packageID == package.packageID }) { return .uninstallations }
        if installdeps.raw.contains(where: { $0.package.packageID == package.packageID }) { return .installdeps }
        if uninstalldeps.raw.contains(where: { $0.package.packageID == package.packageID }) { return .uninstalldeps }
        return .none
    }
    func find(package: String) -> DownloadManagerQueue { .none }
    func add(package: Package, queue: DownloadManagerQueue, approved: Bool = false) {
        let autoKinds: Set<PackageActionKind>
        switch queue {
        case .upgrades: autoKinds = [.update]
        case .installations: autoKinds = [.install, .reinstall]
        case .uninstallations: autoKinds = [.remove]
        default: autoKinds = []
        }
        var newActions: [PackageAction] = []
        compatMain {
            let model = AppModel.shared
            let existing = model.installedPackage(for: package.packageID)
            let record: PackageRecord
            if let found = model.bestRecord(for: package.packageID) ?? model.catalog.first(where: { $0.packageID == package.packageID }) { record = found }
            else if let installed = existing, queue == .uninstallations || queue == .uninstalldeps { record = compatPackageRecord(installed) }
            else { return }
            let kind: PackageActionKind
            switch queue {
            case .uninstallations: kind = .remove
            case .upgrades: kind = .update
            case .installations: kind = existing == nil ? .install : .reinstall
            case .installdeps: kind = .install
            case .uninstalldeps: kind = .remove
            case .none: return
            }
            let before = Set(model.queue.map(\.id))
            try? model.enqueue(kind: kind, package: record)
            // Capture every action added by this request, including
            // automatically resolved dependencies, so auto-completion never
            // leaves half a transaction sitting in the queue.
            newActions = model.queue.filter { !before.contains($0.id) }
        }
        reloadData(recheckPackages: false)
        let originalQueueMode = compatMain {
            AppModel.shared.preferences.settings.effectiveTweakActivationPolicy == .queue
        }
        let autoComplete = UserDefaults.standard.bool(forKey: "AutoComplete")
        if Self.shouldAutoApply(queueMode: originalQueueMode,
                                autoComplete: autoComplete,
                                hasKinds: !autoKinds.isEmpty,
                                newActionCount: newActions.count) {
            // Sileo-lite has no separate download phase. In switch-control
            // mode, or when the user explicitly enabled "Auto Complete
            // Queue", apply the new actions immediately instead of showing a
            // queue popup that needs manual confirmation.
            let kinds = Set(newActions.map(\.kind))
            let packageIDs = Set(newActions.map(\.package.packageID))
            AppLog.shared.log(.info, .package, "Queue auto-complete",
                              detail: "mode=\(originalQueueMode ? "queue" : "direct") autoComplete=\(autoComplete) actions=\(newActions.count)")
            Task { @MainActor in
                if originalQueueMode {
                    // "Auto Complete Queue": the confirmation popup is
                    // skipped, so complete the whole pending queue.
                    _ = await AppModel.shared.applyQueue()
                } else {
                    _ = await AppModel.shared.applyBuiltInQueueActions(kinds: kinds, packageIDs: packageIDs)
                }
                DownloadManager.shared.reloadData(recheckPackages: false)
                TabBarController.singleton?.updatePopup()
            }
            return
        }
        DispatchQueue.main.async { TabBarController.singleton?.updatePopup() }
    }
    /// Pure policy helper for the "Auto Complete Queue" switch: built-in
    /// actions apply immediately in switch-control mode, and in queue mode
    /// only when the user enabled auto-completion.
    static func shouldAutoApply(queueMode: Bool, autoComplete: Bool, hasKinds: Bool, newActionCount: Int) -> Bool {
        newActionCount > 0 && hasKinds && (!queueMode || autoComplete)
    }

    func remove(package: String) {
        compatMain {
            let model = AppModel.shared
            if let item = model.queue.first(where: { $0.package.packageID == package }) { model.removeQueueItem(item.id) }
        }
        reloadData(recheckPackages: false)
        DispatchQueue.main.async { TabBarController.singleton?.updatePopup() }
    }
    func remove(package: Package, queue: DownloadManagerQueue) { remove(package: package.packageID) }
    func remove(downloadPackage: DownloadPackage, queue: DownloadManagerQueue) { remove(package: downloadPackage.package.packageID) }
    func upgradeAll(packages: Set<Package>, _ completion: @escaping () -> ()) { PackageListManager.shared.upgradeAll(completion: completion) }
    func reloadData() { reloadData(recheckPackages: false, completion: nil) }
    func reloadData(recheckPackages: Bool) { reloadData(recheckPackages: recheckPackages, completion: nil) }
    func reloadData(recheckPackages: Bool, completion: (() -> Void)?) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.reloadData(recheckPackages: recheckPackages, completion: completion)
            }
            return
        }
        let actions = compatMain { AppModel.shared.queue }
        upgrades = SafeSet(); installations = SafeSet(); uninstallations = SafeSet(); installdeps = SafeSet(); uninstalldeps = SafeSet()
        for action in actions {
            let repo = RepoManager.shared.repoList.first { $0.compatSourceID == action.package.sourceID }
            let installed = compatMain { AppModel.shared.installedPackage(for: action.package.packageID) }
            let pkg = Package(record: action.package, installed: installed, repo: repo)
            let dp = DownloadPackage(package: pkg)
            switch action.kind {
            case .update: upgrades.insert(dp)
            case .remove: uninstallations.insert(dp)
            case .install, .reinstall: if action.automaticDependency { installdeps.insert(dp) } else { installations.insert(dp) }
            }
        }
        NotificationCenter.default.post(name: PackageListManager.stateChange, object: nil)
        viewController.reloadData()
        completion?()
    }
    func removeAllItems() {
        guard Thread.isMainThread else {
            DispatchQueue.main.sync { [weak self] in
                self?.removeAllItems()
            }
            return
        }
        upgrades = SafeSet(); installations = SafeSet(); uninstallations = SafeSet(); installdeps = SafeSet(); uninstalldeps = SafeSet(); errors = SafeSet()
        compatMain { AppModel.shared.clearQueue() }
    }
    func cancelDownloads() { removeAllItems() }
    func startMoreDownloads() {}
    func download(package: String) -> Download? { downloads[package] }
    func isEssential(_ package: Package) -> Bool { false }
    func register(downloadOverrideProvider: AnyObject, repo: Repo) {}
    func deregister(downloadOverrideProvider: AnyObject, repo: Repo) {}
    func deregister(downloadOverrideProvider: AnyObject) {}
}

enum DownloadManagerQueue: Int { case upgrades, installations, uninstallations, installdeps, uninstalldeps, none }

// MARK: - Wishlist

final class WishListManager {
    static let shared = WishListManager()
    static let changeNotification = Notification.Name("SileoWishlistChangeNotification")
    private let key = "SileoLite.compat.wishlist"
    private var ids: Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    func isPackageInWishList(_ package: String) -> Bool { ids.contains(package) }
    @discardableResult func addPackageToWishList(_ package: String) -> Bool { var s = ids; s.insert(package); UserDefaults.standard.set(Array(s), forKey: key); NotificationCenter.default.post(name: Self.changeNotification, object: nil); return true }
    func removePackageFromWishList(_ package: String) { var s = ids; s.remove(package); UserDefaults.standard.set(Array(s), forKey: key); NotificationCenter.default.post(name: Self.changeNotification, object: nil) }
}

// MARK: - Payment (no providers in Sileo-lite, so paid packages fail closed)

enum PaymentStatus: Int { case immediateSuccess = 0, actionRequred = 1, failed = -1, cancel = -2 }
class PaymentError: CustomStringConvertible {
    var message: String
    var recoveryURL: URL?
    var shouldInvalidate: Bool
    init(message: String?, recoveryURL: URL? = nil, shouldInvalidate: Bool = false) { self.message = message ?? "Payment unavailable"; self.recoveryURL = recoveryURL; self.shouldInvalidate = shouldInvalidate }
    var description: String { message }
    static let invalidResponse = PaymentError(message: "Invalid payment provider response")
    static let noPaymentProvider = PaymentError(message: "No payment provider configured")
    convenience init(error: Error?) { self.init(message: error?.localizedDescription) }
    func alert(title: String) -> UIAlertController { let a = UIAlertController(title: title, message: message, preferredStyle: .alert); a.addAction(UIAlertAction(title: "OK", style: .cancel)); return a }
    static func alert(for error: PaymentError?, title: String) -> UIAlertController { (error ?? PaymentError(message: "Payment unavailable")).alert(title: title) }
}
class PaymentPackageInfo {
    var price: String; var purchased: Bool; var available: Bool
    init(price: String, purchased: Bool, available: Bool) { self.price = price; self.purchased = purchased; self.available = available }
}
class PaymentProvider: Hashable {
    let baseURL: URL; let repoURL: String
    var info: [String: AnyObject]?
    var storedUserInfo: [String: AnyObject]?
    var isInfoFresh = false; var isUserInfoFresh = false
    var isAuthenticated = false
    var authenticationToken: String? { nil }
    var authenticationURL: URL { baseURL }
    init(baseURL: URL, repoURL: String) { self.baseURL = baseURL; self.repoURL = repoURL }
    static func == (lhs: PaymentProvider, rhs: PaymentProvider) -> Bool { lhs.baseURL == rhs.baseURL && lhs.repoURL == rhs.repoURL }
    func hash(into hasher: inout Hasher) { hasher.combine(baseURL); hasher.combine(repoURL) }
    func fetchInfo(fromCache: Bool, completion: ((PaymentError?, [String: AnyObject]?) -> Void)?) { completion?(.noPaymentProvider, nil) }
    func fetchUserInfo(fromCache: Bool, completion: ((PaymentError?, [String: AnyObject]?) -> Void)?) { completion?(.noPaymentProvider, nil) }
    func getPackageInfo(forIdentifier id: String, completion: @escaping (PaymentError?, PaymentPackageInfo?) -> Void) { completion(.noPaymentProvider, nil) }
    func initiatePurchase(forPackageIdentifier id: String, completion: @escaping (PaymentError?, PaymentStatus, URL?) -> Void) { completion(.noPaymentProvider, .failed, nil) }
    func authenticate(withToken token: String, paymentSecret: String) {}
    func signOut(completion: @escaping () -> Void) { completion() }
    func invalidateSavedToken() {}
    static let listUpdateNotificationName = "SileoPaymentProviderListUpdate"
}
final class PaymentManager {
    static let shared = PaymentManager()
    var paymentProvidersForURL: [String: PaymentProvider] = [:]
    private init() {}
    func getAllPaymentProviders(completion: @escaping (Set<PaymentProvider>) -> Void) { completion([]) }
    func getPaymentProvider(for repo: Repo, completion: @escaping (PaymentError?, PaymentProvider?) -> Void) { completion(.noPaymentProvider, nil) }
    func getPaymentProvider(for endpoint: String) -> PaymentProvider? { nil }
}
final class PaymentAuthenticator {
    static let shared = PaymentAuthenticator()
    private init() {}
    func authenticate(provider: PaymentProvider, window: UIWindow?, completion: ((PaymentError?, Bool) -> Void)?) { completion?(.noPaymentProvider, false) }
    func handlePayment(actionURL: URL, provider: PaymentProvider, window: UIWindow?, completion: ((PaymentError?, Bool) -> Void)?) { completion?(.noPaymentProvider, false) }
}

// MARK: - Dpkg compatibility facade (never runs dpkg)
final class DpkgWrapper {
    static var architecture = DPKGArchitecture()
    static func isVersion(_ lhs: String, greaterThan rhs: String) -> Bool { DebVersion.compare(lhs, rhs) > 0 }
    static func ignoreUpdates(_ ignore: Bool, package: String) {}
    static func dpkgInterrupted() -> Bool { false }
}

// MARK: - Small compatibility utilities

enum CommandPath {
    static let prefix = ""
    static let RepoIcon = "RepoIcon"
    static let uicache = "/usr/bin/uicache"
    static let whoami = "/usr/bin/whoami"
    static let dpkg = "/usr/bin/dpkg"
    static let dpkgDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("SileoLite-compat-dpkg")
    static let cp = "/bin/cp"
}
func spawn(command: String, args: [String], root: Bool = false) -> (Int, String, String) { (1, "", "") }
func spawnAsRoot(args: [String], platformatise: Bool = false, outputCallback: ((String?) -> Void)? = nil) -> (Int, String, String) { (1, "", "") }

enum APTWrapper {
    enum FINISH: Int { case back = 0, uicache, reopen, restart, reload, reboot, usreboot }
    static let debugFD: Int32 = -1
    static func installProgress(aptStatus: String) -> (Bool, Bool, String, String) { (false, false, aptStatus, "") }
    static func performOperations(installs: [DownloadPackage], removals: [DownloadPackage], installDeps: [DownloadPackage], progressCallback: @escaping (Double, Bool, String, String) -> Void, outputCallback: @escaping (String, Int32) -> Void, completionCallback: @escaping (Bool, FINISH, Bool) -> Void) {
        Task { @MainActor in
            progressCallback(0, true, "Verifying and staging packages...", "")
            let ok = await AppModel.shared.applyQueue()
            // Finish the original queue UI's install phase explicitly. With
            // the stock download manager this happened through download
            // completion callbacks; here the transaction is already complete.
            DownloadManager.shared.lockedForInstallation = false
            DownloadManager.shared.queueStarted = false
            DownloadManager.shared.reloadData(recheckPackages: false)
            let message = ok ? "Transaction committed." : (AppModel.shared.errorMessage ?? "Transaction failed")
            outputCallback(message + "\n", ok ? STDOUT_FILENO : STDERR_FILENO)
            progressCallback(1, ok, ok ? "Done" : "Failed", "")
            DispatchQueue.main.async { completionCallback(ok, .back, true) }
        }
    }
}

final class DownloadOverrideProviding: NSObject {}

enum URLManager {
    static func urlRequest(_ url: URL?) -> URLRequest { URLRequest(url: url ?? URL(string: "about:blank")!) }
    static func url(package: String) -> String { "https://sileo.app/package/\(package)" }
    static func viewController(url: URL?, isExternalOpen: Bool = true, presentModally: inout Bool) -> UIViewController? {
        guard let url else { return nil }
        if isExternalOpen { UIApplication.shared.open(url); return nil }
        let vc = UIViewController(); vc.view.backgroundColor = .systemBackground; return vc
    }
}

struct ControlFileParser {
    static func authorName(string: String) -> String { Maintainer(string: string).name ?? string }
    static func authorEmail(string: String) -> String? { Maintainer(string: string).email }
    static func dictionary(controlFile: String, isReleaseFile: Bool = false) -> (([String: String]?) , Error?) { return (DebArchive.parseControl(controlFile), nil) }
}
final class PackageStub {
    var repoURL: String = ""
    var package: String = ""
    var firstSeen: Int64?
    var userReadDate: Int = 0
    static func timestamps() -> [Int] { [] }
}

final class CanisterResolver {
    static let shared = CanisterResolver()
    static let refreshList = Notification.Name("SileoCanisterRefresh")
    static let nistercanQueue = DispatchQueue(label: "SileoLiteCanister")
    var packages: [ProvisionalPackage] = []
    private var provisionals: [String: ProvisionalPackage] = [:]
    func package(for package: String) -> Package? { nil }
    func queuePackage(_ package: Package) {}
    func fetch(_ text: String, completion: @escaping (Bool) -> Void) { completion(false) }
    func batchFetch(_ ids: [String], completion: @escaping (Bool) -> Void) { completion(false) }
    func ingest(packages: [Package]) {}
    static func package(_ p: ProvisionalPackage) -> Package? { nil }
    static func piracy(_ urls: [URL], completion: @escaping ([URL], [URL]) -> Void) { completion(urls, []) }
    static func piracy(_ urls: [String], completion: @escaping ([String], [String]) -> Void) { completion(urls, []) }
}

final class DatabaseManager { static let shared = DatabaseManager(); private init() {}; func markAsSeen(_ package: Package) {}; func stubsAtTimestamp(_ timestamp: Int) -> [PackageStub] { [] } }

extension UIDevice {
    @objc public var platform: String { DeviceSnapshot.current().modelIdentifier }
    @objc public var uniqueIdentifier: String { identifierForVendor?.uuidString ?? "" }
    public var kernOSType: String { "Darwin" }
    public var kernOSRelease: String { ProcessInfo.processInfo.operatingSystemVersionString }
}

extension URL {
    var isSecure: Bool { isSecure(prefix: "") }
    func isSecure(prefix: String) -> Bool { let s = scheme?.lowercased() ?? ""; return prefix.isEmpty ? s == "https" : s == prefix.lowercased() + "-https" }
    var aptPath: String { path }
    var aptUrl: URL { self }
}

extension UIPasteboard {
    func sources() -> [URL] {
        guard let string = string else { return [] }
        return string.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.compactMap(URL.init(string:))
    }
    func newSources() -> [URL] { sources().filter { (($0.scheme ?? "").lowercased() == "https" || ($0.scheme ?? "").lowercased() == "http") && !RepoManager.shared.hasRepo(with: $0) } }
}

extension Date {
    var logTimestamp: String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm:ss.SSS"; return f.string(from: self) }
    var shortDateTime: String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MMM d, HH:mm"; return f.string(from: self) }
}

func compatPackageRecord(_ installed: InstalledPackage) -> PackageRecord {
    PackageRecord(sourceID: installed.sourceID, sourceName: installed.sourceName, sourceURL: installed.sourceURL,
                  packageID: installed.packageID, name: installed.name, version: installed.version,
                  architecture: "all", author: installed.manifest.author, maintainer: installed.manifest.author,
                  summary: installed.manifest.summary, details: installed.manifest.summary, section: "Other",
                  iconURL: nil, depictionURL: nil, homepage: nil, screenshots: [], changelog: "",
                  downloadURL: "", size: installed.archiveSize, installedSize: installed.archiveSize,
                  sha256: installed.archiveSHA256, dependencies: installed.dependencies, conflicts: installed.conflicts,
                  provides: installed.provides, replaces: [], tags: [], minIOS: installed.manifest.minIOS, maxIOS: nil,
                  runtimeHint: installed.manifest.runtime.rawValue, permissionHints: [], signatureHint: nil,
                  publishedAt: nil, popularity: nil, indexedAt: installed.updatedAt)
}
