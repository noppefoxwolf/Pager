import ObjectiveC
import UIKit

@MainActor
public final class Page: Identifiable {
    public let identifier: String
    public nonisolated var id: String { identifier }
    public let title: String
    public let viewControllerProvider: @MainActor @Sendable (Page) -> UIViewController

    private var _viewController: UIViewController? = nil

    @MainActor
    public var viewController: UIViewController {
        if let _viewController {
            return _viewController
        }
        let newViewController = viewControllerProvider(self)
        newViewController.setPage(self)
        _viewController = newViewController
        return newViewController
    }

    public init(
        title: String,
        identifier: String,
        viewControllerProvider: @MainActor @Sendable @escaping (Page) -> UIViewController
    ) {
        self.title = title
        self.identifier = identifier
        self.viewControllerProvider = viewControllerProvider
    }
}

private final class WeakPageBox {
    weak var value: Page?

    init(_ value: Page?) {
        self.value = value
    }
}

@MainActor
private var pageAssociationKey: UInt8 = 0

extension UIViewController {
    /// The `Page` instance that was used to create the receiver, and represents the view controller. Default is `nil`.
    @MainActor
    public var page: Page? {
        let box = objc_getAssociatedObject(self, &pageAssociationKey) as? WeakPageBox
        return box?.value
    }

    @MainActor
    fileprivate func setPage(_ page: Page?) {
        let box = page.map(WeakPageBox.init)
        objc_setAssociatedObject(
            self,
            &pageAssociationKey,
            box,
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
    }
}
