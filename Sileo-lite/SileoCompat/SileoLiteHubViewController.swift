import UIKit
import Combine

final class SileoLiteTweakSwitch: UISwitch {
    var packageID = ""
}

final class SileoLiteTweakRunButton: UIButton {
    var packageID = ""
}

/// Replaces the unused remote News tab with Sileo-lite's local runtime bar.
@MainActor
enum SileoLiteRuntimeTab {
    static func install(in tabBar: UITabBarController) {
        guard var controllers = tabBar.viewControllers else { return }
        let hub = SileoLiteHubViewController(style: .grouped)
        let image = (UIImage(systemName: "wrench.and.screwdriver.fill") ?? UIImage(named: "News"))?
            .withRenderingMode(.alwaysTemplate)
        let item = UITabBarItem(title: "Runtime", image: image, selectedImage: image)
        if let index = controllers.firstIndex(where: {
            ($0 as? UINavigationController)?.viewControllers.first is NewsViewController
        }), let navigation = controllers[index] as? UINavigationController {
            navigation.setViewControllers([hub], animated: false)
            navigation.tabBarItem = item
        } else if controllers.count >= 5, let navigation = controllers[4] as? UINavigationController {
            navigation.setViewControllers([hub], animated: false)
            navigation.tabBarItem = item
        } else {
            let navigation = SileoNavigationController(rootViewController: hub)
            navigation.tabBarItem = item
            controllers.append(navigation)
            tabBar.setViewControllers(controllers, animated: false)
        }
    }
}

/// Local, visible control surface for the real lara runtime. The table uses
/// the original Sileo cells and colours, with live progress from the bridges.
final class SileoLiteHubViewController: SileoTableViewController {
    private var cancellables = Set<AnyCancellable>()
    private var pendingToggles: [String: Bool] = [:]
    private var pendingActionRuns: Set<String> = []
    private enum PendingRuntimeOperation {
        case enable(String)
        case run(String)
    }
    private var pendingRuntimeOperation: PendingRuntimeOperation?
    private var startingRuntime = false
    private var reloadScheduled = false

    private struct DemoPackage {
        let id: String
        let title: String
        let detail: String
        let resource: String
        let version: String
    }

    private static let demoPackages: [DemoPackage] = [
        .init(id: "com.hayaralv.demo.openapp", title: "Demo: Open Settings",
              detail: "One-shot: opens Settings through SpringBoard UIApplication.openURL:options:completionHandler:. The URL is configurable.",
              resource: "DemoOpenApp-1.2.0", version: "1.2.0"),
        .init(id: "com.hayaralv.demo.opensafari", title: "Demo: Open Safari",
              detail: "One-shot: opens the project page in Safari through SpringBoard. The URL is configurable.",
              resource: "DemoOpenSafari-1.2.0", version: "1.2.0"),
        .init(id: "com.hayaralv.demo.gravity", title: "Demo: Gravity",
              detail: "Persistent visual tweak: real SpringBoard physics for Home Screen icons. Modes: tilt with CoreMotion, fall, or shake toggle.",
              resource: "DemoGravity-2.0.0", version: "2.0.0"),
        .init(id: "com.hayaralv.demo.snow", title: "Demo: Snow",
              detail: "Persistent visual tweak: animated snowfall on the Home Screen with density, flake size, speed and full-screen spawning.",
              resource: "DemoSnow-1.0.0", version: "1.0.0"),
        .init(id: "com.hayaralv.demo.iconshapes", title: "Demo: Icon Shapes",
              detail: "Persistent visual tweak: masks Home Screen icons into circle, heart or triple-drop shapes.",
              resource: "DemoIconShapes-1.0.0", version: "1.0.0"),
        .init(id: "com.hayaralv.demo.iconbounce", title: "Demo: Icon Bounce",
              detail: "Persistent visual tweak: continuous staggered bounce and wiggle on Home Screen and Dock icons.",
              resource: "DemoIconBounce-1.0.0", version: "1.0.0"),
        .init(id: "com.hayaralv.demo.cylinder", title: "Demo: Cylinder",
              detail: "Persistent visual tweak: static cylinder perspective for Home Screen icons with rotation and reversed curve.",
              resource: "DemoCylinder-1.0.0", version: "1.0.0")
    ]

