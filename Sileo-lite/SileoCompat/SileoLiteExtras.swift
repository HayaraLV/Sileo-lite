import UIKit
import WebKit
import UniformTypeIdentifiers
import Combine

// New Sileo-lite menus drawn with the original Sileo table/cell theme.
// They use Sileo-lite's own diagnostics, logging, security policy and runtime.

final class SileoSystemViewController: SileoTableViewController {
    private var timer: Timer?
    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localizationKey: "System")
        tableView.backgroundColor = .sileoBackgroundColor
        tableView.separatorColor = .sileoSeparatorColor
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 58
        Task { @MainActor in await AppModel.shared.refreshDiagnostics(verifyRemote: false); self.tableView.reloadData() }
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); tableView.reloadData() }
    override func numberOfSections(in tableView: UITableView) -> Int { 3 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if section == 0 { return 4 }
        if section == 1 { return 5 }
        return compatMain { DiagnosticsCenter.shared.snapshot.checks }.count + 1
    }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section { case 0: return String(localizationKey: "Runtime"); case 1: return String(localizationKey: "Controls"); default: return String(localizationKey: "Subsystem_Diagnostics") }
    }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 0 { return String(localizationKey: "Runtime_Footer") }
        if section == 1 { return String(localizationKey: "Controls_Footer") }
        return String(localizationKey: "Verification_Footer")
    }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = SileoTableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.textColor = .sileoLabel
        cell.detailTextLabel?.textColor = .sileoLabel
        cell.detailTextLabel?.numberOfLines = 3
        if indexPath.section == 0 {
            if indexPath.row == 0 {
                let state = KernelRWBridge.shared.state
                cell.textLabel?.text = String(localizationKey: "Kernel_RW")
                cell.detailTextLabel?.text = state.title + (state == .ready ? String(format: " · base 0x%llx", KernelRWBridge.shared.kernelBase) : "")
            } else if indexPath.row == 1 {
                let state = RemoteCallBridge.shared.state
                cell.textLabel?.text = String(localizationKey: "RemoteCall")
                cell.detailTextLabel?.text = state.title + (RemoteCallBridge.shared.sessionPID > 0 ? " · SpringBoard pid \(RemoteCallBridge.shared.sessionPID)" : "")
            } else if indexPath.row == 2 {
                let count = compatMain { AppModel.shared.installed.filter { $0.enabled && $0.manifest.runtime == .javascript }.count }
                cell.textLabel?.text = String(localizationKey: "JavaScript_Runtime")
                cell.detailTextLabel?.text = "\(count) enabled JS tweak(s) · JavaScriptCore + real RemoteCall bridge"
            } else {
                let k = KernelRWBridge.shared
                cell.textLabel?.text = String(localizationKey: "Signed_Profile")
                cell.detailTextLabel?.text = (k.profileSigned ? "Loaded" : "Unavailable") + " · \(k.machine.isEmpty ? "unknown" : k.machine) / \(k.build.isEmpty ? "unknown" : k.build)"
            }
            cell.selectionStyle = .none
        } else if indexPath.section == 1 {
            let labels = [String(localizationKey: "Refresh_Profile"), String(localizationKey: "Initialize_Kernel"), String(localizationKey: "Connect_RemoteCall"), String(localizationKey: "Refresh_Diagnostics"), String(localizationKey: "Respring")]
            cell.textLabel?.text = labels[indexPath.row]
            cell.detailTextLabel?.text = indexPath.row == 4 ? String(localizationKey: "Respring_Footer") : nil
            cell.accessoryType = indexPath.row == 3 ? .none : .disclosureIndicator
        } else {
            if indexPath.row == 0 {
                cell.textLabel?.text = String(localizationKey: "Run_Diagnostics")
                cell.detailTextLabel?.text = String(localizationKey: "Diagnostics_Footer")
                cell.accessoryType = .disclosureIndicator
            } else {
                let checks = compatMain { DiagnosticsCenter.shared.snapshot.checks }
                let c = checks[indexPath.row - 1]
                cell.textLabel?.text = c.title
                cell.detailTextLabel?.text = "[\(c.level.title)] \(c.summary)\n\(c.detail)"
            }
        }
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 1 {
            switch indexPath.row {
            case 0: Task { @MainActor in await AppModel.shared.refreshSignedProfile(); self.tableView.reloadData() }
            case 1:
                if KernelRWBridge.shared.state == .ready {
                    let alert = UIAlertController(title: String(localizationKey: "Kernel_RW_Already_Running"),
                                                  message: String(localizationKey: "Kernel_RW_Already_Running_Message"),
                                                  preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK", style: .cancel))
                    present(alert, animated: true)
                } else {
                    confirm(String(localizationKey: "Initialize_Kernel?"), String(localizationKey: "Initialize_Kernel_Message")) { Task { @MainActor in await AppModel.shared.initializeKernel(); self.tableView.reloadData() } }
                }
            case 2:
                let state = RemoteCallBridge.shared.state
                if state == .connected {
                    let sheet = UIAlertController(title: String(localizationKey: "RemoteCall"), message: String(format: String(localizationKey: "RemoteCall_Message"), RemoteCallBridge.shared.sessionPID), preferredStyle: .actionSheet)
                    sheet.addAction(UIAlertAction(title: String(localizationKey: "Health_Check"), style: .default) { _ in Task { @MainActor in _ = await RemoteCallBridge.shared.healthCheck(); await AppModel.shared.refreshDiagnostics(verifyRemote: false); self.tableView.reloadData() } })
                    sheet.addAction(UIAlertAction(title: String(localizationKey: "Recover_Connection"), style: .default) { _ in Task { @MainActor in await AppModel.shared.recoverRemote(); self.tableView.reloadData() } })
                    sheet.addAction(UIAlertAction(title: String(localizationKey: "Disconnect"), style: .destructive) { _ in Task { @MainActor in await AppModel.shared.disconnectRemote(); self.tableView.reloadData() } })
                    sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                    present(sheet, animated: true)
                } else if state == .initializing {
                    let alert = UIAlertController(title: String(localizationKey: "RemoteCall_Is_Starting"),
                                                  message: String(localizationKey: "RemoteCall_Is_Starting_Message"),
                                                  preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK", style: .cancel))
                    present(alert, animated: true)
                } else {
                    Task { @MainActor in _ = await AppModel.shared.connectRemote(); self.tableView.reloadData() }
                }
            case 3: Task { @MainActor in await AppModel.shared.refreshDiagnostics(verifyRemote: true); self.tableView.reloadData() }
            case 4: confirm(String(localizationKey: "Respring_SpringBoard?"), String(localizationKey: "Respring_Message")) {
                Task { @MainActor in
                    let ok = await AppModel.shared.performConfirmedRespring()
                    if ok {
                        let vc = SileoRespringViewController()
                        vc.modalPresentationStyle = .fullScreen
                        self.present(vc, animated: false)
                    }
                    self.tableView.reloadData()
                }
            }
            default: break
            }
        } else if indexPath.section == 2 && indexPath.row == 0 {
            Task { @MainActor in await AppModel.shared.refreshDiagnostics(verifyRemote: true); self.tableView.reloadData() }
        }
    }
    private func confirm(_ title: String, _ message: String, action: @escaping () -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Continue", style: .destructive) { _ in action() })
        present(alert, animated: true)
    }
}

