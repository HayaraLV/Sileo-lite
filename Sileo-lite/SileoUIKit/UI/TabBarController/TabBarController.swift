//
//  TabBarController.swift
//  Sileo
//
//  Created by CoolStar on 4/20/20.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import Foundation
import LNPopupController

private final class PopupDockView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        nil
    }
}

class TabBarController: UITabBarController, UITabBarControllerDelegate {
    static var singleton: TabBarController?
    private var downloadsController: UINavigationController?
    private(set) public var popupIsPresented = false
    private var popupLock = DispatchSemaphore(value: 1)
    private var shouldSelectIndex = -1
    private var fuckedUpSources = false
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        delegate = self
        TabBarController.singleton = self
        localizeTabBarTitles()
        
        downloadsController = UINavigationController(rootViewController: DownloadManager.shared.viewController)
        downloadsController?.isNavigationBarHidden = true
        downloadsController?.popupItem.title = ""
        downloadsController?.popupItem.subtitle = ""
        
        weak var weakSelf = self
        NotificationCenter.default.addObserver(weakSelf as Any,
                                               selector: #selector(updateSileoColors),
                                               name: SileoThemeManager.sileoChangedThemeNotification,
                                               object: nil)
        updateSileoColors()
    }

    private func localizeTabBarTitles() {
        for controller in viewControllers ?? [] {
            let localizationKey: String?
            if controller is SourcesSplitViewController {
                localizationKey = "Sources_Page"
            } else if let navigation = controller as? UINavigationController,
                      let root = navigation.viewControllers.first {
                if root is FeaturedViewController {
                    localizationKey = "Featured_Page"
                } else if let packageList = root as? PackageListViewController,
                          !packageList.localizableTitle.isEmpty {
                    localizationKey = packageList.localizableTitle
                } else {
                    localizationKey = nil
                }
            } else {
                localizationKey = nil
            }
            guard let localizationKey else { continue }
            let title = String(localizationKey: localizationKey)
            controller.tabBarItem.title = title
            controller.tabBarItem._setInternalTitle(title)
        }
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        self.updatePopup()
    }
    
    func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        shouldSelectIndex = tabBarController.selectedIndex
        return true
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        if shouldSelectIndex == tabBarController.selectedIndex {
            if let splitViewController = viewController as? UISplitViewController {
                if let navController = splitViewController.viewControllers[0] as? UINavigationController {
                    navController.popToRootViewController(animated: true)
                }
            }
        }
        let reselected = shouldSelectIndex == tabBarController.selectedIndex
        if reselected,
           let navController = viewController as? UINavigationController,
           let packageList = navController.viewControllers.first as? PackageListViewController {
            if packageList.localizableTitle == "Search_Page" {
                packageList.searchController?.searchBar.becomeFirstResponder()
            } else if packageList.localizableTitle == "Packages_Page",
                      let collectionView = packageList.collectionView {
                let yVal = -1 * collectionView.adjustedContentInset.top
                collectionView.setContentOffset(CGPoint(x: 0, y: yVal), animated: true)
            }
        }
        if let sourcesSVC = viewController as? UISplitViewController, !fuckedUpSources {
            if let sourcesNaVC = sourcesSVC.viewControllers[0] as? SileoNavigationController {
                if sourcesNaVC.presentedViewController == nil {
                    sourcesNaVC.popToRootViewController(animated: false)
                }
            }
            fuckedUpSources = true
        }
        if viewController as? SileoNavigationController != nil { return }
        if viewController as? SourcesSplitViewController != nil { return }
        fatalError("View Controller mismatch")
    }
    
    func presentPopup() {
        presentPopup(completion: nil)
    }
    
    func presentPopup(completion: (() -> Void)?) {
        guard let downloadsController = downloadsController,
              !popupIsPresented
        else {
            if let completion = completion {
                completion()
            }
            return
        }
        
        popupLock.wait()
        defer {
            popupLock.signal()
        }
        
        popupIsPresented = true
        self.popupContentView.popupCloseButtonAutomaticallyUnobstructsTopBars = false
        self.popupBar.toolbar.tag = WHITE_BLUR_TAG
        self.popupBar.barStyle = .prominent
        
        self.updateSileoColors()
        
        self.popupBar.toolbar.setBackgroundImage(nil, forToolbarPosition: .any, barMetrics: .default)
        self.popupBar.tabBarHeight = self.tabBar.frame.height
        if UIDevice.current.userInterfaceIdiom == .pad {
            self.popupBar.isInlineWithTabBar = true
            self.popupBar.tabBarHeight += 1
        }
        self.popupBar.progressViewStyle = .bottom
        self.popupInteractionStyle = .drag
        let originalCompletion = completion
        self.presentPopupBar(withContentViewController: downloadsController, animated: true) { [weak self] in
            self?.capturePopupShadowOverlay()
            self?.updatePopupShadowInterception()
            originalCompletion?()
        }
        
        self.updateSileoColors()
    }

    /// LNPopupController adds a full-screen `_popupShadowView` next to the
    /// popup content. Its dismissal removes the bar and content but leaves the
    /// shadow in the root view; when its alpha/interaction state is stale it
    /// swallows every tap intended for the bottom tab bar. Keep a reference so
    /// it can never intercept touches while the popup is closed and remove it
    /// completely when the popup bar is dismissed.
    private weak var popupShadowOverlay: UIView?

    private func capturePopupShadowOverlay() {
        if let existing = popupShadowOverlay, existing.superview === view { return }
        let width = view.bounds.width
        let height = view.bounds.height
        for subview in view.subviews {
            guard type(of: subview) == UIView.self,
                  subview !== popupDockView,
                  abs(subview.bounds.width - width) < 0.5,
                  abs(subview.bounds.height - height) < 0.5,
                  let recognizers = subview.gestureRecognizers,
                  recognizers.contains(where: { $0 is UITapGestureRecognizer }) else { continue }
            popupShadowOverlay = subview
            return
        }
    }

    private func removePopupShadowOverlay() {
        popupShadowOverlay?.isUserInteractionEnabled = false
        popupShadowOverlay?.removeFromSuperview()
        popupShadowOverlay = nil
    }

    private func updatePopupShadowInterception() {
        guard popupIsPresented else {
            removePopupShadowOverlay()
            return
        }
        capturePopupShadowOverlay()
        // LNPopupController leaves its full-screen backdrop behind after a
        // popup bar is dismissed. While the bar is only presented it must not
        // intercept touches; only an open popup may use it to dismiss on an
        // outside tap.
        let state = popupPresentationState
        popupShadowOverlay?.isUserInteractionEnabled = state == .open
    }

    /// iOS 26 nests the real tab bar inside `_UITabBarContainerWrapperView`,
    /// which only covers the 83pt bar strip. LNPopupController inserts its
    /// full-screen popup content next to the tab bar (inside that strip), so
    /// touches above the strip fall through to the tab content underneath and
    /// the popup bar is laid out in the wrong coordinate space (blank labels,
    /// dead Confirm/Clear buttons). Give LNPopupController an invisible docking
    /// view that lives directly in our full-screen root view so both the popup
    /// bar and its content are siblings of our root view in root coordinates.
    private lazy var popupDockView: UIView = {
        let view = PopupDockView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }()

    private func ensurePopupDockView() {
        guard isViewLoaded else { return }
        if popupDockView.superview !== self.view {
            self.view.insertSubview(popupDockView, at: 0)
        }
    }

    override var bottomDockingViewForPopupBar: UIView? {
        ensurePopupDockView()
        return popupDockView
    }

    override var defaultFrameForBottomDockingView: CGRect {
        var tabBarFrame = CGRect(x: 0,
                                 y: self.view.bounds.height - self.tabBar.frame.height,
                                 width: self.view.bounds.width,
                                 height: self.tabBar.frame.height)
        if UIDevice.current.userInterfaceIdiom == .pad {
            tabBarFrame.origin.x = 0
            tabBarFrame.size.width = self.view.bounds.width
            if tabBarFrame.width >= 768 {
                tabBarFrame.size.width -= 320
            }
        }
        return tabBarFrame
    }
    
    func dismissPopup() {
        dismissPopup(completion: nil)
    }
    
    func dismissPopup(completion: (() -> Void)?) {
        guard popupIsPresented else {
            if let completion = completion {
                completion()
            }
            return
        }
        
        popupLock.wait()
        defer {
            popupLock.signal()
        }
        
        popupIsPresented = false
        popupShadowOverlay?.isUserInteractionEnabled = false
        let originalCompletion = completion
        let cleanup: (() -> Void)? = { [weak self] in
            self?.removePopupShadowOverlay()
            originalCompletion?()
        }
        self.dismissPopupBar(animated: true, completion: cleanup)
    }
    
    func presentPopupController() {
        self.presentPopupController(completion: nil)
    }
    
    func presentPopupController(completion: (() -> Void)?) {
        guard popupIsPresented else {
            if let completion = completion {
                completion()
            }
            return
        }
        
        popupLock.wait()
        defer {
            popupLock.signal()
        }
        
        let originalCompletion = completion
        self.openPopup(animated: true) { [weak self] in
            self?.capturePopupShadowOverlay()
            self?.updatePopupShadowInterception()
            originalCompletion?()
        }
    }
    
    func dismissPopupController() {
        self.dismissPopupController(completion: nil)
    }
    
    func dismissPopupController(completion: (() -> Void)?) {
        guard popupIsPresented else {
            completion?()
            return
        }
        
        popupLock.wait()
        defer {
            popupLock.signal()
        }
        
        popupShadowOverlay?.isUserInteractionEnabled = false
        self.closePopup(animated: true, completion: completion)
    }
    
    func updatePopup() {
        updatePopup(completion: nil)
    }
    
    func updatePopup(completion: (() -> Void)? = nil, bypass: Bool = false) {
        func hideRegardless() {
            if UIDevice.current.userInterfaceIdiom == .pad && self.view.frame.width >= 768 {
                downloadsController?.popupItem.title = String(localizationKey: "Queued_Package_Status")
                downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), 0)
                self.presentPopup(completion: completion)
            } else {
                self.dismissPopup(completion: completion)
            }
        }
        if bypass {
            hideRegardless()
            return
        }
        let manager = DownloadManager.shared
        if manager.lockedForInstallation {
            downloadsController?.popupItem.title = String(localizationKey: "Installing_Package_Status")
            downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), manager.readyPackages())
            downloadsController?.popupItem.progress = Float(manager.totalProgress)
            self.presentPopup(completion: completion)
        } else if manager.downloadingPackages() > 0 {
            downloadsController?.popupItem.title = String(localizationKey: "Downloading_Package_Status")
            downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), manager.downloadingPackages())
            downloadsController?.popupItem.progress = 0
            self.presentPopup(completion: completion)
        } else if manager.operationCount() > 0 {
            downloadsController?.popupItem.title = String(localizationKey: "Queued_Package_Status")
            downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), manager.operationCount())
            downloadsController?.popupItem.progress = 0
            self.presentPopup(completion: completion)
        } else if manager.readyPackages() > 0 {
            downloadsController?.popupItem.title = String(localizationKey: "Ready_Status")
            downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), manager.readyPackages())
            downloadsController?.popupItem.progress = 0
            self.presentPopup(completion: completion)
        } else if manager.uninstallingPackages() > 0 {
            downloadsController?.popupItem.title = String(localizationKey: "Removal_Queued_Package_Status")
            downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), manager.uninstallingPackages())
            downloadsController?.popupItem.progress = 0
            self.presentPopup(completion: completion)
        } else {
            hideRegardless()
        }
        if ProcessInfo.processInfo.environment["SILEO_DEBUG_OPEN_QUEUE"] == "1" {
            AppLog.shared.log(.info, .app, "DEBUG popup update",
                              detail: "ops=\(manager.operationCount()) title=\(downloadsController?.popupItem.title ?? "nil") subtitle=\(downloadsController?.popupItem.subtitle ?? "nil") presented=\(popupIsPresented) state=\(popupPresentationState.rawValue)")
        }
    }
    
    override var insetsForBottomDockingView: UIEdgeInsets {
        if UIDevice.current.userInterfaceIdiom == .pad {
            if self.view.bounds.width < 768 {
                return .zero
            }
            return UIEdgeInsets(top: self.tabBar.frame.height, left: self.view.bounds.width - 320, bottom: 0, right: 0)
        }
        return .zero
    }
    
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        updateSileoColors()
    }
    
    @objc func updateSileoColors() {
        if UIColor.isDarkModeEnabled {
            self.popupBar.systemBarStyle = .black
            self.popupBar.toolbar.barStyle = .black
        } else {
            self.popupBar.systemBarStyle = .default
            self.popupBar.toolbar.barStyle = .default
        }
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        self.tabBar.itemPositioning = .centered
        if UIDevice.current.userInterfaceIdiom == .pad {
            self.updatePopup()
        }
        updatePopupShadowInterception()
    }
    
    #if DEBUG
    func debugLogPopup(_ tag: String) {
        let bar = self.popupBar
        let barSuper = bar.superview.map { "\(String(describing: type(of: $0)))(\($0.frame))" } ?? "nil"
        let contentSuper = self.popupContentView.superview.map { "\(String(describing: type(of: $0)))(\($0.frame))" } ?? "nil"
        let barRect = bar.convert(bar.bounds, to: nil)
        func dump(_ v: UIView, depth: Int = 0) -> [String] {
            guard depth < 4 else { return [] }
            var out: [String] = []
            let label = v as? UILabel
            let textPart = label.map { " text=\($0.text ?? "nil")" } ?? ""
            out.append("\(String(repeating: " ", count: depth))\(String(describing: type(of: v))) frame=\(v.frame) hidden=\(v.isHidden) alpha=\(v.alpha)\(textPart)")
            for sub in v.subviews { out += dump(sub, depth: depth + 1) }
            return out
        }
        let hitPoint = bar.convert(CGPoint(x: bar.bounds.midX, y: bar.bounds.midY), to: nil)
        let hitView = bar.window?.hitTest(hitPoint, with: nil)
        let rootSubviews = self.view.subviews.map {
            "\(String(describing: type(of: $0)))(\($0.frame),hidden=\($0.isHidden),ui=\($0.isUserInteractionEnabled))"
        }
        AppLog.shared.log(.info, .app, "DEBUG popup bar \(tag)",
                          detail: "barFrame=\(bar.frame) barWindowRect=\(barRect) hidden=\(bar.isHidden) alpha=\(bar.alpha) barSuper=\(barSuper) contentSuper=\(contentSuper) barHit=\(hitView.map { String(describing: type(of: $0)) } ?? "nil") rootSubviews=\(rootSubviews) tree=\(dump(bar).joined(separator: " | "))")
    }
    #endif

    public func displayError(_ string: String) {
        if !Thread.isMainThread {
            DispatchQueue.main.async {
                self.displayError(string)
            }
            return
        }
        let alertController = UIAlertController(title: String(localizationKey: "Unknown", type: .error), message: string, preferredStyle: .alert)
        alertController.addAction(UIAlertAction(title: String(localizationKey: "OK"), style: .default))
        self.present(alertController, animated: true, completion: nil)
    }
}
