import Observation
import UIKit

@MainActor
@Observable
public final class PageTab: Identifiable {
    public let id: String

    private var storedTitle: String

    @ObservationIgnored
    private var titleProvider: (@MainActor @Sendable () -> String)?

    /// The tab title.
    ///
    /// When the tab was created with a `titleProvider`, this is the value
    /// most recently pulled from the provider: once at creation, and again
    /// whenever `reloadTitle()` (or the controller's `reloadTitles()`) is
    /// called, in the style of `UITableView.reloadData()`. The consumer's
    /// state stays the source of truth; Pager only holds the displayed
    /// snapshot.
    ///
    /// Assigning a title replaces the provider with a fixed value.
    public var title: String {
        get {
            storedTitle
        }
        set {
            titleProvider = nil
            storedTitle = newValue
        }
    }

    /// Pulls the current title from the `titleProvider`, if any.
    ///
    /// Call this after the consumer state behind the provider changes.
    /// `PageTabBarController.reloadTitles()` reloads every tab at once.
    public func reloadTitle() {
        guard let titleProvider else { return }
        storedTitle = titleProvider()
    }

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

    /// Releases the cached view controller so the next access creates a new one.
    ///
    /// If the view controller is currently displayed, the view hierarchy keeps
    /// that instance alive; only the cache entry is dropped. Prefer
    /// `PageTabBarController.evictViewController(forID:)` or the controller's
    /// `evictionDistance` policy, which skip visible pages.
    public func unloadViewController() {
        _viewController = nil
    }

    public init(
        title: String,
        id: String,
        viewControllerProvider: @MainActor @Sendable @escaping (PageTab) -> UIViewController
    ) {
        self.storedTitle = title
        self.titleProvider = nil
        self.id = id
        self.viewControllerProvider = viewControllerProvider
    }

    /// Creates a tab whose title is provided by the consumer's state.
    ///
    /// The provider is read once here and again on `reloadTitle()` /
    /// `PageTabBarController.reloadTitles()`, like a data source:
    ///
    /// ```swift
    /// PageTab(id: page.id, titleProvider: { page.displayTitle }) { _ in
    ///     PageViewController(page: page)
    /// }
    /// ```
    public init(
        id: String,
        titleProvider: @MainActor @Sendable @escaping () -> String,
        viewControllerProvider: @MainActor @Sendable @escaping (PageTab) -> UIViewController
    ) {
        self.storedTitle = titleProvider()
        self.titleProvider = titleProvider
        self.id = id
        self.viewControllerProvider = viewControllerProvider
    }
}