final class SileoRespringViewController: UIViewController {
    private let webView = WKWebView()
    override func loadView() { view = webView }
    override func viewDidLoad() {
        super.viewDidLoad()
        webView.backgroundColor = .black
        webView.loadHTMLString(respringdoc, baseURL: nil)
    }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
}

final class SileoLogsViewController: SileoTableViewController, UISearchResultsUpdating {
    private var entries: [LogEntry] = []
    private var filter = ""
    private var level: LogLevel?
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Logs"
        tableView.backgroundColor = .sileoBackgroundColor
        tableView.separatorColor = .sileoSeparatorColor
        let search = UISearchController(searchResultsController: nil)
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = false
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(image: UIImage(systemName: "square.and.arrow.up"), style: .plain, target: self, action: #selector(exportLogs)),
            UIBarButtonItem(image: UIImage(systemName: "ellipsis.circle"), style: .plain, target: self, action: #selector(showFilters))
        ]
        load()
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); load() }
    private func load() {
        let all = compatMain { AppLog.shared.entries }
        entries = all.filter { e in
            (level == nil || e.level == level) && (filter.isEmpty || e.message.localizedCaseInsensitiveContains(filter) || (e.detail ?? "").localizedCaseInsensitiveContains(filter))
        }
        tableView.reloadData()
    }
    func updateSearchResults(for searchController: UISearchController) { filter = searchController.searchBar.text ?? ""; load() }
    @objc private func showFilters() {
        let sheet = UIAlertController(title: "Log Level", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "All", style: .default) { _ in self.level = nil; self.load() })
        for l in LogLevel.allCases { sheet.addAction(UIAlertAction(title: l.title, style: .default) { _ in self.level = l; self.load() }) }
        sheet.addAction(UIAlertAction(title: "Clear Logs", style: .destructive) { _ in Task { @MainActor in AppLog.shared.clear(); self.load() } })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(sheet, animated: true)
    }
    @objc private func exportLogs() {
        let url = compatMain { try? AppLog.shared.exportURL() }
        guard let url else { return }
        let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        present(vc, animated: true)
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { entries.count }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = SileoTableViewCell(style: .subtitle, reuseIdentifier: nil)
        let e = entries[indexPath.row]
        cell.textLabel?.text = e.message
        cell.textLabel?.textColor = .sileoLabel
        cell.detailTextLabel?.text = "\(e.date.logTimestamp) · \(e.level.title) · \(e.category.title)"
        cell.detailTextLabel?.textColor = .sileoLabel
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let e = entries[indexPath.row]
        let alert = UIAlertController(title: e.message, message: "\(e.date.shortDateTime) · \(e.level.title) · \(e.category.title)\n\n\(e.detail ?? "No additional details")", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .cancel))
        present(alert, animated: true)
    }
}

