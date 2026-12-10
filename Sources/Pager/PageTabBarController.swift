import UIKit
import ViewControllerContentConfiguration
import os

open class PageTabBarController: WorkaroundCollectionViewController {
    /// The neutral model that owns the tab list and scroll position.
    ///
    /// The controller and `PageTabBar` both project from this model; it is
    /// the single source of truth for `tabs`.
    public let pagerState: PagerState

    /// Former name of ``pagerState``.
    @available(*, deprecated, renamed: "pagerState")
    public var tabBarState: PagerState {
        pagerState
    }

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
            reloadData()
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
    }

    open override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        reloadData()
    }

    open override func scrollViewDidScroll(_ scrollView: UIScrollView) {
        update(percentComplete)
    }

    private var tabsByID: [PageTab.ID: PageTab] = [:]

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
        setCurrentContentScrollView()
        delegate?.pageTabBarController(self, didFinishTransitionTo: currentTab)
    }

    open override func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        setCurrentContentScrollView()
        delegate?.pageTabBarController(self, didFinishTransitionTo: currentTab)
    }

    open override func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        delegate?.pageTabBarController(self, willTransitionTo: [tabs[indexPath.row]])
    }
}

private extension PageTabBarController {
    func selectTab(at index: Int) {
        guard tabs.indices.contains(index) else { return }
        collectionView.scrollToItem(
            at: IndexPath(row: index, section: 0),
            at: .centeredHorizontally,
            animated: true
        )
    }
}

private extension UIViewController {
    var rootScrollView: UIScrollView? {
        viewIfLoaded as? UIScrollView
    }
}
