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
///   the selected page. It is not called for mere cell display or
///   prefetching, not repeatedly during one transition, and not for
///   non-animated selection application (appearance restore or
///   tab-list re-centering).
/// - ``pageTabBarController(_:didFinishTransitionTo:)`` is called
///   once when settling changes the selection in the model: a swipe
///   that settles on a page different from the one `selectedTabID`
///   held before the settle write-back. It is not called from
///   `reloadData()` or tab-list changes, a swipe that returns to the
///   already-selected page does not call it, and neither does
///   settling on a selection the consumer already wrote into the
///   model — observing `PagerState` is how that change is received.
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

    /// Called once when settling changes the selection in the model.
    @MainActor
    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didFinishTransitionTo selectedTab: PageTab?
    )
}
