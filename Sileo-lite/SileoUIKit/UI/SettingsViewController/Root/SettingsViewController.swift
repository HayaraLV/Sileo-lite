//
//  SettingsViewController.swift
//  Sileo
//
//  Created by Skitty on 1/26/20.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import Alderis
import UIKit
import Evander
import Combine

class SettingsViewController: BaseSettingsViewController, ThemeSelected {
    private var authenticatedProviders: [PaymentProvider] = Array()
    private var unauthenticatedProviders: [PaymentProvider] = Array()
    private var hasLoadedOnce: Bool = false
    private var observer: Any?
    public var themeExpanded = false
    private var tweakCancellables = Set<AnyCancellable>()
    private var settingsStartingRuntime = false
    private var runtimeRefreshScheduled = false
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }
    
    override init(style: UITableView.Style) {
        super.init(style: style)
    }
    
    deinit {
        guard let obs = observer else { return }
        NotificationCenter.default.removeObserver(obs)
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        authenticatedProviders = Array()
        unauthenticatedProviders = Array()
        self.loadProviders()
        
        self.title = "Sileo-lite"
        
        headerView = SettingsIconHeaderView()
        
        observer = NotificationCenter.default.addObserver(forName: NSNotification.Name(rawValue: PaymentProvider.listUpdateNotificationName),
                                                          object: nil,
                                                          queue: OperationQueue.main) { _ in
            self.loadProviders()
        }
        
        weak var weakSelf = self
        NotificationCenter.default.addObserver(weakSelf as Any,
                                               selector: #selector(updateSileoColors),
                                               name: SileoThemeManager.sileoChangedThemeNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(weakSelf as Any,
                                               selector: #selector(developerModeDidChange),
                                               name: Notification.Name("DeveloperMode"),
                                               object: nil)
        observeTweakRuntime()
    }
    
    override func updateSileoColors() {
        super.updateSileoColors()
        tableView.reloadData()
    }

    @objc private func developerModeDidChange() {
        DispatchQueue.main.async { [weak self] in
            self?.tableView?.reloadSections(IndexSet(integer: 3), with: .none)
        }
    }

    private var appVersionBuild: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (build \(build))"
    }

    private func copyDeveloperDiagnostics() {
        let info = Bundle.main.infoDictionary
        let kernel = KernelRWBridge.shared
        let remote = RemoteCallBridge.shared
        let snapshotCount = ((try? FileManager.default.contentsOfDirectory(atPath: AppPaths.snapshotsRoot.path)) ?? []).count
        let report = [
            "Sileo-lite \(appVersionBuild)",
            "Bundle: \(Bundle.main.bundleIdentifier ?? "?")",
            "Device: \(UIDevice.current.model) · iOS \(UIDevice.current.systemVersion)",
            "Profile: \(kernel.machine.isEmpty ? "?" : kernel.machine) / \(kernel.build.isEmpty ? "?" : kernel.build)",
            "Kernel R/W: \(kernel.state.title)",
            "RemoteCall: \(remote.state.title)",
            "Sources: \(AppModel.shared.sources.count)",
            "Installed packages: \(AppModel.shared.installed.count)",
            "Queued actions: \(AppModel.shared.queue.count)",
            "Snapshots: \(snapshotCount)"
        ].joined(separator: "\n")
        UIPasteboard.general.string = report
        let alert = UIAlertController(title: "Developer Diagnostics Copied", message: report, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .cancel))
        present(alert, animated: true)
    }

    func loadProviders() {
        PaymentManager.shared.getAllPaymentProviders { providers in
            self.hasLoadedOnce = true
            
            self.authenticatedProviders = Array()
            self.unauthenticatedProviders = Array()

            for provider in providers {
                if provider.isAuthenticated {
                    self.authenticatedProviders.append(provider)
                } else {
                    self.unauthenticatedProviders.append(provider)
                }
            }
            
            DispatchQueue.main.async {
                self.tableView.reloadSections(IndexSet(integersIn: 0...0), with: UITableView.RowAnimation.automatic)
            }
        }
    }
}

