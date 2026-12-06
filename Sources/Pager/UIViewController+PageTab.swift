import UIKit

extension UIViewController {
    /// The page tab that contains this view controller, if any.
    @MainActor
    public var pageTab: PageTab? {
        var current = parent
        while let viewController = current {
            if let pageItemViewController = viewController as? PageItemViewController {
                return pageItemViewController.itemTab
            }
            current = viewController.parent
        }
        return nil
    }

    /// The nearest ancestor in the view controller hierarchy that is a page tab bar controller.
    @MainActor
    public var pageTabBarController: PageTabBarController? {
        var current = parent
        while let viewController = current {
            if let pageTabBarController = viewController as? PageTabBarController {
                return pageTabBarController
            }
            current = viewController.parent
        }
        return nil
    }
}
