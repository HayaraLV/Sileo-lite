//
//  PackageListViewController.swift
//  Sileo
//
//  Created by CoolStar on 8/14/19.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import Foundation
import Evander
import os
import SwipeCellKit
import UniformTypeIdentifiers

var searchHistory: [String] {
    get {
        return UserDefaults.standard.stringArray(forKey: "UserSearchHistory") ?? []
    }
    
    set {
        UserDefaults.standard.set(Array(Set(newValue)), forKey: "UserSearchHistory")
    }
}

class PackageListViewController: SileoViewController, UIGestureRecognizerDelegate {
    @IBOutlet final var collectionView: UICollectionView?
    @IBOutlet final var downloadsButton: UIBarButtonItem?
    
    @IBInspectable final var showSearchField: Bool = false
    @IBInspectable final var showUpdates: Bool = false
    private var configuredShowUpdates: Bool = false
    @IBInspectable final var showLocalImport: Bool = false
    @IBInspectable final public var loadProvisional: Bool = false
     
    @IBInspectable final public var packagesLoadIdentifier: String = ""
    final public var repoContext: Repo?
    final private var showProvisional: Bool = false
    
    final private var packages: [Package] = []
    final private var availableUpdates: [Package] = []
    final private var ignoredUpdates: [Package] = []
    final private var searchCache: [String: [Package]] = [:]
    final private var provisionalPackages: [ProvisionalPackage] = []
    final private var cachedInstalled: [Package]?
    
    private var displaySettings = false
    
    private let searchingQueue = DispatchQueue(label: "Sileo.PackageList.Searching", qos: .userInitiated)
    private var updatingCount = 0 {
        didSet {
            if updatingCount < 0 {
                updatingCount = 0
            }
        }
    }
    private var canisterHeartbeat: Timer?
    private var packagesImportItem: UIBarButtonItem?
    private var packagesEditItem: UIBarButtonItem?
    private var packagesRemoveItem: UIBarButtonItem?
    private var selectedPackageIDs: Set<String> = []
    private var removingPackages = false
    private var packagesLoaded = false
    private lazy var packagesEmptyView = PackageListEmptyStateView()
    
    @IBInspectable var localizableTitle: String = ""
    
    var showSearchHistory: Bool {
        // make sure we're on the search page
        guard let title = navigationItem.title, title == String(localizationKey: "Search_Page") else {
            return false
        }
        return !searchHistory.isEmpty && (searchController?.searchBar.text?.isEmpty ?? false)
    }
    
    var searchController: UISearchController?
    
    @objc func updateSileoColors() {
        self.statusBarStyle = .default
        if let textField = searchController?.searchBar.value(forKey: "searchField") as? UITextField {
            textField.textColor = .sileoLabel
        }
        (collectionView?.backgroundView as? PackageListEmptyStateView)?.applyColors()
    }
    
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        updateSileoColors()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateSileoColors()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        self.navigationController?.navigationBar._hidesShadow = true
        
