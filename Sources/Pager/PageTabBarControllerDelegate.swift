import UIKit

/// Transition callbacks for ``PageTabBarController``.
///
/// Selection and visibility themselves live in ``PagerState``
/// (`selectedTabID`, `visibleTabIDs`, `position`) and should be
/// observed there. These callbacks only mark the start and end of a
/// page transition, with the following exact semantics:
///
/// - ``pageTabBarController(_:willTransitionTo:)`` is called once
///   when a transition toward a different page actually begins: an
///   animated scroll driven by a selection write (including tab-bar
///   taps), or the end of a user drag whose target page differs from
///   the settled page. It is not called for mere cell display or
///   prefetching, not repeatedly during one transition, and not for
///   non-animated selection application (appearance restore or
///   tab-list re-centering).
/// - ``pageTabBarController(_:didFinishTransitionTo:)`` is called
///   once when the pager settles on a page different from the
///   previously settled page: swipe settle, animated scroll end, or
///   non-animated selection application that changes the settled
///   page. It is not called from `reloadData()` or tab-list changes
///   that leave the settled page unchanged, and a swipe that returns
///   to the already-settled page does not call it.
public protocol PageTabBarControllerDelegate: AnyObject {
    /// Called once when a transition toward a different page begins.
    ///
    /// `pendingTabs` contains the single incoming tab the pager is
    /// transitioning to.
    @MainActor
    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        willTransitionTo pendingTabs: [PageTab]
    )

    /// Called once when the pager settles on a page different from
    /// the previously settled page.
    @MainActor
    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didFinishTransitionTo selectedTab: PageTab?
    )
}