final class SileoSecurityPolicyViewController: SileoTableViewController {
    private let rows: [(String, String, WritableKeyPath<AppSettings, Bool>)] = [
        ("Runtime simulation before install", "Execute JavaScript in a mocked JavaScriptCore sandbox with no RemoteCall/libkrw/VFS binding and a cooperative step limit.", \AppSettings.runRuntimeSimulation),
        ("Refresh sources on launch", "Revalidate enabled indexes after startup.", \AppSettings.refreshSourcesOnLaunch)
    ]
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Install Policy"
        tableView.backgroundColor = .sileoBackgroundColor
        tableView.separatorColor = .sileoSeparatorColor
    }
    override func numberOfSections(in tableView: UITableView) -> Int { 2 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? rows.count : 1 }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { section == 0 ? "Sileo-lite Security" : "Trust Rules" }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? { section == 0 ? "Critical verification failures and Blocked packages can never be installed. Static analysis is not an antivirus." : "Verified requires a valid Ed25519 repository signature plus matching SHA-256. Trusted is HTTPS with a matching pinned index. No known repository name upgrades trust." }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 1 {
            let cell = SileoTableViewCell(style: .subtitle, reuseIdentifier: nil)
            cell.textLabel?.text = "Install policy: open"
            cell.detailTextLabel?.text = "Unknown and Suspicious .deb packages install without an override. Critical/Blocked findings stay blocked."
            cell.detailTextLabel?.numberOfLines = 2
            cell.selectionStyle = .none
            return cell
        }
        let item = rows[indexPath.row]
        let cell = SileoTableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.text = item.0
        cell.detailTextLabel?.text = item.1
        cell.detailTextLabel?.numberOfLines = 0
        let sw = UISwitch()
        sw.isOn = SettingsStore.shared.settings[keyPath: item.2]
        sw.tag = indexPath.row
        sw.addTarget(self, action: #selector(toggled(_:)), for: .valueChanged)
        cell.accessoryView = sw
        return cell
    }
    @objc private func toggled(_ sender: UISwitch) {
        let key = rows[sender.tag].2
        SettingsStore.shared.settings[keyPath: key] = sender.isOn
        tableView.reloadData()
    }
}