        guard #available(iOS 13, *) else {
            if showSearchField {
                self.navigationItem.hidesSearchBarWhenScrolling = false
            }
            return
        }
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        self.navigationController?.navigationBar._hidesShadow = false
        
        guard let visibleCells = collectionView?.visibleCells else {
            return
        }
        for cell in visibleCells {
            if let packageCell = cell as? PackageCollectionViewCell {
                packageCell.hideSwipe(animated: false)
            }
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configuredShowUpdates = showUpdates
        
        if loadProvisional {
            showProvisional = UserDefaults.standard.bool(forKey: "ShowProvisional", fallback: true)
            _ = NotificationCenter.default.addObserver(forName: Notification.Name("ShowProvisional"), object: nil, queue: nil) { _ in
                self.showProvisional = UserDefaults.standard.bool(forKey: "ShowProvisional", fallback: true)
                self.collectionView?.reloadData()
            }
        }
        
        if showUpdates {
            _ = NotificationCenter.default.addObserver(forName: Notification.Name("ShowIgnoredUpdates"), object: nil, queue: nil) { _ in
                self.reloadUpdates()
            }
        }

        if showLocalImport {
            let importBtn = SileoCircularAddButton(accessibilityLabel: "Import Local .deb Packages")
            importBtn.accessibilityIdentifier = "packages-import-local"
            importBtn.addTarget(self, action: #selector(self.openLocalImport(_:)), for: .touchUpInside)
            let importItem = UIBarButtonItem(customView: importBtn)
            packagesImportItem = importItem
            self.navigationItem.rightBarButtonItem = importItem

            let editItem = UIBarButtonItem(title: String(localizationKey: "Edit"),
                                           style: .done,
                                           target: self,
                                           action: #selector(togglePackageEditing(_:)))
            editItem.accessibilityIdentifier = "packages-edit"
            packagesEditItem = editItem
            navigationItem.leftBarButtonItem = editItem

            let removeItem = UIBarButtonItem(title: String(localizationKey: "Remove"),
                                             style: .done,
                                             target: self,
                                             action: #selector(removeSelectedTweaks(_:)))
            removeItem.tintColor = .systemRed
            removeItem.isEnabled = false
            removeItem.accessibilityIdentifier = "packages-remove-selected"
            packagesRemoveItem = removeItem
        }
        
        if !localizableTitle.isEmpty {
            self.title = String(localizationKey: localizableTitle)
        }
        
        NotificationCenter.default.addObserver(self, selector: #selector(self.reloadData),
                                               name: PackageListManager.reloadNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(self.reloadStates(_:)), name: PackageListManager.stateChange, object: nil)
        if self.showUpdates {
            NotificationCenter.default.addObserver(self, selector: #selector(self.reloadUpdates),
                                                   name: PackageListManager.prefsNotification,
                                                   object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(self.reloadUpdates), name: PackageListManager.installChange, object: nil)
        }
        if loadProvisional {
            NotificationCenter.default.addObserver(self, selector: #selector(self.reloadData),
                                                   name: CanisterResolver.refreshList,
                                                   object: nil)
        }
        
        // A value of exactly 17.0 (the default) causes the text to auto-shrink
        UITextField.appearance(whenContainedInInstancesOf: [UISearchBar.self]).defaultTextAttributes = [
            NSAttributedString.Key.font: UIFont.systemFont(ofSize: 17.01)
        ]
        
        searchController = UISearchController(searchResultsController: nil)
        searchController?.searchBar.placeholder = String(localizationKey: "Package_Search.Placeholder")
        if #available(iOS 13, *) {
            searchController?.searchBar.searchTextField.semanticContentAttribute = (LanguageHelper.shared.isRtl ?? false) ? .forceRightToLeft : .forceLeftToRight
        } else {
            let textfieldOfSearchBar = searchController?.searchBar.value(forKey: "searchField") as? UITextField
            textfieldOfSearchBar?.semanticContentAttribute = (LanguageHelper.shared.isRtl ?? false) ? .forceRightToLeft : .forceLeftToRight
        }
        searchController?.searchBar.delegate = self
        searchController?.searchResultsUpdater = self
        searchController?.obscuresBackgroundDuringPresentation = false
        searchController?.hidesNavigationBarDuringPresentation = true
        
        self.navigationController?.navigationBar.superview?.tag = WHITE_BLUR_TAG
        
        self.navigationItem.hidesSearchBarWhenScrolling = false
        self.navigationItem.searchController = searchController
        self.definesPresentationContext = true
        
        var sbTextField: UITextField?
        if #available(iOS 13, *) {
            sbTextField = searchController?.searchBar.searchTextField
        } else {
            sbTextField = searchController?.searchBar.value(forKey: "_searchField") as? UITextField
        }
        sbTextField?.font = UIFont.systemFont(ofSize: 13)
        
        let tapRecognizer = UITapGestureRecognizer(target: searchController?.searchBar, action: #selector(UISearchBar.resignFirstResponder))
        tapRecognizer.cancelsTouchesInView = false
        tapRecognizer.delegate = self
        
        if let collectionView = collectionView {
            collectionView.addGestureRecognizer(tapRecognizer)
            collectionView.register(UINib(nibName: "PackageCollectionViewCell", bundle: nil),
                                    forCellWithReuseIdentifier: "PackageListViewCellIdentifier")
        
            let flowLayout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout
            // Keep the navigation search bar as the only thing that stays
            // visible while scrolling. Section headers (Installed / sort)
            // scroll away with the content.
            flowLayout?.sectionHeadersPinToVisibleBounds = false
        
            collectionView.register(UINib(nibName: "PackageListHeader", bundle: nil),
                                    forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                                    withReuseIdentifier: "PackageListHeader")
            collectionView.register(UINib(nibName: "PackageListHeaderBlank", bundle: nil),
                                    forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                                    withReuseIdentifier: "PackageListHeaderBlank")
            collectionView.register(SearchHistoryCollectionViewCell.self,
                                    forCellWithReuseIdentifier: "HistoryViewCellIdentifier")
            
            self.registerForPreviewing(with: self, sourceView: collectionView)
        }
        DispatchQueue.global(qos: .userInteractive).async {
            let packageMan = PackageListManager.shared
            
            if !self.showSearchField {
                let pkgs = packageMan.packageList(identifier: self.packagesLoadIdentifier, sortPackages: true, repoContext: self.repoContext)
                self.packages = pkgs
                self.searchCache[""] = pkgs
                AppLog.shared.log(.debug, .package, "Package list loaded",
                                  detail: "identifier=\(self.packagesLoadIdentifier) count=\(pkgs.count)")
                if let controller = self.searchController {
                    DispatchQueue.main.async { self.updateSearchResults(for: controller) }
                }
            }
            if self.showUpdates {
                let updates = packageMan.availableUpdates()
                self.availableUpdates = updates.filter({ $0.1?.wantInfo != .hold }).map({ $0.0 })
                if UserDefaults.standard.bool(forKey: "ShowIgnoredUpdates", fallback: true) {
                    self.ignoredUpdates = updates.filter({ $0.1?.wantInfo == .hold }).map({ $0.0 })
                }
            }
            
            DispatchQueue.main.async {
                if !self.availableUpdates.isEmpty {
                    self.navigationController?.tabBarItem.badgeValue = String(format: "%ld", self.availableUpdates.count)
                } else {
                    self.navigationController?.tabBarItem.badgeValue = nil
                }
                
                if let searchController = self.searchController {
                    self.updateSearchResults(for: searchController)
                }
            }
        }
    }

    @objc private func togglePackageEditing(_ sender: Any?) {
        setEditing(!isEditing, animated: true)
    }

    override func setEditing(_ editing: Bool, animated: Bool) {
        guard showLocalImport else { return }
        super.setEditing(editing, animated: animated)
        guard let collectionView else { return }
        // UICollectionView selection is not tied to UIViewController editing,
        // so manage it explicitly and keep the navigation contract (Edit on
        // the left, Remove on the right) in sync with the Sources screen.
        let previouslySelected = collectionView.indexPathsForSelectedItems ?? []
        collectionView.allowsMultipleSelection = false
        collectionView.allowsMultipleSelectionDuringEditing = false
        previouslySelected.forEach { collectionView.deselectItem(at: $0, animated: false) }
        selectedPackageIDs.removeAll()
        collectionView.allowsMultipleSelection = editing
        collectionView.allowsMultipleSelectionDuringEditing = editing
        updatePackageEditingNavigation()
        collectionView.reloadData()
        updatePackagesEmptyState()
    }

    private func updatePackageEditingNavigation() {
        guard showLocalImport else { return }
        packagesEditItem?.title = String(localizationKey: isEditing ? "Done" : "Edit")
        if isEditing {
            packagesEditItem?.isEnabled = !removingPackages
            let base = String(localizationKey: "Remove")
            packagesRemoveItem?.title = selectedPackageIDs.isEmpty
                ? base
                : "\(base) (\(selectedPackageIDs.count))"
            packagesRemoveItem?.isEnabled = !selectedPackageIDs.isEmpty
                && !removingPackages
                && !AppModel.shared.isApplying
            navigationItem.rightBarButtonItem = packagesRemoveItem
        } else {
            packagesRemoveItem?.isEnabled = false
            navigationItem.rightBarButtonItem = packagesImportItem
            packagesEditItem?.isEnabled = packagesLoaded && !packages.isEmpty && !removingPackages
        }
    }

    private func updatePackagesEmptyState() {
        guard isViewLoaded, showLocalImport else { return }
        let query = (searchController?.searchBar.text ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let hasContent = !packages.isEmpty
            || !availableUpdates.isEmpty
            || !ignoredUpdates.isEmpty
            || !provisionalPackages.isEmpty
        let shouldShowEmpty = packagesLoaded
            && query.isEmpty
            && !hasContent
            && !isEditing
        if shouldShowEmpty {
            packagesEmptyView.applyColors()
            collectionView?.backgroundView = packagesEmptyView
        } else if collectionView?.backgroundView === packagesEmptyView {
            collectionView?.backgroundView = nil
        }
        if !isEditing {
            packagesEditItem?.isEnabled = packagesLoaded && !packages.isEmpty && !removingPackages
        }
    }

    private func editablePackageID(at indexPath: IndexPath) -> String? {
        let section = findWhatFuckingSectionThisIs(indexPath.section)
        guard section == .packages || section == .reallyBoringList,
              let package = packages[safe: indexPath.row] else { return nil }
        return package.packageID
    }

    @objc private func removeSelectedTweaks(_ sender: Any?) {
        guard !removingPackages, !selectedPackageIDs.isEmpty else { return }
        let ids = selectedPackageIDs
        let names = ids.compactMap { packageID in
            compatMain { AppModel.shared.installedPackage(for: packageID)?.name }
        }.sorted()
        let alert = UIAlertController(
            title: "Remove Selected Tweaks?",
            message: "Stop active effects and remove \(names.count) package(s):\n\n\(names.joined(separator: "\n"))",
            preferredStyle: .alert
        )
        alert.view.tintColor = SileoThemeManager.shared.tintColor
        alert.addAction(UIAlertAction(title: String(localizationKey: "Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: String(localizationKey: "Remove"), style: .destructive) { [weak self] _ in
            // Let the confirmation alert finish dismissing before presenting
            // the blocking progress alert.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self?.performSelectedRemoval(ids)
            }
        })
        present(alert, animated: true)
    }

    private func performSelectedRemoval(_ ids: Set<String>) {
        guard !ids.isEmpty, !removingPackages else { return }
        removingPackages = true
        updatePackageEditingNavigation()
        let progress = UIAlertController(title: "Removing Selected Tweaks",
                                         message: "Stopping active effects and removing \(ids.count) package(s)…",
                                         preferredStyle: .alert)
        present(progress, animated: true)
        Task { @MainActor [weak self] in
            let ok = await AppModel.shared.removePackages(ids)
            guard let self else { return }
            self.removingPackages = false
            progress.dismiss(animated: true) { [weak self] in
                guard let self else { return }
                self.setEditing(false, animated: false)
                self.reloadData()
                if ok {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } else if self.view.window != nil {
                    let error = UIAlertController(title: "Could Not Remove Tweaks",
                                                  message: AppModel.shared.errorMessage ?? "The removal did not complete.",
                                                  preferredStyle: .alert)
                    error.addAction(UIAlertAction(title: "OK", style: .cancel))
                    self.present(error, animated: true)
                }
            }
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        searchController?.searchBar.isFirstResponder ?? false
    }
    
    func controller(package: Package) -> PackageActions {
        NativePackageViewController.viewController(for: package)
    }
    
    func controller(indexPath: IndexPath) -> PackageActions? {
        switch findWhatFuckingSectionThisIs(indexPath.section) {
        case .canister:
            let pro = provisionalPackages[indexPath.row]
            guard let package = CanisterResolver.package(pro) else { return nil }
            return controller(package: package)
        case .ignoredUpdates: return controller(package: ignoredUpdates[indexPath.row])
        case .packages, .reallyBoringList: return controller(package: packages[indexPath.row])
        case .updates: return controller(package: availableUpdates[indexPath.row])
        case .searchHistoryList:
            searchController?.searchBar.text = searchHistory[safe: indexPath.row]
            return nil
        }
    }

    @objc func reloadData() {
        if isEditing { setEditing(false, animated: false) }
        self.searchCache = [:]
        self.cachedInstalled = nil
        if showUpdates {
            self.reloadUpdates()
        } else {
            if let searchController = self.searchController {
                self.updateSearchResults(for: searchController)
            }
        }
    }
    
    @objc func reloadStates(_ notification: Notification) {
        let wasInstall = notification.object as? Bool ?? false
        Thread.mainBlock { [weak self] in
            guard let self = self else { return }
            let packageCells = self.collectionView?.visibleCells.compactMap { $0 as? PackageCollectionViewCell } ?? []
            if wasInstall {
                packageCells.forEach { $0.stateBadgeView?.isHidden = true }
            } else {
                packageCells.forEach { $0.refreshState() }
            }
        }
    }
        
    @objc func reloadUpdates() {
        if showUpdates {
            DispatchQueue.global(qos: .userInteractive).async {
                let updates = PackageListManager.shared.availableUpdates()
                self.availableUpdates = updates.filter({ $0.1?.wantInfo != .hold }).map({ $0.0 })
                if UserDefaults.standard.bool(forKey: "ShowIgnoredUpdates", fallback: true) {
                    self.ignoredUpdates = updates.filter({ $0.1?.wantInfo == .hold }).map({ $0.0 })
                } else {
                    self.ignoredUpdates.removeAll()
                }
                DispatchQueue.main.async {
                    if !self.availableUpdates.isEmpty {
                        self.navigationController?.tabBarItem.badgeValue = String(format: "%ld", self.availableUpdates.count)
                        UIApplication.shared.applicationIconBadgeNumber = self.availableUpdates.count
                    } else {
                        self.navigationController?.tabBarItem.badgeValue = nil
                        UIApplication.shared.applicationIconBadgeNumber = 0
                    }
                    self.cachedInstalled = nil
                    self.searchCache = [:]
                    if let searchController = self.searchController {
                        self.updateSearchResults(for: searchController)
                    }
                }
            }
        }
    }
    
    @objc func exportButtonClicked(_ button: UIButton?) {
        let alert = UIAlertController(title: String(localizationKey: "Export"), message: String(localizationKey: "Export_Packages"), preferredStyle: .alert)
        
        let defaultAction = UIAlertAction(title: String(localizationKey: "Export_Yes"), style: .default, handler: { _ in
            let pkgs = self.getPackages()
            let activityVC = UIActivityViewController(activityItems: [pkgs], applicationActivities: nil)

            activityVC.popoverPresentationController?.sourceView = self.view
            activityVC.popoverPresentationController?.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 0, height: 0)

            self.present(activityVC, animated: true, completion: nil)
        })
        
        alert.addAction(defaultAction)
        
        let cancelAction = UIAlertAction(title: String(localizationKey: "Export_No"), style: .cancel, handler: { _ in
        })
        alert.addAction(cancelAction)
        
        self.present(alert, animated: true)
    }
    
    func getPackages() -> String {
        var bodyFromArray = ""
        let packages = self.packages
        for package in packages {
            guard let packageName = package.name else {
                continue
            }
            let packageVersion = package.version
            
            bodyFromArray += "\(packageName):(\(package.packageID)) \(packageVersion)\n"
        }
        
        if let subRange = Range<String.Index>(NSRange(location: bodyFromArray.count - 1, length: 1), in: bodyFromArray) {
            bodyFromArray.removeSubrange(subRange)
        }
        
        return bodyFromArray
    }
    
    enum SortMode: String {
        case name = "name"
        case nameDescending = "nameDescending"
        case installdate = "installdate"
        case size = "size"
        
        init(from string: String?) {
            switch string {
            case "nameDescending": self = .nameDescending
            case "installdate": self = .installdate
            case "size": self = .size
            default: self = .name
            }
        }
        
        init() {
            self = .init(from: UserDefaults.standard.string(forKey: "InstallSortType"))
        }

        var titleKey: String {
            switch self {
            case .name: return "Sort_Name"
            case .nameDescending: return "Sort_Name_Reverse"
            case .installdate: return "Sort_Date"
            case .size: return "Sort_Install_Size"
            }
        }

        func sorted(_ packages: [Package]) -> [Package] {
            func nameOrder(_ lhs: Package, _ rhs: Package) -> Bool {
                let lhsName = lhs.name ?? lhs.packageID
                let rhsName = rhs.name ?? rhs.packageID
                let comparison = lhsName.localizedCaseInsensitiveCompare(rhsName)
                if comparison == .orderedSame {
                    return lhs.packageID.localizedCaseInsensitiveCompare(rhs.packageID) == .orderedAscending
                }
                return comparison == .orderedAscending
            }

            switch self {
            case .name:
                return packages.sorted(by: nameOrder)
            case .nameDescending:
                return packages.sorted { nameOrder($1, $0) }
            case .installdate:
                return packages.sorted { lhs, rhs in
                    switch (lhs.installDate, rhs.installDate) {
                    case let (lhsDate?, rhsDate?):
                        if lhsDate != rhsDate {
                            return lhsDate > rhsDate
                        }
                        return nameOrder(lhs, rhs)
                    case (_?, nil):
                        return true
                    case (nil, _?):
                        return false
                    case (nil, nil):
                        return nameOrder(lhs, rhs)
                    }
                }
            case .size:
                return packages.sorted { lhs, rhs in
                    let lhsSize = lhs.installedSize ?? 0
                    let rhsSize = rhs.installedSize ?? 0
                    if lhsSize != rhsSize {
                        return lhsSize > rhsSize
                    }
                    return nameOrder(lhs, rhs)
                }
            }
        }
    }
    
    @objc func openLocalImport(_ sender: Any?) {
        let type = UTType(filenameExtension: "deb") ?? .data
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [type], asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = true
        present(picker, animated: true)
    }
    
    private func hapticResponse() {
        if #available(iOS 13, *) {
            let generator = UIImpactFeedbackGenerator(style: .soft)
            generator.impactOccurred()
        } else {
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
        }
    }
    
    var isEnabled = true
    @objc func upgradeAllClicked(_ sender: Any?) {
        guard isEnabled else { return }
        isEnabled = false
        hapticResponse()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            PackageListManager.shared.upgradeAll {
                self?.isEnabled = true
            }
        }
    }
    
    @objc func sortPopup(sender: UIView?) {
        let alert = UIAlertController(title: String(localizationKey: "Sort_By"), message: nil, preferredStyle: .actionSheet)
        alert.modalPresentationStyle = .popover
        alert.popoverPresentationController?.sourceView = sender
        if let popover = alert.popoverPresentationController {
            popover.sourceRect = sender?.bounds ?? .zero
            popover.permittedArrowDirections = .up
        }

        let current = SortMode()
        let modes: [SortMode] = [.name, .nameDescending, .installdate, .size]
        for mode in modes {
            let title = (mode == current ? "✓ " : "") + String(localizationKey: mode.titleKey)
            let action = UIAlertAction(title: title, style: .default, handler: { [weak self] _ in
                self?.selectSort(mode)
                self?.dismiss(animated: true, completion: nil)
            })
            alert.addAction(action)
        }
        
        let cancelAction = UIAlertAction(title: String(localizationKey: "Cancel"), style: .cancel, handler: { _ in
            self.dismiss(animated: true, completion: nil)
        })
        alert.addAction(cancelAction)
        
        self.present(alert, animated: true, completion: nil)
    }

    func selectSort(_ mode: SortMode) {
        UserDefaults.standard.set(mode.rawValue, forKey: "InstallSortType")
        applySelectedSort()
    }

    private func applySelectedSort() {
        searchCache = [:]
        cachedInstalled = nil
        if let searchController = self.searchController {
            updateSearchResults(for: searchController)
        } else {
            collectionView?.reloadData()
        }
    }
    
    @objc
    func clearHistory() {
        searchHistory.removeAll()
        collectionView?.performBatchUpdates({
            collectionView?.deleteSections(.init(integer: 0))
        }, completion: nil)
    }
}

