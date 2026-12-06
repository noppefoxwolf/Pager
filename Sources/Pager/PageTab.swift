import UIKit

@MainActor
public final class PageTab: Identifiable {
    public let id: String
    public let title: String
    public let viewControllerProvider: @MainActor @Sendable (PageTab) -> UIViewController

    private var _viewController: UIViewController? = nil

    @MainActor
    public var viewController: UIViewController {
        if let _viewController {
            return _viewController
        }
        let newViewController = viewControllerProvider(self)
        newViewController.associatedPageTab = self
        _viewController = newViewController
        return newViewController
    }

    public init(
        title: String,
        id: String,
        viewControllerProvider: @MainActor @Sendable @escaping (PageTab) -> UIViewController
    ) {
        self.title = title
        self.id = id
        self.viewControllerProvider = viewControllerProvider
    }
}
