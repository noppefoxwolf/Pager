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
}
