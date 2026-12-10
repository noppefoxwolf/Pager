import Observation
import SwiftUI
import Testing
import UIKit

@testable import Pager
@testable import ViewControllerContentConfiguration

@Suite(.serialized) @MainActor
struct PagerTests {
    @Test
    func contentConfigurationLoadsOnlyAfterWindowAttachment() throws {
        let parent = UIViewController()
        let child = SafeAreaPageViewController()
        let configuration = ViewControllerContentConfiguration(
            viewController: child,
            parent: parent
        )
        let contentView = configuration.makeContentView()

        parent.view.addSubview(contentView)
        #expect(!child.isViewLoaded)
        #expect(child.parent == nil)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = parent
        #expect(child.isViewLoaded)
        #expect(child.parent === parent)

        contentView.removeFromSuperview()
        #expect(child.parent == nil)
    }

    @Test(arguments: [
        UIEdgeInsets.zero,
        UIEdgeInsets(top: 12, left: 7, bottom: 9, right: 11),
        UIEdgeInsets(top: 0, left: -96, bottom: 0, right: -160),
    ])
    func horizontalSafeAreaRemainsConstantWhilePaging(itemInsets: UIEdgeInsets) async throws {
        let children = (0..<3).map { _ in SafeAreaPageViewController() }
        let tabs = children.enumerated()
            .map { index, child in
                PageTab(
                    title: "Page \(index)",
                    id: "page-\(index)",
                    viewControllerProvider: { _ in child }
                )
            }
        let pager = PageTabBarController(tabs: tabs)
        pager.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 48, bottom: 0, right: 32)
        pager.tabContentInsets = itemInsets
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        window.frame = try #require(window.windowScene).coordinateSpace.bounds
        window.rootViewController = pager
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }
        let expected = pager.view.safeAreaInsets
        #expect(expected.left >= 48)
        #expect(expected.right >= 32)
        let width = pager.collectionView.bounds.width
        for pagerInsets in [
            UIEdgeInsets(top: 0, left: 48, bottom: 0, right: 32),
            UIEdgeInsets(top: 16, left: 24, bottom: 8, right: 64),
            .zero,
        ] {
            pager.additionalSafeAreaInsets = pagerInsets
            window.layoutIfNeeded()
            var expected = pager.view.safeAreaInsets
            expected.left = expected.left + max(0, itemInsets.left)
            expected.right = expected.right + max(0, itemInsets.right)
            for position in [0.0, 0.1, 0.25, 0.5, 0.75, 0.9, 1.0, 1.5, 2.0, 1.0, 0.0] {
                pager.collectionView.contentOffset.x = width * position
                window.layoutIfNeeded()
                #expect(!pager.collectionView.visibleCells.isEmpty)
                for cell in pager.collectionView.visibleCells {
                    guard let indexPath = pager.collectionView.indexPath(for: cell) else {
                        continue
                    }
                    let child = children[indexPath.item]
                    child.view.layoutIfNeeded()
                    #expect(
                        abs(
                            child.scrollView.adjustedContentInset.left - expected.left
                        ) < 1
                    )
                    #expect(
                        abs(
                            child.scrollView.adjustedContentInset.right - expected.right
                        ) < 1
                    )
                    #expect(abs(child.view.safeAreaInsets.top - expected.top - itemInsets.top) < 1)
                    #expect(
                        abs(child.view.safeAreaInsets.bottom - expected.bottom - itemInsets.bottom)
                            < 1,
                        "position \(position): child \(child.view.safeAreaInsets), parent \(expected), item \(itemInsets)"
                    )
                    #expect(
                        abs(child.view.safeAreaInsets.left - expected.left) < 1,
                        "position \(position), page \(indexPath.item), left \(child.view.safeAreaInsets)"
                    )
                    #expect(
                        abs(child.view.safeAreaInsets.right - expected.right)
                            < 1,
                        "position \(position), page \(indexPath.item), right \(child.view.safeAreaInsets)"
                    )
                }
            }
        }
    }

    @Test
    func pageTabAndPageTabBarControllerAccess() async throws {
        let standalone = UIViewController()
        #expect(standalone.pageTab == nil)
        #expect(standalone.pageTabBarController == nil)

        let leaf = UIViewController()
        let nav = UINavigationController(rootViewController: leaf)
        let tab = PageTab(
            title: "First",
            id: "first",
            viewControllerProvider: { _ in nav }
        )

        #expect(tab.viewControllerIfLoaded == nil)
        #expect(tab.viewController === nav)
        #expect(tab.viewControllerIfLoaded === nav)
        #expect(nav.pageTab == nil)
        #expect(leaf.pageTab == nil)
        #expect(nav.pageTabBarController == nil)
        #expect(leaf.pageTabBarController == nil)

        let pager = PageTabBarController(tabs: [tab])
        #expect(pager.pageTab == nil)
        #expect(pager.pageTabBarController == nil)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = pager
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }

        #expect(nav.pageTab === tab)
        #expect(leaf.pageTab === tab)
        #expect(nav.pageTabBarController === pager)
        #expect(leaf.pageTabBarController === pager)
        #expect(pager.pageTab == nil)
        #expect(pager.pageTabBarController == nil)

        await confirmation { titleChanged in
            withObservationTracking {
                _ = tab.title
            } onChange: {
                titleChanged()
            }
            leaf.pageTab?.title = "Updated"
        }
        #expect(tab.title == "Updated")
    }

    @Test
    func pageTabBarProxySelectsAndComputesSelectionProgress() {
        let state = PagerState()
        let first = PageTab(title: "First", id: "first") { _ in UIViewController() }
        let second = PageTab(title: "Second", id: "second") { _ in UIViewController() }
        let third = PageTab(title: "Third", id: "third") { _ in UIViewController() }
        let missing = PageTab(title: "Missing", id: "missing") { _ in UIViewController() }
        state.tabs = [first, second, third]
        state.position = 0.25

        let proxy = PageTabBarProxy(state: state)
        proxy.select(second)
        #expect(state.selectedTabID == "second")
        proxy.select(id: "third")
        #expect(state.selectedTabID == "third")
        proxy.select(at: 0)
        #expect(state.selectedTabID == "first")
        // Selecting a tab that is not in the list is ignored by the proxy.
        proxy.select(missing)
        proxy.select(id: "missing")
        #expect(state.selectedTabID == "first")

        #expect(abs(proxy.selectionProgress(for: first) - 0.75) < 0.0001)
        #expect(abs(proxy.selectionProgress(for: second) - 0.25) < 0.0001)
        #expect(proxy.selectionProgress(for: third) == 0)
        #expect(proxy.selectionProgress(for: missing) == 0)

        let customTabBar = PageTabBar(pagerState: state) { tab, proxy in
            Menu {
                Button("Select") {
                    proxy.select(tab)
                }
            } label: {
                PageTabLabel(tab.title, selectionProgress: proxy.selectionProgress(for: tab))
            } primaryAction: {
                proxy.select(tab)
            }
        }
        #expect(customTabBar.intrinsicContentSize.height == PageTabBarView<EmptyView>.height)
    }

    @Test func pagerStateIsSingleSourceOfTruthForTabs() {
        let first = PageTab(title: "First", id: "first") { _ in UIViewController() }
        let second = PageTab(title: "Second", id: "second") { _ in UIViewController() }
        let controller = PageTabBarController(tabs: [first, second])

        #expect(controller.tabs.map(\.id) == ["first", "second"])
        #expect(controller.pagerState.tabs.map(\.id) == ["first", "second"])

        controller.pagerState.position = 1
        controller.tabs = [first]
        #expect(controller.pagerState.tabs.map(\.id) == ["first"])
        #expect(controller.pagerState.position == 0)
    }

    @Test func controllerProjectsFromExistingPagerState() {
        let first = PageTab(title: "First", id: "first") { _ in UIViewController() }
        let state = PagerState(tabs: [first])
        let controller = PageTabBarController(pagerState: state)

        #expect(controller.pagerState === state)
        #expect(controller.tabs.map(\.id) == ["first"])
    }

    @Test func settingIdenticalTabInstancesSkipsReloadData() {
        let first = PageTab(title: "First", id: "first") { _ in UIViewController() }
        let second = PageTab(title: "Second", id: "second") { _ in UIViewController() }
        let controller = ReloadTrackingPageTabBarController(tabs: [first, second])

        controller.tabs = [first, second]
        #expect(controller.reloadCount == 0)

        controller.tabs = [second, first]
        #expect(controller.reloadCount == 1)

        let replacement = PageTab(title: "Second", id: "second") { _ in UIViewController() }
        controller.tabs = [replacement, first]
        #expect(controller.reloadCount == 2)
    }
    @Test
    func pendingSelectionAppliesWhenTabArrives() async {
        let first = PageTab(title: "First", id: "first") { _ in UIViewController() }
        let second = PageTab(title: "Second", id: "second") { _ in UIViewController() }
        // Restoring a saved selection before its tab exists: assign it
        // after init, before the controller's view loads; the ID is kept
        // in the model as a pending selection.
        let state = PagerState(tabs: [first])
        state.selectedTabID = "second"
        let pager = PageTabBarController(pagerState: state)
        #expect(state.selectedTabID == "second")
        #expect(state.selectedTab == nil)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = pager
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }
        #expect(state.selectedTabID == "second")

        state.tabs = [first, second]
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }
        #expect(state.selectedTabID == "second")
        #expect(state.selectedTab === second)
        #expect(state.position == 1)
    }

    @Test
    func selectionIsTrackedByIDAcrossReorderAndRemoval() async {
        let first = PageTab(title: "First", id: "first") { _ in UIViewController() }
        let second = PageTab(title: "Second", id: "second") { _ in UIViewController() }
        let third = PageTab(title: "Third", id: "third") { _ in UIViewController() }
        let pager = PageTabBarController(tabs: [first, second, third])
        let state = pager.pagerState
        #expect(state.selectedTabID == "first")

        // Restoring a selection before appearance applies it without
        // animation when the pager appears.
        state.selectedTabID = "third"

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = pager
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }
        #expect(state.selectedTab === third)
        #expect(state.position == 2)

        // Reordering keeps the selection and re-centers on it.
        state.tabs = [third, first, second]
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }
        #expect(state.selectedTabID == "third")
        #expect(state.position == 0)

        // Removing the selected page leaves the selection pending: it
        // is kept as-is, with no fallback, until the tab returns or a
        // new selection is written.
        state.tabs = [first, second]
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }
        #expect(state.selectedTabID == "third")
        #expect(state.selectedTab == nil)

        // When the tab returns, the pending selection applies again.
        state.tabs = [first, second, third]
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }
        #expect(state.selectedTab === third)
        #expect(state.position == 2)

        // Removing it again and writing a new selection replaces the
        // pending selection. The tab-list change re-centers on the new
        // selection without animation.
        state.selectedTabID = "second"
        state.tabs = [first, second]
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }
        #expect(state.selectedTab === second)
        #expect(state.position == 1)
    }

    @Test
    func stateDrivenSelectionAndVisibility() async throws {
        let tabs = (0..<3).map { index in
            PageTab(title: "Page \(index)", id: "page-\(index)") { _ in
                UIViewController()
            }
        }
        let pager = PageTabBarController(tabs: tabs)
        let state = pager.pagerState
        let delegate = RecordingPageTabBarControllerDelegate()
        pager.delegate = delegate

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = pager
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }

        #expect(state.visibleTabIDs.contains("page-0"))
        #expect(state.selectedTabID == "page-0")

        // Writing the selection into the model scrolls the pager
        // (animated, since it is visible). Simulate the scroll
        // settling on the target page.
        state.selectedTabID = "page-2"
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }
        #expect(state.selectedTabID == "page-2")
        let pageWidth = pager.collectionView.bounds.width
        pager.collectionView.contentOffset.x = pageWidth * 2
        pager.scrollViewDidEndScrollingAnimation(pager.collectionView)
        #expect(state.position == 2)
        // The selection was already written into the model, so
        // settling on it does not report a finish; observing the
        // model is how that change is received. The transition start
        // is still reported.
        #expect(delegate.pendingTabIDs == ["page-2"])
        #expect(delegate.finishedTabIDs.isEmpty)
        #expect(state.visibleTabIDs.contains("page-2"))

        // A user swipe settling on another page writes the selection
        // back into the model.
        let width = pager.collectionView.bounds.width
        pager.collectionView.contentOffset.x = width
        pager.scrollViewDidEndDecelerating(pager.collectionView)
        #expect(state.selectedTabID == "page-1")
        #expect(delegate.finishedTabIDs == ["page-1"])
    }


    @Test
    func delegateTransitionSemantics() async throws {
        let tabs = (0..<3).map { index in
            PageTab(title: "Page \(index)", id: "page-\(index)") { _ in
                UIViewController()
            }
        }
        let pager = PageTabBarController(tabs: tabs)
        let delegate = RecordingPageTabBarControllerDelegate()
        pager.delegate = delegate

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = pager
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }

        // Cell display (willDisplay) and reloading are not transitions.
        pager.reloadData()
        for _ in 0..<5 {
            await Task.yield()
            window.layoutIfNeeded()
        }
        #expect(delegate.pendingTabIDs.isEmpty)
        #expect(delegate.finishedTabIDs.isEmpty)

        // A drag ending toward another page reports the transition
        // start once, with that page as the pending tab.
        let width = pager.collectionView.bounds.width
        var targetOffset = CGPoint(x: width, y: 0)
        withUnsafeMutablePointer(to: &targetOffset) { pointer in
            pager.scrollViewWillEndDragging(
                pager.collectionView,
                withVelocity: .zero,
                targetContentOffset: pointer
            )
        }
        #expect(delegate.pendingTabIDs == ["page-1"])

        // Settling reports the finish once; settling again on the
        // same page does not repeat it.
        pager.collectionView.contentOffset.x = width
        pager.scrollViewDidEndDecelerating(pager.collectionView)
        pager.scrollViewDidEndDecelerating(pager.collectionView)
        #expect(delegate.finishedTabIDs == ["page-1"])

        // A drag that returns to the settled page is not a transition.
        var returnOffset = CGPoint(x: width, y: 0)
        withUnsafeMutablePointer(to: &returnOffset) { pointer in
            pager.scrollViewWillEndDragging(
                pager.collectionView,
                withVelocity: .zero,
                targetContentOffset: pointer
            )
        }
        pager.scrollViewDidEndDecelerating(pager.collectionView)
        #expect(delegate.pendingTabIDs == ["page-1"])
        #expect(delegate.finishedTabIDs == ["page-1"])
    }

    @Test
    func duplicateTabIDsAreDeduplicatedFirstWins() {
        let first = PageTab(title: "First", id: "dup") { _ in UIViewController() }
        let duplicate = PageTab(title: "Duplicate", id: "dup") { _ in UIViewController() }
        let second = PageTab(title: "Second", id: "second") { _ in UIViewController() }

        // In init and on later assignment alike, later duplicates are
        // dropped instead of trapping.
        let state = PagerState(tabs: [first, duplicate, second])
        #expect(state.tabs.map(\.id) == ["dup", "second"])
        #expect(state.tabs.first === first)

        state.tabs = [second, duplicate, first]
        #expect(state.tabs.map(\.id) == ["second", "dup"])
        #expect(state.tabs.last === duplicate)
    }


}

@MainActor
private final class ReloadTrackingPageTabBarController: PageTabBarController {
    var reloadCount = 0

    override func reloadData() {
        reloadCount += 1
        super.reloadData()
    }
}

@MainActor
private final class SafeAreaPageViewController: UIViewController {
    let scrollView = UIScrollView()

    override func viewDidLoad() {
        super.viewDidLoad()
        scrollView.contentInsetAdjustmentBehavior = .always
        view.addSubview(scrollView)
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        scrollView.contentSize = CGSize(width: 800, height: 2000)
    }
}

@MainActor
private final class RecordingPageTabBarControllerDelegate: PageTabBarControllerDelegate {
    var pendingTabIDs: [PageTab.ID] = []
    var finishedTabIDs: [PageTab.ID?] = []

    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        willTransitionTo pendingTabs: [PageTab]
    ) {
        pendingTabIDs.append(contentsOf: pendingTabs.map(\.id))
    }

    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didFinishTransitionTo selectedTab: PageTab?
    ) {
        finishedTabIDs.append(selectedTab?.id)
    }
}
