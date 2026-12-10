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

    /// Called when a page's cell becomes visible, including the incoming page
    /// during a swipe transition. Pair with `didHide` to feed page visibility
    /// into consumer state (for example starting/stopping streaming).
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
        didShow tab: PageTab
    ) {}

    @MainActor
    public func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didHide tab: PageTab
    ) {}
}
