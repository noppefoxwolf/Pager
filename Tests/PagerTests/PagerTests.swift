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
        let state = PageTabBarState()
        let first = PageTab(title: "First", id: "first") { _ in UIViewController() }
        let second = PageTab(title: "Second", id: "second") { _ in UIViewController() }
        let third = PageTab(title: "Third", id: "third") { _ in UIViewController() }
        let missing = PageTab(title: "Missing", id: "missing") { _ in UIViewController() }
        state.tabs = [first, second, third]
        state.position = 0.25

        var selectedIndices: [Int] = []
        state.onSelect = { selectedIndices.append($0) }

        let proxy = PageTabBarProxy(state: state)
        proxy.select(second)
        proxy.select(id: "third")
        proxy.select(at: 0)
        proxy.select(missing)
        proxy.select(id: "missing")

        #expect(selectedIndices == [1, 2, 0])
        #expect(abs(proxy.selectionProgress(for: first) - 0.75) < 0.0001)
        #expect(abs(proxy.selectionProgress(for: second) - 0.25) < 0.0001)
        #expect(proxy.selectionProgress(for: third) == 0)
        #expect(proxy.selectionProgress(for: missing) == 0)

        let customTabBar = PageTabBar(state: state) { tab, proxy in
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
    func titleProviderReloadsExplicitly() async {
        let model = TitleModel(title: "Home")
        let tab = PageTab(id: "home", titleProvider: { model.title }) { _ in
            UIViewController()
        }
        #expect(tab.title == "Home")

        // The displayed title is a snapshot; it only changes on reload,
        // in the style of UITableView.reloadData().
        model.title = "Renamed"
        #expect(tab.title == "Home")

        await confirmation { titleChanged in
            withObservationTracking {
                _ = tab.title
            } onChange: {
                titleChanged()
            }
            tab.reloadTitle()
        }
        #expect(tab.title == "Renamed")

        // Assigning a title replaces the provider with a fixed value.
        tab.title = "Fixed"
        model.title = "Ignored"
        tab.reloadTitle()
        #expect(tab.title == "Fixed")
    }

    @Test
    func reloadTitlesReloadsEveryTab() {
        let model = TitleModel(title: "Home")
        let provided = PageTab(id: "home", titleProvider: { model.title }) { _ in
            UIViewController()
        }
        let fixed = PageTab(title: "List", id: "list") { _ in UIViewController() }
        let pager = PageTabBarController(tabs: [provided, fixed])

        model.title = "Renamed"
        pager.reloadTitles()
        #expect(provided.title == "Renamed")
        #expect(fixed.title == "List")
    }

    @Test
    func unloadViewControllerDropsCache() {
        var providerCount = 0
        let tab = PageTab(title: "First", id: "first") { _ in
            providerCount += 1
            return UIViewController()
        }
        let first = tab.viewController
        #expect(tab.viewController === first)
        #expect(providerCount == 1)

        tab.unloadViewController()
        #expect(tab.viewControllerIfLoaded == nil)
        #expect(tab.viewController !== first)
        #expect(providerCount == 2)
    }

    @Test
    func pendingSelectionAppliesWhenTabArrives() {
        let first = PageTab(title: "First", id: "first") { _ in UIViewController() }
        let pager = PageTabBarController(tabs: [first])
        #expect(pager.selectedTabID == "first")

        // Selecting a tab that does not exist yet is kept as pending,
        // which makes restoring a saved selection straightforward.
        pager.selectTab(id: "second", animated: false)
        #expect(pager.selectedTabID == "first")

        let second = PageTab(title: "Second", id: "second") { _ in UIViewController() }
        pager.tabs = [first, second]
        #expect(pager.selectedTabID == "second")
        #expect(pager.selectedTab === second)
    }

    @Test
    func selectionIsTrackedByIDAcrossReorderAndRemoval() {
        let first = PageTab(title: "First", id: "first") { _ in UIViewController() }
        let second = PageTab(title: "Second", id: "second") { _ in UIViewController() }
        let third = PageTab(title: "Third", id: "third") { _ in UIViewController() }
        let pager = PageTabBarController(tabs: [first, second, third])
        #expect(pager.selectedTabID == "first")
        #expect(pager.selectedTab === first)

        pager.selectTab(id: "third", animated: false)
        #expect(pager.selectedTab === third)

        pager.tabs = [third, first, second]
        #expect(pager.selectedTabID == "third")
        #expect(pager.selectedTab === third)

        // Removing the selected page falls back to the page at the position.
        pager.tabs = [first, second]
        #expect(pager.selectedTabID != nil)
        #expect(pager.selectedTabID != "third")
    }

    @Test
    func cachePolicyPrefetchesAndEvictsByDistance() {
        var providerCounts: [String: Int] = [:]
        let tabs = (0..<4).map { index in
            PageTab(title: "Page \(index)", id: "page-\(index)") { tab in
                providerCounts[tab.id, default: 0] += 1
                return UIViewController()
            }
        }
        let pager = PageTabBarController(tabs: tabs)
        #expect(pager.viewController(forID: "page-1") == nil)

        pager.prefetchDistance = 1
        #expect(providerCounts["page-0"] == 1)
        #expect(providerCounts["page-1"] == 1)
        #expect(providerCounts["page-2"] == nil)
        #expect(pager.viewController(forID: "page-1") != nil)

        _ = tabs[3].viewController
        pager.evictionDistance = 1
        #expect(tabs[1].viewControllerIfLoaded != nil)
        #expect(tabs[3].viewControllerIfLoaded == nil)
        #expect(pager.viewController(forID: "page-3") == nil)

        pager.evictViewController(forID: "page-1")
        #expect(tabs[1].viewControllerIfLoaded == nil)
    }

    @Test
    func selectTabByIDAndVisibilityEvents() async throws {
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

        #expect(delegate.shownTabIDs.contains("page-0"))
        #expect(pager.tabBarState.visibleTabIDs.contains("page-0"))

        // Programmatic selection does not report didSelect, matching
        // UICollectionView.selectItem(at:animated:scrollPosition:).
        pager.selectTab(id: "page-2", animated: false)
        #expect(pager.selectedTabID == "page-2")
        #expect(delegate.finishedTabIDs.last == "page-2")
        #expect(delegate.selectedTabIDs.isEmpty)

        // A user swipe settling on another page reports didSelect.
        let width = pager.collectionView.bounds.width
        pager.collectionView.contentOffset.x = width
        pager.scrollViewDidEndDecelerating(pager.collectionView)
        #expect(pager.selectedTabID == "page-1")
        #expect(delegate.selectedTabIDs == ["page-1"])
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
private final class TitleModel {
    var title: String

    init(title: String) {
        self.title = title
    }
}

@MainActor
private final class RecordingPageTabBarControllerDelegate: PageTabBarControllerDelegate {
    var shownTabIDs: [PageTab.ID] = []
    var hiddenTabIDs: [PageTab.ID] = []
    var finishedTabIDs: [PageTab.ID?] = []
    var selectedTabIDs: [PageTab.ID] = []

    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        willTransitionTo pendingTabs: [PageTab]
    ) {}

    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didFinishTransitionTo selectedTab: PageTab?
    ) {
        finishedTabIDs.append(selectedTab?.id)
    }

    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didSelect tab: PageTab
    ) {
        selectedTabIDs.append(tab.id)
    }

    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didShow tab: PageTab
    ) {
        shownTabIDs.append(tab.id)
    }

    func pageTabBarController(
        _ pageTabBarController: PageTabBarController,
        didHide tab: PageTab
    ) {
        hiddenTabIDs.append(tab.id)
    }
}