    private var installedJS: [InstalledPackage] {
        compatMain { AppModel.shared.installed.filter { $0.manifest.runtime == .javascript } }
    }

    private var runtimeReady: Bool {
        KernelRWBridge.shared.state == .ready && RemoteCallBridge.shared.state == .connected
    }

    private var runtimeBusy: Bool {
        startingRuntime
            || KernelRWBridge.shared.state == .initializing
            || RemoteCallBridge.shared.state == .initializing
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "Runtime"
        navigationItem.largeTitleDisplayMode = .always
        tableView.backgroundColor = .sileoBackgroundColor
        tableView.separatorColor = .sileoSeparatorColor
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 70
        observeRuntime()
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged),
                                               name: SileoThemeManager.sileoChangedThemeNotification, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshColors()
        tableView.reloadData()
    }

    private func observeRuntime() {
        let reload: () -> Void = { [weak self] in self?.scheduleReload() }
        AppModel.shared.$installed.receive(on: DispatchQueue.main).sink { _ in reload() }.store(in: &cancellables)
        TweakRuntimeManager.shared.objectWillChange.receive(on: DispatchQueue.main).sink { _ in reload() }.store(in: &cancellables)
        KernelRWBridge.shared.objectWillChange.receive(on: DispatchQueue.main).sink { _ in reload() }.store(in: &cancellables)
        RemoteCallBridge.shared.objectWillChange.receive(on: DispatchQueue.main).sink { _ in reload() }.store(in: &cancellables)
    }

    private func scheduleReload() {
        guard !reloadScheduled else { return }
        reloadScheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.reloadScheduled = false
            self?.tableView.reloadData()
        }
    }

    @objc private func themeChanged() {
        refreshColors()
        scheduleReload()
    }

    private func refreshColors() {
        tableView.backgroundColor = .sileoBackgroundColor
        tableView.separatorColor = .sileoSeparatorColor
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 3 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return max(installedJS.count, 1)
        case 1: return 3
        default: return Self.demoPackages.count
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["Installed JS Tweaks", "Kernel R/W & RemoteCall", "Bundled Demo Tweaks"][section]
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch section {
        case 0:
            if installedJS.isEmpty {
                return "No JavaScript tweaks installed yet. Import a local .deb or install one of the bundled demo .deb packages below. New packages start disabled."
            }
            if runtimeReady {
                return "Switches keep persistent tweaks running; Run buttons execute one-shot actions once. Tap a tweak name for configuration and verification."
            }
            return "Starting a tweak while the runtime is stopped offers to initialize Kernel R/W and RemoteCall first. No exploit runs until you confirm."
        case 1:
            if runtimeBusy {
                return "Preparing runtime. Progress updates live above and continues if you leave this screen."
            }
            if runtimeReady {
                return "Kernel R/W and RemoteCall are ready. Enabled JS tweaks are restored automatically after reconnecting."
            }
            if let error = KernelRWBridge.shared.errorMessage ?? RemoteCallBridge.shared.lastError, !error.isEmpty {
                return "Last error: \(error)"
            }
            return "Start Runtime runs lara's real ds_run() and attaches to SpringBoard with RemoteCall after one confirmation. Nothing runs automatically at launch."
        case 2:
            return "Bundled .deb packages still go through local review, SHA-256/manifest checks, static analysis and explicit installation. The growing library lives at hayaralv.github.io/Sileo-lite/."
        default:
            return nil
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch indexPath.section {
        case 0: return tweakCell(indexPath)
        case 1: return runtimeCell(indexPath)
        default: return demoCell(indexPath)
        }
    }

    override func tableView(_ tableView: UITableView, willDisplayFooterView view: UIView, forSection section: Int) {
        // The stock theme's header color is intentionally translucent and is
        // unreadable for the live status footers in this compact screen.
        (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = .sileoLabel
    }

    private func baseCell() -> SileoTableViewCell {
        let cell = SileoTableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.textColor = .sileoLabel
        // Runtime shows live kernel/RemoteCall state. Full label color keeps
        // it readable in every Sileo theme; headerColor is too translucent.
        cell.detailTextLabel?.textColor = .sileoLabel
        cell.detailTextLabel?.numberOfLines = 0
        cell.backgroundColor = .clear
        return cell
    }

    private func spinner() -> UIActivityIndicatorView {
        let activity = UIActivityIndicatorView(style: .medium)
        activity.startAnimating()
        return activity
    }

    private func progressView(_ progress: Double) -> UIProgressView {
        let view = UIProgressView(progressViewStyle: .default)
        view.frame = CGRect(x: 0, y: 0, width: 88, height: 4)
        view.progress = Float(max(0, min(1, progress)))
        view.tintColor = .sileoHighlightColor
        return view
    }

    private func tweakCell(_ indexPath: IndexPath) -> UITableViewCell {
        let tweaks = installedJS
        let cell = baseCell()
        guard !tweaks.isEmpty else {
            cell.textLabel?.text = "No JavaScript Tweaks"
            cell.detailTextLabel?.text = "Import a local .deb with SileoLite/manifest.json to add one."
            cell.selectionStyle = .none
            return cell
        }
        let package = tweaks[indexPath.row]
        let runtimeState = TweakRuntimeManager.shared.state(for: package.packageID, manifest: package.manifest)
        cell.textLabel?.text = package.name
        cell.accessibilityIdentifier = "hub-tweak-\(package.packageID)"
        if package.manifest.activation == .action, pendingActionRuns.contains(package.packageID) {
            cell.detailTextLabel?.text = "Running one-shot action…\nThe engine is released immediately afterwards."
            cell.accessoryView = spinner()
            cell.selectionStyle = .none
        } else if package.manifest.activation == .action,
                  startingRuntime, case .run(let waitingID) = pendingRuntimeOperation,
                  waitingID == package.packageID {
            cell.detailTextLabel?.text = "Waiting for Kernel R/W and RemoteCall…"
            cell.accessoryView = spinner()
            cell.selectionStyle = .none
        } else if let pending = pendingToggles[package.packageID] {
            cell.detailTextLabel?.text = pending
                ? "Starting JavaScriptCore → RemoteCall…\nThis may take a moment."
                : "Stopping tweak…"
            cell.accessoryView = spinner()
            cell.selectionStyle = .none
        } else if startingRuntime && package.manifest.activation == .persistent && !package.enabled {
            cell.detailTextLabel?.text = "Waiting for the runtime to become ready…"
            cell.accessoryView = spinner()
            cell.selectionStyle = .none
        } else if package.manifest.activation == .action {
            cell.detailTextLabel?.text = "One-shot action · v\(package.version)\nTap Run (or the row) to execute once. No persistent switch is kept."
            let run = SileoLiteTweakRunButton(type: .system)
            var configuration = UIButton.Configuration.bordered()
            configuration.title = "Run"
            configuration.image = UIImage(systemName: "play.fill")
            configuration.imagePadding = 4
            configuration.cornerStyle = .capsule
            configuration.baseForegroundColor = .sileoLabel
            configuration.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
            run.configuration = configuration
            run.packageID = package.packageID
            run.accessibilityIdentifier = "hub-run-\(package.packageID)"
            run.addTarget(self, action: #selector(tweakRunTapped(_:)), for: .touchUpInside)
            run.isEnabled = !runtimeBusy && !AppModel.shared.isApplying
            cell.accessoryView = run
            cell.selectionStyle = .default
        } else {
            let status = package.enabled
                ? (runtimeReady ? runtimeState.title : "Enabled · waiting for runtime")
                : runtimeState.title
            let backgroundNote = package.manifest.background == .persist ? " · visible on Home Screen" : ""
            cell.detailTextLabel?.text = "\(status) · v\(package.version) · \(package.manifest.config.count) parameter(s)\(backgroundNote)\nTap the name for configuration, options and verification."
            let toggle = SileoLiteTweakSwitch()
            toggle.packageID = package.packageID
            toggle.isOn = package.enabled
            toggle.accessibilityIdentifier = "hub-switch-\(package.packageID)"
            toggle.isEnabled = !runtimeBusy && !AppModel.shared.isApplying
            toggle.addTarget(self, action: #selector(tweakToggleChanged(_:)), for: .valueChanged)
            cell.accessoryView = toggle
            cell.selectionStyle = .default
        }
        return cell
    }

    private func runtimeCell(_ indexPath: IndexPath) -> UITableViewCell {
        let cell = baseCell()
        let kernel = KernelRWBridge.shared
        let remote = RemoteCallBridge.shared
        if indexPath.row == 0 {
            cell.accessibilityIdentifier = "hub-start-runtime"
            if runtimeBusy {
                cell.textLabel?.text = "Preparing Runtime…"
                if kernel.state == .initializing {
                    let percent = Int(kernel.progress * 100)
                    cell.detailTextLabel?.text = "Kernel R/W \(percent)%\n\(kernel.statusMessage.isEmpty ? "Running lara ds_run()…" : kernel.statusMessage)"
                } else if remote.state == .initializing {
                    cell.detailTextLabel?.text = "Attaching RemoteCall to SpringBoard…"
                } else {
                    cell.detailTextLabel?.text = "Preparing signed offset profile for this device…"
                }
                cell.accessoryView = spinner()
                cell.selectionStyle = .none
            } else if runtimeReady {
                cell.textLabel?.text = "Runtime Ready"
                cell.detailTextLabel?.text = "Kernel R/W and SpringBoard RemoteCall are connected."
                cell.accessoryType = .none
                cell.selectionStyle = .none
            } else {
                cell.textLabel?.text = "Start Kernel R/W + RemoteCall"
                cell.detailTextLabel?.text = "One confirmation, real ds_run(), then the SpringBoard RemoteCall handshake. Live progress appears here."
                cell.accessoryType = .disclosureIndicator
                cell.selectionStyle = .default
            }
            return cell
        }
        if indexPath.row == 1 {
            cell.textLabel?.text = "Kernel R/W"
            cell.selectionStyle = .none
            switch kernel.state {
            case .initializing:
                let percent = Int(kernel.progress * 100)
                cell.detailTextLabel?.text = "Initializing \(percent)%\n\(kernel.statusMessage.isEmpty ? "Starting libkrw backend…" : kernel.statusMessage)"
                cell.accessoryView = progressView(kernel.progress)
            case .ready:
                cell.detailTextLabel?.text = String(format: "Ready · base 0x%llx\nSigned profile: %@", kernel.kernelBase,
                                                    kernel.profileSigned ? "loaded" : "not verified")
            case .failed(let message):
                cell.detailTextLabel?.text = "Failed\n\(message)"
            case .profileMissing:
                cell.detailTextLabel?.text = "No signed profile for \(kernel.machine) / \(kernel.build)\n\(kernel.refreshState)"
            case .idle:
                cell.detailTextLabel?.text = "Not initialized\nSigned profile is ready; waiting for confirmation."
            case .unsupported(let message):
                cell.detailTextLabel?.text = "Unsupported\n\(message)"
            }
            return cell
        }
        cell.textLabel?.text = "RemoteCall"
        cell.selectionStyle = .none
        switch remote.state {
        case .initializing:
            cell.detailTextLabel?.text = "Attaching to SpringBoard…\nPending operations: \(remote.pendingOperations)"
            cell.accessoryView = spinner()
        case .connected:
            cell.detailTextLabel?.text = "Connected · SpringBoard pid \(remote.sessionPID)\nCompleted \(remote.completedOperations) · Failed \(remote.failedOperations) · Last \(remote.lastLatencyMilliseconds) ms"
        case .failed(let message):
            cell.detailTextLabel?.text = "Failed\n\(message)"
        case .disconnected:
            cell.detailTextLabel?.text = "Not connected\nStart Runtime attaches to SpringBoard."
        case .unsupported:
            cell.detailTextLabel?.text = "Unsupported in this build."
        }
        return cell
    }

    private func demoCell(_ indexPath: IndexPath) -> UITableViewCell {
        let cell = baseCell()
        let demo = Self.demoPackages[indexPath.row]
        let installed = compatMain { AppModel.shared.installedPackage(for: demo.id) }
        let state = installed == nil ? "Bundled .deb"
            : (installed?.version == demo.version ? "Installed — tap to reinstall." : "\(demo.version) update available — tap to install.")
        cell.textLabel?.text = demo.title
        cell.detailTextLabel?.text = "\(demo.detail) \(state)"
        cell.accessoryType = .disclosureIndicator
        cell.selectionStyle = .default
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch indexPath.section {
        case 0:
            if installedJS.isEmpty {
                return
            } else {
                let package = installedJS[indexPath.row]
                if package.manifest.activation == .action {
                    runActionOrOfferRuntime(package)
                } else {
                    navigationController?.pushViewController(SileoLitePackageOptionsController(packageID: package.packageID), animated: true)
                }
            }
        case 1:
            if indexPath.row == 0 && !runtimeBusy && !runtimeReady {
                confirmRuntimeStart()
            }
        case 2:
            let resource = Self.demoPackages[indexPath.row].resource
            guard let url = Bundle.main.url(forResource: resource, withExtension: "deb") else {
                showAlert("Demo Package Missing", "The bundled \(resource).deb was not found in this build.")
                return
            }
            navigationController?.pushViewController(SileoLocalPackageReviewController(fileURL: url), animated: true)
        default:
            break
        }
    }

    @objc private func tweakToggleChanged(_ sender: SileoLiteTweakSwitch) {
        guard let package = installedJS.first(where: { $0.packageID == sender.packageID }) else { return }
        let enabled = sender.isOn
        if enabled && !runtimeReady {
            sender.isOn = false
            confirmEnableAfterRuntime(package)
            return
        }
        performToggle(packageID: package.packageID, enabled: enabled)
    }

    @objc private func tweakRunTapped(_ sender: SileoLiteTweakRunButton) {
        guard let package = installedJS.first(where: { $0.packageID == sender.packageID }) else { return }
        runActionOrOfferRuntime(package)
    }

    /// One-shot actions are started by tapping the row or its Run button. If
    /// no live session exists, offer the same confirmed runtime startup used
    /// by persistent switches.
    private func runActionOrOfferRuntime(_ package: InstalledPackage) {
        guard package.manifest.activation == .action, !runtimeBusy else { return }
        if !runtimeReady {
            confirmRunAfterRuntime(package)
        } else {
            performAction(packageID: package.packageID)
        }
    }

    private func confirmRunAfterRuntime(_ package: InstalledPackage) {
        let alert = UIAlertController(
            title: "Start Runtime to Run Action?",
            message: "\(package.name) is a one-shot action. Sileo-lite will run lara's real kernel exploit and attach RemoteCall to SpringBoard before executing it once. The engine is released immediately afterwards.\n\nThis can fail or destabilize the device. Nothing runs without your confirmation.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Start & Run", style: .destructive) { [weak self] _ in
            self?.startRuntime(then: .run(package.packageID))
        })
        present(alert, animated: true)
    }

    private func performAction(packageID: String) {
        guard pendingActionRuns.insert(packageID).inserted else { return }
        scheduleReload()
        Task { @MainActor [weak self] in
            guard let self, let package = self.installedJS.first(where: { $0.packageID == packageID }) else { return }
            let ok = await AppModel.shared.runAction(for: package)
            self.pendingActionRuns.remove(packageID)
            self.scheduleReload()
            if !ok, self.view.window != nil {
                self.showAlert("Could Not Run Action", AppModel.shared.errorMessage ?? "The one-shot action failed.")
            }
        }
    }

    private func performToggle(packageID: String, enabled: Bool) {
        guard pendingToggles[packageID] == nil else { return }
        pendingToggles[packageID] = enabled
        scheduleReload()
        Task { @MainActor [weak self] in
            guard let self, let package = self.installedJS.first(where: { $0.packageID == packageID }) else { return }
            let ok = await AppModel.shared.setEnabled(enabled, for: package)
            self.pendingToggles.removeValue(forKey: packageID)
            self.scheduleReload()
            if !ok {
                let message = AppModel.shared.errorMessage ?? "JavaScriptCore rejected the tweak."
                if self.view.window != nil {
                    self.showAlert("Could Not \(enabled ? "Enable" : "Disable") Tweak", message)
                }
            }
        }
    }

    private func confirmEnableAfterRuntime(_ package: InstalledPackage) {
        let alert = UIAlertController(
            title: "Start Runtime to Enable Tweak?",
            message: "Enabling \(package.name) needs live Kernel R/W and SpringBoard RemoteCall. Sileo-lite will run lara's real kernel exploit, attach to SpringBoard and then enable this tweak. This can fail or destabilize the device.\n\nProgress will be shown on this screen.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Start Runtime", style: .destructive) { [weak self] _ in
            self?.startRuntime(then: .enable(package.packageID))
        })
        present(alert, animated: true)
    }

    private func confirmRuntimeStart() {
        let alert = UIAlertController(
            title: "Start Kernel R/W + RemoteCall?",
            message: "Sileo-lite will fetch the signed offset profile if needed, run lara's real ds_run() kernel exploit and attach a RemoteCall session to SpringBoard. This is not a simulation and may fail or destabilize the device. Nothing runs without this confirmation.\n\nLive progress will be shown here.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Continue", style: .destructive) { [weak self] _ in
            self?.startRuntime(then: nil)
        })
        present(alert, animated: true)
    }

    private func startRuntime(then operation: PendingRuntimeOperation?) {
        guard !runtimeBusy else { return }
        startingRuntime = true
        pendingRuntimeOperation = operation
        scheduleReload()
        Task { @MainActor [weak self] in
            let kernel = KernelRWBridge.shared
            let remote = RemoteCallBridge.shared
            if kernel.state != .ready {
                await AppModel.shared.initializeKernel()
            }
            if kernel.state == .ready, remote.state != .connected {
                _ = await AppModel.shared.connectRemote()
            }
            guard let self else { return }
            let ready = kernel.state == .ready && remote.state == .connected
            self.startingRuntime = false
            let pending = self.pendingRuntimeOperation
            self.pendingRuntimeOperation = nil
            self.scheduleReload()
            if ready {
                if let pending {
                    switch pending {
                    case .enable(let packageID):
                        self.performToggle(packageID: packageID, enabled: true)
                    case .run(let packageID):
                        self.performAction(packageID: packageID)
                    }
                }
            } else if self.view.window != nil {
                let detail = kernel.errorMessage ?? remote.lastError ?? kernel.statusMessage
                self.showAlert("Runtime Not Ready", detail.isEmpty ? "Kernel R/W or RemoteCall did not become ready. Logs are in Settings → Sileo-lite." : detail)
            }
        }
    }

    private func showAlert(_ title: String, _ message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .cancel))
        present(alert, animated: true)
    }
}
