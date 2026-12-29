import UIKit
import Combine

@main
final class SileoLiteAppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private var lastScheduledDebURL: URL?
    private var lastScheduledDebDate = Date.distantPast
    private var pendingDebReviewURL: URL?
    private var debReviewWorkItem: DispatchWorkItem?
    private var backgroundCleanupTask: UIBackgroundTaskIdentifier = .invalid
    private var backgroundCleanupInFlight = false
    private var welcomePresented = false

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            // Unit tests run hosted. Do not touch package stores or start UI work.
            window.rootViewController = UIViewController()
            window.makeKeyAndVisible()
            self.window = window
            return true
        }
        let storyboard = UIStoryboard(name: "Main", bundle: .main)
        let root = storyboard.instantiateInitialViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        self.window = window

        SileoThemeManager.shared.updateUserInterface()
        if let tab = root as? UITabBarController {
            tab.delegate = tab as? UITabBarControllerDelegate
            tab.tabBar._blurEnabled = true
            tab.tabBar.tag = WHITE_BLUR_TAG
            SileoLiteRuntimeTab.removeNewsTab(from: tab)
        }
        CompatRuntime.shared.start()
        #if DEBUG
        // Manual lifecycle probe, never present in Release builds. Launch with
        // SILEO_DEBUG_AUTOSTART_RUNTIME=1, background the app, then kill it to
        // verify the real AppDelegate background cleanup without UI taps.
        if ProcessInfo.processInfo.environment["SILEO_DEBUG_AUTOSTART_RUNTIME"] == "1" {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(3))
                let model = AppModel.shared
                await model.initializeKernel()
                if model.kernel.state == .ready {
                    _ = await model.connectRemote()
                }
                AppLog.shared.log(.info, .app, "DEBUG runtime autostart complete",
                                  detail: "kernel=\(model.kernel.state) remote=\(model.remote.state)")
            }
        }
        if ProcessInfo.processInfo.environment["SILEO_DEBUG_REFRESH_SOURCES"] == "1" {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(3))
                guard let root = self?.window?.rootViewController,
                      let sources = Self.findSourcesController(in: root) else {
                    AppLog.shared.log(.error, .app, "DEBUG Sources controller not found")
                    return
                }
                sources.loadViewIfNeeded()
                AppLog.shared.log(.info, .app, "DEBUG Sources refresh requested")
                sources.refreshSources(nil)
                AppLog.shared.log(.info, .app, "DEBUG Sources refresh returned")
            }
        }
        if ProcessInfo.processInfo.environment["SILEO_DEBUG_SHOW_PACKAGES"] == "1" {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(3))
                guard let tab = self?.window?.rootViewController as? UITabBarController,
                      let controllers = tab.viewControllers,
                      let index = controllers.firstIndex(where: { controller in
                          guard let navigation = controller as? UINavigationController,
                                let list = navigation.viewControllers.first as? PackageListViewController else {
                              return false
                          }
                          return list.localizableTitle == "Packages_Page"
                      }) else {
                    AppLog.shared.log(.error, .app, "DEBUG Packages tab not found")
                    return
                }
                tab.selectedIndex = index
                AppLog.shared.log(.info, .app, "DEBUG Packages tab selected", detail: "index=\(index)")
            }
        }
        if let filename = ProcessInfo.processInfo.environment["SILEO_DEBUG_OPEN_LOCAL_DEB"],
           !filename.isEmpty {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(4))
                guard let directory = FileManager.default.urls(for: .documentDirectory,
                                                               in: .userDomainMask).first else { return }
                let url = directory.appendingPathComponent(filename)
                guard FileManager.default.fileExists(atPath: url.path) else {
                    AppLog.shared.log(.error, .app, "DEBUG local .deb not found", detail: filename)
                    return
                }
                AppLog.shared.log(.info, .app, "DEBUG opening local .deb review", detail: filename)
                self?.presentLocalDebReview(url)
            }
        }
        if ProcessInfo.processInfo.environment["SILEO_DEBUG_APPLY_UPDATES"] == "1" {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                AppLog.shared.log(.info, .app, "DEBUG Update All requested")
                PackageListManager.shared.upgradeAll {
                    AppLog.shared.log(.info, .app, "DEBUG Update All returned")
                }
            }
        }
        if let packageID = ProcessInfo.processInfo.environment["SILEO_DEBUG_INSTALL_FROM_REPO"],
           !packageID.isEmpty {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                guard let package = PackageListManager.shared.allPackagesArray.first(where: {
                    $0.packageID == packageID
                }) else {
                    AppLog.shared.log(.error, .app, "DEBUG repository package not found", detail: packageID)
                    return
                }
                AppLog.shared.log(.info, .app, "DEBUG repository install requested", detail: packageID)
                DownloadManager.shared.add(package: package, queue: .installations)
            }
        }
        if ProcessInfo.processInfo.environment["SILEO_DEBUG_REPO_COUNT"] == "1" {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                let repo = RepoManager.shared.repoList.first { $0.compatSourceID != nil }
                let count = PackageListManager.shared.packageList(
                    identifier: "category:Tweaks", repoContext: repo).count
                AppLog.shared.log(.info, .app, "DEBUG repository category count", detail: "Tweaks=\(count)")
            }
        }
        if let iconName = ProcessInfo.processInfo.environment["SILEO_DEBUG_ALT_ICON"],
           !iconName.isEmpty {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(4))
                let requested: String? = iconName.lowercased() == "stock" ? nil : iconName
                UIApplication.shared.setAlternateIconName(requested) { error in
                    AppLog.shared.log(error == nil ? .info : .error, .app,
                                      "DEBUG alternate icon result",
                                      detail: "requested=\(iconName) error=\(error?.localizedDescription ?? "none")")
                }
            }
        }
        if ProcessInfo.processInfo.environment["SILEO_DEBUG_APPLY_REMOVALS"] == "1" {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                let ok = await AppModel.shared.applyBuiltInQueueActions(kinds: [.remove])
                AppLog.shared.log(.info, .app, "DEBUG apply removals", detail: "ok=\(ok)")
            }
        }
        if ProcessInfo.processInfo.environment["SILEO_DEBUG_RUNTIME_PREFLIGHT"] == "1" {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                let first = await AppModel.shared.ensureRuntimeReady()
                let second = await AppModel.shared.ensureRuntimeReady()
                AppLog.shared.log(.info, .app, "DEBUG runtime preflight",
                                  detail: "first=\(first) second=\(second) kernel=\(KernelRWBridge.shared.state) remote=\(RemoteCallBridge.shared.state)")
            }
        }
        if ProcessInfo.processInfo.environment["SILEO_DEBUG_OPEN_QUEUE"] == "1" {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(6))
                let before = self.window?.rootViewController?.presentedViewController
                AppLog.shared.log(.info, .app, "DEBUG queue presented before dismiss",
                                  detail: "\(before.map { String(describing: type(of: $0)) } ?? "nil")")
                self.window?.rootViewController?.dismiss(animated: false)
                try? await Task.sleep(for: .seconds(1))
                let after = self.window?.rootViewController?.presentedViewController
                AppLog.shared.log(.info, .app, "DEBUG queue presented after dismiss",
                                  detail: "\(after.map { String(describing: type(of: $0)) } ?? "nil")")
                DownloadManager.shared.reloadData(recheckPackages: false)
                TabBarController.singleton?.updatePopup()
                try? await Task.sleep(for: .seconds(1))
                #if DEBUG
                TabBarController.singleton?.debugLogPopup("closed")
                #endif
                TabBarController.singleton?.presentPopupController()
                try? await Task.sleep(for: .seconds(1))
                #if DEBUG
                TabBarController.singleton?.debugLogPopup("open")
                #endif
                let vc = DownloadManager.shared.viewController
                let rows = vc.tableView?.numberOfRows(inSection: 0) ?? -1
                let frame = vc.view.frame
                let footer = vc.footerView?.frame ?? .zero
                AppLog.shared.log(.info, .app, "DEBUG queue popup opened",
                                  detail: "rows0=\(rows) frame=\(frame) footer=\(footer) popup=\(TabBarController.singleton?.popupIsPresented ?? false)")
                if let button = vc.confirmButton {
                    let point = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: vc.view)
                    let inWindow = vc.view.convert(point, to: nil)
                    let hit = vc.view.window?.hitTest(inWindow, with: nil)
                    var chain: [String] = []
                    var cursor = hit
                    while let current = cursor {
                        chain.append(String(describing: type(of: current)))
                        cursor = current.superview
                    }
                    var vcChain: [String] = []
                    var vcCursor: UIView? = vc.view
                    while let current = vcCursor {
                        vcChain.append("\(String(describing: type(of: current)))(\(current.frame))")
                        vcCursor = current.superview
                    }
                    let subviews = vc.view.subviews.map { "\(String(describing: type(of: $0)))(\($0.frame),hidden=\($0.isHidden),alpha=\($0.alpha),ui=\($0.isUserInteractionEnabled))" }
                    AppLog.shared.log(.info, .app, "DEBUG queue confirm hit",
                                      detail: "point=\(point) inWindow=\(inWindow) hit=\(hit.map { String(describing: type(of: $0)) } ?? "nil") inVC=\(hit?.isDescendant(of: vc.view) ?? false) chain=\(chain) vcChain=\(vcChain) subviews=\(subviews) table=\(vc.tableView?.frame ?? .zero)")
                }
                if ProcessInfo.processInfo.environment["SILEO_DEBUG_CONFIRM_QUEUE"] == "1" {
                    try? await Task.sleep(for: .seconds(1))
                    if let button = vc.confirmButton {
                        let point = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
                        let hit = vc.view.window?.hitTest(point, with: nil)
                        AppLog.shared.log(.info, .app, "DEBUG queue confirm hit target",
                                          detail: "point=\(point) hit=\(hit.map { String(describing: type(of: $0)) } ?? "nil")")
                        (hit as? UIControl)?.sendActions(for: .touchUpInside)
                    }
                    AppLog.shared.log(.info, .app, "DEBUG queue confirm sent")
                }
                if ProcessInfo.processInfo.environment["SILEO_DEBUG_CLEAR_QUEUE"] == "1" {
                    try? await Task.sleep(for: .seconds(1))
                    if let point = vc.cancelButton.map({ $0.convert(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY), to: nil) }) {
                        let hit = vc.view.window?.hitTest(point, with: nil)
                        AppLog.shared.log(.info, .app, "DEBUG queue clear hit",
                                          detail: "point=\(point) hit=\(hit.map { String(describing: type(of: $0)) } ?? "nil")")
                        (hit as? UIControl)?.sendActions(for: .touchUpInside)
                    }
                    try? await Task.sleep(for: .seconds(2))
                    let rowsAfter = vc.tableView?.numberOfRows(inSection: 0) ?? -1
                    AppLog.shared.log(.info, .app, "DEBUG queue clear done",
                                      detail: "rows0=\(rowsAfter) operations=\(DownloadManager.shared.operationCount()) popup=\(TabBarController.singleton?.popupIsPresented ?? false)")
                }
            }
        }
        #endif
        if let url = launchOptions?[.url] as? URL, url.pathExtension.lowercased() == "deb" {
            scheduleLocalDebReview(url)
        }
        return true
    }

    func application(_ application: UIApplication, open url: URL,
                     options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        guard url.pathExtension.lowercased() == "deb" else { return false }
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return false }
        scheduleLocalDebReview(url)
        return true
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        Task { @MainActor in
            await AppModel.shared.handleAppDidBecomeActive()
        }
        if pendingDebReviewURL != nil {
            scheduleDebReviewPresentation(after: 0.35)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                self?.presentWelcomeIfNeeded()
            }
        }
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        suspendRuntimeForLifecycle()
    }

    /// App-switcher force-quit can deliver only `.inactive` and then SIGKILL,
    /// skipping applicationDidEnterBackground. Detach RemoteCall/carrier while
    /// we still get this callback so the kernel socket cannot be torn down
    /// under a live target (sbflush).
    func applicationWillResignActive(_ application: UIApplication) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let kernel = KernelRWBridge.shared.state
        guard kernel == .ready || kernel == .initializing
                || laramgr.shared.dsrunning || laramgr.shared.dsready else { return }
        suspendRuntimeForLifecycle()
    }

    private func suspendRuntimeForLifecycle() {
        guard !backgroundCleanupInFlight else { return }
        backgroundCleanupInFlight = true
        // Ask iOS for a short grace period so the ordered kernel/RemoteCall
        // teardown can complete before the process is suspended or killed.
        endBackgroundCleanup()
        backgroundCleanupTask = UIApplication.shared.beginBackgroundTask(withName: "Sileo-lite lifecycle teardown") { [weak self] in
            Task { @MainActor in
                AppLog.shared.log(.error, .app, "Background lifecycle teardown grant expired")
                self?.backgroundCleanupInFlight = false
                self?.endBackgroundCleanup()
            }
        }
        Task { @MainActor [weak self] in
            await AppModel.shared.handleAppDidEnterBackground()
            self?.backgroundCleanupInFlight = false
            self?.endBackgroundCleanup()
        }
    }

    func applicationWillTerminate(_ application: UIApplication) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        AppLog.shared.log(.info, .app, "Application terminating; final kernel cleanup")
        laramgr.shared.terminateForLifecycle()
    }

    private func endBackgroundCleanup() {
        guard backgroundCleanupTask != .invalid else { return }
        let task = backgroundCleanupTask
        backgroundCleanupTask = .invalid
        UIApplication.shared.endBackgroundTask(task)
    }

    #if DEBUG
    private static func findSourcesController(in controller: UIViewController?) -> SourcesViewController? {
        guard let controller else { return nil }
        if let sources = controller as? SourcesViewController { return sources }
        if let navigation = controller as? UINavigationController {
            for child in navigation.viewControllers {
                if let found = findSourcesController(in: child) { return found }
            }
        }
        if let tab = controller as? UITabBarController {
            for child in tab.viewControllers ?? [] {
                if let found = findSourcesController(in: child) { return found }
            }
        }
        if let split = controller as? UISplitViewController {
            for child in split.viewControllers {
                if let found = findSourcesController(in: child) { return found }
            }
        }
        for child in controller.children {
            if let found = findSourcesController(in: child) { return found }
        }
        return nil
    }
    #endif

    /// Cold launching a document can deliver the URL both in launch options and
    /// through application(_:open:). Sileo-lite must present exactly one review.
    private func scheduleLocalDebReview(_ url: URL) {
        let normalized = url.standardizedFileURL
        let now = Date()
        if pendingDebReviewURL == normalized
            || (lastScheduledDebURL == normalized && now.timeIntervalSince(lastScheduledDebDate) < 2) {
            AppLog.shared.log(.debug, .app, "Ignoring duplicate local .deb open request",
                              detail: normalized.lastPathComponent)
            return
        }
        lastScheduledDebURL = normalized
        lastScheduledDebDate = now
        pendingDebReviewURL = normalized
        AppLog.shared.log(.debug, .app, "Received local .deb open request",
                          detail: normalized.lastPathComponent)
        scheduleDebReviewPresentation(after: 0.35)
    }

    private func scheduleDebReviewPresentation(after delay: TimeInterval) {
        debReviewWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let url = self.pendingDebReviewURL else { return }
            guard UIApplication.shared.applicationState == .active, self.window?.rootViewController != nil else { return }
            self.pendingDebReviewURL = nil
            self.presentLocalDebReview(url)
        }
        debReviewWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func presentLocalDebReview(_ url: URL) {
        guard let root = window?.rootViewController else { return }
        AppLog.shared.log(.debug, .app, "Presenting local .deb review",
                          detail: url.lastPathComponent)
        var presenter = root
        while let presented = presenter.presentedViewController, !(presented is UIAlertController) {
            presenter = presented
        }
        let review = SileoLocalPackageReviewController(fileURL: url, presentedModally: true)
        let navigation = SileoNavigationController(rootViewController: review)
        navigation.modalPresentationStyle = .formSheet
        if let alert = presenter.presentedViewController as? UIAlertController {
            alert.dismiss(animated: false) {
                presenter.present(navigation, animated: true)
            }
        } else {
            presenter.present(navigation, animated: true)
        }
    }

    /// The library site greets the user once per cold launch. The modal is
    /// read-only and does not delay or auto-start any kernel operation.
    private func presentWelcomeIfNeeded() {
        guard !welcomePresented,
              pendingDebReviewURL == nil,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
              UIApplication.shared.applicationState == .active,
              let root = window?.rootViewController else { return }
        var presenter = root
        while let presented = presenter.presentedViewController, !(presented is UIAlertController) {
            presenter = presented
        }
        guard !(presenter.presentedViewController is UIAlertController) else { return }
        welcomePresented = true
        AppLog.shared.log(.info, .app, "Presenting Sileo-lite library welcome")
        let welcome = SileoLiteWelcomeViewController()
        presenter.present(welcome, animated: true)
    }
}

/// Connects the imported original UI to Sileo-lite's own observable data layer.
@MainActor
final class CompatRuntime {
    static let shared = CompatRuntime()
    private var cancellables = Set<AnyCancellable>()
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        let model = AppModel.shared
        let changed: () -> Void = { [weak self] in self?.modelChanged() }
        model.$catalog.receive(on: DispatchQueue.main).sink { _ in changed() }.store(in: &cancellables)
        model.$installed.receive(on: DispatchQueue.main).sink { _ in changed() }.store(in: &cancellables)
        model.$sources.receive(on: DispatchQueue.main).sink { _ in changed() }.store(in: &cancellables)
        model.$queue.receive(on: DispatchQueue.main).sink { _ in changed() }.store(in: &cancellables)
        Task { @MainActor in
            await model.bootstrap()
            self.modelChanged()
        }
    }

    private func modelChanged() {
        DownloadManager.shared.reloadData(recheckPackages: false)
        NotificationCenter.default.post(name: PackageListManager.reloadNotification, object: nil)
        NotificationCenter.default.post(name: PackageListManager.stateChange, object: nil)
        NotificationCenter.default.post(name: PackageListManager.installChange, object: nil)
    }
}
