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
    /// When the tab was created with a `titleProvider`, the title is read from
    /// the provider on every access, so the consumer's own state stays the
    /// single source of truth and Pager holds no copy. If the provider reads
    /// an `@Observable` model, views and `withObservationTracking` callers
    /// that read `title` are invalidated when that model changes.
    ///
    /// Assigning a title replaces the provider with a fixed value.
    public var title: String {
        get {
            titleProvider?() ?? storedTitle
        }
        set {
            titleProvider = nil
            storedTitle = newValue
        }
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
    /// Use this when the consumer owns the page state (for example an
    /// `@Observable` page model) and Pager should only project it:
    ///
    /// ```swift
    /// PageTab(id: page.id.uuidString, titleProvider: { page.displayTitle }) { _ in
    ///     TimelineViewController(pageState: page)
    /// }
    /// ```
    public init(
        id: String,
        titleProvider: @MainActor @Sendable @escaping () -> String,
        viewControllerProvider: @MainActor @Sendable @escaping (PageTab) -> UIViewController
    ) {
        self.storedTitle = ""
        self.titleProvider = titleProvider
        self.id = id
        self.viewControllerProvider = viewControllerProvider
    }
}