final class SileoLitePackageOptionsController: SileoTableViewController {
    let packageID: String
    private var installed: InstalledPackage? { compatMain { AppModel.shared.installedPackage(for: packageID) } }
    private var runtimeCancellables = Set<AnyCancellable>()
    private var runtimeRefreshScheduled = false
    private var runtimeReady: Bool {
        KernelRWBridge.shared.state == .ready && RemoteCallBridge.shared.state == .connected
    }
    init(packageID: String) { self.packageID = packageID; super.init(style: .grouped) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Sileo-lite Options"
        tableView.backgroundColor = .sileoBackgroundColor
        tableView.separatorColor = .sileoSeparatorColor
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: PackageListManager.reloadNotification, object: nil)
        KernelRWBridge.shared.objectWillChange.receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.scheduleRuntimeRefresh() }.store(in: &runtimeCancellables)
        RemoteCallBridge.shared.objectWillChange.receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.scheduleRuntimeRefresh() }.store(in: &runtimeCancellables)
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); tableView.reloadData() }
    @objc private func reload() { DispatchQueue.main.async { self.tableView.reloadData() } }
    private func scheduleRuntimeRefresh() {
        guard !runtimeRefreshScheduled else { return }
        runtimeRefreshScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            self.runtimeRefreshScheduled = false
            guard self.isViewLoaded else { return }
            self.tableView.reloadSections(IndexSet(integer: 0), with: .none)
        }
    }
    override func numberOfSections(in tableView: UITableView) -> Int { 3 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if section == 0 { return 1 }
        if section == 1 { return installed?.manifest.runtime == .javascript ? 3 : 1 }
        return 1
    }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["Runtime", "Configuration", "Security Report"][section]
    }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = SileoTableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.textColor = .sileoLabel; cell.detailTextLabel?.textColor = .sileoLabel
        if indexPath.section == 0 {
            if let inst = installed {
                if inst.manifest.runtime == .javascript {
                    if inst.manifest.activation == .action {
                        cell.textLabel?.text = "Run One-Shot Action"
                        cell.detailTextLabel?.text = "Execute once through JavaScriptCore → SpringBoard RemoteCall. The engine is released afterwards."
                        cell.accessoryType = .disclosureIndicator
                        cell.selectionStyle = .default
                    } else {
                        let state = TweakRuntimeManager.shared.state(for: packageID, manifest: inst.manifest)
                        cell.textLabel?.text = "Enabled"
                        cell.detailTextLabel?.text = state.title + (runtimeReady
                            ? " · runs only while Sileo-lite is active with live RemoteCall"
                            : " · RemoteCall is inactive; start Runtime to toggle")
                        let sw = UISwitch()
                        sw.isOn = inst.enabled
                        sw.isEnabled = runtimeReady && !AppModel.shared.isApplying
                        sw.addTarget(self, action: #selector(toggleRuntime(_:)), for: .valueChanged)
                        cell.accessoryView = sw
                        cell.selectionStyle = .none
                    }
                } else {
                    cell.textLabel?.text = inst.manifest.runtime.title; cell.detailTextLabel?.text = inst.manifest.runtime.installSupport; cell.detailTextLabel?.numberOfLines = 0; cell.selectionStyle = .none
                }
            }
        } else if indexPath.section == 1 {
            if installed?.manifest.runtime == .javascript {
                if indexPath.row == 0 {
                    cell.textLabel?.text = "Configure Parameters"; cell.accessoryType = .disclosureIndicator
                    let count = installed?.manifest.config.count ?? 0
                    let inferred = installed?.manifest.config.contains { !($0.warning ?? "").isEmpty } ?? false
                    cell.detailTextLabel?.text = "\(count) configurable field(s)" + (inferred ? " · WARNING: parsed from JS @param" : "")
                }
                else if indexPath.row == 1 { cell.textLabel?.text = "Save / Reset Configuration"; cell.accessoryType = .disclosureIndicator }
                else { cell.textLabel?.text = "Configuration is app-local"; cell.detailTextLabel?.text = "Values are validated and injected when the tweak starts."; cell.selectionStyle = .none; cell.detailTextLabel?.numberOfLines = 0 }
            } else { cell.textLabel?.text = "No runtime configuration"; cell.selectionStyle = .none }
        } else {
            cell.textLabel?.text = "View Verification & Static Analysis"; cell.accessoryType = .disclosureIndicator
            cell.detailTextLabel?.text = installed.map { "\($0.security.trust.title) · Security \($0.security.securityScore)/100 · Compatibility \($0.security.compatibilityScore)/100" }
        }
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0, let inst = installed, inst.manifest.activation == .action {
            guard KernelRWBridge.shared.state == .ready,
                  RemoteCallBridge.shared.state == .connected else {
                let alert = UIAlertController(title: "Runtime Not Ready",
                                              message: "Start Kernel R/W + RemoteCall from the Runtime section of the profile menu, then run this action again.",
                                              preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .cancel))
                present(alert, animated: true)
                return
            }
            Task { @MainActor in
                let ok = await AppModel.shared.runAction(for: inst)
                if !ok {
                    let alert = UIAlertController(title: "Could Not Run Action",
                                                  message: AppModel.shared.errorMessage ?? "The action failed.",
                                                  preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK", style: .cancel))
                    self.present(alert, animated: true)
                }
                self.tableView.reloadData()
            }
        } else if indexPath.section == 1 && installed?.manifest.runtime == .javascript {
            if indexPath.row == 0 { navigationController?.pushViewController(SileoConfigViewController(packageID: packageID), animated: true) }
            if indexPath.row == 1 { showConfigActions() }
        } else if indexPath.section == 2 {
            navigationController?.pushViewController(SileoSecurityReportViewController(packageID: packageID), animated: true)
        }
    }
    @objc private func toggleRuntime(_ sender: UISwitch) {
        guard let inst = installed else { return }
        guard runtimeReady else {
            sender.setOn(inst.enabled, animated: true)
            tableView.reloadSections(IndexSet(integer: 0), with: .none)
            return
        }
        sender.isEnabled = false
        Task { @MainActor in
            _ = await AppModel.shared.setEnabled(sender.isOn, for: inst)
            sender.isEnabled = true
            PackageListManager.shared.installChange()
            self.tableView.reloadData()
        }
    }
    private func showConfigActions() {
        guard let inst = installed else { return }
        let sheet = UIAlertController(title: "Configuration", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Reset to Defaults", style: .destructive) { _ in Task { @MainActor in _ = await AppModel.shared.resetConfiguration(for: inst); self.tableView.reloadData() } })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(sheet, animated: true)
    }
}