extension PackageListViewController: UICollectionViewDataSource {
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        if showSearchHistory { return 1 }
        var count = 0
        if !packages.isEmpty { count += 1 }
        if showUpdates {
            if !availableUpdates.isEmpty { count += 1 }
            if !ignoredUpdates.isEmpty { count += 1 }
        }
        if showProvisional && loadProvisional {
            if !provisionalPackages.isEmpty { count += 1 }
        }
        return count
    }
    
    private func findWhatFuckingSectionThisIs(_ section: Int) -> PackageListSection {
        if showSearchHistory {
            return .searchHistoryList
        }
        
        if showUpdates {
            if !availableUpdates.isEmpty && section == 0 {
                return .updates
            } else if availableUpdates.isEmpty && !ignoredUpdates.isEmpty && section == 0 {
                return .ignoredUpdates
            } else if section == 1 && !availableUpdates.isEmpty && !ignoredUpdates.isEmpty {
                return .ignoredUpdates
            }
            return .packages
        }
        if loadProvisional {
            if !showProvisional { return .reallyBoringList }
            if section == 1 {
                return .canister
            } else if section == 0 && !packages.isEmpty {
                return .packages
            } else if section == 0 && packages.isEmpty {
                return .canister
            }
        }
        return .reallyBoringList
    }
    
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        switch findWhatFuckingSectionThisIs(section) {
        case .canister: return provisionalPackages.count
        case .ignoredUpdates: return ignoredUpdates.count
        case .packages, .reallyBoringList: return packages.count
        case .updates: return availableUpdates.count
        case .searchHistoryList: return searchHistory.count
        }
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let section = findWhatFuckingSectionThisIs(indexPath.section)
        if section == .searchHistoryList {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "HistoryViewCellIdentifier", for: indexPath) as! SearchHistoryCollectionViewCell
            cell.label.text = searchHistory[indexPath.row]
            return cell
        }
        
        let cellIdentifier = "PackageListViewCellIdentifier"
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: cellIdentifier, for: indexPath) as? PackageCollectionViewCell else {
            fatalError("This is what we call a pro gamer move, where we fatalError because of something horrendous")
        }
        
        switch section {
        case .canister: cell.provisionalTarget = provisionalPackages[safe: indexPath.row]; cell.targetPackage = nil
        case .ignoredUpdates: cell.targetPackage = ignoredUpdates[safe: indexPath.row]; cell.provisionalTarget = nil
        case .packages, .reallyBoringList: cell.targetPackage = packages[safe: indexPath.row]; cell.provisionalTarget = nil
        case .updates: cell.targetPackage = availableUpdates[safe: indexPath.row]; cell.provisionalTarget = nil
        case .searchHistoryList:
            fatalError("Shouldn't have gotten here!")
        }
        cell.selectionMode = isEditing
            && (section == .packages || section == .reallyBoringList)
        
        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        let section = findWhatFuckingSectionThisIs(indexPath.section)
        if section == .reallyBoringList {
            if kind == UICollectionView.elementKindSectionHeader {
                let headerView = collectionView.dequeueReusableSupplementaryView(ofKind: kind,
                                                                                 withReuseIdentifier: "PackageListHeaderBlank",
                                                                                 for: indexPath)
                return headerView
            }
        }
        guard let headerView = collectionView.dequeueReusableSupplementaryView(ofKind: kind,
                                                                               withReuseIdentifier: "PackageListHeader",
                                                                               for: indexPath) as? PackageListHeader
        else {
            return UICollectionReusableView()
        }
        switch findWhatFuckingSectionThisIs(indexPath.section) {
        case .canister:
            headerView.actionText = nil
            headerView.separatorView?.isHidden = false
            headerView.sortContainer?.isHidden = true
            headerView.upgradeButton?.isHidden = true
            headerView.label?.text = String(localizationKey: "External_Repo")
            return headerView
        case .ignoredUpdates:
            headerView.actionText = nil
            headerView.separatorView?.isHidden = false
            headerView.sortContainer?.isHidden = true
            headerView.upgradeButton?.isHidden = true
            headerView.label?.text = String(localizationKey: "Ignored Updates")
            return headerView
        case .updates:
            headerView.label?.text = String(localizationKey: "Updates_Heading")
            headerView.actionText = String(localizationKey: "Upgrade_All_Button")
            headerView.sortContainer?.isHidden = true
            headerView.separatorView?.isHidden = true
            headerView.upgradeButton?.addTarget(self, action: #selector(self.upgradeAllClicked(_:)), for: .touchUpInside)
            return headerView
        case .packages:
            if showUpdates {
                headerView.label?.text = String(localizationKey: "Installed_Heading")
                headerView.actionText = nil
                headerView.sortContainer?.isHidden = false
                let sortMode = SortMode()
                headerView.sortHeader?.text = String(localizationKey: sortMode.titleKey)
                headerView.sortContainer?.addTarget(self, action: #selector(self.sortPopup(sender:)), for: .touchUpInside)
                headerView.separatorView?.isHidden = false
                return headerView
            } else if showProvisional && loadProvisional {
                headerView.actionText = nil
                headerView.separatorView?.isHidden = false
                headerView.sortContainer?.isHidden = true
                headerView.upgradeButton?.isHidden = true
                headerView.label?.text = String(localizationKey: "Internal_Repo")
                return headerView
            }
        case .reallyBoringList: fatalError("Literally impossible to be here")
        case .searchHistoryList:
            headerView.actionText = String(localizationKey: "Clear_Search_History")
            headerView.separatorView?.isHidden = false
            headerView.sortContainer?.isHidden = true
            headerView.upgradeButton?.isHidden = false
            headerView.upgradeButton?.addTarget(nil, action: #selector(clearHistory), for: .touchUpInside)
            headerView.label?.text = String(localizationKey: "Search_History")
            return headerView
        }
        return UICollectionReusableView()
    }
}

extension PackageListViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        guard isEditing else { return true }
        return editablePackageID(at: indexPath) != nil
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        if isEditing {
            if let packageID = editablePackageID(at: indexPath) {
                selectedPackageIDs.insert(packageID)
                updatePackageEditingNavigation()
            }
            return
        }
        collectionView.deselectItem(at: indexPath, animated: true)
        guard let pvc = self.controller(indexPath: indexPath) else { return }
        self.navigationController?.pushViewController(pvc, animated: true)
    }

    func collectionView(_ collectionView: UICollectionView, didDeselectItemAt indexPath: IndexPath) {
        guard isEditing else { return }
        if let packageID = editablePackageID(at: indexPath) {
            selectedPackageIDs.remove(packageID)
            updatePackageEditingNavigation()
        }
    }
}

