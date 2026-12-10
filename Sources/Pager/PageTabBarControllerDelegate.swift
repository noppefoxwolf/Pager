import UIKit

public protocol PageTabBarControllerDelegate: AnyObject {
    @MainActor
    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        willTransitionTo pendingTabs: [PageTab]
    )

    @MainActor
    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didFinishTransitionTo selectedTab: PageTab?
    )

    /// Called when the user changes the settled selection to a different
    /// tab, by swiping or tapping the tab bar.
    ///
    /// This is the selection counterpart of
    /// `collectionView(_:didSelectItemAt:)`: read the new selection from
    /// `tab` (or `pageTabBarController.selectedTabID`) and write it back
    /// into consumer state if needed. Like UIKit's programmatic selection,
    /// `selectTab(id:animated:)` does not call this, and neither does a
    /// transition that settles on the already-selected tab.
    @MainActor
    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didSelect tab: PageTab
    )

    /// Called when a page's cell becomes visible, including the incoming page
    /// during a swipe transition. Pair with `didHide` to track page
    /// visibility in consumer state.
    @MainActor
    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didShow tab: PageTab
    )

    /// Called when a page's cell stops being visible.
    @MainActor
    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didHide tab: PageTab
    )
}

extension PageTabBarControllerDelegate {
    @MainActor
    public func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didSelect tab: PageTab
    ) {}

    @MainActor
    public func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didShow tab: PageTab
    ) {}

    @MainActor
    public func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didHide tab: PageTab
    ) {}
}
