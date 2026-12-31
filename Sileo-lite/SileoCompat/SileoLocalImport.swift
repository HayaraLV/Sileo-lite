import UIKit
import UniformTypeIdentifiers

enum LocalImportKind: Sendable {
    case deb
    case js

    var fileExtension: String {
        switch self {
        case .deb: return "deb"
        case .js: return "js"
        }
    }

    var displayName: String { "Local .\(fileExtension)" }

    var listTitle: String { "Import \(displayName)" }

    var reviewTitle: String { "Review \(displayName)" }
}

/// Original-Sileo-styled entry point for user-supplied `.deb` and `.js`
/// files. Files can arrive through Files.app (Documents sharing) or the
/// document picker.
final class SileoLocalImportViewController: SileoTableViewController, UIDocumentPickerDelegate {
    private let kind: LocalImportKind
    private var files: [URL] = []
    private let cellIdentifier = "SileoLocalImportFileCell"

    init(kind: LocalImportKind = .deb) {
        self.kind = kind
        super.init(style: .grouped)
    }

    required init?(coder: NSCoder) {
        self.kind = .deb
        super.init(coder: coder)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = kind.listTitle
        tableView.backgroundColor = .sileoBackgroundColor
        tableView.separatorColor = .sileoSeparatorColor
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 64
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Files…", style: .plain,
                                                            target: self, action: #selector(chooseFile))
        refreshFiles()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshFiles()
    }