extension PackageListViewController: UICollectionViewDelegateFlowLayout {
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, referenceSizeForHeaderInSection section: Int) -> CGSize {
        switch findWhatFuckingSectionThisIs(section) {
        case .reallyBoringList: return .zero
        case .ignoredUpdates, .updates, .canister: return CGSize(width: collectionView.bounds.width, height: 65)
        case .packages, .searchHistoryList:
            return (showUpdates && displaySettings) ? CGSize(width: collectionView.bounds.width, height: 109) : CGSize(width: collectionView.bounds.width, height: 65)
        }
    }
    
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        var width = collectionView.bounds.size.width
        if UIDevice.current.userInterfaceIdiom == .pad || UIApplication.shared.statusBarOrientation.isLandscape {
            if width > 330 {
                width = 330
            }
        }
        if findWhatFuckingSectionThisIs(indexPath.section) == .searchHistoryList {
            return CGSize(width: width, height: 50)
        }
        
        return CGSize(width: width, height: 73)
    }
    
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, minimumLineSpacingForSectionAt section: Int) -> CGFloat {
        0
    }
}

extension PackageListViewController: UIViewControllerPreviewingDelegate {
    func previewingContext(_ previewingContext: UIViewControllerPreviewing, viewControllerForLocation location: CGPoint) -> UIViewController? {
        guard !isEditing else { return nil }
        guard let indexPath = collectionView?.indexPathForItem(at: location),
              let pvc = self.controller(indexPath: indexPath)
        else {
            return nil
        }
        return pvc
    }
    
