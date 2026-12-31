import Foundation
import Combine

enum AppModelError: LocalizedError {
    case alreadyInstalled(String)
    case notInstalled(String)
    case alreadyUpToDate(String)
    case alreadyQueued(String)
    case noUpdate(String)
    case invalidSource(String)

    var errorDescription: String? {
        switch self {
        case .alreadyInstalled(let name): return "\(name) is already installed"
        case .notInstalled(let name): return "\(name) is not installed"
        case .alreadyUpToDate(let name): return "\(name) is already up to date"
        case .alreadyQueued(let name): return "\(name) is already in the queue"
        case .noUpdate(let name): return "No update is available for \(name)"
        case .invalidSource(let reason): return reason
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    let repositoryManager = RepositoryManager()
    let packageManager = PackageManager()
    let kernel = KernelRWBridge.shared
    let remote = RemoteCallBridge.shared
    let runtime = TweakRuntimeManager.shared
    let respring = RespringManager.shared
    let diagnostics = DiagnosticsCenter.shared
    let preferences = SettingsStore.shared

    @Published var sources: [RepositorySource] = []
    @Published var catalog: [PackageRecord] = []
    @Published var installed: [InstalledPackage] = []
    @Published var queue: [PackageAction] = []
    @Published var history: [OperationHistoryRecord] = []
    @Published private(set) var bootstrapped = false
    @Published private(set) var isRefreshingSources = false
    @Published private(set) var refreshingSourceIDs: Set<UUID> = []
    @Published private(set) var isApplying = false
    @Published var busyMessage: String?
    @Published var errorMessage: String?
    @Published private(set) var inspections: [String: PackageInspection] = [:]

    private var acceptingQueue = true

    private init() {
        AppPaths.ensureDirectoriesIfNeeded()
        loadSources()
        ensureBuiltInRepository()
        loadQueue()
    }

    // MARK: - Bootstrap

    func bootstrap() async {
        guard !bootstrapped else { return }
        bootstrapped = true
        installed = await packageManager.installedSnapshot()
        history = await packageManager.historySnapshot()
        var cached: [PackageRecord] = []
        for source in sources {
            cached.append(contentsOf: await repositoryManager.loadCached(sourceID: source.id))
        }
        catalog = CatalogSanitizer.unique(cached)
        pruneQueueForCurrentCatalog()
        await cleanupRetiredBuiltInPackages()
        await cleanupStandaloneJavaScriptPackages()
        runtime.applyInstalledState(installed)
        AppLog.shared.log(.info, .app, "Sileo-lite started",
                          detail: "\(sources.count) source(s), \(installed.count) installed package(s), \(cached.count) catalog record(s)")
        await kernel.prepareProfile()
        await refreshDiagnostics(verifyRemote: false)
        if preferences.settings.refreshSourcesOnLaunch, !sources.isEmpty {
            Task { @MainActor [weak self] in
                await self?.refreshAllSources()
                await self?.refreshDiagnostics(verifyRemote: false)
            }
        }
        if preferences.settings.effectiveAutoStartRemoteCall {
            Task { @MainActor [weak self] in
                guard let self, self.preferences.settings.effectiveAutoStartRemoteCall else { return }
                AppLog.shared.log(.info, .runtime, "Auto-starting Runtime on launch")
                _ = await self.ensureRuntimeReady()
            }
        }
    }

    // MARK: - Sources

    private func loadSources() {
        guard let data = try? Data(contentsOf: AppPaths.sourcesFile),
              let decoded = try? JSONDecoder().decode([RepositorySource].self, from: data) else { return }
        sources = decoded
    }

    /// The GitHub Pages library is a first-class source, available immediately
    /// after installation. It is re-created/renamed/re-enabled on startup so a
    /// stale source list or accidental deletion cannot remove the library.
    private func ensureBuiltInRepository() {
        let url = SileoLiteLibrary.repositoryURLString
        let matchingIndices = sources.indices.filter { index in
            sources[index].normalizedURL.caseInsensitiveCompare(url) == .orderedSame
                || sources[index].id == SileoLiteLibrary.builtInRepositoryID
        }
        if let index = matchingIndices.first {
            var changed = matchingIndices.count > 1
            for duplicate in matchingIndices.dropFirst().reversed() {
                sources.remove(at: duplicate)
            }
            if sources[index].url != url { sources[index].url = url; changed = true }
            if sources[index].name != SileoLiteLibrary.builtInRepositoryName {
                sources[index].name = SileoLiteLibrary.builtInRepositoryName; changed = true
            }
            if !sources[index].enabled { sources[index].enabled = true; changed = true }
            if !sources[index].isSystem { sources[index].isSystem = true; changed = true }
            if sources[index].indexKind != .debianFlat { sources[index].indexKind = .debianFlat; changed = true }
            if changed { saveSources() }
        } else {
            let source = RepositorySource(id: SileoLiteLibrary.builtInRepositoryID,
                                          url: url,
                                          name: SileoLiteLibrary.builtInRepositoryName,
                                          indexKind: .debianFlat,
                                          enabled: true, isSystem: true)
            sources.insert(source, at: 0)
            saveSources()
            AppLog.shared.log(.info, .repository, "Embedded Sileo-lite Library source installed")
        }
    }

    private func loadQueue() {
        guard let data = try? Data(contentsOf: AppPaths.queueFile),
              let decoded = try? JSONDecoder().decode([PackageAction].self, from: data) else { return }
        queue = decoded
    }

    private func saveSources() {
        if let data = try? JSONEncoder().encode(sources) { try? AppPaths.writeProtected(data, to: AppPaths.sourcesFile) }
    }

    private func saveQueue() {
        if let data = try? JSONEncoder().encode(queue) { try? AppPaths.writeProtected(data, to: AppPaths.queueFile) }
    }

    @discardableResult
    func addSource(url: String, publicKey: String = "") async -> Bool {
        do {
            let validated = try RepositoryManager.validate(urlString: url, publicKey: publicKey.nonEmpty)
            guard !sources.contains(where: { $0.normalizedURL.caseInsensitiveCompare(validated.url) == .orderedSame }) else {
                throw AppModelError.invalidSource("This repository is already configured")
            }
            let host = URL(string: validated.url)?.host ?? validated.url
            let isJSON = URL(string: validated.url)?.pathExtension.lowercased() == "json"
            let source = RepositorySource(url: validated.url,
                                          name: host.replacingOccurrences(of: "www.", with: ""),
                                          indexKind: isJSON ? .sileoLiteJSON : .debianFlat,
                                          publicKeyBase64: validated.key)
            sources.append(source)
            saveSources()
            AppLog.shared.log(.info, .repository, "Repository added: \(source.normalizedURL)")
            await refreshSource(source.id)
            return true
        } catch {
            errorMessage = error.localizedDescription
            AppLog.shared.log(.error, .repository, "Could not add repository", detail: error.localizedDescription)
            return false
        }
    }

    func removeSource(_ id: UUID) async {
        guard let source = sources.first(where: { $0.id == id }) else { return }
        guard !source.isSystem else {
            errorMessage = "The built-in Sileo-lite Library source cannot be removed."
            AppLog.shared.log(.warning, .repository, "Refused to remove built-in source", detail: source.displayName)
            return
        }
        sources.removeAll { $0.id == id }
        catalog.removeAll { $0.sourceID == id }
        pruneQueueForCurrentCatalog()
        saveSources()
        await repositoryManager.removeCache(sourceID: id)
        AppLog.shared.log(.info, .repository, "Repository removed: \(source.displayName)")
        await refreshDiagnostics(verifyRemote: false)
    }

    func refreshSource(_ id: UUID) async {
        guard let source = sources.first(where: { $0.id == id }), !refreshingSourceIDs.contains(id) else { return }
        refreshingSourceIDs.insert(id)
        defer { refreshingSourceIDs.remove(id) }
        do {
            let result = try await repositoryManager.refresh(source)
            applyRefreshResults([result], failures: [:])
        } catch {
            markSourceError(id, error)
        }
        await refreshDiagnostics(verifyRemote: false)
    }

    func refreshAllSources() async {
        guard !isRefreshingSources else { return }
        isRefreshingSources = true
        defer { isRefreshingSources = false }
        let enabled = sources.filter(\.enabled)
        guard !enabled.isEmpty else {
            AppLog.shared.log(.info, .repository, "No enabled repositories to refresh")
            return
        }
        refreshingSourceIDs = Set(enabled.map(\.id))
        let (results, failures) = await repositoryManager.refreshAll(enabled)
        refreshingSourceIDs.removeAll()
        applyRefreshResults(results, failures: failures)
        await refreshDiagnostics(verifyRemote: false)
    }

    private func applyRefreshResults(_ results: [RepositoryFetchResult], failures: [UUID: String]) {
        for result in results {
            if let index = sources.firstIndex(where: { $0.id == result.source.id }) {
                sources[index] = result.source
            }
            catalog.removeAll { $0.sourceID == result.source.id }
            catalog.append(contentsOf: CatalogSanitizer.unique(result.packages))
        }
        for (id, message) in failures { markSourceError(id, message: message) }
        saveSources()
        if settingsAllowCatalogRefresh { catalog.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } }
        pruneQueueForCurrentCatalog()
    }

    /// A repository may drop or rename packages between releases. Never leave
    /// an action queued for a package that can no longer be resolved: such a
    /// queue would fail at transaction time and block later installs. This
    /// only removes actions whose target is genuinely unavailable (or whose
    /// installed source package was removed), never a valid pending action.
    private func pruneQueueForCurrentCatalog() {
        guard !queue.isEmpty else { return }
        let installedIDs = Set(installed.map(\.packageID))
        let catalogIDs = Set(catalog.map(\.packageID))
        let stale = queue.filter { action in
            let id = action.package.packageID
            switch action.kind {
            case .install: return !catalogIDs.contains(id)
            case .update, .reinstall: return !installedIDs.contains(id) || !catalogIDs.contains(id)
            case .remove: return !installedIDs.contains(id)
            }
        }
        guard !stale.isEmpty else { return }
        let staleIDs = Set(stale.map(\.id))
        queue.removeAll { staleIDs.contains($0.id) }
        saveQueue()
        AppLog.shared.log(.warning, .package, "Removed stale queued actions",
                          detail: stale.map { "\($0.kind.rawValue) \($0.package.packageID) \($0.package.version)" }.joined(separator: ", "))
    }

    /// The app no longer bundles or publishes the one-shot Open Settings /
    /// Open Safari demos, the two local configuration fixtures, or the retired
    /// Icon Bounce / Cylinder visuals. Remove those retired packages once so an
    /// upgrade does not leave hidden or stale experimental tweaks behind.
    private static let retiredBuiltInPackageIDs: Set<String> = [
        "com.hayaralv.demo.openapp",
        "com.hayaralv.demo.opensafari",
        "com.sileolite.fixtures.aurora",
        "com.sileolite.fixtures.library",
        "com.hayaralv.demo.iconbounce",
        "com.hayaralv.demo.cylinder"
    ]

    private func cleanupRetiredBuiltInPackages() async {
        let retired = installed.filter { Self.retiredBuiltInPackageIDs.contains($0.packageID) }
        guard !retired.isEmpty else { return }
        let actions = retired.map {
            PackageAction(kind: .remove, package: compatPackageRecord($0), fromVersion: $0.version)
        }
        AppLog.shared.log(.info, .package, "Removing retired built-in test packages",
                          detail: retired.map { "\($0.packageID) \($0.version)" }.joined(separator: ", "))
        // Removal-only transactions never download or inspect new artifacts.
        let removed = await apply(actions: actions, localArtifacts: [:], confirmedLocalImport: false,
                                  allowLocalSuspiciousOverride: false, allowUnknownOverride: false,
                                  allowSuspiciousOverride: false, clearsQueue: false)
        if !removed {
            AppLog.shared.log(.warning, .package, "Retired built-in package cleanup failed",
                              detail: errorMessage ?? "unknown error")
        }
    }

    /// Sileo-lite installs only real .deb packages. Older builds could
    /// install direct .js files (local or Cyanide JSON feeds). Remove only
    /// those synthesized packages; legacy JavaScript inside a real .deb stays
    /// supported until the native port is complete.
    private func cleanupStandaloneJavaScriptPackages() async {
        let standalone = installed.filter { package in
            guard package.manifest.runtime == .javascript else { return false }
            return package.verification.checks.contains {
                $0.id == "structure" && $0.status == .skipped && $0.detail.hasPrefix("No .deb container")
            }
        }
        guard !standalone.isEmpty else { return }
        let actions = standalone.map {
            PackageAction(kind: .remove, package: compatPackageRecord($0), fromVersion: $0.version)
        }
        AppLog.shared.log(.info, .package, "Removing standalone JavaScript packages",
                          detail: standalone.map { "\($0.packageID) \($0.version)" }.joined(separator: ", "))
        let removed = await apply(actions: actions, localArtifacts: [:], confirmedLocalImport: false,
                                  allowLocalSuspiciousOverride: false, allowUnknownOverride: false,
                                  allowSuspiciousOverride: false, clearsQueue: false)
        if !removed {
            AppLog.shared.log(.warning, .package, "Standalone JavaScript cleanup deferred",
                              detail: errorMessage ?? "Package transaction rejected")
        }
    }

    private var settingsAllowCatalogRefresh: Bool { true }

    private func markSourceError(_ id: UUID, _ error: Error) {
        markSourceError(id, message: error.localizedDescription)
    }

    private func markSourceError(_ id: UUID, message: String) {
        guard let index = sources.firstIndex(where: { $0.id == id }) else { return }
        sources[index].lastError = message
        saveSources()
        AppLog.shared.log(.error, .repository, "Index sync failed: \(sources[index].displayName)", detail: message)
    }

    // MARK: - Catalog helpers

    func bestRecord(for packageID: String) -> PackageRecord? {
        catalog.filter { $0.packageID == packageID }.max { lhs, rhs in
            DebVersion.compare(lhs.version, rhs.version) < 0
        }
    }

    func record(for installed: InstalledPackage) -> InstalledPackage? {
        self.installed.first { $0.packageID == installed.packageID }
    }

    func availableUpdate(for package: InstalledPackage) -> PackageRecord? {
        guard let candidate = bestRecord(for: package.packageID) else { return nil }
        return DebVersion.compare(candidate.version, package.version) > 0 ? candidate : nil
    }

    var updateCount: Int { installed.filter { availableUpdate(for: $0) != nil }.count }

    func categories() -> [String] {
        Array(Set(catalog.map { $0.section.isEmpty ? "Other" : $0.section })).sorted()
    }

    func package(for id: String) -> PackageRecord? {
        catalog.first { $0.id == id }
    }

    func installedPackage(for packageID: String) -> InstalledPackage? {
        installed.first { $0.packageID == packageID }
    }

    // MARK: - Inspection

    @discardableResult
    func inspect(_ package: PackageRecord) async -> Result<PackageInspection, Error> {
        do {
            let map = Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0) })
            let result = try await packageManager.inspect(package, sources: map, snapshot: DeviceSnapshot.current(), policy: preferences.installPolicy)
            inspections[package.id] = result
            return .success(result)
        } catch {
            AppLog.shared.log(.error, .verification, "Inspection failed for \(package.name)", detail: error.localizedDescription)
            return .failure(error)
        }
    }

    /// Inspects a user-selected `.js` file entirely from local bytes using the
    /// direct-JavaScript verification, static analysis and mocked sandbox
    /// pipeline. The local source remains Unknown, so installation always
    /// requires explicit confirmation.
    @discardableResult
    func inspectLocalJS(_ data: Data, filename: String) async -> Result<PackageInspection, Error> {
        do {
            let result = try await packageManager.inspectLocalJS(
                data: data, filename: filename, snapshot: DeviceSnapshot.current(),
                policy: preferences.installPolicy
            )
            inspections[result.package.id] = result
            AppLog.shared.log(.info, .verification,
                              "Inspected local .js: \(result.package.name) \(result.package.version)",
                              detail: "trust \(result.trust.title); SHA-256 \(result.package.sha256.prefix(16))…")
            return .success(result)
        } catch {
            AppLog.shared.log(.error, .verification, "Local .js inspection failed", detail: error.localizedDescription)
            return .failure(error)
        }
    }

    /// Inspects a user-selected `.deb` entirely from local bytes. The package
    /// remains Unknown by design, so installation always needs a confirmation.
    @discardableResult
    func inspectLocalDeb(_ data: Data) async -> Result<PackageInspection, Error> {
        do {
            let result = try await packageManager.inspectLocalDeb(
                data: data, snapshot: DeviceSnapshot.current(), policy: preferences.installPolicy
            )
            inspections[result.package.id] = result
            AppLog.shared.log(.info, .verification,
                              "Inspected local .deb: \(result.package.name) \(result.package.version)",
                              detail: "trust \(result.trust.title); SHA-256 \(result.package.sha256.prefix(16))…")
            return .success(result)
        } catch {
            AppLog.shared.log(.error, .verification, "Local .deb inspection failed", detail: error.localizedDescription)
            return .failure(error)
        }
    }

    // MARK: - Queue

    func enqueue(kind: PackageActionKind, package: PackageRecord) throws {
        guard !queue.contains(where: { $0.package.packageID == package.packageID }) else {
            throw AppModelError.alreadyQueued(package.name)
        }
        let existing = installedPackage(for: package.packageID)
        switch kind {
        case .install:
            if existing != nil { throw AppModelError.alreadyInstalled(package.name) }
        case .update:
            guard let existing else { throw AppModelError.notInstalled(package.name) }
            guard DebVersion.compare(package.version, existing.version) > 0 else { throw AppModelError.alreadyUpToDate(package.name) }
        case .reinstall:
            if existing == nil { throw AppModelError.notInstalled(package.name) }
        case .remove:
            if existing == nil { throw AppModelError.notInstalled(package.name) }
        }
        if kind == .remove {
            queue.append(PackageAction(kind: .remove, package: package, fromVersion: existing?.version))
            saveQueue()
            return
        }
        // Compatibility pre-check before network. Full checks still happen on
        // the downloaded manifest in PackageVerifier.
        let os = PackageRuntimeSupport.osCompatible(minimum: package.minIOS, maximum: package.maxIOS, snapshot: DeviceSnapshot.current())
        guard os.0 else { throw AppModelError.invalidSource(os.1) }
        let architecture = PackageRuntimeSupport.architectureCompatible(packageArchitecture: package.architecture, manifest: nil, snapshot: DeviceSnapshot.current())
        guard architecture.0 else { throw AppModelError.invalidSource(architecture.1) }
        // If the action is for a newer version of an already installed package,
        // resolve against the installed version still present in `installed`.
        let dictionary = Dictionary(uniqueKeysWithValues: installed.map { ($0.packageID, $0) })
        let planned: [PackageRecord]
        do {
            planned = try DependencyResolver.resolveInstall(package: package, installed: dictionary, catalog: catalog,
                                                             snapshot: DeviceSnapshot.current(),
                                                             forceIncludeRoot: kind != .install)
        } catch { throw AppModelError.invalidSource(error.localizedDescription) }
        for item in planned {
            if queue.contains(where: { $0.package.packageID == item.packageID }) { continue }
            let isRoot = item.packageID == package.packageID
            let plannedKind: PackageActionKind = isRoot ? kind : (installedPackage(for: item.packageID) == nil ? .install : .update)
            if plannedKind == .install || plannedKind == .update || plannedKind == .reinstall {
                // A dependency cannot satisfy itself only via an already queued removal.
                if queue.contains(where: { $0.package.packageID == item.packageID && $0.kind == .remove }) { continue }
            }
            queue.append(PackageAction(kind: plannedKind, package: item,
                                       automaticDependency: !isRoot,
                                       fromVersion: installedPackage(for: item.packageID)?.version))
        }
        saveQueue()
        AppLog.shared.log(.info, .package, "Queued \(kind.title.lowercased()): \(package.name) \(package.version)",
                          detail: planned.count > 1 ? "\(planned.count - 1) dependency action(s) added automatically" : nil)
    }

    func enqueueAllUpdates() {
        for package in installed {
            guard let candidate = availableUpdate(for: package) else { continue }
            if queue.contains(where: { $0.package.packageID == package.packageID }) { continue }
            try? enqueue(kind: .update, package: candidate)
        }
        if updateCount == 0 { AppLog.shared.log(.info, .package, "No package updates are available") }
    }

    func removeQueueItem(_ id: UUID) {
        queue.removeAll { $0.id == id }
        saveQueue()
    }

    func clearQueue() {
        queue.removeAll()
        saveQueue()
    }

    /// Removes installed packages chosen in the Packages tab's edit mode. The
    /// action goes through the same verified transaction/rollback pipeline as
    /// an ordinary uninstall, but does not wait for the install queue popup:
    /// the user already confirmed this batch explicitly.
    @discardableResult
    func removePackages(_ packageIDs: Set<String>) async -> Bool {
        guard !packageIDs.isEmpty else { return false }
        guard !isApplying else {
            errorMessage = "Another package transaction is already in progress."
            return false
        }
        let actions: [PackageAction] = packageIDs.compactMap { packageID in
            guard let installed = installedPackage(for: packageID) else { return nil }
            return PackageAction(kind: .remove,
                                 package: compatPackageRecord(installed),
                                 fromVersion: installed.version)
        }
        guard !actions.isEmpty else {
            errorMessage = "None of the selected packages are installed."
            return false
        }
        errorMessage = nil
        AppLog.shared.log(.info, .package, "Removing selected tweaks",
                          detail: actions.map { $0.package.packageID }.joined(separator: ", "))
        let ok = await apply(actions: actions, localArtifacts: [:], confirmedLocalImport: false,
                             allowLocalSuspiciousOverride: false,
                             allowUnknownOverride: false, allowSuspiciousOverride: false,
                             clearsQueue: false)
        guard ok else { return false }
        let removedIDs = Set(actions.map { $0.package.packageID })
        let finished = queue.filter { removedIDs.contains($0.package.packageID) }
        if !finished.isEmpty {
            queue.removeAll { removedIDs.contains($0.package.packageID) }
            saveQueue()
            AppLog.shared.log(.info, .package, "Cleared queued work for removed packages",
                              detail: finished.map { "\($0.kind.rawValue) \($0.package.packageID)" }.joined(separator: ", "))
        }
        return true
    }

    @discardableResult
    func applyQueue(allowUnknownOverride: Bool = false, allowSuspiciousOverride: Bool = false) async -> Bool {
        guard !isApplying, !queue.isEmpty else { return false }
        let actions = queue
        return await apply(actions: actions, localArtifacts: [:], confirmedLocalImport: false,
                           allowLocalSuspiciousOverride: false,
                           allowUnknownOverride: allowUnknownOverride,
                           allowSuspiciousOverride: allowSuspiciousOverride,
                           clearsQueue: true)
    }

    /// Applies built-in repository UI actions (Install/Update buttons and
    /// Update All) without requiring the broken Downloads/LNPopup confirmation
    /// screen. Only the requested action kinds (and optionally package IDs)
    /// are executed; unrelated pending queue items are left untouched.
    @discardableResult
    func applyBuiltInQueueActions(kinds: Set<PackageActionKind>,
                                  packageIDs: Set<String>? = nil) async -> Bool {
        guard !isApplying else { return false }
        let matching = queue.filter { action in
            kinds.contains(action.kind) && (packageIDs == nil || packageIDs!.contains(action.package.packageID))
        }
        guard !matching.isEmpty else { return false }
        let before = Dictionary(uniqueKeysWithValues: installed.map { ($0.packageID, $0.updatedAt) })
        let ok = await apply(actions: matching, localArtifacts: [:], confirmedLocalImport: false,
                             allowLocalSuspiciousOverride: false,
                             allowUnknownOverride: false, allowSuspiciousOverride: false,
                             clearsQueue: false)
        if ok {
            let changed = Set(installed.filter { before[$0.packageID] != $0.updatedAt }.map(\.packageID))
            let appliedIDs = Set(matching.map(\.id))
            let finished = queue.filter { appliedIDs.contains($0.id) || changed.contains($0.package.packageID) }
            if !finished.isEmpty {
                let finishedIDs = Set(finished.map(\.id))
                queue.removeAll { finishedIDs.contains($0.id) }
                saveQueue()
                AppLog.shared.log(.info, .package, "Built-in action completed",
                                  detail: finished.map { "\($0.kind.rawValue) \($0.package.packageID) \($0.package.version)" }.joined(separator: ", "))
            }
        }
        return ok
    }

    /// Installs or replaces a package from a local `.deb` using the regular
    /// verified transaction pipeline. The root payload is supplied locally;
    /// any missing dependencies still come from configured repositories.
    @discardableResult
    func installLocalDeb(_ data: Data, inspection: PackageInspection, confirmed: Bool,
                         allowSuspiciousOverride: Bool = false) async -> Bool {
        await installLocalImport(
            data, inspection: inspection, expectedSourceID: LocalDebPackage.sourceID,
            kind: "deb", confirmed: confirmed, allowSuspiciousOverride: allowSuspiciousOverride
        )
    }

    /// Installs or replaces a direct JavaScript tweak from a local `.js` file
    /// through the same verified transaction pipeline as repository tweaks.
    @discardableResult
    func installLocalJS(_ data: Data, inspection: PackageInspection, confirmed: Bool,
                        allowSuspiciousOverride: Bool = false) async -> Bool {
        await installLocalImport(
            data, inspection: inspection, expectedSourceID: LocalJSPackage.sourceID,
            kind: "js", confirmed: confirmed, allowSuspiciousOverride: allowSuspiciousOverride
        )
    }

    private func installLocalImport(_ data: Data, inspection: PackageInspection,
                                    expectedSourceID: UUID, kind: String,
                                    confirmed: Bool, allowSuspiciousOverride: Bool) async -> Bool {
        guard inspection.package.sourceID == expectedSourceID else {
            errorMessage = "This inspection does not belong to a local .\(kind) import."
            return false
        }
        guard confirmed else {
            errorMessage = "Local .\(kind) installation requires explicit confirmation."
            return false
        }
        guard !isApplying else {
            errorMessage = "Another package transaction is already in progress."
            return false
        }
        let maximumBytes = kind == "js" ? PackageVerifier.maximumCyanideScriptBytes : PackageManager.maximumArtifactBytes
        guard !data.isEmpty, data.count <= maximumBytes else {
            errorMessage = PackageManagerError.responseTooLarge.localizedDescription
            return false
        }
        guard await RepositoryManager.sha256(data) == inspection.package.sha256 else {
            errorMessage = "The selected .\(kind) changed after inspection. Import the file again."
            return false
        }
        let existing = installedPackage(for: inspection.package.packageID)
        let action = PackageAction(kind: existing == nil ? .install : .reinstall,
                                   package: inspection.package, fromVersion: existing?.version)
        AppLog.shared.log(.info, .package,
                          "\(existing == nil ? "Importing" : "Replacing") local .\(kind): \(inspection.package.name) \(inspection.package.version)",
                          detail: "Local file only; SHA-256 \(inspection.package.sha256.prefix(16))…")
        let before = Dictionary(uniqueKeysWithValues: installed.map { ($0.packageID, $0.updatedAt) })
        let success = await apply(actions: [action],
                                  localArtifacts: [inspection.package.packageID: data],
                                  confirmedLocalImport: true,
                                  allowLocalSuspiciousOverride: allowSuspiciousOverride,
                                  allowUnknownOverride: false, allowSuspiciousOverride: false,
                                  clearsQueue: false)
        if success {
            // Installing a local file (and any dependencies it pulled in)
            // supersedes queued work for those exact packages. Unrelated
            // queue items remain pending and are never cleared implicitly.
            let changed = Set(installed.filter { before[$0.packageID] != $0.updatedAt }.map(\.packageID))
            let superseded = Self.queuedActionsSuperseded(by: changed, in: queue)
            if !superseded.isEmpty {
                let ids = Set(superseded.map(\.id))
                queue.removeAll { ids.contains($0.id) }
                saveQueue()
                AppLog.shared.log(.info, .package, "Local install superseded queued actions",
                                  detail: superseded.map { "\($0.kind.rawValue) \($0.package.packageID) \($0.package.version)" }.joined(separator: ", "))
            }
        }
        return success
    }

    /// Queue entries that a successful local install replaces. Kept as a
    /// small pure helper so the behavior is covered without touching the
    /// device's real pending queue in tests.
    nonisolated static func queuedActionsSuperseded(by changedPackageIDs: Set<String>,
                                                    in queue: [PackageAction]) -> [PackageAction] {
        guard !changedPackageIDs.isEmpty else { return [] }
        return queue.filter { changedPackageIDs.contains($0.package.packageID) }
    }

    private func transactionSources() -> [UUID: RepositorySource] {
        var map = Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0) })
        map[LocalDebPackage.sourceID] = LocalDebPackage.source
        map[LocalJSPackage.sourceID] = LocalJSPackage.source
        return map
    }

    @discardableResult
    private func apply(actions: [PackageAction], localArtifacts: [String: Data],
                       confirmedLocalImport: Bool, allowLocalSuspiciousOverride: Bool,
                       allowUnknownOverride: Bool, allowSuspiciousOverride: Bool,
                       clearsQueue: Bool) async -> Bool {
        guard !isApplying, !actions.isEmpty else { return false }
        isApplying = true
        busyMessage = "Verifying, simulating and staging packages…"
        errorMessage = nil
        await runtime.stopAll(enabled: installed)
        // Sileo-lite installs .deb packages from third-party repositories
        // without an allow-toggle. Blocked findings remain blocked for safety.
        let policy = InstallPolicy(allowUnknownSources: true,
                                   allowSuspiciousPackages: true,
                                   runRuntimeSimulation: preferences.settings.runRuntimeSimulation)
        do {
            let map = transactionSources()
            let outcome = try await packageManager.execute(
                actions: actions, sources: map, catalog: catalog,
                snapshot: DeviceSnapshot.current(), policy: policy,
                localArtifacts: localArtifacts, confirmedLocalImport: confirmedLocalImport,
                allowLocalSuspiciousOverride: allowLocalSuspiciousOverride
            )
            installed = await packageManager.installedSnapshot()
            history = outcome.history
            if clearsQueue {
                queue.removeAll()
                saveQueue()
            }
            // await activateQueuedPersistentTweaks(actions) // Disabled: installed tweaks should not auto-enable
            runtime.applyInstalledState(installed)
            await restoreRuntimeIfConnected()
            AppLog.shared.log(.success, .package, "Package transaction completed",
                              detail: "\(outcome.changedPackageIDs.count) package(s) changed; transaction \(outcome.transactionID.uuidString.prefix(8))")
            isApplying = false
            busyMessage = nil
            await refreshDiagnostics(verifyRemote: false)
            return true
        } catch {
            installed = await packageManager.installedSnapshot()
            history = await packageManager.historySnapshot()
            errorMessage = error.localizedDescription
            AppLog.shared.log(.error, .package, "Package transaction rejected", detail: error.localizedDescription)
            await restoreRuntimeIfConnected()
            isApplying = false
            busyMessage = nil
            await refreshDiagnostics(verifyRemote: false)
            return false
        }
    }

    @discardableResult
    func perform(kind: PackageActionKind, package: PackageRecord, allowUnknownOverride: Bool = false, allowSuspiciousOverride: Bool = false) async -> Bool {
        do {
            try enqueue(kind: kind, package: package)
        } catch {
            errorMessage = error.localizedDescription
            AppLog.shared.log(.error, .package, "Cannot queue \(kind.title.lowercased()) for \(package.name)", detail: error.localizedDescription)
            return false
        }
        return await applyQueue(allowUnknownOverride: allowUnknownOverride, allowSuspiciousOverride: allowSuspiciousOverride)
    }

    // MARK: - Runtime and configuration

    /// In original-style queue mode a freshly installed persistent tweak is
    /// activated by the same transaction that installed it, but only while
    /// Kernel R/W + RemoteCall are live. Without a live runtime the package
    /// stays disabled instead of leaving an enabled-looking switch for a
    /// tweak that is not actually running; the user can enable it later and
    /// only that tweak starts.
    private func activateQueuedPersistentTweaks(_ actions: [PackageAction]) async {
        guard preferences.settings.effectiveTweakActivationPolicy == .queue else { return }
        let runtimeLive = remote.state == .connected && kernel.state == .ready
        for action in actions
            where action.kind == .install && !action.automaticDependency {
            guard let package = installedPackage(for: action.package.packageID),
                  package.manifest.runtime == .javascript,
                  package.manifest.activation == .persistent,
                  !package.enabled else { continue }
            guard runtimeLive else {
                AppLog.shared.log(.info, .runtime,
                                  "Queue activation deferred: runtime not connected, \(package.name) stays disabled")
                continue
            }
            do {
                installed = try await packageManager.setEnabled(true, packageID: package.packageID)
                AppLog.shared.log(.info, .runtime, "Queue activation: enabled \(package.name)")
            } catch {
                AppLog.shared.log(.warning, .runtime,
                                  "Queue activation could not enable \(package.name)",
                                  detail: error.localizedDescription)
            }
        }
    }

    func restoreRuntimeIfConnected() async {
        guard remote.state == .connected else { return }
        await runtime.restoreEnabledTweaks(installed)
    }

    /// Tweak switches are only meaningful while lara's kernel context and
    /// SpringBoard RemoteCall are both live. UI checks this before enabling a
    /// control; the model repeats the check so an automated or stale control
    /// can never start a native cleanup against an absent session.
    var runtimeReady: Bool {
        kernel.state == .ready && remote.state == .connected
    }

    @discardableResult
    func setEnabled(_ enabled: Bool, for package: InstalledPackage) async -> Bool {
        guard package.manifest.runtime == .javascript else { return true }
        guard package.manifest.activation == .persistent else {
            errorMessage = "This is a one-shot action. Use Run instead of a persistent switch."
            return false
        }
        guard !isApplying else {
            AppLog.shared.log(.warning, .package, "Enable/disable skipped: already applying")
            return false
        }
        errorMessage = nil
        guard runtimeReady else {
            errorMessage = "Kernel R/W and RemoteCall are not active. Start the runtime in Runtime before changing a tweak."
            AppLog.shared.log(.warning, .runtime,
                              "Tweak switch blocked: RemoteCall is not active",
                              detail: package.name)
            return false
        }
        // A cached .connected state can outlive a respring or a broken
        // SpringBoard worker. Never call on_cleanup (or apply a native visual)
        // through a session that does not answer even getpid.
        let sessionAlive = await remote.healthCheck()
        guard sessionAlive else {
            errorMessage = "RemoteCall is not responding. Reconnect the runtime before changing a tweak."
            AppLog.shared.log(.warning, .runtime,
                              "Tweak switch blocked: RemoteCall health check failed",
                              detail: package.name)
            return false
        }
        do {
            if enabled {
                let alreadyRunning = package.enabled
                    && remote.state == .connected
                    && kernel.state == .ready
                    && runtime.state(for: package.packageID, manifest: package.manifest).isRunning
                if !alreadyRunning {
                    try await runtime.start(package)
                    installed = try await packageManager.setEnabled(true, packageID: package.packageID)
                    AppLog.shared.log(.info, .package, "Enabled \(package.name)")
                }
            } else {
                await runtime.stop(packageID: package.packageID, name: package.name)
                installed = try await packageManager.setEnabled(false, packageID: package.packageID)
                AppLog.shared.log(.info, .package, "Disabled \(package.name)")
            }
            await refreshDiagnostics(verifyRemote: false)
            return true
        } catch {
            errorMessage = error.localizedDescription
            AppLog.shared.log(.error, .runtime, "Could not \(enabled ? "enable" : "disable") \(package.name)", detail: error.localizedDescription)
            return false
        }
    }

    /// Executes a one-shot JavaScript action once and releases its engine. It
    /// does not change the installed package's persistent `enabled` flag.
    @discardableResult
    func runAction(for package: InstalledPackage) async -> Bool {
        guard package.manifest.runtime == .javascript,
              package.manifest.activation == .action else {
            errorMessage = "This tweak is not a one-shot action."
            return false
        }
        guard !isApplying else {
            AppLog.shared.log(.warning, .package, "Run action skipped: already applying")
            return false
        }
        errorMessage = nil
        do {
            try await runtime.runOnce(package)
            await refreshDiagnostics(verifyRemote: false)
            return true
        } catch {
            errorMessage = error.localizedDescription
            AppLog.shared.log(.error, .runtime, "Could not run \(package.name)",
                              detail: error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func saveConfiguration(_ values: [String: String], for package: InstalledPackage) async -> Bool {
        errorMessage = nil
        guard !isApplying else {
            AppLog.shared.log(.warning, .package, "Configuration save skipped: already applying")
            return false
        }
        do {
            let wasRunning = runtime.state(for: package.packageID, manifest: package.manifest).isRunning
            installed = try await packageManager.setConfiguration(values, packageID: package.packageID)
            if wasRunning, let updated = installedPackage(for: package.packageID) {
                let appliedLive = await runtime.updateConfigurationWithTimeout(updated, timeout: 5.0)
                if appliedLive {
                    AppLog.shared.log(.info, .runtime, "Configuration applied live: \(package.name)")
                } else {
                    await runtime.stop(packageID: package.packageID, name: package.name)
                    do { try await runtime.start(updated) }
                    catch {
                        errorMessage = "Configuration saved, but the tweak could not restart: \(error.localizedDescription)"
                    }
                }
            }
            AppLog.shared.log(.success, .package, "Configuration saved for \(package.name)")
            await refreshDiagnostics(verifyRemote: false)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func resetConfiguration(for package: InstalledPackage) async -> Bool {
        let defaults = Dictionary(uniqueKeysWithValues: package.manifest.config.map { ($0.key, $0.defaultValue) })
        return await saveConfiguration(defaults, for: package)
    }

    // MARK: - Engine actions

    func refreshSignedProfile() async {
        await kernel.refreshSignedProfile()
        await refreshDiagnostics(verifyRemote: false)
    }

    func initializeKernel() async {
        await kernel.initializeKernelRW()
        await refreshDiagnostics(verifyRemote: false)
    }

    /// Single preflight for every UI entry point. If ds_run/RemoteCall are
    /// already ready, do not run them again; if one is initializing, wait for
    /// it instead of starting a competing attempt.
    @discardableResult
    func ensureRuntimeReady() async -> Bool {
        if kernel.state == .ready && remote.state == .connected {
            AppLog.shared.log(.debug, .runtime, "Runtime already ready; skipping startup")
            return true
        }
        if kernel.state != .ready {
            if kernel.state == .initializing || laramgr.shared.dsrunning {
                AppLog.shared.log(.info, .runtime, "Kernel initialization already in progress; waiting")
                for _ in 0..<80 where kernel.state == .initializing || laramgr.shared.dsrunning {
                    try? await Task.sleep(for: .milliseconds(250))
                }
            } else {
                await initializeKernel()
            }
        }
        guard kernel.state == .ready else { return false }
        if remote.state == .initializing {
            AppLog.shared.log(.info, .runtime, "RemoteCall initialization already in progress; waiting")
            for _ in 0..<40 where remote.state == .initializing {
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        if remote.state != .connected {
            _ = await connectRemote()
        }
        return kernel.state == .ready && remote.state == .connected
    }

    @discardableResult
    func connectRemote() async -> Bool {
        var ok = false
        for attempt in 1...4 {
            if await remote.connect() {
                ok = true
                break
            }
            guard kernel.state == .ready, attempt < 4 else { break }
            AppLog.shared.log(.info, .runtime, "RemoteCall connect retry",
                              detail: "attempt \(attempt + 1)/4")
            try? await Task.sleep(for: .milliseconds(400))
        }
        if ok {
            let orbitEnabled = installed.contains {
                $0.packageID == "com.hayaralv.demo.sileoorbit" && $0.enabled
            }
            let cleanup = orbitEnabled
                ? SileoLiteVisualTweaks.flushPendingOrbitCleanup()
                : SileoLiteVisualTweaks.forceOrbitStop()
            if cleanup.0 {
                AppLog.shared.log(.debug, .runtime, "Sileo Orbit cleanup checked",
                                  detail: orbitEnabled ? "enabled" : "disabled")
            } else {
                AppLog.shared.log(.warning, .runtime, "Sileo Orbit cleanup deferred", detail: cleanup.1)
            }
            let gravityEnabled = installed.contains {
                $0.packageID == "com.hayaralv.demo.gravity" && $0.enabled
            }
            let gravityCleanup = gravityEnabled
                ? SileoLiteVisualTweaks.flushPendingGravityCleanup()
                : SileoLiteVisualTweaks.forceGravityStop()
            if gravityCleanup.0 {
                AppLog.shared.log(.debug, .runtime, "Gravity cleanup checked",
                                  detail: gravityEnabled ? "enabled" : "disabled")
            } else {
                AppLog.shared.log(.warning, .runtime, "Gravity cleanup deferred", detail: gravityCleanup.1)
            }
            let aniTimeEnabled = installed.contains {
                $0.packageID == "com.hayaralv.demo.anitime" && $0.enabled
            }
            let aniTimeCleanup = aniTimeEnabled
                ? SileoLiteVisualTweaks.flushPendingAniTimeCleanup()
                : SileoLiteVisualTweaks.forceAniTimeStop()
            if aniTimeCleanup.0 {
                AppLog.shared.log(.debug, .runtime, "AniTime cleanup checked",
                                  detail: aniTimeEnabled ? "enabled" : "disabled")
            } else {
                AppLog.shared.log(.warning, .runtime, "AniTime cleanup deferred", detail: aniTimeCleanup.1)
            }
            let snowEnabled = installed.contains {
                $0.packageID == "com.hayaralv.demo.snow" && $0.enabled
            }
            let snowCleanup = snowEnabled
                ? SileoLiteVisualTweaks.flushPendingSnowCleanup()
                : SileoLiteVisualTweaks.forceSnowStop()
            if snowCleanup.0 {
                AppLog.shared.log(.debug, .runtime, "Snow cleanup checked",
                                  detail: snowEnabled ? "enabled" : "disabled")
            } else {
                AppLog.shared.log(.warning, .runtime, "Snow cleanup deferred", detail: snowCleanup.1)
            }
            let shapesEnabled = installed.contains {
                $0.packageID == "com.hayaralv.demo.iconshapes" && $0.enabled
            }
            let shapesCleanup = shapesEnabled
                ? SileoLiteVisualTweaks.flushPendingIconShapesCleanup()
                : SileoLiteVisualTweaks.forceIconShapesStop()
            if shapesCleanup.0 {
                AppLog.shared.log(.debug, .runtime, "Icon Shapes cleanup checked",
                                  detail: shapesEnabled ? "enabled" : "disabled")
            } else {
                AppLog.shared.log(.warning, .runtime, "Icon Shapes cleanup deferred", detail: shapesCleanup.1)
            }
            let statusClockEnabled = installed.contains {
                $0.packageID == "com.hayaralv.demo.statusclock" && $0.enabled
            }
            let statusClockCleanup = statusClockEnabled
                ? SileoLiteVisualTweaks.flushPendingStatusClockCleanup()
                : SileoLiteVisualTweaks.forceStatusClockStop()
            if statusClockCleanup.0 {
                AppLog.shared.log(.debug, .runtime, "Status clock cleanup checked",
                                  detail: statusClockEnabled ? "enabled" : "disabled")
            } else {
                AppLog.shared.log(.warning, .runtime, "Status clock cleanup deferred", detail: statusClockCleanup.1)
            }
            let statusBarColorsEnabled = installed.contains {
                $0.packageID == "com.hayaralv.demo.statusbarcolors" && $0.enabled
            }
            let statusBarColorsCleanup = statusBarColorsEnabled
                ? SileoLiteVisualTweaks.flushPendingStatusBarColorsCleanup()
                : SileoLiteVisualTweaks.forceStatusBarColorsStop()
            if statusBarColorsCleanup.0 {
                AppLog.shared.log(.debug, .runtime, "Status bar colors cleanup checked",
                                  detail: statusBarColorsEnabled ? "enabled" : "disabled")
            } else {
                AppLog.shared.log(.warning, .runtime, "Status bar colors cleanup deferred",
                                  detail: statusBarColorsCleanup.1)
            }
            let islandGlowEnabled = installed.contains {
                $0.packageID == "com.hayaralv.demo.islandglow" && $0.enabled
            }
            let islandGlowCleanup = islandGlowEnabled
                ? SileoLiteVisualTweaks.flushPendingIslandGlowCleanup()
                : SileoLiteVisualTweaks.forceIslandGlowStop()
            if islandGlowCleanup.0 {
                AppLog.shared.log(.debug, .runtime, "Island Glow cleanup checked",
                                  detail: islandGlowEnabled ? "enabled" : "disabled")
            } else {
                AppLog.shared.log(.warning, .runtime, "Island Glow cleanup deferred", detail: islandGlowCleanup.1)
            }
            await restoreRuntimeIfConnected()
        }
        await refreshDiagnostics(verifyRemote: false)
        return ok
    }

    func disconnectRemote() async {
        await runtime.stopAll(enabled: installed)
        await remote.disconnect(keepEngine: true)
        await refreshDiagnostics(verifyRemote: false)
    }

    // MARK: - Application lifecycle

    /// Never leave a SpringBoard RemoteCall worker or the ds_run socket
    /// carrier parked while iOS suspends the process. The upstream lara app
    /// had to add this cleanup after app-switcher kills produced sbflush
    /// panics. While ds_run is still in flight the only safe route is a full,
    /// ordered teardown; once kernel R/W is idle only the carrier is suspended.
    func handleAppDidEnterBackground() async {
        if kernel.state == .initializing || laramgr.shared.dsrunning {
            AppLog.shared.log(.info, .app, "Application entered background during kernel setup; tearing down")
            await remote.teardownForLifecycle(reason: "background")
        } else if kernel.state == .ready || laramgr.shared.dsready {
            // Native visual tweaks marked `background: persist` stay alive in
            // SpringBoard so they are visible on the Home Screen. RemoteCall
            // and the kernel carrier are still detached below.
            await runtime.stopAll(enabled: installed, preservingBackgroundEffects: true)
            AppLog.shared.log(.info, .app, "Application entered background; suspending runtime carrier")
            await remote.suspendForBackground()
        }
        await refreshDiagnostics(verifyRemote: false)
    }

    /// Language changes need a fresh process, but calling exit(0) with a live
    /// RemoteCall leaves SpringBoard's RemoteCall worker and the kernel socket
    /// carrier behind, which can look like (or cause) a respring. Reuse the
    /// proven background suspension before terminating this process. Native
    /// `background: persist` effects deliberately remain in SpringBoard, just
    /// as they do after a normal app-switcher dismissal.
    func prepareForRelaunch(reason: String) async {
        AppLog.shared.log(.info, .app, "Preparing Sileo-lite relaunch", detail: reason)
        await runtime.stopAll(enabled: installed, preservingBackgroundEffects: true)
        await remote.suspendForBackground()
        await refreshDiagnostics(verifyRemote: false)
        AppLog.shared.log(.info, .app, "Relaunch teardown finished; safe to exit", detail: reason)
    }

    /// Foreground resumes only the existing kernel carrier. ds_run is never
    /// re-executed on activation; RemoteCall is reattached only when it was
    /// connected before the app went to background.
    func handleAppDidBecomeActive() async {
        let shouldReconnect = await remote.resumeAfterBackgroundIfNeeded()
        if shouldReconnect {
            AppLog.shared.log(.info, .app, "Foreground: restoring RemoteCall after background")
            _ = await connectRemote()
        } else {
            await refreshDiagnostics(verifyRemote: false)
        }
    }

    func recoverRemote() async {
        await runtime.stopAll(enabled: installed)
        let ok = await remote.recoverConnection()
        if ok { await restoreRuntimeIfConnected() }
        await refreshDiagnostics(verifyRemote: false)
    }

    @discardableResult
    func performConfirmedRespring() async -> Bool {
        let ok = await respring.performUserConfirmedRespring(installed: installed)
        await refreshDiagnostics(verifyRemote: false)
        return ok
    }

    func refreshDiagnostics(verifyRemote: Bool = false) async {
        let snapshot = await diagnostics.makeSnapshot(
            kernel: kernel, remote: remote, sources: sources, catalog: catalog, installed: installed,
            runtime: runtime, history: history, snapshot: DeviceSnapshot.current(),
            settings: preferences.settings, verifyRemote: verifyRemote)
        diagnostics.update(snapshot)
    }
}

extension AppPaths {
    static func ensureDirectoriesIfNeeded() {
        try? ensureDirectories()
    }
}
