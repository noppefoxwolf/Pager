import ObjectiveC
import UIKit

@MainActor
private var pageTabAssociatedObjectKey: UInt8 = 0

private final class WeakPageTabBox {
    weak var pageTab: PageTab?

    init(_ pageTab: PageTab) {
        self.pageTab = pageTab
    }
}

extension UIViewController {
    @MainActor
    var associatedPageTab: PageTab? {
        get {
            (objc_getAssociatedObject(self, &pageTabAssociatedObjectKey) as? WeakPageTabBox)?
                .pageTab
        }
        set {
            let box = newValue.map(WeakPageTabBox.init)
            objc_setAssociatedObject(
                self,
                &pageTabAssociatedObjectKey,
                box,
                .OBJC_ASSOCIATION_RETAIN_NONATOMIC
            )
        }
    }

    /// The page tab that contains this view controller, if any.
    @MainActor
    public var pageTab: PageTab? {
        var current: UIViewController? = self
        while let viewController = current {
            if let pageTab = viewController.associatedPageTab {
                return pageTab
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
