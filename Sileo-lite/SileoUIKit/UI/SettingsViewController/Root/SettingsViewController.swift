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
        observeTweakRuntime()
    }
    
    override func updateSileoColors() {
        super.updateSileoColors()
        tableView.reloadData()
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
        case 2:
            return 11
        case 3: // About section
            return 5
        case 4:
            return 6
        case 5:
            return 1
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
                cell.defaultKey = "SwipeActions"
            case 1:
                cell.amyPogLabel.text = String(localizationKey: "Show_Provisional")
                cell.fallback = true
                cell.defaultKey = "ShowProvisional"
            case 2:
                cell.amyPogLabel.text = String(localizationKey: "iCloud_Profile")
                cell.fallback = true
                cell.defaultKey = "iCloudProfile"
            case 3:
                cell.amyPogLabel.text = String(localizationKey: "Show_Ignored_Updates")
                cell.fallback = true
                cell.defaultKey = "ShowIgnoredUpdates"
            case 4:
                cell.amyPogLabel.text = String(localizationKey: "Auto_Refresh_Sources")
                cell.fallback = true
                cell.defaultKey = "AutoRefreshSources"
            case 5:
                cell.amyPogLabel.text = String(localizationKey: "Auto_Complete_Queue")
                cell.defaultKey = "AutoComplete"
            case 6:
                cell.amyPogLabel.text = String(localizationKey: "Show_Search_History")
                cell.defaultKey = "ShowSearchHistory"
                cell.fallback = true
            case 7:
                cell.amyPogLabel.text = String(localizationKey: "Auto_Show_Queue")
                cell.fallback = true
                cell.defaultKey = "UpgradeAllAutoQueue"
            case 8:
                cell.amyPogLabel.text = String(localizationKey: "Always_Show_Install_Log")
                cell.defaultKey = "AlwaysShowLog"
            case 9:
                cell.amyPogLabel.text = String(localizationKey: "Auto_Confirm_Upgrade_All_Shortcut")
                cell.defaultKey = "AutoConfirmUpgradeAllShortcut"
            case 10:
                cell.amyPogLabel.text = String(localizationKey: "Developer_Mode")
                cell.fallback = false
                cell.defaultKey = "DeveloperMode"
                cell.viewControllerForPresentation = self
            default:
                fatalError("You done goofed")
            }
            return cell
        case 4:
            let titles = ["Import Local .deb…", "System Console", "Logs", "Security & Install Policy", "Package Queue", "Tweak Activation"]
            if indexPath.row == 5 {
                let cell = self.reusableCell(withStyle: .subtitle, reuseIdentifier: "SileoLiteTweakActivationCellIdentifier")
                cell.textLabel?.text = titles[indexPath.row]
                cell.detailTextLabel?.text = AppModel.shared.preferences.settings.effectiveTweakActivationPolicy.title
                cell.detailTextLabel?.numberOfLines = 2
                cell.accessoryType = .disclosureIndicator
                return cell
            }
            let cell = self.reusableCell(withStyle: .default, reuseIdentifier: "SileoLiteCellIdentifier")
            cell.textLabel?.text = titles[indexPath.row]
            cell.accessoryType = .disclosureIndicator
            return cell
        case 5:
            return settingsTweakCell(indexPath)
        case 3: // About section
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
        case 4:
            switch indexPath.row {
            case 0: self.navigationController?.pushViewController(SileoLocalImportViewController(style: .grouped), animated: true)
            case 1: self.navigationController?.pushViewController(SileoSystemViewController(style: .grouped), animated: true)
            case 2: self.navigationController?.pushViewController(SileoLogsViewController(style: .plain), animated: true)
            case 3: self.navigationController?.pushViewController(SileoSecurityPolicyViewController(style: .grouped), animated: true)
            case 4:
                if DownloadManager.shared.operationCount() > 0 { TabBarController.singleton?.presentPopupController() }
                else { let a = UIAlertController(title: "Package Queue", message: "The queue is empty. Add or remove a package from its page.", preferredStyle: .alert); a.addAction(UIAlertAction(title: "OK", style: .cancel)); self.present(a, animated: true) }
            case 5:
                presentTweakActivationModePicker()
            default: break
            }
        case 3: // About section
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
        case 5:
            if indexPath.row == 0 {
                runtimeSettingsRowTapped()
            }
        default:
            break
        }
        tableView.deselectRow(at: indexPath, animated: true)
    }
    
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: // Payment Providers section
            return String(localizationKey: "Settings_Payment_Provider_Heading")
        case 1:
            return String(localizationKey: "Theme_Settings")
        case 2: // Translation Credit Section OR Settings section
            return String(localizationKey: "Settings")
        case 4:
            return "Sileo-lite"
        case 3: // About section
            return String(localizationKey: "About")
        case 5:
            return "Runtime"
        default:
            return nil
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 4 { return "Developed by HayaraLV." }
        if section == 5 {
            return "Start or verify Kernel R/W + RemoteCall here. Tweaks are enabled, run and configured from the Packages tab. An already running runtime is not started again."
        }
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
        let reload: () -> Void = { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.isViewLoaded else { return }
                self.tableView.reloadSections(IndexSet(integer: 5), with: .none)
            }
        }
        AppModel.shared.$installed.receive(on: DispatchQueue.main)
            .sink { _ in reload() }.store(in: &tweakCancellables)
        TweakRuntimeManager.shared.objectWillChange.receive(on: DispatchQueue.main)
            .sink { _ in reload() }.store(in: &tweakCancellables)
        KernelRWBridge.shared.objectWillChange.receive(on: DispatchQueue.main)
            .sink { _ in reload() }.store(in: &tweakCancellables)
        RemoteCallBridge.shared.objectWillChange.receive(on: DispatchQueue.main)
            .sink { _ in reload() }.store(in: &tweakCancellables)
    }

    private func presentTweakActivationModePicker() {
        let current = AppModel.shared.preferences.settings.effectiveTweakActivationPolicy
        let alert = UIAlertController(
            title: "Tweak Activation",
            message: "Choose how repository installs and updates are applied. Manual package-card switches stay available in both modes.",
            preferredStyle: .alert
        )
        for mode in TweakActivationPolicy.allCases {
            let title = (mode == current ? "✓ " : "") + mode.title
            alert.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                AppModel.shared.preferences.settings.tweakActivationPolicy = mode
                AppLog.shared.log(.info, .app, "Tweak activation mode changed", detail: "\(mode.title) — \(mode.detail)")
                self?.tableView.reloadSections(IndexSet(integer: 4), with: .none)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    private func settingsTweakCell(_ indexPath: IndexPath) -> UITableViewCell {
        let cell = SileoTableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.backgroundColor = .clear
        cell.textLabel?.textColor = .sileoLabel
        cell.detailTextLabel?.textColor = .sileoLabel
        cell.detailTextLabel?.numberOfLines = 0

        if indexPath.row == 0 {
            let kernel = KernelRWBridge.shared
            let remote = RemoteCallBridge.shared
            cell.accessibilityIdentifier = "settings-runtime"
            if settingsStartingRuntime {
                cell.textLabel?.text = "Starting Runtime…"
                cell.detailTextLabel?.text = "Kernel R/W: \(kernel.state.title) · RemoteCall: \(remote.state.title)\nAlready-running parts are reused, never started twice."
                let spinner = UIActivityIndicatorView(style: .medium)
                spinner.startAnimating()
                cell.accessoryView = spinner
                cell.selectionStyle = .none
            } else if runtimeReady {
                cell.textLabel?.text = "Runtime · Ready"
                cell.detailTextLabel?.text = "Kernel R/W and RemoteCall are already running.\nNothing is reinitialized when you open tweaks."
                cell.selectionStyle = .none
            } else {
                cell.textLabel?.text = "Verify / Start Runtime"
                cell.detailTextLabel?.text = "Kernel R/W: \(kernel.state.title) · RemoteCall: \(remote.state.title)\nTap to check runtime and start only the missing part."
                cell.accessoryType = .disclosureIndicator
            }
            return cell
        }

        let tweaks = installedJSTweaks
        guard !tweaks.isEmpty else {
            cell.textLabel?.text = "No JavaScript tweaks installed"
            cell.detailTextLabel?.text = "Install a visual from Sileo-lite Library. New tweaks start disabled."
            cell.selectionStyle = .none
            return cell
        }
        let package = tweaks[indexPath.row - 1]
        cell.textLabel?.text = package.name
        let state = TweakRuntimeManager.shared.state(for: package.packageID, manifest: package.manifest)
        let isRunning = package.enabled && state.isRunning
        let status: String
        if isRunning {
            status = state.title
        } else if package.enabled {
            status = runtimeReady ? state.title : "Waiting for runtime"
        } else {
            status = state.title
        }
        cell.detailTextLabel?.text = "v\(package.version) · \(status)\n\(package.manifest.config.count) parameter(s) · tap for configuration"
        cell.accessibilityIdentifier = "settings-tweak-\(package.packageID)"

        if package.manifest.activation == .action {
            let run = SileoLiteTweakRunButton(type: .system)
            var configuration = UIButton.Configuration.bordered()
            configuration.title = "Run"
            configuration.image = UIImage(systemName: "play.fill")
            configuration.imagePadding = 4
            configuration.cornerStyle = .capsule
            configuration.baseForegroundColor = .sileoLabel
            run.configuration = configuration
            run.packageID = package.packageID
            run.addTarget(self, action: #selector(settingsTweakRunTapped(_:)), for: .touchUpInside)
            cell.accessoryView = run
        } else {
            let toggle = SileoLiteTweakSwitch()
            toggle.packageID = package.packageID
            toggle.isOn = isRunning
            toggle.isEnabled = !runtimeBusy && !AppModel.shared.isApplying
            toggle.addTarget(self, action: #selector(settingsTweakToggleChanged(_:)), for: .valueChanged)
            cell.accessoryView = toggle
        }
        return cell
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
        tableView.reloadSections(IndexSet(integer: 5), with: .none)
        Task { @MainActor [weak self] in
            guard let self else { return }
            let ready = await AppModel.shared.ensureRuntimeReady()
            self.settingsStartingRuntime = false
            self.tableView.reloadSections(IndexSet(integer: 5), with: .none)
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
            self.tableView.reloadSections(IndexSet(integer: 5), with: .none)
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
                self.tableView.reloadSections(IndexSet(integer: 5), with: .none)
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
            return indexPath.row == 0 ? 78 : 92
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
