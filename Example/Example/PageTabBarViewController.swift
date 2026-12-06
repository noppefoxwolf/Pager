import Pager
import SwiftUI
import UIKit
import os

final class PageTabBarViewController: Pager.PageTabBarController, Pager.PageTabBarControllerDelegate {

    lazy var pageTabBar = PageTabBar(state: tabBarState) {
        Button("First Page", systemImage: "backward.end") { [weak self] in
            self?.tabBarState.onSelect?(0)
        }
        .labelStyle(.iconOnly)
    } trailing: { [weak self] in
        Button("Edit Title", systemImage: "pencil") { [weak self] in
            self?.presentTitleEditor()
        }
        .labelStyle(.iconOnly)
    }
    
    let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier!,
        category: #file
    )

    private lazy var editButton = UIBarButtonItem(
        image: UIImage(systemName: "pencil"),
        primaryAction: UIAction { [unowned self] _ in
            presentTitleEditor()
        }
    )

    override func viewDidLoad() {
        super.viewDidLoad()

        delegate = self
        navigationItem.title = "Pager Example"
        
        setupPalette()
        setupToolbarItems()
        updateEditButtonState()
    }
    
    func setupPalette() {
        if #available(iOS 26.0, *) {
            let containerView = ScrollEdgeElementContainerView(content: pageTabBar)
            view.addSubview(containerView)
            containerView.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                containerView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
                containerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                containerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ])
            tabContentInsets.top = containerView.intrinsicContentSize.height

            let interaction = UIScrollEdgeElementContainerInteraction()
            interaction.scrollView = collectionView
            interaction.edge = .top
            containerView.addInteraction(interaction)
            collectionView.topEdgeEffect.style = .hard
        } else {
            pageTabBar.automaticParentResolution = false
            if let palette = NavigationBarPalette(contentView: pageTabBar) {
                palette.setPreferredHeight(pageTabBar.intrinsicContentSize.height)
                navigationItem.setBottomPalette(palette)
                tabContentInsets.top = 0
            } else {
                fatalError("UINavigationBarPalette is unavailable")
            }
        }
    }
    
    func setupToolbarItems() {
        let decrementButton = UIBarButtonItem(
            image: UIImage(systemName: "minus"),
            primaryAction: UIAction { [unowned self] _ in
                if !tabs.isEmpty {
                    tabs.removeLast()
                    updateEditButtonState()
                }
            }
        )
        let incrementButton = UIBarButtonItem(
            image: UIImage(systemName: "plus"),
            primaryAction: UIAction { [unowned self] _ in
                // random length words
                let phrases: [String] = [
                    "🦊",
                    "For you",
                    "Buisiness & Finance",
                    "Entertainment, Fun, Games & More",
                ]
                let phrase = phrases.randomElement()!
                let tab = PageTab(
                    title: phrase,
                    id: UUID().uuidString,
                    viewControllerProvider: { tab in
                        //ChildViewController(text: tab.title)
                        let vc = TableViewController(style: .plain)
                        vc.title = phrase
                        return vc
                    }
                )
                tabs.append(tab)
                updateEditButtonState()
            }
        )

        navigationItem.rightBarButtonItems = [
            incrementButton,
            decrementButton,
            editButton,
        ]
    }

    func pageTabBarController(
        _ pageTabBarController: Pager.PageTabBarController,
        willTransitionTo pendingTabs: [PageTab]
    ) {
        logger.debug("willTransition: \(pendingTabs.map(\.title))")
    }

    func pageTabBarController(
        _ pageTabBarController: Pager.PageTabBarController,
        didFinishTransitionTo selectedTab: PageTab?
    ) {
        logger.debug("didFinishTransition: \(selectedTab?.title ?? "nil")")
    }
}

extension PageTabBarViewController {
    fileprivate var currentPageIndex: Int? {
        let width = collectionView.bounds.width
        guard width > 0 else { return nil }
        let value = collectionView.contentOffset.x / width
        guard value.isFinite else { return nil }
        let index = Int(value.rounded())
        return tabs.indices.contains(index) ? index : nil
    }

    fileprivate func updateEditButtonState() {
        editButton.isEnabled = !tabs.isEmpty
    }

    fileprivate func presentTitleEditor() {
        guard let index = currentPageIndex else { return }
        let tab = tabs[index]

        let alert = UIAlertController(title: "Edit Title", message: nil, preferredStyle: .alert)
        alert.addTextField { textField in
            textField.text = tab.title
            textField.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(
            UIAlertAction(title: "Save", style: .default) { [weak self, weak alert] _ in
                guard let self else { return }
                let newTitle =
                    alert?.textFields?.first?.text?
                    .trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ) ?? ""
                guard !newTitle.isEmpty else { return }
                updatePageTitle(at: index, title: newTitle)
            }
        )

        present(alert, animated: true)
    }

    fileprivate func updatePageTitle(at index: Int, title: String) {
        guard tabs.indices.contains(index) else { return }
        let tab = tabs[index]
        let viewController = tab.viewController
        viewController.title = title
        if let childViewController = viewController as? ChildViewController {
            childViewController.label.text = title
        }

        let updatedTab = PageTab(
            title: title,
            id: tab.id,
            viewControllerProvider: { _ in
                viewController
            }
        )
        tabs[index] = updatedTab
    }
}

extension PageTabBarViewController {
    static func seededTabs() -> [PageTab] {
        [
            PageTab(
                title: "Home",
                id: "home",
                viewControllerProvider: { tab in
                    ChildViewController(text: tab.title)
                }
            ),
            PageTab(
                title: "Table",
                id: "table",
                viewControllerProvider: { _ in
                    TableViewController(style: .plain)
                }
            ),
            PageTab(
                title: "Collection",
                id: "collection",
                viewControllerProvider: { _ in
                    CollectionViewController(style: .insetGrouped)
                }
            ),
        ]
    }
}
