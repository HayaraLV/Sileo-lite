import UIKit

extension UITabBarController {
    /// Tabs are no longer addressed by hard-coded indexes: the Runtime tab is
    /// gone and the original News tab is removed as well.
    var sourcesSplitController: UISplitViewController? {
        viewControllers?.first(where: { $0 is UISplitViewController }) as? UISplitViewController
    }

    func navigationController(rootedAt type: AnyClass) -> UINavigationController? {
        viewControllers?.compactMap { $0 as? UINavigationController }.first {
            guard let root = $0.viewControllers.first else { return false }
            return root.isKind(of: type)
        }
    }
}
