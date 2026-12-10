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
        self.lastAppliedTabs = tabs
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
        self.lastAppliedTabs = pagerState.tabs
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
        reloadData()
        // Apply any selection written before the view appeared, without
        // animation, then treat later selection writes as animated
        // unless they say otherwise.
        applyState()
        hasAppeared = true
    }

    open override func scrollViewDidScroll(_ scrollView: UIScrollView) {
        update(percentComplete)
    }

    private var tabsByID: [PageTab.ID: PageTab] = [:]
    /// Tab list as of the last `applyState()`, used to detect reloads and
    /// a selected tab disappearing (as opposed to a pending selection
    /// whose tab has not arrived yet).
    private var lastAppliedTabs: [PageTab]
    private var hasAppeared = false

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
    private func applyState() {
        let newTabs = pagerState.tabs
        let tabsChanged = !newTabs.elementsEqual(lastAppliedTabs, by: ===)

        // If the selected tab was present before and is gone now, fall
        // back to the page at the current position. A selected ID that
        // was never in the list is a pending selection and is kept until
        // its tab arrives.
        if let selectedTabID = pagerState.selectedTabID,
            !newTabs.contains(where: { $0.id == selectedTabID }),
            lastAppliedTabs.contains(where: { $0.id == selectedTabID })
        {
            let index = min(
                max(0, Int(pagerState.position.rounded())),
                max(0, newTabs.count - 1)
            )
            pagerState.selectedTabID =
                newTabs.indices.contains(index) ? newTabs[index].id : nil
        }

        lastAppliedTabs = newTabs
        tabsByID = Dictionary(uniqueKeysWithValues: newTabs.map { ($0.id, $0) })
        pagerState.position = min(
            pagerState.position,
            Double(max(0, newTabs.count - 1))
        )
        pagerState.visibleTabIDs.formIntersection(Set(newTabs.map(\.id)))

        guard isViewLoaded else { return }
        if tabsChanged {
            reloadData()
        }
        // A tab-list change re-centers on the selected page without
        // animation; selection writes animate unless they say otherwise.
        scrollToSelectionIfNeeded(animated: tabsChanged ? false : nil)
    }

    private func scrollToSelectionIfNeeded(animated animatedOverride: Bool? = nil) {
        guard let selectedTabID = pagerState.selectedTabID,
            let index = tabs.firstIndex(where: { $0.id == selectedTabID })
        else {
            return
        }
        let target = Double(index)
        guard abs(pagerState.position - target) > 0.001 else { return }

        let animated = hasAppeared && (animatedOverride ?? pagerState.nextSelectionAnimated)
        pagerState.nextSelectionAnimated = true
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
        finishTransition()
    }

    open override func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        finishTransition()
    }

    open override func scrollViewDidEndDragging(
        _ scrollView: UIScrollView,
        willDecelerate decelerate: Bool
    ) {
        if !decelerate {
            finishTransition()
        }
    }

    /// Settles on the centered page: writes the selection back into the
    /// model and notifies the delegate.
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
        delegate?.pageTabBarController(self, didFinishTransitionTo: settledTab)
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
        pagerState.visibleTabIDs.insert(id)
        delegate?.pageTabBarController(self, willTransitionTo: [tab])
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