final class SileoConfigViewController: SileoTableViewController, UITextFieldDelegate, UIDocumentPickerDelegate {
    let packageID: String
    private var record: InstalledPackage? { compatMain { AppModel.shared.installedPackage(for: packageID) } }
    private var draft: [String: String] = [:]
    private var fields: [ConfigField] = []
    private var pendingImageKey: String?
    private var liveApplyTask: Task<Void, Never>?
    private var liveApplyRevision = 0
    init(packageID: String) { self.packageID = packageID; super.init(style: .grouped) }
    required init?(coder: NSCoder) { fatalError() }
    deinit { liveApplyTask?.cancel() }
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Configure"
        tableView.backgroundColor = .sileoBackgroundColor
        tableView.separatorColor = .sileoSeparatorColor
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Save", style: .done, target: self, action: #selector(save))
        reloadDraft()
    }
    private func reloadDraft() {
        guard let r = compatMain({ AppModel.shared.installedPackage(for: packageID) }) else { return }
        fields = r.manifest.config; draft = r.configuration
        tableView.reloadData()
    }
    private func update(_ key: String, _ value: String) {
        draft[key] = value
        navigationItem.rightBarButtonItem?.isEnabled = draft != record?.configuration
    }
    @objc private func save() {
        liveApplyTask?.cancel()
        liveApplyRevision += 1
        guard let inst = compatMain({ AppModel.shared.installedPackage(for: packageID) }) else { return }
        Task { @MainActor in
            let ok = await AppModel.shared.saveConfiguration(self.draft, for: inst)
            if ok { self.navigationController?.popViewController(animated: true) }
            else if let error = AppModel.shared.errorMessage {
                let alert = UIAlertController(title: "Configuration Error", message: error, preferredStyle: .alert); alert.addAction(UIAlertAction(title: "OK", style: .cancel)); self.present(alert, animated: true)
            }
        }
    }

    /// Sliders apply to the running tweak while dragging: debounce briefly so
    /// a continuous drag does not restart/apply on every pixel, then save the
    /// latest draft without leaving the screen. The Save button still works
    /// for explicit validation/pop navigation.
    private func scheduleLiveApply() {
        liveApplyTask?.cancel()
        liveApplyRevision += 1
        let revision = liveApplyRevision
        let snapshot = draft
        let packageID = self.packageID
        liveApplyTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, let self, self.liveApplyRevision == revision else { return }
            guard let inst = AppModel.shared.installedPackage(for: packageID) else { return }
            let ok = await AppModel.shared.saveConfiguration(snapshot, for: inst)
            if ok, self.liveApplyRevision == revision {
                self.navigationItem.rightBarButtonItem?.isEnabled = self.draft != self.record?.configuration
            }
        }
    }
    override func numberOfSections(in tableView: UITableView) -> Int { 1 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { fields.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        guard fields.contains(where: { !($0.warning ?? "").isEmpty }) else { return nil }
        return "WARNING: Parameters below were parsed from Cyanide-style // @param comments in the JavaScript. Values are injected as JavaScript variables; review the script before changing them."
    }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        var notes = ["Sliders apply live while dragging. Saving restarts the JS tweak if it is currently running and the script has no live preference handler."]
        let warnings = Array(Set(fields.compactMap { $0.warning }.filter { !$0.isEmpty })).sorted()
        notes.append(contentsOf: warnings)
        return notes.joined(separator: "\n\n")
    }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let field = fields[indexPath.row]
        let value = draft[field.key] ?? field.defaultValue
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.backgroundColor = .clear; cell.textLabel?.textColor = .sileoLabel
        cell.textLabel?.text = field.title; cell.detailTextLabel?.textColor = .sileoLabel; cell.selectionStyle = .none
        switch field.type {
        case .toggle:
            let sw = UISwitch(); sw.isOn = value.lowercased() == "true" || value == "1"; sw.tag = indexPath.row
            sw.addTarget(self, action: #selector(toggleChanged(_:)), for: .valueChanged); cell.accessoryView = sw
        case .slider:
            let slider = UISlider(); slider.minimumValue = Float(field.minimum ?? 0); slider.maximumValue = Float(field.maximum ?? 100); slider.value = Float(value) ?? 0; slider.tag = indexPath.row
            slider.addTarget(self, action: #selector(sliderChanged(_:)), for: .valueChanged); slider.frame = CGRect(x: 0, y: 0, width: 170, height: 32); cell.accessoryView = slider
            cell.detailTextLabel?.text = value
        case .picker:
            let button = UIButton(type: .system); button.setTitle(value + " ▾", for: .normal); button.tag = indexPath.row; button.showsMenuAsPrimaryAction = true
            button.menu = UIMenu(children: (field.options ?? []).map { option in UIAction(title: option, state: option == value ? .on : .off) { [weak self] _ in self?.update(field.key, option); self?.tableView.reloadData() } })
            cell.accessoryView = button
        case .color:
            let well = UIColorWell(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
            well.selectedColor = UIColor(css: value) ?? .systemBlue
            well.supportsAlpha = false
            well.tag = indexPath.row
            well.accessibilityIdentifier = "config-color-\(field.key)"
            well.addTarget(self, action: #selector(colorChanged(_:)), for: .valueChanged)
            cell.accessoryView = well
            cell.detailTextLabel?.text = value
        case .image:
            cell.selectionStyle = .default
            cell.accessoryType = .disclosureIndicator
            cell.accessibilityIdentifier = "config-image-\(field.key)"
            cell.accessibilityTraits.insert(.button)
            cell.detailTextLabel?.text = value.isEmpty ? "Built-in Sileo icon" : "Custom PNG · normalized 512×512"
        case .text, .number:
            let tf = UITextField(frame: CGRect(x: 0, y: 0, width: 170, height: 34)); tf.text = value; tf.textAlignment = .right; tf.tag = indexPath.row; tf.delegate = self; tf.keyboardType = field.type == .number ? .decimalPad : .default; tf.autocorrectionType = .no; tf.autocapitalizationType = .none; tf.textColor = .sileoLabel; tf.addTarget(self, action: #selector(textChanged(_:)), for: .editingChanged); cell.accessoryView = tf
        }
        return cell
    }
    @objc private func toggleChanged(_ sw: UISwitch) { update(fields[sw.tag].key, sw.isOn ? "true" : "false") }
    @objc private func colorChanged(_ well: UIColorWell) {
        guard well.tag >= 0, well.tag < fields.count, let color = well.selectedColor else { return }
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        if color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            let hex = String(format: "#%02X%02X%02X", Int(round(red * 255)), Int(round(green * 255)), Int(round(blue * 255)))
            update(fields[well.tag].key, hex)
            if let cell = well.superview?.superview as? UITableViewCell {
                cell.detailTextLabel?.text = hex
            }
        }
    }
    @objc private func sliderChanged(_ s: UISlider) {
        let v = String(format: "%.2f", s.value); let field = fields[s.tag]; update(field.key, v)
        if let cell = tableView.cellForRow(at: IndexPath(row: s.tag, section: 0)) {
            cell.detailTextLabel?.text = v
        }
        scheduleLiveApply()
    }
    @objc private func textChanged(_ tf: UITextField) { update(fields[tf.tag].key, tf.text ?? "") }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.row >= 0, indexPath.row < fields.count else { return }
        let field = fields[indexPath.row]
        guard field.type == .image else { return }
        let value = draft[field.key] ?? field.defaultValue
        if value.isEmpty {
            chooseImage(for: field)
            return
        }
        let sheet = UIAlertController(
            title: field.title,
            message: "PNG is normalized to a 512×512 square. The tweak's own size setting controls the on-screen size.",
            preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Change PNG…", style: .default) { [weak self] _ in
            self?.chooseImage(for: field)
        })
        sheet.addAction(UIAlertAction(title: "Use Built-in", style: .destructive) { [weak self] _ in
            self?.update(field.key, "")
            self?.tableView.reloadData()
        })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = tableView
            popover.sourceRect = tableView.rectForRow(at: indexPath)
        }
        present(sheet, animated: true)
    }

    private func chooseImage(for field: ConfigField) {
        pendingImageKey = field.key
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.png], asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        DispatchQueue.main.async { [weak self] in
            self?.present(picker, animated: true)
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        pendingImageKey = nil
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let key = pendingImageKey, let url = urls.first else {
            pendingImageKey = nil
            return
        }
        pendingImageKey = nil
        let packageID = self.packageID
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let storedPath = try SileoImageStorage.importPNG(from: url, packageID: packageID, key: key)
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.update(key, storedPath)
                    self.tableView.reloadData()
                }
            } catch {
                DispatchQueue.main.async {
                    guard let self else { return }
                    let alert = UIAlertController(title: "PNG Import Error",
                                                  message: error.localizedDescription,
                                                  preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK", style: .cancel))
                    self.present(alert, animated: true)
                }
            }
        }
    }
}