    func previewingContext(_ previewingContext: UIViewControllerPreviewing, commit viewControllerToCommit: UIViewController) {
        self.navigationController?.pushViewController(viewControllerToCommit, animated: true)
    }
}

@available(iOS 13.0, *)
extension PackageListViewController {
    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        guard !isEditing else { return nil }
        if findWhatFuckingSectionThisIs(indexPath.section) == .searchHistoryList {
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
                let copyItemAction = UIAction(title: "Copy", image: UIImage(systemName: "doc.on.doc")) { _ in
                    UIPasteboard.general.string = searchHistory[safe: indexPath.row]
                }
                
                return UIMenu(children: [copyItemAction])
            }
        }
        
        guard let pvc = self.controller(indexPath: indexPath) else {
            return nil
        }
        
        let menuItems = pvc.actions()
        let config = UIContextMenuConfiguration(identifier: nil, previewProvider: {
            pvc
        }, actionProvider: { _ in
            UIMenu(title: "", options: .displayInline, children: menuItems)
        })
        
        return config
    }
    
    func collectionView(_ collectionView: UICollectionView, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration, animator: UIContextMenuInteractionCommitAnimating) {
        if let previewController = animator.previewViewController {
            animator.addAnimations {
                self.show(previewController, sender: self)
            }
        }
    }
}

