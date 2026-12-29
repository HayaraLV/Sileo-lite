import UIKit
import Combine

@main
final class SileoLiteAppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private var lastScheduledDebURL: URL?
    private var lastScheduledDebDate = Date.distantPast
    private var pendingDebReviewURL: URL?
    private var debReviewWorkItem: DispatchWorkItem?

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
            SileoLiteRuntimeTab.install(in: tab)
        }
        CompatRuntime.shared.start()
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
        guard pendingDebReviewURL != nil else { return }
        scheduleDebReviewPresentation(after: 0.35)
    }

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
