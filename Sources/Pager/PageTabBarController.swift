import UIKit
import ViewControllerContentConfiguration
import os

open class PageTabBarController: WorkaroundCollectionViewController {
    public let tabBarState: PageTabBarState

    lazy var dataSource = UICollectionViewDiffableDataSource<Section, PageTab.ID>(
        collectionView: collectionView,
        cellProvider: { [unowned self] collectionView, indexPath, item in
            collectionView.dequeueConfiguredReusableCell(
                using: cellRegistration,
                for: indexPath,
                item: item
            )
        }
    )
    public weak var delegate: (any PageTabBarControllerDelegate)? = nil

    public var tabContentInsets: UIEdgeInsets = .zero {
        didSet {
            reconfigure()
        }
    }

    /// How many neighbor pages on each side of the selected page to load
    /// (create their view controllers) when a transition settles.
    ///
    /// The default `0` preserves the previous behavior: a page's view
    /// controller is created when its cell is first displayed. Loading does
    /// not attach the view controller to the hierarchy or load its view.
    public var prefetchDistance: Int = 0 {
        didSet {
            applyCachePolicy()
        }
    }

    /// When set, cached view controllers farther than this distance from the
    /// selected page are released on settle, except pages currently visible.
    ///
    /// The default `nil` never evicts, preserving the previous behavior.
    /// Eviction only drops Pager's cache entry; see
    /// `PageTab.unloadViewController()`.
    public var evictionDistance: Int? = nil {
        didSet {
            applyCachePolicy()
        }
    }