extension SettingsViewController { // UITableViewDataSource
    override func numberOfSections(in tableView: UITableView) -> Int {
        6
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: // Payment Providers section
            return authenticatedProviders.count + unauthenticatedProviders.count + (hasLoadedOnce ? 0 : 1)
        case 1: // Themes
            return 5
        case 2: // Settings
            return 4
        case 3: // Sileo-lite
            return 5 + (UserDefaults.standard.bool(forKey: "DeveloperMode") ? 1 : 0)
        case 4: // Runtime
            return 4
        case 5: // About
            return 5
        default:
            return 0
        }
    }
    
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch indexPath.section {
        case 0: // Payment Providers section
            if indexPath.row < authenticatedProviders.count {
                // Authenticated Provider
                let style = UITableViewCell.CellStyle.subtitle
                let id = "PaymentProviderCellIdentifier"
                let cellClass = PaymentProviderTableViewCell.self
                let cell = self.reusableCell(withStyle: style, reuseIdentifier: id, cellClass: cellClass) as? PaymentProviderTableViewCell
                cell?.isAuthenticated = true
                cell?.provider = authenticatedProviders[indexPath.row]
                return cell ?? UITableViewCell()
            } else if indexPath.row - authenticatedProviders.count < unauthenticatedProviders.count {
                // Unauthenticated Provider
                let style = UITableViewCell.CellStyle.subtitle
                let id = "PaymentProviderCellIdentifier"
                let cellClass = PaymentProviderTableViewCell.self
                let cell = self.reusableCell(withStyle: style, reuseIdentifier: id, cellClass: cellClass) as? PaymentProviderTableViewCell
                cell?.provider = unauthenticatedProviders[indexPath.row - authenticatedProviders.count]
                return cell ?? UITableViewCell()
            } else if !hasLoadedOnce && (indexPath.row - authenticatedProviders.count - unauthenticatedProviders.count) == 0 {
                let style = UITableViewCell.CellStyle.subtitle
                let id = "LoadingCellIdentifier"
                let cellClass = SettingsLoadingTableViewCell.self
                return self.reusableCell(withStyle: style, reuseIdentifier: id, cellClass: cellClass)
            }
            return UITableViewCell()
        case 1: // Translation Credit Section OR Settings section
            switch indexPath.row {
            case 0:
                let cell = ThemePickerCell(style: .default, reuseIdentifier: "SettingsCellIdentifier")
                cell.values = SileoThemeManager.shared.themeList.map({ $0.name })
                cell.pickerView.selectRow(cell.values.firstIndex(of: SileoThemeManager.shared.currentTheme.name) ?? 0, inComponent: 0, animated: false)
                cell.callback = self
                cell.title.text = String(localizationKey: "Theme")
                cell.subtitle.text = cell.values[cell.pickerView.selectedRow(inComponent: 0)]
                cell.backgroundColor = .clear
                cell.title.textColor = .tintColor
                cell.subtitle.textColor = .tintColor
                return cell
            case 1:
                let cell = SettingsColorTableViewCell()
                cell.textLabel?.text = String(localizationKey: "Tint_Color")
                return cell
            case 2:
                let cell = self.reusableCell(withStyle: .default, reuseIdentifier: "ResetTintCellIdentifier")
                cell.textLabel?.text = String(localizationKey: "Reset_Tint_Color")
                return cell
            case 3:
                let cell = self.reusableCell(withStyle: .default, reuseIdentifier: "AltIconCell")
                cell.textLabel?.text = String(localizationKey: "Alternate_Icon_Title")
                cell.accessoryType = .disclosureIndicator
                return cell
            case 4:
                let cell = self.reusableCell(withStyle: .default, reuseIdentifier: "CreateTheme")
                cell.textLabel?.text = String(localizationKey: "Manage_Themes")
                cell.accessoryType = .disclosureIndicator
                return cell
            default:
                fatalError("You done goofed")
            }
        case 2:
            let cell = SettingsSwitchTableViewCell()
            switch indexPath.row {
            case 0:
                cell.amyPogLabel.text = String(localizationKey: "Swipe_Actions")
                cell.fallback = true
                cell.defaultKey = "SwipeSettings"
            case 1:
                cell.amyPogLabel.text = String(localizationKey: "Auto_Complete_Queue")
                cell.defaultKey = "AutoComplete"
            case 2:
                cell.amyPogLabel.text = String(localizationKey: "Show_Search_History")
                cell.defaultKey = "ShowSearchHistory"
                cell.fallback = true
            case 3:
                cell.amyPogLabel.text = String(localizationKey: "Developer_Mode")
                cell.fallback = false
                cell.defaultKey = "DeveloperMode"
                cell.viewControllerForPresentation = self
            default:
                fatalError("You done goofed")
            }
            return cell
        case 3:
            let titles = ["System Console", "Logs", "Security & Install Policy", "Package Queue", "Tweak Activation"]
            if indexPath.row == 4 {
                let cell = self.reusableCell(withStyle: .subtitle, reuseIdentifier: "SileoLiteTweakActivationCellIdentifier")
                cell.textLabel?.text = titles[indexPath.row]
                cell.detailTextLabel?.text = AppModel.shared.preferences.settings.effectiveTweakActivationPolicy.title
                cell.detailTextLabel?.numberOfLines = 2
                cell.accessoryType = .disclosureIndicator
                return cell
            }
            if indexPath.row == 5, UserDefaults.standard.bool(forKey: "DeveloperMode") {
                let cell = self.reusableCell(withStyle: .subtitle, reuseIdentifier: "SileoLiteDeveloperDiagnosticsCellIdentifier")
                cell.textLabel?.text = "Developer Diagnostics"
                cell.detailTextLabel?.text = "Copy build, device, Runtime, package and snapshot report."
                cell.detailTextLabel?.numberOfLines = 2
                cell.accessibilityIdentifier = "settings-developer-diagnostics"
                return cell
            }
            let cell = self.reusableCell(withStyle: .default, reuseIdentifier: "SileoLiteCellIdentifier")
            cell.textLabel?.text = titles[indexPath.row]
            cell.accessoryType = .disclosureIndicator
            return cell
        case 4:
            if indexPath.row == 3 { return autoStartRemoteCallCell() }
            return settingsTweakCell(indexPath)
        case 5:
            switch indexPath.row {
            case 0:
                let cell = self.reusableCell(withStyle: .value1, reuseIdentifier: "CacheSizeIdenitifer")
                cell.textLabel?.text = String(localizationKey: "Cache_Size")
                cell.detailTextLabel?.text = FileManager.default.sizeString(EvanderNetworking._cacheDirectory)
                return cell
            case 1:
                let cell: UITableViewCell = self.reusableCell(withStyle: UITableViewCell.CellStyle.default, reuseIdentifier: "LicenseCellIdentifier")
                cell.textLabel?.text = String(localizationKey: "Sileo_Team")
                cell.accessoryType = UITableViewCell.AccessoryType.disclosureIndicator
                return cell
            case 2:
                let cell: UITableViewCell = self.reusableCell(withStyle: UITableViewCell.CellStyle.default, reuseIdentifier: "LicenseCellIdentifier")
                cell.textLabel?.text = String(localizationKey: "Licenses_Page_Title")
                cell.accessoryType = UITableViewCell.AccessoryType.disclosureIndicator
                return cell
            case 3:
                let cell: UITableViewCell = self.reusableCell(withStyle: UITableViewCell.CellStyle.default, reuseIdentifier: "LicenseCellIdentifier")
                cell.textLabel?.text = String(localizationKey: "Language")
                cell.accessoryType = UITableViewCell.AccessoryType.disclosureIndicator
                return cell
            case 4:
                let cell = self.reusableCell(withStyle: .default, reuseIdentifier: "LicenseCellIdentifier")
                cell.textLabel?.text = String(localizationKey: "Canister_Policy")
                cell.accessoryType = .disclosureIndicator
                return cell
            default:
                fatalError("You done goofed")
            }
        case 6:
            if indexPath.row == 0 {
                let cell = self.reusableCell(withStyle: .value1, reuseIdentifier: "VersionCellIdentifier")
                cell.textLabel?.text = String(localizationKey: "Version")
                if let version = Bundle.main.infoDictionary?[kCFBundleVersionKey as String] as? String {
                    cell.detailTextLabel?.text = version
                }
                return cell
            }
            return UITableViewCell()

        default:
            return UITableViewCell()
        }
    }
        
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        if indexPath.row == 0 && indexPath.section == 1 {
            themeExpanded = !themeExpanded
            tableView.beginUpdates()
            tableView.endUpdates()
        }

        switch indexPath.section {
        case 0: // Payment Providers section
            if indexPath.row < authenticatedProviders.count {
                // Authenticated Provider
                let provider: PaymentProvider = authenticatedProviders[indexPath.row]
                let profileViewController: PaymentProfileViewController = PaymentProfileViewController(provider: provider)
                self.navigationController?.pushViewController(profileViewController, animated: true)
            } else if indexPath.row - authenticatedProviders.count < unauthenticatedProviders.count {
                // Unauthenticated Provider
                let provider: PaymentProvider = unauthenticatedProviders[indexPath.row - authenticatedProviders.count]
                PaymentAuthenticator.shared.authenticate(provider: provider, window: self.view.window) { error, _ in
                    if error != nil {
                        let title: String = String(localizationKey: "Provider_Auth_Fail.Title", type: .error)
                        self.present(PaymentError.alert(for: error, title: title), animated: true)
                    }
                }
            }
        case 1:
            switch indexPath.row {
            case 1: self.presentAlderis() // Tint color selector
            case 2: SileoThemeManager.shared.resetTintColor() // Tint color reset
            case 3:
#if targetEnvironment(macCatalyst)
                let errorVC = UIAlertController(title: "Not Supported", message: "Alternate Icons are currently not supported in macOS", preferredStyle: .alert)
                errorVC.addAction(UIAlertAction(title: "Ok", style: .cancel, handler: { _ in errorVC.dismiss(animated: true) }))
                self.present(errorVC, animated: true)
#else
                let altVC = AltIconTableViewController()
                self.navigationController?.pushViewController(altVC, animated: true)
#endif
            case 4:
                let menuSettingsVC = ThemesSectionViewController(style: .grouped)
                menuSettingsVC.settingsSender = self
                self.navigationController?.pushViewController(menuSettingsVC, animated: true)
            default: break
            }
        case 2:
            break // Setting switches are handled by SettingsSwitchTableViewCell.
        case 3:
            switch indexPath.row {
            case 0: self.navigationController?.pushViewController(SileoSystemViewController(style: .grouped), animated: true)
            case 1: self.navigationController?.pushViewController(SileoLogsViewController(style: .plain), animated: true)
            case 2: self.navigationController?.pushViewController(SileoSecurityPolicyViewController(style: .grouped), animated: true)
            case 3:
                if DownloadManager.shared.operationCount() > 0 { TabBarController.singleton?.presentPopupController() }
                else { let a = UIAlertController(title: String(localizationKey: "Package_Queue"), message: String(localizationKey: "Package_Queue_Empty"), preferredStyle: .alert); a.addAction(UIAlertAction(title: "OK", style: .cancel)); self.present(a, animated: true) }
            case 4:
                presentTweakActivationModePicker()
            case 5 where UserDefaults.standard.bool(forKey: "DeveloperMode"):
                copyDeveloperDiagnostics()
            default: break
            }
        case 4:
            if indexPath.row == 3 { autoStartRemoteCallCell(); return }
            settingsTweakCell(indexPath); return
        case 5:
            switch indexPath.row {
            case 0:
                self.cacheClear()
            case 1:
                let teamViewController: SileoTeamViewController = SileoTeamViewController()
                self.navigationController?.pushViewController(teamViewController, animated: true)
            case 2:
                let licensesViewController: LicensesTableViewController = LicensesTableViewController()
                self.navigationController?.pushViewController(licensesViewController, animated: true)
            case 3:
                let languageSelection = LanguageSelectionViewController(style: .grouped)
                self.navigationController?.pushViewController(languageSelection, animated: true)
            case 4:
                let vc = PrivacyViewController.viewController(privacyLink: canisterPrivacyPolicy)
                self.present(vc, animated: true)
            default: break
            }
        case 6:
            // About section - nothing to do
            break
        default:
            break
        }
        tableView.deselectRow(at: indexPath, animated: true)
    }
    
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: // Payment Providers section
            if hasLoadedOnce && authenticatedProviders.isEmpty && unauthenticatedProviders.isEmpty {
                return nil
            }
            return String(localizationKey: "Settings_Payment_Provider_Heading")
        case 1:
            return String(localizationKey: "Theme_Settings")
        case 2: // Settings
            return String(localizationKey: "Settings")
        case 3: // Sileo-lite
            return "Sileo-lite"
        case 4: // Runtime
            return String(localizationKey: "Runtime")
        case 5: // About
            return String(localizationKey: "About")
        default:
            return nil
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 4 { return String(localizationKey: "Footer_Runtime") }
        if section == 5 { return "Sileo-lite \(appVersionBuild)\n\(String(localizationKey: "Footer_HayaraLV"))" }
        return nil
    }

    private var installedJSTweaks: [InstalledPackage] {
        compatMain {
            AppModel.shared.installed
                .filter { $0.manifest.runtime == .javascript }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    private var runtimeReady: Bool {
        KernelRWBridge.shared.state == .ready && RemoteCallBridge.shared.state == .connected
    }

    private var runtimeBusy: Bool {
        settingsStartingRuntime
            || KernelRWBridge.shared.state == .initializing
            || RemoteCallBridge.shared.state == .initializing
    }

    private func observeTweakRuntime() {
        let schedule: () -> Void = { [weak self] in
            self?.scheduleRuntimeRowsRefresh()
        }
        AppModel.shared.$installed.receive(on: DispatchQueue.main)
            .sink { _ in schedule() }.store(in: &tweakCancellables)
        TweakRuntimeManager.shared.objectWillChange.receive(on: DispatchQueue.main)
            .sink { _ in schedule() }.store(in: &tweakCancellables)
        KernelRWBridge.shared.objectWillChange.receive(on: DispatchQueue.main)
            .sink { _ in schedule() }.store(in: &tweakCancellables)
        RemoteCallBridge.shared.objectWillChange.receive(on: DispatchQueue.main)
            .sink { _ in schedule() }.store(in: &tweakCancellables)
    }

    /// Runtime bridges publish many times per second while initializing.
    /// Reloading the whole section on each tick made cells overlap while
    /// UITableView was still laying out the previous reload. Coalesce updates
    /// and reconfigure visible cells in place instead.
    private func scheduleRuntimeRowsRefresh() {
        guard !runtimeRefreshScheduled else { return }
        runtimeRefreshScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            self.runtimeRefreshScheduled = false
            self.refreshRuntimeRowsInPlace()
        }
    }

    private func refreshRuntimeRowsInPlace() {
        guard isViewLoaded, let tableView else { return }
        let rows = tableView.numberOfRows(inSection: 4)
        guard rows > 0 else { return }
        var needsHeightUpdate = false
        for row in 0..<rows {
            let indexPath = IndexPath(row: row, section: 4)
            if let autoCell = tableView.cellForRow(at: indexPath) as? SileoLiteAutoStartCell {
                autoCell.setSwitchOn(AppModel.shared.preferences.settings.effectiveAutoStartRemoteCall)
                continue
            }
            guard let cell = tableView.cellForRow(at: indexPath) as? SileoLiteRuntimeRowCell else { continue }
            let oldHeight = cell.bounds.height
            configureRuntimeCell(cell, row: row)
            let width = cell.contentView.bounds.width > 0 ? cell.contentView.bounds.width : tableView.bounds.width
            let fitting = cell.contentView.systemLayoutSizeFitting(
                CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
                withHorizontalFittingPriority: .required,
                verticalFittingPriority: .fittingSizeLevel
            ).height
            if abs(fitting - oldHeight) > 0.5 {
                needsHeightUpdate = true
            }
        }
        if needsHeightUpdate {
            UIView.performWithoutAnimation {
                tableView.beginUpdates()
                tableView.endUpdates()
            }
        }
    }

    private func presentTweakActivationModePicker() {
        let current = AppModel.shared.preferences.settings.effectiveTweakActivationPolicy
        let alert = UIAlertController(
            title: String(localizationKey: "Tweak_Activation"),
            message: String(localizationKey: "Tweak_Activation_Message"),
            preferredStyle: .alert
        )
        for mode in TweakActivationPolicy.allCases {
            let title = (mode == current ? "✓ " : "") + mode.title
            alert.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                AppModel.shared.preferences.settings.tweakActivationPolicy = mode
                AppLog.shared.log(.info, .app, "Tweak activation mode changed", detail: "\(mode.title) — \(mode.detail)")
                self?.tableView.reloadSections(IndexSet(integer: 3), with: .none)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    private func autoStartRemoteCallCell() -> UITableViewCell {
        let cell = SileoLiteAutoStartCell()
        cell.configure(isOn: AppModel.shared.preferences.settings.effectiveAutoStartRemoteCall)
        cell.onChange = { [weak self] isOn in
            AppModel.shared.preferences.settings.autoStartRemoteCall = isOn
            AppLog.shared.log(.info, .app, "Auto-start RemoteCall on launch",
                              detail: isOn ? "Enabled" : "Disabled")
            self?.refreshRuntimeRowsInPlace()
        }
        return cell
    }

    private func toggleAutoStartRemoteCall() {
        let current = AppModel.shared.preferences.settings.effectiveAutoStartRemoteCall
        AppModel.shared.preferences.settings.autoStartRemoteCall = !current
        refreshRuntimeRowsInPlace()
    }

    private func settingsTweakCell(_ indexPath: IndexPath) -> UITableViewCell {
        let identifiers = ["SileoLiteRuntimeKernelCell", "SileoLiteRuntimeRemoteCell", "SileoLiteRuntimeAllCell"]
        let accessibilityIdentifiers = ["settings-runtime-kernel", "settings-runtime-remote", "settings-runtime"]
        let row = min(max(indexPath.row, 0), identifiers.count - 1)
        let cell = SileoLiteRuntimeRowCell(reuseIdentifier: identifiers[row])
        cell.accessibilityIdentifier = accessibilityIdentifiers[row]
        configureRuntimeCell(cell, row: row)
        return cell
    }

    private func configureRuntimeCell(_ cell: SileoLiteRuntimeRowCell, row: Int) {
        let kernel = KernelRWBridge.shared
        let remote = RemoteCallBridge.shared

        switch row {
        case 0:
            let detail: String
            switch kernel.state {
            case .initializing:
                let pct = Int((kernel.progress * 100).rounded())
                let msg = kernel.statusMessage.isEmpty ? "Running ds_run()…" : kernel.statusMessage
                detail = "\(msg) (\(pct)%)"
            case .ready:
                detail = String(format: "Ready · Base 0x%llx · Slide 0x%llx", kernel.kernelBase, kernel.kernelSlide)
            case .failed(let message):
                detail = message.isEmpty ? "Failed" : message
            case .unsupported(let message):
                detail = message
            case .profileMissing:
                detail = kernel.state.title
            case .idle:
                detail = kernel.state.title
            }
            let resolvedButtonTitle: String?
            switch kernel.state {
            case .idle, .profileMissing: resolvedButtonTitle = "Start"
            case .failed: resolvedButtonTitle = "Retry"
            case .ready, .initializing, .unsupported: resolvedButtonTitle = nil
            }
            cell.configure(
                title: "Kernel R/W",
                detail: detail,
                progress: kernel.state == .initializing ? Float(kernel.progress) : nil,
                isSpinning: kernel.state == .initializing,
                isReady: kernel.state == .ready,
                buttonTitle: resolvedButtonTitle,
                buttonEnabled: !runtimeBusy
            ) { [weak self] in
                self?.startKernelOnly()
            }

        case 1:
            let detail: String
            let buttonTitle: String?
            switch remote.state {
            case .connected:
                detail = remote.sessionPID > 0 ? "Connected · SpringBoard PID \(remote.sessionPID)" : "Connected"
                buttonTitle = nil
            case .initializing:
                detail = "Attaching to SpringBoard…"
                buttonTitle = nil
            case .failed(let message):
                detail = message.isEmpty ? "Connection failed" : message
                buttonTitle = "Retry"
            case .disconnected:
                detail = kernel.state == .ready ? "Ready to attach to SpringBoard" : "Initialize Kernel R/W first"
                buttonTitle = "Connect"
            case .unsupported:
                detail = remote.state.title
                buttonTitle = nil
            }
            cell.configure(
                title: "RemoteCall",
                detail: detail,
                progress: nil,
                isSpinning: remote.state == .initializing,
                isReady: remote.state == .connected,
                buttonTitle: buttonTitle,
                buttonEnabled: kernel.state == .ready && !runtimeBusy
            ) { [weak self] in
                self?.startRemoteOnly()
            }

        default:
            if runtimeReady {
                cell.configure(
                    title: "Runtime Active",
                    detail: "Kernel R/W and RemoteCall are connected.",
                    progress: nil,
                    isSpinning: false,
                    isReady: true,
                    buttonTitle: nil,
                    buttonEnabled: false,
                    onTapButton: nil
                )
            } else if runtimeBusy {
                let stage = kernel.state == .initializing
                    ? "Step 1/2: Initializing Kernel R/W (\(Int((kernel.progress * 100).rounded()))%)…"
                    : "Step 2/2: Connecting RemoteCall…"
                cell.configure(
                    title: "Starting Runtime…",
                    detail: stage,
                    progress: kernel.state == .initializing ? Float(kernel.progress) : nil,
                    isSpinning: true,
                    isReady: false,
                    buttonTitle: nil,
                    buttonEnabled: false,
                    onTapButton: nil
                )
            } else {
                cell.configure(
                    title: "Start Runtime",
                    detail: "Run Kernel R/W and connect RemoteCall in one step.",
                    progress: nil,
                    isSpinning: false,
                    isReady: false,
                    buttonTitle: "Start All",
                    buttonEnabled: true
                ) { [weak self] in
                    self?.startRuntime(then: nil)
                }
            }
        }
    }

    private func startKernelOnly() {
        guard !runtimeBusy, KernelRWBridge.shared.state != .ready else { return }
        Task { @MainActor [weak self] in
            await AppModel.shared.initializeKernel()
            guard let self else { return }
            self.refreshRuntimeRowsInPlace()
            if KernelRWBridge.shared.state != .ready,
               let message = KernelRWBridge.shared.errorMessage,
               self.view.window != nil {
                self.showSettingsError("Kernel R/W Failed", message)
            }
        }
    }

    private func startRemoteOnly() {
        guard !runtimeBusy, RemoteCallBridge.shared.state != .connected else { return }
        guard KernelRWBridge.shared.state == .ready else {
            showSettingsError("Kernel R/W Not Ready", "Start Kernel R/W before connecting RemoteCall.")
            return
        }
        Task { @MainActor [weak self] in
            let ok = await AppModel.shared.connectRemote()
            guard let self else { return }
            self.refreshRuntimeRowsInPlace()
            if !ok, self.view.window != nil {
                self.showSettingsError("RemoteCall Failed", RemoteCallBridge.shared.lastError)
            }
        }
    }

    private func runtimeSettingsRowTapped() {
        if runtimeReady {
            let alert = UIAlertController(title: "Runtime Is Already Running",
                                          message: "Kernel R/W and RemoteCall are connected. Nothing was restarted.",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .cancel))
            present(alert, animated: true)
        } else if runtimeBusy {
            let alert = UIAlertController(title: "Runtime Is Starting",
                                          message: "Initialization is already in progress; no second attempt was started.",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .cancel))
            present(alert, animated: true)
        } else {
            confirmRuntimeStart(then: nil)
        }
    }

    private func confirmRuntimeStart(then completion: (() -> Void)?) {
        guard !runtimeBusy else { return }
        let alert = UIAlertController(
            title: "Start Runtime?",
            message: "Sileo-lite will run real ds_run() only if Kernel R/W is not already ready, then attach RemoteCall if needed. Nothing is started twice.",
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Continue", style: .destructive) { [weak self] _ in
            self?.startRuntime(then: completion)
        })
        present(alert, animated: true)
    }

    private func startRuntime(then completion: (() -> Void)?) {
        guard !settingsStartingRuntime else { return }
        if runtimeReady {
            completion?()
            return
        }
        settingsStartingRuntime = true
        refreshRuntimeRowsInPlace()
        Task { @MainActor [weak self] in
            guard let self else { return }
            let ready = await AppModel.shared.ensureRuntimeReady()
            self.settingsStartingRuntime = false
            self.refreshRuntimeRowsInPlace()
            if ready {
                completion?()
            } else if self.view.window != nil {
                let detail = KernelRWBridge.shared.errorMessage
                    ?? RemoteCallBridge.shared.lastError
                    ?? KernelRWBridge.shared.statusMessage
                self.showSettingsError("Runtime Not Ready", detail)
            }
        }
    }

    private func showSettingsError(_ title: String, _ message: String?) {
        let alert = UIAlertController(title: title,
                                      message: (message?.isEmpty ?? true) ? "The operation did not complete." : message,
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .cancel))
        present(alert, animated: true)
    }

    @objc private func settingsTweakToggleChanged(_ sender: SileoLiteTweakSwitch) {
        guard let package = installedJSTweaks.first(where: { $0.packageID == sender.packageID }) else { return }
        let enabled = sender.isOn
        if enabled && !runtimeReady {
            sender.isOn = false
            let alert = UIAlertController(title: "Start Runtime to Enable?",
                                          message: "\(package.name) needs Kernel R/W and RemoteCall. The already-ready parts will be reused.",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            alert.addAction(UIAlertAction(title: "Start Runtime", style: .destructive) { [weak self] _ in
                self?.startRuntime {
                    self?.setTweakEnabled(package, true)
                }
            })
            present(alert, animated: true)
            return
        }
        setTweakEnabled(package, enabled)
    }

    private func setTweakEnabled(_ package: InstalledPackage, _ enabled: Bool) {
        Task { @MainActor [weak self] in
            let ok = await AppModel.shared.setEnabled(enabled, for: package)
            guard let self else { return }
            if !ok {
                self.showSettingsError(enabled ? "Could Not Enable Tweak" : "Could Not Disable Tweak",
                                       AppModel.shared.errorMessage)
            }
            self.refreshRuntimeRowsInPlace()
        }
    }

    @objc private func settingsTweakRunTapped(_ sender: SileoLiteTweakRunButton) {
        guard let package = installedJSTweaks.first(where: { $0.packageID == sender.packageID }) else { return }
        runSettingsTweak(package)
    }

    private func runSettingsTweak(_ package: InstalledPackage) {
        if runtimeReady {
            Task { @MainActor [weak self] in
                let ok = await AppModel.shared.runAction(for: package)
                guard let self else { return }
                if !ok { self.showSettingsError("Action Failed", AppModel.shared.errorMessage) }
                self.refreshRuntimeRowsInPlace()
            }
            return
        }
        let alert = UIAlertController(title: "Start Runtime to Run Action?",
                                      message: "The action needs Kernel R/W and RemoteCall. Already-ready parts are reused.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Start Runtime", style: .destructive) { [weak self] _ in
            self?.startRuntime { [weak self] in
                self?.runSettingsTweak(package)
            }
        })
        present(alert, animated: true)
    }
    
    private func cacheClear() {
        let alert = UIAlertController(title: String(localizationKey: "Clear_Cache"),
                                      message: String(format: String(localizationKey: "Clear_Cache_Message"), FileManager.default.sizeString(EvanderNetworking._cacheDirectory)),
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localizationKey: "OK"), style: .destructive) { _ in
            EvanderNetworking.clearCache()
            self.tableView.reloadData()
        })
        alert.addAction(UIAlertAction(title: String(localizationKey: "Cancel"), style: .cancel))
        self.present(alert, animated: true)
    }
    
    private func presentAlderis() {
        if #available(iOS 14, *) {
            let colorPickerViewController = UIColorPickerViewController()
            colorPickerViewController.delegate = self
            colorPickerViewController.supportsAlpha = false
            colorPickerViewController.selectedColor = .tintColor
            self.present(colorPickerViewController, animated: true)
        } else {
            let colorPickerViewController = ColorPickerViewController()
            colorPickerViewController.delegate = self
            colorPickerViewController.configuration = ColorPickerConfiguration(color: .tintColor)
            if UIDevice.current.userInterfaceIdiom == .pad {
                if #available(iOS 13, *) {
                    colorPickerViewController.popoverPresentationController?.sourceView = self.navigationController?.view
                }
            }
            colorPickerViewController.modalPresentationStyle = .overFullScreen
            self.parent?.present(colorPickerViewController, animated: true, completion: nil)
        }
        
    }
    
    override func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        if indexPath.row == 0 && indexPath.section == 1 {
            return !themeExpanded ? 44 : 160
        }
        
        let auth = authenticatedProviders.count
        let unauth = unauthenticatedProviders.count
        if indexPath.section == 0 && (indexPath.row < auth || indexPath.row - auth < unauth) {
            return 54
        }
        if indexPath.section == 5 {
            return UITableView.automaticDimension
        }
        if indexPath.section == 4 && indexPath.row == 5 {
            return 62
        }
        return super.tableView(tableView, heightForRowAt: indexPath)
    }
    
    func themeSelected(_ index: Int) {
        SileoThemeManager.shared.activate(theme: SileoThemeManager.shared.themeList[index])
    }

}