extension PackageListViewController: UISearchBarDelegate {
    func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) {
        if isEditing { setEditing(false, animated: false) }
    }
    
    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        self.provisionalPackages.removeAll()
        self.packages.removeAll()
        self.collectionView?.reloadData()
    }
    
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        guard let text = searchBar.text,
              !text.isEmpty,
              showProvisional,
              loadProvisional
        else {
            return
        }
        
        if UserDefaults.standard.bool(forKey: "ShowSearchHistory", fallback: true) {
            searchHistory.append(text)
        }
        
        CanisterResolver.shared.fetch(text) { change in
            guard change else { return }
            DispatchQueue.main.async {
                self.updateSearchResults(for: self.searchController ?? UISearchController())
            }
        }
    }

    private enum UpdateType {
       case insert
       case delete
       case refresh
       case nothing
   }
   
   @discardableResult private func updateProvisional() -> UpdateType {
       if !showProvisional {
           return .nothing
       }
       
       let text = (searchController?.searchBar.text ?? "").lowercased()
       let oldEmpty = provisionalPackages.isEmpty
       if text.count < 3 {
           self.provisionalPackages.removeAll()
           return oldEmpty ? .nothing : .delete
       }
       
       let all = packages
       self.provisionalPackages = CanisterResolver.shared.packages.filter {(package: ProvisionalPackage) -> Bool in
           let searchTerms = [package.name, package.package, package.description, package.author?.name].compactMap { $0?.lowercased() }
           var contains = false
           for term in searchTerms {
               if strstr(term, text) != nil {
                   contains = true
                   break
               }
           }
           if !contains { return false }
           
           if let existingPackage = all.first(where: { $0.packageID == package.package }) {
               return DpkgWrapper.isVersion(package.version, greaterThan: existingPackage.version)
           }
           return true
       }
       if oldEmpty && provisionalPackages.isEmpty {
           return .nothing
       } else if !oldEmpty && provisionalPackages.isEmpty {
           return .delete
       } else if oldEmpty && !provisionalPackages.isEmpty {
           return .insert
       } else {
           return .refresh
       }
   }
}