    private func refreshFiles() {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        let urls = (try? fm.contentsOfDirectory(at: AppPaths.documents, includingPropertiesForKeys: keys,
                                                options: [.skipsHiddenFiles])) ?? []
        files = urls.filter { url in
            guard url.pathExtension.lowercased() == kind.fileExtension else { return false }
            return (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }.sorted { lhs, rhs in
            let left = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let right = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if left == right { return lhs.lastPathComponent.localizedCaseInsensitiveCompare(rhs.lastPathComponent) == .orderedAscending }
            return left > right
        }
        tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(files.count, 1)
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        kind == .js ? "Local .js Tweaks" : "Local .deb Packages"
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if files.isEmpty {
            if kind == .js {
                return "No .js files are in Documents. Use Files… above, or open Files → On My iPhone → Sileo-lite and copy a .js tweak into this app's folder.\n\nLocal JavaScript tweaks use the same direct-JavaScript verification, static analysis, mocked sandbox and transactional install pipeline as repository tweaks. Scripts are UTF-8 and limited to 512 KiB."
            }
            return "No .deb files are in Documents. Use Files… above, or open Files → On My iPhone → Sileo-lite and copy a .deb into this app's folder.\n\nBoth Sileo-lite packages with SileoLite/manifest.json and ordinary Cyanide-style .deb packages are supported. Plain, gzip and bzip2 archives are supported; xz and zstd are not. Maintainer scripts are never executed."
        }
        if kind == .js {
            return "Choose a local .js tweak to inspect its static security analysis, @param configuration warnings and sandbox result before installation. Scripts are stored as SileoLite/main.js and run only when you enable the tweak."
        }
        return "Choose a local .deb to inspect its signature, security analysis and sandbox result before installation. Ordinary .deb JavaScript parameters are parsed from // @param comments and clearly marked WARNING. XZ and zstd archives are not supported."
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = SileoTableViewCell(style: .subtitle, reuseIdentifier: "\(cellIdentifier)-\(indexPath.row == 0 ? "empty" : "file")")
        cell.textLabel?.textColor = .sileoLabel
        cell.detailTextLabel?.textColor = .sileoLabel
        cell.detailTextLabel?.numberOfLines = 3
        cell.selectionStyle = .default
        if files.isEmpty {
            cell.textLabel?.text = kind == .js ? "No Local .js Tweaks" : "No Local Packages"
            cell.detailTextLabel?.text = kind == .js
                ? "Tap Files… to choose a .js file, or copy one into Sileo-lite's Documents folder."
                : "Tap Files… to choose a .deb, or copy one into Sileo-lite's Documents folder."
            cell.accessoryType = .none
            return cell
        }
        let url = files[indexPath.row]
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let size = ByteCountFormatter.string(fromByteCount: Int64(values?.fileSize ?? 0), countStyle: .file)
        let date = (values?.contentModificationDate ?? .distantPast).shortDateTime
        cell.textLabel?.text = url.lastPathComponent
        cell.detailTextLabel?.text = "\(size) · \(date)"
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.row < files.count else {
            chooseFile()
            return
        }
        review(fileURL: files[indexPath.row])
    }

    @objc private func chooseFile() {
        // A declared custom UTI would need an app Info.plist. The broad data
        // type keeps both file types selectable in Files; the extension is
        // checked again after selection and inside the review screen.
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        guard url.pathExtension.lowercased() == kind.fileExtension else {
            presentAlert(title: "Unsupported File",
                         message: kind == .js
                            ? "Only .js tweaks can be imported from this screen. Choose a file whose name ends in .js."
                            : "Only .deb packages can be imported from this screen. Choose a file whose name ends in .deb.")
            return
        }
        review(fileURL: url)
    }

    private func review(fileURL: URL) {
        navigationController?.pushViewController(SileoLocalPackageReviewController(fileURL: fileURL, kind: kind), animated: true)
    }

    private func presentAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .cancel))
        present(alert, animated: true)
    }

    /// The Packages tab's `+` menu and Settings entry point use the same
    /// explicit JS / .deb / Cancel choice.
    static func presentImportMenu(from presenter: UIViewController,
                                  sourceView: UIView? = nil,
                                  sourceRect: CGRect? = nil) {
        let alert = UIAlertController(title: "Import Local File", message: nil, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "JS", style: .default) { _ in
            open(kind: .js, from: presenter)
        })
        alert.addAction(UIAlertAction(title: ".deb", style: .default) { _ in
            open(kind: .deb, from: presenter)
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if let popover = alert.popoverPresentationController {
            if let sourceView {
                popover.sourceView = sourceView
                popover.sourceRect = sourceRect ?? sourceView.bounds
            } else {
                popover.sourceView = presenter.view
                popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
        }
        presenter.present(alert, animated: true)
    }

    private static func open(kind: LocalImportKind, from presenter: UIViewController) {
        let controller = SileoLocalImportViewController(kind: kind)
        if let navigation = presenter.navigationController {
            navigation.pushViewController(controller, animated: true)
        } else {
            presenter.present(UINavigationController(rootViewController: controller), animated: true)
        }
    }
}

/// Reads the chosen file, runs the regular verification + static security +
/// mocked sandbox pipeline, and asks for explicit confirmation before handing
/// the untouched local bytes to AppModel's transactional installer.
final class SileoLocalPackageReviewController: SileoTableViewController {
    private let fileURL: URL
    private let sourceFilename: String
    private let kind: LocalImportKind
    private let presentedModally: Bool
    private var packageData: Data?
    private var inspection: PackageInspection?
    private var errorText: String?
    private var loading = true
    private var installing = false
    private var rightActivity: UIActivityIndicatorView?

    init(fileURL: URL, kind: LocalImportKind? = nil, presentedModally: Bool = false) {
        self.fileURL = fileURL
        self.sourceFilename = fileURL.lastPathComponent
        if let kind {
            self.kind = kind
        } else {
            self.kind = fileURL.pathExtension.lowercased() == "js" ? .js : .deb
        }
        self.presentedModally = presentedModally
        super.init(style: .grouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = kind.reviewTitle
        tableView.backgroundColor = .sileoBackgroundColor
        tableView.separatorColor = .sileoSeparatorColor
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 68
        AppLog.shared.log(.debug, .app, "Loaded local .\(kind.fileExtension) review", detail: sourceFilename)
        if presentedModally {
            navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Close", style: .plain,
                                                               target: self, action: #selector(closeReview))
        }
        showRightActivity()
        beginInspection()
    }

    @objc private func closeReview() {
        presentingViewController?.dismiss(animated: true)
    }

    private func showRightActivity() {
        let activity = UIActivityIndicatorView(style: .medium)
        activity.startAnimating()
        rightActivity = activity
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: activity)
    }

    private func beginInspection() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let data = try await Self.readData(at: self.fileURL, kind: self.kind)
                let result: Result<PackageInspection, Error>
                if self.kind == .js {
                    result = await AppModel.shared.inspectLocalJS(data, filename: self.sourceFilename)
                } else {
                    result = await AppModel.shared.inspectLocalDeb(data)
                }
                switch result {
                case .success(let value):
                    self.packageData = data
                    self.inspection = value
                case .failure(let error):
                    self.errorText = error.localizedDescription
                }
            } catch {
                self.errorText = error.localizedDescription
                AppLog.shared.log(.error, .package, "Local .\(self.kind.fileExtension) review failed",
                                  detail: error.localizedDescription)
            }
            self.loading = false
            self.tableView.reloadData()
            self.updateInstallButton()
        }
    }

    private static func readData(at url: URL, kind: LocalImportKind) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            guard url.pathExtension.lowercased() == kind.fileExtension else {
                throw NSError(domain: "Sileo-lite.LocalImport", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "Only .\(kind.fileExtension) files can be imported here."])
            }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true else {
                throw NSError(domain: "Sileo-lite.LocalImport", code: 2,
                              userInfo: [NSLocalizedDescriptionKey: "The selected item is not a regular file."])
            }
            let maximumBytes = kind == .js ? PackageVerifier.maximumCyanideScriptBytes : PackageManager.maximumArtifactBytes
            if let size = values.fileSize, size > maximumBytes {
                throw PackageManagerError.responseTooLarge
            }
            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            guard data.count <= maximumBytes else { throw PackageManagerError.responseTooLarge }
            return data
        }.value
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        inspection == nil ? 1 : 3
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if loading || errorText != nil { return 1 }
        guard let inspection else { return 1 }
        switch section {
        case 0: return 6
        case 1: return 2 + inspection.security.findings.count
        default: return inspection.verification.checks.count
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        if inspection == nil { return "Local Package" }
        switch section {
        case 0: return "Local Package"
        case 1: return "Security & Mocked Sandbox"
        default: return "Artifact Verification"
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 0 {
            guard let inspection else { return nil }
            var notes = [kind == .js
                ? "This .js tweak is a user-selected local file. It has no repository signature, so integrity checks do not verify the developer's identity."
                : "This .deb is a user-selected local file. It has no repository signature, so integrity checks do not verify the developer's identity."]
            if let existing = AppModel.shared.installedPackage(for: inspection.package.packageID) {
                notes.append("Version \(existing.version) is currently installed. Replacing preserves its saved configuration and is protected by the transaction rollback journal.")
            }
            let queue = AppModel.shared.queue
            if let queued = queue.first(where: { $0.package.packageID == inspection.package.packageID }) {
                notes.append("This package has a queued \(queued.kind.rawValue) action. Installing this local file replaces that queued action; other queue items remain unchanged.")
            } else if !queue.isEmpty {
                notes.append("\(queue.count) other package(s) are queued. A local install can run now and leaves those queue items unchanged.")
            }
            return notes.joined(separator: "\n\n")
        }
        if section == 1 {
            return "Static analysis and the mocked JavaScript sandbox are risk assessments, not proof of safety. No RemoteCall, kernel R/W or maintainer script runs during inspection or installation."
        }
        return nil
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = SileoTableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.textColor = .sileoLabel
        cell.detailTextLabel?.textColor = .sileoLabel
        cell.detailTextLabel?.numberOfLines = 0
        cell.selectionStyle = .none
        if loading {
            cell.textLabel?.text = "Reading and verifying .\(kind.fileExtension)…"
            cell.detailTextLabel?.text = "SHA-256, \(kind == .js ? "UTF-8 JavaScript, @param schema" : "archive structure, manifest"), static JavaScript analysis and mocked sandbox simulation."
            return cell
        }
        if let errorText {
            cell.textLabel?.text = "Cannot Import .\(kind.fileExtension)"
            cell.detailTextLabel?.text = errorText
            return cell
        }
        guard let inspection else { return cell }
        if indexPath.section == 0 {
            let package = inspection.package
            if indexPath.row == 0 {
                cell.textLabel?.text = "\(package.name) \(package.version)"
                cell.detailTextLabel?.text = "Identifier: \(package.packageID)\nRuntime: \(inspection.verification.manifest?.runtime.title ?? package.runtimeHint ?? "Unknown") · Architecture: \(package.architecture)\nFile: \(sourceFilename)"
            } else if indexPath.row == 1 {
                cell.textLabel?.text = "Source & Trust: \(inspection.trust.title)"
                cell.detailTextLabel?.text = "\(kind.displayName) · a file chosen by the user\n\(inspection.security.trustRationale)"
            } else if indexPath.row == 2 {
                let security = inspection.security
                cell.textLabel?.text = "Security \(security.securityScore)/100 · Compatibility \(security.compatibilityScore)/100"
                cell.detailTextLabel?.text = security.summary
            } else if indexPath.row == 3 {
                cell.textLabel?.text = "Dependencies"
                cell.detailTextLabel?.text = kind == .js
                    ? "None. A local JavaScript tweak is self-contained."
                    : (package.dependencies.isEmpty
                        ? "None declared in control. Any dependency added here must come from installed packages or configured repositories."
                        : package.dependencies.map(\.display).joined(separator: "\n"))
            } else if indexPath.row == 4 {
                cell.textLabel?.text = "SHA-256"
                cell.detailTextLabel?.text = "\(package.sha256)\n\(ByteCountFormatter.string(fromByteCount: Int64(package.size), countStyle: .file)) · \(kind == .js ? "UTF-8 JavaScript" : "ar + tar")"
                if let config = inspection.verification.manifest?.config, !config.isEmpty,
                   config.contains(where: { !($0.warning ?? "").isEmpty }) {
                    cell.detailTextLabel?.text = (cell.detailTextLabel?.text ?? "") + "\nWARNING: \(config.count) parameter(s) parsed from JavaScript @param comments"
                }
            } else {
                cell.textLabel?.text = "Installed State"
                if let existing = AppModel.shared.installedPackage(for: package.packageID) {
                    cell.detailTextLabel?.text = "Installed version \(existing.version). This import will replace it; the saved configuration is preserved."
                } else {
                    cell.detailTextLabel?.text = "Not installed. New packages start disabled and can be enabled in Sileo-lite Options."
                }
            }
            return cell
        }
        if indexPath.section == 1 {
            let security = inspection.security
            if indexPath.row == 0 {
                cell.textLabel?.text = "Static analysis: \(security.staticStatus)"
                cell.detailTextLabel?.text = "Confidence: \(security.confidence.title) · \(security.highFindings.count) high and \(security.blockingFindings.count) critical finding(s)\nKernel risk: \(security.kernelRisk.title) · Screenshot/SpringBoard refresh: \(security.potentialRespring.title)"
            } else if indexPath.row == 1 {
                cell.textLabel?.text = "Sandbox simulation"
                if let simulation = security.runtimeSimulation {
                    cell.detailTextLabel?.text = "\(simulation.status) in \(simulation.durationMilliseconds) ms · \(simulation.apiCalls.values.reduce(0, +)) mocked calls · \(simulation.timersCreated) timers\n\(simulation.isolationNote)"
                    if !simulation.errors.isEmpty {
                        let existing = cell.detailTextLabel?.text ?? ""
                        cell.detailTextLabel?.text = existing + "\n" + simulation.errors.joined(separator: "\n")
                    }
                } else {
                    cell.detailTextLabel?.text = "Not run: the package is not a JavaScript runtime package, simulation is disabled, or no entry point exists."
                }
            } else {
                let finding = security.findings[indexPath.row - 2]
                cell.textLabel?.text = "[\(finding.severity.title)] \(finding.title)"
                cell.detailTextLabel?.text = finding.detail + (finding.line.map { " (line \($0))" } ?? "") + (finding.evidence.map { "\n\($0)" } ?? "")
            }
            return cell
        }
        let check = inspection.verification.checks[indexPath.row]
        cell.textLabel?.text = "[\(check.status.rawValue)] \(check.title)"
        cell.detailTextLabel?.text = check.detail
        return cell
    }

    private func updateInstallButton() {
        guard let inspection else {
            if loading || installing { showRightActivity() }
            else { navigationItem.rightBarButtonItem = nil }
            return
        }
        if installing {
            showRightActivity()
            return
        }
        let existing = AppModel.shared.installedPackage(for: inspection.package.packageID)
        let item = UIBarButtonItem(title: existing == nil ? "Install" : "Replace", style: .done,
                                   target: self, action: #selector(installTapped))
        let enabled = Self.installButtonEnabled(trust: inspection.trust,
                                                isApplying: AppModel.shared.isApplying)
        item.isEnabled = enabled
        navigationItem.rightBarButtonItem = item
        AppLog.shared.log(.debug, .package, "Local review install button",
                          detail: "title=\(item.title ?? "Install") enabled=\(enabled) queue=\(AppModel.shared.queue.count) applying=\(AppModel.shared.isApplying) trust=\(inspection.trust.title)")
    }

    /// A pending unrelated queue must not disable installation of a local
    /// file. Only a blocked package or an active transaction does that. If the
    /// queue also contains this package, AppModel removes that superseded
    /// queue item after the local transaction succeeds.
    nonisolated static func installButtonEnabled(trust: TrustLevel, isApplying: Bool) -> Bool {
        trust != .blocked && !isApplying
    }

    @objc private func installTapped() {
        guard let inspection, let data = packageData, !installing else { return }
        if inspection.trust == .blocked {
            presentInstallError("This package is blocked by static analysis. Sileo-lite will not install it.")
            return
        }
        let package = inspection.package
        let existing = AppModel.shared.installedPackage(for: package.packageID)
        let suspicious = inspection.trust == .suspicious
        var lines: [String] = []
        if let existing {
            lines.append("Install \(package.name) \(package.version) from this local .\(kind.fileExtension) file and replace installed version \(existing.version)?")
        } else {
            lines.append("Install \(package.name) \(package.version) from this local .\(kind.fileExtension) file?")
        }
        if kind == .js {
            lines.append("Sileo-lite will re-verify it, store it only inside its managed app container, and keep a rollback backup. The script is not executed during installation; it runs only in the sandboxed JavaScript runtime when you enable it.")
        } else {
            lines.append("Sileo-lite will re-verify it, extract it only inside its managed app container, and keep a rollback backup. Maintainer scripts are never executed.")
        }
        lines.append("This file has no signed repository origin. Only continue if you trust it.")
        if let queued = AppModel.shared.queue.first(where: { $0.package.packageID == package.packageID }) {
            lines.append("The queued \(queued.kind.rawValue) action for \(package.name) will be replaced by this local install. Other queue items remain unchanged.")
        }
        if suspicious {
            lines.append("The security analysis found high-severity risk patterns. Review them above; Install Anyway is available only after this confirmation.")
        }
        let title: String
        if suspicious {
            title = kind == .js ? "Install Suspicious Local .js?" : "Install Suspicious Local .deb?"
        } else {
            title = kind == .js ? "Install Local .js?" : "Install Local .deb?"
        }
        let alert = UIAlertController(title: title,
                                      message: lines.joined(separator: "\n\n"), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: suspicious ? "Install Anyway" : "Install",
                                      style: suspicious ? .destructive : .default) { [weak self] _ in
            self?.performInstall(data: data, inspection: inspection)
        })
        present(alert, animated: true)
    }

    private func performInstall(data: Data, inspection: PackageInspection) {
        guard !installing else { return }
        let replaced = AppModel.shared.installedPackage(for: inspection.package.packageID) != nil
        installing = true
        updateInstallButton()
        Task { @MainActor [weak self] in
            guard let self else { return }
            let ok: Bool
            if self.kind == .js {
                ok = await AppModel.shared.installLocalJS(
                    data, inspection: inspection, confirmed: true,
                    allowSuspiciousOverride: inspection.trust == .suspicious
                )
            } else {
                ok = await AppModel.shared.installLocalDeb(
                    data, inspection: inspection, confirmed: true,
                    allowSuspiciousOverride: inspection.trust == .suspicious
                )
            }
            self.installing = false
            self.updateInstallButton()
            self.tableView.reloadData()
            if ok {
                self.presentInstalledAlert(packageID: inspection.package.packageID,
                                           name: inspection.package.name,
                                           version: inspection.package.version,
                                           replaced: replaced)
            } else {
                self.presentInstallError(AppModel.shared.errorMessage ?? "Installation failed.")
            }
        }
    }

    private func presentInstalledAlert(packageID: String, name: String, version: String, replaced: Bool) {
        let alert = UIAlertController(
            title: replaced ? "Package Replaced" : "Package Installed",
            message: "\(name) \(version) is installed in Sileo-lite's managed container. Enable and configure it from its Options screen; no native code was injected.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Done", style: .cancel) { [weak self] _ in
            guard let self else { return }
            if self.presentedModally {
                self.presentingViewController?.dismiss(animated: true)
            } else {
                self.navigationController?.popViewController(animated: true)
            }
        })
        alert.addAction(UIAlertAction(title: "Options", style: .default) { [weak self] _ in
            let options = SileoLitePackageOptionsController(packageID: packageID)
            if let navigation = self?.navigationController {
                navigation.pushViewController(options, animated: true)
            } else {
                self?.present(UINavigationController(rootViewController: options), animated: true)
            }
        })
        present(alert, animated: true)
    }

    private func presentInstallError(_ message: String) {
        let alert = UIAlertController(title: "Cannot Install .\(kind.fileExtension)", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .cancel))
        present(alert, animated: true)
    }
}
