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

    let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier!,
        category: #file
    )

    public var tabs: [PageTab] = [] {
        didSet {
            tabsByID = Dictionary(uniqueKeysWithValues: tabs.map { ($0.id, $0) })
            tabBarState.tabs = tabs
            tabBarState.position = min(
                tabBarState.position,
                Double(max(0, tabs.count - 1))
            )
            reloadData()
        }
    }

    // TODO: setTabs

    public init(tabs: [PageTab] = []) {
        let tabBarState = PageTabBarState()
        tabBarState.tabs = tabs
        self.tabBarState = tabBarState
        self.tabs = tabs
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
            let contentViewController = tab.viewController
            let viewController = PageItemViewController(viewController: contentViewController)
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
