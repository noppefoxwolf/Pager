import Observation
import UIKit
import ViewControllerContentConfiguration
import os

open class PageTabBarController: WorkaroundCollectionViewController {
    /// The neutral model that owns the tab list, scroll position,
    /// selection, and visibility.
    ///
    /// The controller and `PageTabBar` both project from this model. The
    /// controller observes it: writing `pagerState.tabs` or
    /// `pagerState.selectedTabID` reloads or scrolls the pager, and user
    /// swipes write the settled selection back into the model.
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
    /// no-op. Otherwise the model is updated and the pager reloads its
    /// pages. Assigning `pagerState.tabs` directly works the same way;
    /// this property exists as a convenience.
    public var tabs: [PageTab] {
        get {
            pagerState.tabs
        }
        set {
            guard !newValue.elementsEqual(pagerState.tabs, by: ===) else { return }
            pagerState.tabs = newValue
            applyState()
        }
    }

    public init(tabs: [PageTab] = []) {
        self.pagerState = PagerState(tabs: tabs)
        super.init(collectionViewLayout: .paging())
    }

    /// Creates a pager projecting from an existing model.
    ///
    /// Use this when the model is created outside the controller, for
    /// example to hand the same `PagerState` to a `PageTabBar` first.
    /// A selection assigned to the model before the view loads is
    /// applied when the view appears.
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