extension PackageListViewController: UISearchResultsUpdating {
    
    func updateSearchResults(for searchController: UISearchController) {
        if !Thread.isMainThread {
            DispatchQueue.main.async { [weak self] in
                self?.updateSearchResults(for: searchController)
            }
            return
        }
        func handleResponse(_ response: UpdateType) {
            switch response {
            case .nothing: return
            case .refresh: collectionView?.reloadSections(IndexSet(integer: packages.isEmpty ? 0 : 1))
            case .delete: collectionView?.deleteSections(IndexSet(integer: packages.isEmpty ? 0 : 1))
            case .insert: collectionView?.insertSections(IndexSet(integer: packages.isEmpty ? 0 : 1))
            }
        }
        
        let searchBar = searchController.searchBar
        self.canisterHeartbeat?.invalidate()
    
        if searchBar.text?.isEmpty ?? true {
            if showSearchField {
                packages = []
                provisionalPackages = []
            }
        } else {
            canisterHeartbeat = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
                CanisterResolver.shared.fetch(searchBar.text ?? "") { change in
                    guard change else { return }
                    DispatchQueue.main.async {
                        let response = self?.updateProvisional() ?? .nothing
                        handleResponse(response)
                    }
                }
            }
        }
        
        let query = searchBar.text ?? ""
        updatePackagesEmptyState()
        // Only the Packages (installed/updates) tab is configured to show the
        // "Installed" header and sort control. Repository category, All
        // Categories, wishlist and author lists must stay plain lists: they
        // previously inherited showUpdates = true for every empty query and
        // showed a pinned "Installed / Name" header that overlapped content.
        self.showUpdates = query.isEmpty && configuredShowUpdates
        // The search tab keeps its lightweight empty-query reload. The
        // Packages tab has the same empty identifier and no repo context, but
        // must go through the sorting path so its sort control takes effect.
        if query.isEmpty && packagesLoadIdentifier.isEmpty && repoContext == nil && !configuredShowUpdates {
            collectionView?.reloadData()
            return
        }
        searchingQueue.async {
            self.updatingCount += 1
            
            let packageManager = PackageListManager.shared
            var packages: [Package] = []

            if let cachedPackages = self.searchCache[query.lowercased()] {
                packages = cachedPackages
            } else if self.packagesLoadIdentifier == "--contextInstalled" {
                guard let context = self.repoContext,
                      let url = context.url else { return }
                let betterContext = RepoManager.shared.repo(with: url) ?? context
                packages = packageManager.packageList(identifier: self.packagesLoadIdentifier,
                                                      search: query,
                                                      sortPackages: true,
                                                      repoContext: nil,
                                                      lookupTable: self.searchCache,
                                                      packagePrepend: betterContext.installed ?? [])
                self.searchCache[query.lowercased()] = packages
            } else {
                packages = packageManager.packageList(identifier: self.showSearchField ? "--all" : self.packagesLoadIdentifier,
                                                      search: query,
                                                      sortPackages: self.packagesLoadIdentifier != "--installed",
                                                      repoContext: self.repoContext,
                                                      lookupTable: self.searchCache)
                self.searchCache[query.lowercased()] = packages
            }
            
            let isPackagesTab = self.packagesLoadIdentifier.isEmpty
                && self.repoContext == nil
                && self.configuredShowUpdates
            if self.packagesLoadIdentifier == "--installed" || isPackagesTab {
                packages = SortMode().sorted(packages)
            }
            
            self.updatingCount -= 1
            if self.updatingCount != 0 {
                return
            }
            DispatchQueue.main.async {
                self.packages = packages
                self.packagesLoaded = true
                AppLog.shared.log(.debug, .package, "Package list results",
                                  detail: "identifier=\(self.packagesLoadIdentifier) query=\(query) count=\(packages.count)")
                self.updateProvisional()
                
                if self.updatingCount == 0 {
                    UIView.performWithoutAnimation {
                        self.collectionView?.reloadData()
                    }
                    self.updatePackagesEmptyState()
                }
            }
        }
    }
}

