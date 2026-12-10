import UIKit
import ViewControllerContentConfiguration
import os

open class PageTabBarController: WorkaroundCollectionViewController {
    /// The neutral model that owns the tab list and scroll position.
    ///
    /// The controller and `PageTabBar` both project from this model; it is
    /// the single source of truth for `tabs`.
    public let pagerState: PagerState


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

    let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier!,
        category: #file
    )

    /// The tabs shown by the pager, forwarded to ``pagerState``.
    ///
    /// Assigning a list with the same tab instances in the same order is a
    /// no-op. Otherwise the model is updated, the scroll position is clamped
    /// to the new list, and the pager reloads its pages.
    public var tabs: [PageTab] {
        get {
            pagerState.tabs
        }
        set {
            guard !newValue.elementsEqual(pagerState.tabs, by: ===) else { return }
            tabsByID = Dictionary(uniqueKeysWithValues: newValue.map { ($0.id, $0) })
            pagerState.tabs = newValue
            pagerState.position = min(
                pagerState.position,
                Double(max(0, newValue.count - 1))
            )
            // Selection is tracked by ID: keep it across reorders and
            // replacements, and only fall back to the page at the current
            // position when the selected page disappeared.
            if let selectedTabID = pagerState.selectedTabID,
                newValue.contains(where: { $0.id == selectedTabID })
            {
                // Keep the existing selection.
            } else {
                let index = min(
                    max(0, Int(pagerState.position.rounded())),
                    max(0, tabs.count - 1)
                )
                pagerState.syncSelectedTabID(
                    newValue.indices.contains(index) ? newValue[index].id : nil
                )
            }
            if let pendingSelectedTabID,
                newValue.contains(where: { $0.id == pendingSelectedTabID })
            {
                // A selection requested before its tab arrived (for example
                // restoring a saved selection) is applied now.
                self.pendingSelectedTabID = nil
                pagerState.syncSelectedTabID(pendingSelectedTabID)
                needsScrollToSelection = true
            }
            reloadData()
            if needsScrollToSelection, isViewLoaded,
                let selectedTabID = pagerState.selectedTabID,
                let index = tabs.firstIndex(where: { $0.id == selectedTabID })
            {
                needsScrollToSelection = false
                collectionView.layoutIfNeeded()
                collectionView.scrollToItem(
                    at: IndexPath(row: index, section: 0),
                    at: .centeredHorizontally,
                    animated: false
                )
                pagerState.position = Double(index)
                finishTransition(settledTab: tabs[index])
            }
        }
    }

    public init(tabs: [PageTab] = []) {
        self.pagerState = PagerState(tabs: tabs)
        super.init(collectionViewLayout: .paging())
    }

    /// Creates a pager projecting from an existing model.
    ///
    /// Use this when the model is created outside the controller, for
    /// example to hand the same `PagerState` to a `PageTabBar` first. The
    /// controller installs its selection handler on the model when its view
    /// loads.
    public init(pagerState: PagerState) {
        self.pagerState = pagerState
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

        pagerState.onSelect = { [weak self] index in
            self?.selectTab(at: index)
        }
        if let selectedTabID = pagerState.selectedTabID,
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
            let selectedTabID = pagerState.selectedTabID,
            let index = tabs.firstIndex(where: { $0.id == selectedTabID })
        {
            needsScrollToSelection = false
            collectionView.layoutIfNeeded()
            collectionView.scrollToItem(
                at: IndexPath(row: index, section: 0),
                at: .centeredHorizontally,
                animated: false
            )
            pagerState.position = Double(index)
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
        guard let selectedTabID = pagerState.selectedTabID else { return nil }
        return tabs.first(where: { $0.id == selectedTabID })
    }

    /// The ID of the settled (selected) page. Read-only; select pages with
    /// `selectTab(id:animated:)` and receive changes through the delegate.
    public var selectedTabID: PageTab.ID? {
        pagerState.selectedTabID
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
            pagerState.syncSelectedTabID(id)
            pagerState.position = Double(index)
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
            pagerState.position = Double(index)
            finishTransition(
                settledTab: tabs[index],
                notifySelectionChange: userDriven
            )
        }
    }

    func update(_ percentComplete: Double) {
        pagerState.position = min(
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

    /// Settles on the currently centered page: syncs selection by ID
    /// and notifies the delegate.
    func finishTransition(
        settledTab: PageTab? = nil,
        notifySelectionChange: Bool = false
    ) {
        setCurrentContentScrollView()
        let settledTab = settledTab ?? currentTab
        let previousSelectedTabID = pagerState.selectedTabID
        if let settledTab {
            pagerState.syncSelectedTabID(settledTab.id)
        }
        delegate?.pageTabBarController(self, didFinishTransitionTo: settledTab)
        if notifySelectionChange, let settledTab,
            settledTab.id != previousSelectedTabID
        {
            delegate?.pageTabBarController(self, didSelect: settledTab)
        }
    }

    open override func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        guard tabs.indices.contains(indexPath.row) else { return }
        let tab = tabs[indexPath.row]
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