        observeState()
    }

    open override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        // Project the model without reloading: applyState reloads only
        // when the tab list actually changed since it was last applied
        // (including the first appearance, when the snapshot is still
        // empty), so re-appearing does not churn child view controllers.
        // Any selection written while the view was away is applied
        // without animation; re-evaluating is a no-op when the selected
        // page is already centered.
        applyState(animated: false)
        // The initially centered page is the settled page, even
        // though no transition finished to get there.
        if lastSettledTabID == nil {
            lastSettledTabID = currentTab?.id
        }
    }

    open override func scrollViewDidScroll(_ scrollView: UIScrollView) {
        update(percentComplete)
    }

    /// Derived lookup cache for the cell provider, rebuilt from
    /// `pagerState.tabs` whenever state is applied. Not a second source
    /// of truth: the model owns the tab list.
    private var tabsByID: [PageTab.ID: PageTab] = [:]

    /// The page the pager last settled on, used only to give the
    /// delegate callbacks their documented semantics: a transition
    /// is reported when the settled page actually changes, once.
    /// The selection truth itself lives in ``pagerState``.
    private var lastSettledTabID: PageTab.ID?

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
        guard let indexPath = indexPathForCenterItem,
            let id = dataSource.itemIdentifier(for: indexPath)
        else {
            return nil
        }
        return tabsByID[id]
    }

    /// Observes the model and projects it onto the collection view.
    ///
    /// Re-armed after every change. Applying state is idempotent —
    /// writing the settled selection back into the model does not
    /// trigger a scroll, because the selected page is already centered.
    private func observeState() {
        withObservationTracking {
            _ = pagerState.tabs
            _ = pagerState.selectedTabID
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                observeState()
                applyState()
            }
        }
    }

    /// Projects the current model onto the collection view: reloads when
    /// the tab list changed, and scrolls when the selected page is not
    /// the centered one.
    ///
    /// A `selectedTabID` that is not in `tabs` is a pending selection:
    /// it is kept as-is — whether its tab has not arrived yet or was
    /// removed — until a tab with that ID appears or the consumer
    /// writes a new selection. The controller keeps no copy of the tab
    /// list to tell the two apart.
    private func applyState(animated: Bool = true) {
        let newTabs = pagerState.tabs
        // Change detection is derived from what the collection view
        // currently shows (snapshot IDs, in order) plus instance
        // identity, so no tab-list copy is kept here.
        let appliedIDs = isViewLoaded ? dataSource.snapshot().itemIdentifiers : []
        let tabsChanged =
            appliedIDs != newTabs.map(\.id)
            || newTabs.contains { tabsByID[$0.id] !== $0 }

        tabsByID = Dictionary(
            newTabs.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        pagerState.position = min(
            pagerState.position,
            Double(max(0, newTabs.count - 1))
        )
        pagerState.visibleTabIDs.formIntersection(Set(newTabs.map(\.id)))

        if tabsChanged {
            reloadData()
        }
        guard isViewLoaded else { return }
        // Animation is decided by context, not recorded intent: a
        // selection write while visible animates, while re-centering
        // after a tab-list change (or applying state on appearance,
        // which passes `animated: false`) does not.
        scrollToSelectionIfNeeded(animated: animated && !tabsChanged)
    }

    /// Scrolls to the selected page if it is not already centered.
    ///
    /// A selection whose tab is not in `tabs` is pending: nothing
    /// happens until the tab arrives or a new selection is written.
    private func scrollToSelectionIfNeeded(animated: Bool) {
        guard let selectedTabID = pagerState.selectedTabID,
            let index = tabs.firstIndex(where: { $0.id == selectedTabID })
        else { return }
        let target = Double(index)
        guard abs(pagerState.position - target) > 0.001 else { return }

        if animated, selectedTabID != lastSettledTabID {
            delegate?.pageTabBarController(self, willTransitionTo: [tabs[index]])
        }
        collectionView.layoutIfNeeded()
        collectionView.scrollToItem(
            at: IndexPath(row: index, section: 0),
            at: .centeredHorizontally,
            animated: animated
        )
        if !animated {
            pagerState.position = target
            finishTransition(settledTab: tabs[index])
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

        tabsByID = Dictionary(
            tabs.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var snapshot = NSDiffableDataSourceSnapshot<Section, PageTab.ID>()
        snapshot.appendSections([.main])
        snapshot.appendItems(tabs.map(\.id), toSection: .main)
        snapshot.reconfigureItems(snapshot.itemIdentifiers)

        // Reloading is not a transition: no delegate callbacks here.
        // If the tab-list change moves the settled page, that is
        // reported by the selection application in `applyState`.
        dataSource.apply(snapshot, animatingDifferences: false)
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
        finishTransition()
    }

    open override func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        finishTransition()
    }

    open override func scrollViewWillEndDragging(
        _ scrollView: UIScrollView,
        withVelocity velocity: CGPoint,
        targetContentOffset: UnsafeMutablePointer<CGPoint>
    ) {
        // The drag target is the page the pager will settle on. Report
        // the transition start once, here, rather than on every cell
        // display during the drag.
        let width = collectionView.bounds.width
        guard width > 0 else { return }
        let index = min(
            max(0, Int((targetContentOffset.pointee.x / width).rounded())),
            max(0, tabs.count - 1)
        )
        guard tabs.indices.contains(index) else { return }
        let targetTab = tabs[index]
        if targetTab.id != lastSettledTabID {
            delegate?.pageTabBarController(self, willTransitionTo: [targetTab])
        }
    }

    open override func scrollViewDidEndDragging(
        _ scrollView: UIScrollView,
        willDecelerate decelerate: Bool
    ) {
        if !decelerate {
            finishTransition()
        }
    }

    /// Settles on the centered page: writes the selection back into
    /// the model and, if the settled page changed, notifies the
    /// delegate once.
    func finishTransition(settledTab: PageTab? = nil) {
        setCurrentContentScrollView()
        let settledTab = settledTab ?? currentTab
        if let settledTab,
            let index = tabs.firstIndex(where: { $0.id == settledTab.id })
        {
            // Pin the position before writing the selection so the
            // resulting observation sees the page already centered and
            // does not scroll again.
            pagerState.position = Double(index)
            pagerState.selectedTabID = settledTab.id
        }
        if settledTab?.id != lastSettledTabID {
            lastSettledTabID = settledTab?.id
            delegate?.pageTabBarController(self, didFinishTransitionTo: settledTab)
        }
    }

    open override func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        guard let id = dataSource.itemIdentifier(for: indexPath),
            let tab = tabsByID[id]
        else {
            return
        }
        // Cell display is visibility, not a transition start:
        // record it in the model and leave the delegate alone.
        pagerState.visibleTabIDs.insert(id)
    }

    open override func collectionView(
        _ collectionView: UICollectionView,
        didEndDisplaying cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        guard let id = dataSource.itemIdentifier(for: indexPath) else { return }
        pagerState.visibleTabIDs.remove(id)
    }
}

private extension UIViewController {
    var rootScrollView: UIScrollView? {
        viewIfLoaded as? UIScrollView
    }
}