extension Collection {
    subscript (safe index: Index) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
}

enum PackageListSection {
    case updates
    case ignoredUpdates
    case packages
    case canister
    case reallyBoringList
    case searchHistoryList
}

/// Quiet empty state for the Packages tab when the managed container has no
/// installed tweaks. Without it the tab was an unexplained black screen.
final class PackageListEmptyStateView: UIView {
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        iconView.image = UIImage(systemName: "shippingbox",
                                 withConfiguration: UIImage.SymbolConfiguration(pointSize: 40, weight: .regular))
        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.heightAnchor.constraint(equalToConstant: 56).isActive = true

        titleLabel.text = String(localizationKey: "Packages_Empty_Title")
        titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0

        messageLabel.text = String(localizationKey: "Packages_Empty_Message")
        messageLabel.font = .systemFont(ofSize: 14, weight: .regular)
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel, messageLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8
        stack.setCustomSpacing(14, after: iconView)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -32),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -32)
        ])
        applyColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func applyColors() {
        iconView.tintColor = SileoThemeManager.shared.tintColor
        titleLabel.textColor = .sileoLabel
        messageLabel.textColor = .secondaryLabel
    }
}

extension PackageListViewController: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let selected = urls.filter { $0.pathExtension.lowercased() == "deb" }
        guard !selected.isEmpty else {
            let alert = UIAlertController(title: "No .deb Selected", message: "Only Debian .deb packages can be imported.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .cancel))
            if presentedViewController == nil { present(alert, animated: true) }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.importLocalDebs(selected)
        }
    }

    private func importLocalDebs(_ urls: [URL]) {
        let progress = UIAlertController(title: "Importing .deb Packages",
                                        message: "Verifying and installing \(urls.count) selected file(s)…",
                                        preferredStyle: .alert)
        present(progress, animated: true)
        Task { @MainActor [weak self] in
            var installed: [String] = []
            var failed: [String] = []
            for url in urls {
                do {
                    let data = try await PackageListViewController.readLocalDebData(url)
                    switch await AppModel.shared.inspectLocalDeb(data) {
                    case .failure(let error):
                        failed.append("\(url.lastPathComponent): \(error.localizedDescription)")
                    case .success(let inspection):
                        let ok = await AppModel.shared.installLocalDeb(
                            data, inspection: inspection, confirmed: true,
                            allowSuspiciousOverride: inspection.trust == .suspicious)
                        if ok {
                            installed.append("\(inspection.package.name) \(inspection.package.version)")
                            AppLog.shared.log(.info, .package, "Batch local import installed \(inspection.package.name)")
                        } else {
                            failed.append("\(url.lastPathComponent): \(AppModel.shared.errorMessage ?? "Installation failed")")
                        }
                    }
                } catch {
                    failed.append("\(url.lastPathComponent): \(error.localizedDescription)")
                }
            }
            progress.dismiss(animated: true) { [weak self] in
                guard let self else { return }
                self.reloadData()
                var lines: [String] = []
                if !installed.isEmpty { lines.append("Installed:\n" + installed.joined(separator: "\n")) }
                if !failed.isEmpty { lines.append("Not installed:\n" + failed.joined(separator: "\n")) }
                let alert = UIAlertController(title: failed.isEmpty ? "Import Complete" : "Import Finished with Errors",
                                              message: lines.joined(separator: "\n\n"), preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .cancel))
                self.present(alert, animated: true)
            }
        }
    }

    private static func readLocalDebData(_ url: URL) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            guard url.pathExtension.lowercased() == "deb" else {
                throw NSError(domain: "Sileo-lite.LocalImport", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "Only .deb packages can be imported here."])
            }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true else {
                throw NSError(domain: "Sileo-lite.LocalImport", code: 2,
                              userInfo: [NSLocalizedDescriptionKey: "The selected item is not a regular file."])
            }
            if let size = values.fileSize, size > PackageManager.maximumArtifactBytes {
                throw PackageManagerError.responseTooLarge
            }
            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            guard data.count <= PackageManager.maximumArtifactBytes else { throw PackageManagerError.responseTooLarge }
            return data
        }.value
    }
}