final class SileoSecurityReportViewController: SileoTableViewController {
    let packageID: String
    init(packageID: String) { self.packageID = packageID; super.init(style: .grouped) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Security & Verification"; tableView.backgroundColor = .sileoBackgroundColor; tableView.separatorColor = .sileoSeparatorColor
    }
    override func numberOfSections(in tableView: UITableView) -> Int { 2 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        guard let r = compatMain({ AppModel.shared.installedPackage(for: packageID) }) else { return 0 }
        return section == 0 ? 8 + r.security.findings.count : r.verification.checks.count
    }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { section == 0 ? "Static Analysis & Sandbox" : "Artifact Verification" }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = SileoTableViewCell(style: .subtitle, reuseIdentifier: nil)
        guard let r = compatMain({ AppModel.shared.installedPackage(for: packageID) }) else { return cell }
        cell.textLabel?.textColor = .sileoLabel; cell.detailTextLabel?.textColor = .sileoLabel; cell.detailTextLabel?.numberOfLines = 0; cell.selectionStyle = .none
        if indexPath.section == 0 {
            if indexPath.row == 0 { cell.textLabel?.text = "Trust: \(r.security.trust.title)"; cell.detailTextLabel?.text = r.security.trustRationale }
            else if indexPath.row == 1 { cell.textLabel?.text = "Security \(r.security.securityScore)/100 · Compatibility \(r.security.compatibilityScore)/100"; cell.detailTextLabel?.text = r.security.summary }
            else if indexPath.row == 2 { cell.textLabel?.text = "Static Analysis: \(r.security.staticStatus)"; cell.detailTextLabel?.text = "Confidence: \(r.security.confidence.title)" }
            else if indexPath.row == 3 { cell.textLabel?.text = "Kernel Risk: \(r.security.kernelRisk.title)"; cell.detailTextLabel?.text = "Potential respring: \(r.security.potentialRespring.title)" }
            else if indexPath.row == 4 { cell.textLabel?.text = "Detected APIs"; cell.detailTextLabel?.text = r.security.detectedAPIs.isEmpty ? "None detected" : r.security.detectedAPIs.joined(separator: ", ") }
            else if indexPath.row == 5 { cell.textLabel?.text = "Required capabilities"; cell.detailTextLabel?.text = r.security.requiredPermissions.isEmpty ? "None" : r.security.requiredPermissions.joined(separator: ", ") }
            else if indexPath.row == 6 { cell.textLabel?.text = "Sandbox simulation"; cell.detailTextLabel?.text = r.security.runtimeSimulation.map { "\($0.status) · \($0.apiCalls.values.reduce(0, +)) mock calls\n\($0.isolationNote)" } ?? "Not run" }
            else if indexPath.row == 7 { cell.textLabel?.text = "Runtime errors / warnings"; cell.detailTextLabel?.text = ((r.security.runtimeSimulation?.errors ?? []) + (r.security.runtimeSimulation?.warnings ?? [])).joined(separator: "\n").urldecodedNonEmpty ?? "None reported" }
            else {
                let f = r.security.findings[indexPath.row - 8]; cell.textLabel?.text = "[\(f.severity.title)] \(f.title)"; cell.detailTextLabel?.text = f.detail + (f.evidence.map { "\n\($0)" } ?? "") + (f.line.map { " (line \($0))" } ?? "")
            }
        } else {
            let c = r.verification.checks[indexPath.row]; cell.textLabel?.text = "[\(c.status.rawValue)] \(c.title)"; cell.detailTextLabel?.text = c.detail
        }
        return cell
    }
}