extension SettingsViewController: ColorPickerDelegate {
    func colorPicker(_ colorPicker: ColorPickerViewController, didSelect color: UIColor) {
        SileoThemeManager.shared.setTintColor(color)
    }
}

@available(iOS 14.0, *)
extension SettingsViewController: UIColorPickerViewControllerDelegate {

    func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
        SileoThemeManager.shared.setTintColor(viewController.selectedColor)
    }
    
}

final class SileoLiteRuntimeRowCell: UITableViewCell {
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let progressView = UIProgressView(progressViewStyle: .default)
    private let actionButton = UIButton(type: .system)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let statusIcon = UIImageView()
    private var buttonAction: (() -> Void)?

    init(reuseIdentifier: String?) {
        super.init(style: .default, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        backgroundColor = .clear
        selectionStyle = .none

        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = .sileoLabel
        titleLabel.numberOfLines = 0
        titleLabel.setContentCompressionResistancePriority(.required, for: .vertical)

        detailLabel.font = .systemFont(ofSize: 13)
        detailLabel.textColor = .secondaryLabel
        detailLabel.numberOfLines = 0
        detailLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        detailLabel.setContentHuggingPriority(.required, for: .vertical)

        progressView.isHidden = true
        progressView.tintColor = .tintColor
        progressView.setContentCompressionResistancePriority(.required, for: .vertical)
        progressView.setContentHuggingPriority(.required, for: .vertical)

        statusIcon.image = UIImage(systemName: "checkmark.circle.fill")
        statusIcon.tintColor = .systemGreen
        statusIcon.contentMode = .scaleAspectFit
        statusIcon.isHidden = true

        spinner.hidesWhenStopped = true

        actionButton.addTarget(self, action: #selector(handleButtonTap), for: .touchUpInside)
        actionButton.setContentHuggingPriority(.required, for: .horizontal)
        actionButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        let textStack = UIStackView(arrangedSubviews: [titleLabel, detailLabel, progressView])
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 4
        textStack.setContentCompressionResistancePriority(.required, for: .vertical)
        textStack.setContentHuggingPriority(.required, for: .vertical)

        let trailingStack = UIStackView(arrangedSubviews: [spinner, statusIcon, actionButton])
        trailingStack.axis = .horizontal
        trailingStack.alignment = .center
        trailingStack.spacing = 8

        let rootStack = UIStackView(arrangedSubviews: [textStack, trailingStack])
        rootStack.axis = .horizontal
        rootStack.alignment = .center
        rootStack.spacing = 12
        rootStack.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(rootStack)
        NSLayoutConstraint.activate([
            rootStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            rootStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            rootStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            rootStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            statusIcon.widthAnchor.constraint(equalToConstant: 22),
            statusIcon.heightAnchor.constraint(equalToConstant: 22)
        ])
    }

    func configure(title: String,
                   detail: String,
                   progress: Float?,
                   isSpinning: Bool,
                   isReady: Bool,
                   buttonTitle: String?,
                   buttonEnabled: Bool,
                   onTapButton: (() -> Void)?) {
        titleLabel.text = title
        detailLabel.text = detail
        buttonAction = onTapButton

        if let progress {
            progressView.isHidden = false
            progressView.setProgress(max(0, min(1, progress)), animated: false)
        } else {
            progressView.isHidden = true
        }

        if isSpinning {
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
        }

        statusIcon.isHidden = !isReady

        if let buttonTitle {
            var config = UIButton.Configuration.tinted()
            config.title = buttonTitle
            config.cornerStyle = .capsule
            config.buttonSize = .small
            actionButton.configuration = config
            actionButton.isEnabled = buttonEnabled
            actionButton.isHidden = false
        } else {
            actionButton.isHidden = true
        }
    }

    @objc private func handleButtonTap() {
        buttonAction?()
    }
}


final class SileoLiteAutoStartCell: UITableViewCell {
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let toggle = UISwitch()
    var onChange: ((Bool) -> Void)?

    init() {
        super.init(style: .default, reuseIdentifier: nil)
        backgroundColor = .clear
        selectionStyle = .none
        accessibilityIdentifier = "settings-runtime-autostart"

        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = .sileoLabel
        titleLabel.numberOfLines = 0
        titleLabel.text = "Auto-start RemoteCall on launch"

        detailLabel.font = .systemFont(ofSize: 13)
        detailLabel.textColor = .secondaryLabel
        detailLabel.numberOfLines = 0
        detailLabel.text = "Initialize Kernel R/W and attach RemoteCall automatically when Sileo-lite launches. Manual runtime controls still work when disabled."

        toggle.onTintColor = .tintColor
        toggle.addTarget(self, action: #selector(toggleChanged), for: .valueChanged)
        toggle.setContentHuggingPriority(.required, for: .horizontal)
        toggle.setContentCompressionResistancePriority(.required, for: .horizontal)

        let textStack = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 4

        let rootStack = UIStackView(arrangedSubviews: [textStack, toggle])
        rootStack.axis = .horizontal
        rootStack.alignment = .center
        rootStack.spacing = 12
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(rootStack)
        NSLayoutConstraint.activate([
            rootStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            rootStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            rootStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            rootStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(isOn: Bool) {
        setSwitchOn(isOn)
    }

    func setSwitchOn(_ isOn: Bool) {
        if toggle.isOn != isOn { toggle.setOn(isOn, animated: false) }
    }

    @objc private func toggleChanged() {
        onChange?(toggle.isOn)
    }
}
