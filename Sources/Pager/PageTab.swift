import Observation
import UIKit

@MainActor
@Observable
public final class PageTab: Identifiable {
    public let id: String
    public var title: String
    @ObservationIgnored
    public let viewControllerProvider: @MainActor @Sendable (PageTab) -> UIViewController

    @ObservationIgnored
    private var _viewController: UIViewController? = nil

    /// The tab's view controller, or `nil` if it has not been loaded yet.
    @MainActor
    public var viewControllerIfLoaded: UIViewController? {
        _viewController
    }

    @MainActor
    public var viewController: UIViewController {
        if let _viewController {
            return _viewController
        }
        let newViewController = viewControllerProvider(self)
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