private extension String {
    var urldecodedNonEmpty: String { isEmpty ? "None reported" : self }
}

final class SileoInspectionViewController: SileoTableViewController {
    let packageID: String
    private var record: PackageRecord?
    private var inspection: PackageInspection?
    private var errorText: String?
    private var loading = true
    init(packageID: String) { self.packageID = packageID; super.init(style: .grouped) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad(); title = "Security & Sandbox"; tableView.backgroundColor = .sileoBackgroundColor; tableView.separatorColor = .sileoSeparatorColor
        guard let record = compatMain({ AppModel.shared.bestRecord(for: self.packageID) }) else { errorText = "This package is not present in the connected indexes."; loading = false; return }
        self.record = record
        Task { @MainActor in
            switch await AppModel.shared.inspect(record) {
            case .success(let value): self.inspection = value
            case .failure(let error): self.errorText = error.localizedDescription
            }
            self.loading = false; self.tableView.reloadData()
        }
    }
    override func numberOfSections(in tableView: UITableView) -> Int { inspection == nil ? 1 : 2 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if loading { return 1 }
        guard let i = inspection else { return 1 }
        return section == 0 ? 10 + i.security.findings.count : i.verification.checks.count
    }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { section == 0 ? "Static Analysis & Mocked Sandbox" : "Artifact Verification" }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        section == 0 ? "Inspection has no live RemoteCall, libkrw, VFS or filesystem access. Scores are risk assessments, not proof of safety or kernel-panic predictions." : nil
    }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = SileoTableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.textColor = .sileoLabel; cell.detailTextLabel?.textColor = .sileoLabel; cell.detailTextLabel?.numberOfLines = 0; cell.selectionStyle = .none
        if loading { cell.textLabel?.text = "Verifying and analyzing…"; cell.detailTextLabel?.text = "SHA-256, archive structure, manifest, signature, Esprima AST and mocked runtime simulation."; return cell }
        if let errorText { cell.textLabel?.text = "Inspection Failed"; cell.detailTextLabel?.text = errorText; return cell }
        guard let i = inspection else { return cell }
        if indexPath.section == 0 {
            let s = i.security
            if indexPath.row == 0 { cell.textLabel?.text = "\(i.package.name) \(i.package.version)"; cell.detailTextLabel?.text = "Repository: \(i.package.sourceName)\nTrust: \(i.trust.title)" }
            else if indexPath.row == 1 { cell.textLabel?.text = "Security \(s.securityScore)/100 · Compatibility \(s.compatibilityScore)/100"; cell.detailTextLabel?.text = s.summary }
            else if indexPath.row == 2 { cell.textLabel?.text = "Static analysis: \(s.staticStatus)"; cell.detailTextLabel?.text = "Confidence: \(s.confidence.title) · \(i.verification.manifest?.runtime.title ?? "Unknown runtime")" }
            else if indexPath.row == 3 { cell.textLabel?.text = "Kernel risk: \(s.kernelRisk.title)"; cell.detailTextLabel?.text = "Potential respring: \(s.potentialRespring.title)" }
            else if indexPath.row == 4 { cell.textLabel?.text = "Detected bridge APIs"; cell.detailTextLabel?.text = s.detectedAPIs.isEmpty ? "None" : s.detectedAPIs.joined(separator: ", ") }
            else if indexPath.row == 5 { cell.textLabel?.text = "Requested capabilities"; cell.detailTextLabel?.text = s.requiredPermissions.isEmpty ? "None" : s.requiredPermissions.joined(separator: ", ") }
            else if indexPath.row == 6 { cell.textLabel?.text = "Sandbox simulation"; cell.detailTextLabel?.text = s.runtimeSimulation.map { "\($0.status) in \($0.durationMilliseconds) ms · \($0.apiCalls.values.reduce(0, +)) mock calls · \($0.timersCreated) timers\n\($0.isolationNote)" } ?? "Not run (JS entry point missing or simulation disabled)" }
            else if indexPath.row == 7 { cell.textLabel?.text = "Runtime errors"; cell.detailTextLabel?.text = (s.runtimeSimulation?.errors.joined(separator: "\n")).flatMap { $0.isEmpty ? nil : $0 } ?? "None" }
            else if indexPath.row == 8 { cell.textLabel?.text = "Trust rationale"; cell.detailTextLabel?.text = s.trustRationale }
            else if indexPath.row == 9 { cell.textLabel?.text = "Manifest"; cell.detailTextLabel?.text = i.verification.manifest.map { "ID \($0.id) · version \($0.version) · \($0.config.count) config field(s)" } ?? "Unavailable" }
            else { let f = s.findings[indexPath.row - 10]; cell.textLabel?.text = "[\(f.severity.title)] \(f.title)"; cell.detailTextLabel?.text = f.detail + (f.line.map { " (line \($0))" } ?? "") + (f.evidence.map { "\n\($0)" } ?? "") }
        } else {
            let c = i.verification.checks[indexPath.row]; cell.textLabel?.text = "[\(c.status.rawValue)] \(c.title)"; cell.detailTextLabel?.text = c.detail
        }
        return cell
    }
}