    let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier!,
        category: #file
    )

    public var tabs: [PageTab] = [] {
        didSet {
            guard !tabs.elementsEqual(oldValue, by: ===) else { return }
            tabsByID = Dictionary(uniqueKeysWithValues: tabs.map { ($0.id, $0) })
            tabBarState.tabs = tabs
            tabBarState.position = min(
                tabBarState.position,
                Double(max(0, tabs.count - 1))
            )
            // Selection is tracked by ID: keep it across reorders and
            // replacements, and only fall back to the page at the current
            // position when the selected page disappeared.
            if let selectedTabID = tabBarState.selectedTabID,
                tabs.contains(where: { $0.id == selectedTabID })
            {
                // Keep the existing selection.
            } else {
                let index = min(
                    max(0, Int(tabBarState.position.rounded())),
                    max(0, tabs.count - 1)
                )
                tabBarState.syncSelectedTabID(
                    tabs.indices.contains(index) ? tabs[index].id : nil
                )
            }
            tabBarState.visibleTabIDs.formIntersection(Set(tabs.map(\.id)))
            if let pendingSelectedTabID,
                tabs.contains(where: { $0.id == pendingSelectedTabID })
            {
                // A selection requested before its tab arrived (for example
                // restoring a saved selection) is applied now.
                self.pendingSelectedTabID = nil
                tabBarState.syncSelectedTabID(pendingSelectedTabID)
                needsScrollToSelection = true
            }
            reloadData()
            applyCachePolicy()
            if needsScrollToSelection, isViewLoaded,
                let selectedTabID = tabBarState.selectedTabID,
                let index = tabs.firstIndex(where: { $0.id == selectedTabID })
            {
                needsScrollToSelection = false
                collectionView.layoutIfNeeded()
                collectionView.scrollToItem(
                    at: IndexPath(row: index, section: 0),
                    at: .centeredHorizontally,
                    animated: false
                )
                tabBarState.position = Double(index)
                finishTransition(settledTab: tabs[index])
            }
        }
    }

    // TODO: setTabs

    public init(tabs: [PageTab] = []) {
        let tabBarState = PageTabBarState()
        tabBarState.tabs = tabs
        tabBarState.syncSelectedTabID(tabs.first?.id)
        self.tabBarState = tabBarState
        self.tabs = tabs
        self.tabsByID = Dictionary(uniqueKeysWithValues: tabs.map { ($0.id, $0) })
        super.init(collectionViewLayout: .paging())
    }

    @MainActor required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    open override func loadView() {
        super.loadView()

        collectionView.showsHorizontalScrollIndicator = false
        collectionView.showsVerticalScrollIndicator = false
        collectionView.isPagingEnabled = true
        collectionView.bounces = false
        collectionView.contentInsetAdjustmentBehavior = .never
        _ = cellRegistration

    }

    open override func viewDidLoad() {
        super.viewDidLoad()

        tabBarState.onSelect = { [weak self] index in
            self?.selectTab(at: index)
        }
        if let selectedTabID = tabBarState.selectedTabID,
            let index = tabs.firstIndex(where: { $0.id == selectedTabID }),
            index != 0
        {
            needsScrollToSelection = true
        }
    }

    open override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        reloadData()
        if needsScrollToSelection,
            let selectedTabID = tabBarState.selectedTabID,
            let index = tabs.firstIndex(where: { $0.id == selectedTabID })
        {
            needsScrollToSelection = false
            collectionView.layoutIfNeeded()
            collectionView.scrollToItem(
                at: IndexPath(row: index, section: 0),
                at: .centeredHorizontally,
                animated: false
            )
            tabBarState.position = Double(index)
            finishTransition(settledTab: tabs[index])
        }
    }

    open override func scrollViewDidScroll(_ scrollView: UIScrollView) {
        update(percentComplete)
    }

    private var tabsByID: [PageTab.ID: PageTab] = [:]
    private var needsScrollToSelection = false
    /// Selection requested via `selectTab(id:animated:)` for a tab that is
    /// not in `tabs` yet; applied when the tab arrives.
    private var pendingSelectedTabID: PageTab.ID?
    /// Whether the in-flight animated scroll should report `didSelect`
    /// when it settles. Programmatic selection does not, matching
    /// `UICollectionView.selectItem(at:animated:scrollPosition:)`.
    private var pendingSelectionNotification = false

    lazy var cellRegistration = UICollectionView.CellRegistration<UICollectionViewCell, PageTab.ID>(
        handler: { [unowned self] cell, indexPath, item in
            guard let tab = tabsByID[item] else {
                cell.contentConfiguration = nil
                return
            }
            let viewController = PageItemViewController(tab: tab)
            viewController.additionalSafeAreaInsets = tabContentInsets
            cell.contentConfiguration = cell.viewControllerConfiguration(
                viewController: viewController,
                parent: self
            )
        }
    )

    var percentComplete: CGFloat {
        let width = collectionView.bounds.size.width
        guard width > 0 else { return 0.0 }
        let value = collectionView.contentOffset.x / width
        guard !value.isNaN && value.isFinite else { return 0.0 }
        let maxValue = CGFloat(tabs.count - 1)
        let minValue = 0.0
        guard maxValue > 0 else { return 0.0 }
        let range = minValue...maxValue
        let clampedValue = min(range.upperBound, max(range.lowerBound, value))
        return clampedValue
    }

    var indexPathForCenterItem: IndexPath? {
        let x = collectionView.contentOffset.x + collectionView.bounds.width / 2
        let y = collectionView.bounds.height / 2
        return collectionView.indexPathForItem(at: CGPoint(x: x, y: y))
    }

    private var currentTab: PageTab? {
        guard let indexPath = indexPathForCenterItem, tabs.indices.contains(indexPath.row) else {
            return nil
        }
        return tabs[indexPath.row]
    }

    /// The settled (selected) tab, tracked by ID across reorders.
    public var selectedTab: PageTab? {
        guard let selectedTabID = tabBarState.selectedTabID else { return nil }
        return tabsByID[selectedTabID]
    }

    /// The ID of the settled (selected) page. Read-only; select pages with
    /// `selectTab(id:animated:)` and receive changes through the delegate.
    public var selectedTabID: PageTab.ID? {
        tabBarState.selectedTabID
    }

    /// Scrolls to the page with the given ID and selects it.
    ///
    /// If no tab has the given ID yet, the selection is kept as pending
    /// and applied when such a tab is added to `tabs`, which makes
    /// restoring a saved selection straightforward. When the view is not
    /// loaded yet, the selection is recorded and applied when the view
    /// appears.
    @MainActor
    public func selectTab(id: PageTab.ID, animated: Bool = true) {
        selectTab(id: id, animated: animated, userDriven: false)
    }

    @MainActor
    func selectTab(id: PageTab.ID, animated: Bool, userDriven: Bool) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else {
            pendingSelectedTabID = id
            return
        }
        pendingSelectedTabID = nil
        guard isViewLoaded else {
            tabBarState.syncSelectedTabID(id)
            tabBarState.position = Double(index)
            needsScrollToSelection = index != 0
            return
        }
        pendingSelectionNotification = userDriven
        collectionView.scrollToItem(
            at: IndexPath(row: index, section: 0),
            at: .centeredHorizontally,
            animated: animated
        )
        if !animated {
            tabBarState.position = Double(index)
            finishTransition(
                settledTab: tabs[index],
                notifySelectionChange: userDriven
            )
        }
    }

    /// The loaded view controller for the page with the given ID, if any.
    ///
    /// Pager owns the page view controller cache, so consumers do not need a
    /// side table to find loaded pages.
    @MainActor
    public func viewController(forID id: PageTab.ID) -> UIViewController? {
        tabsByID[id]?.viewControllerIfLoaded
    }

    /// Releases the cached view controller for the page with the given ID.
    /// See `PageTab.unloadViewController()`.
    @MainActor
    public func evictViewController(forID id: PageTab.ID) {
        tabsByID[id]?.unloadViewController()
    }

    /// Reloads every tab's title from its `titleProvider`, if any.
    ///
    /// Call this after the consumer state behind the providers changes,
    /// in the style of `UITableView.reloadData()`. Tabs with a fixed
    /// title are unaffected.
    @MainActor
    public func reloadTitles() {
        for tab in tabs {
            tab.reloadTitle()
        }
    }

    func update(_ percentComplete: Double) {
        tabBarState.position = min(
            Double(max(0, tabs.count - 1)),
            max(0, percentComplete)
        )
    }

    @MainActor
    public func reloadData() {
        guard isViewLoaded else { return }

        tabsByID = Dictionary(uniqueKeysWithValues: tabs.map { ($0.id, $0) })

        var snapshot = NSDiffableDataSourceSnapshot<Section, PageTab.ID>()
        snapshot.appendSections([.main])
        snapshot.appendItems(tabs.map(\.id), toSection: .main)
        snapshot.reconfigureItems(snapshot.itemIdentifiers)

        let diff = dataSource.snapshot().itemIdentifiers.difference(from: snapshot.itemIdentifiers)

        dataSource.apply(snapshot, animatingDifferences: false) { [weak self] in
            guard let self else { return }
            if !diff.isEmpty {
                delegate?.pageTabBarController(self, didFinishTransitionTo: currentTab)
            }
        }
        view.setNeedsLayout()
    }

    func reconfigure() {
        var snapshot = dataSource.snapshot()
        snapshot.reconfigureItems(snapshot.itemIdentifiers)
        dataSource.apply(snapshot)
    }

    func setCurrentContentScrollView() {
        guard isViewLoaded else { return }
        guard let indexPath = indexPathForCenterItem else { return }
        guard tabs.indices.contains(indexPath.row) else { return }
        let contentViewController = tabs[indexPath.row].viewController
        let contentScrollView = contentViewController.contentScrollView(for: .top) ?? contentViewController.rootScrollView
        setContentScrollView(contentScrollView, for: .top)
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        setCurrentContentScrollView()
        update(percentComplete)
    }

    open override func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        finishTransition(notifySelectionChange: pendingSelectionNotification)
        pendingSelectionNotification = false
    }

    open override func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        finishTransition(notifySelectionChange: true)
    }

    open override func scrollViewDidEndDragging(
        _ scrollView: UIScrollView,
        willDecelerate decelerate: Bool
    ) {
        if !decelerate {
            finishTransition(notifySelectionChange: true)
        }
    }

    /// Settles on the currently centered page: syncs selection by ID,
    /// notifies the delegate, and applies the cache policy.
    func finishTransition(
        settledTab: PageTab? = nil,
        notifySelectionChange: Bool = false
    ) {
        setCurrentContentScrollView()
        let settledTab = settledTab ?? currentTab
        let previousSelectedTabID = tabBarState.selectedTabID
        if let settledTab {
            tabBarState.syncSelectedTabID(settledTab.id)
        }
        delegate?.pageTabBarController(self, didFinishTransitionTo: settledTab)
        if notifySelectionChange, let settledTab,
            settledTab.id != previousSelectedTabID
        {
            delegate?.pageTabBarController(self, didSelect: settledTab)
        }
        applyCachePolicy()
    }

    func applyCachePolicy() {
        guard !tabs.isEmpty else { return }
        let selectedIndex: Int
        if let selectedTabID = tabBarState.selectedTabID,
            let index = tabs.firstIndex(where: { $0.id == selectedTabID })
        {
            selectedIndex = index
        } else {
            selectedIndex = min(
                max(0, Int(tabBarState.position.rounded())),
                tabs.count - 1
            )
        }
        if prefetchDistance > 0 {
            let lower = max(0, selectedIndex - prefetchDistance)
            let upper = min(tabs.count - 1, selectedIndex + prefetchDistance)
            for index in lower...upper {
                _ = tabs[index].viewController
            }
        }
        if let evictionDistance {
            for (index, tab) in tabs.enumerated()
            where abs(index - selectedIndex) > evictionDistance
                && !tabBarState.visibleTabIDs.contains(tab.id)
            {
                tab.unloadViewController()
            }
        }
    }

    open override func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        guard tabs.indices.contains(indexPath.row) else { return }
        let tab = tabs[indexPath.row]
        tabBarState.visibleTabIDs.insert(tab.id)
        delegate?.pageTabBarController(self, willTransitionTo: [tab])
        delegate?.pageTabBarController(self, didShow: tab)
    }

    open override func collectionView(
        _ collectionView: UICollectionView,
        didEndDisplaying cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        guard tabs.indices.contains(indexPath.row) else { return }
        let tab = tabs[indexPath.row]
        tabBarState.visibleTabIDs.remove(tab.id)
        delegate?.pageTabBarController(self, didHide: tab)
    }
}

private extension PageTabBarController {
    func selectTab(at index: Int) {
        guard tabs.indices.contains(index) else { return }
        selectTab(id: tabs[index].id, animated: true, userDriven: true)
    }
}

private extension UIViewController {
    var rootScrollView: UIScrollView? {
        viewIfLoaded as? UIScrollView
    }
}
