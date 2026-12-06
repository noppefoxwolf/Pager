import Pager
import SwiftUI
import UIKit
import os

final class PageTabBarViewController: Pager.PageViewController, Pager.PageViewControllerDelegate {

    lazy var pageTabBar = PageTabBar(state: state) {
        Button("First Page", systemImage: "backward.end") { [weak self] in
            self?.state.onSelect?(0)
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
            itemContentInsets.top = containerView.intrinsicContentSize.height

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
                itemContentInsets.top = 0
            } else {
                fatalError("UINavigationBarPalette is unavailable")
            }
        }
    }
    
    func setupToolbarItems() {
        let decrementButton = UIBarButtonItem(
            image: UIImage(systemName: "minus"),
            primaryAction: UIAction { [unowned self] _ in
                if !pages.isEmpty {
                    pages.removeLast()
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
                let tab = Page(
                    title: phrase,
                    identifier: UUID().uuidString,
                    viewControllerProvider: { tab in
                        //ChildViewController(text: tab.title)
                        let vc = TableViewController(style: .plain)
                        vc.title = phrase
                        return vc
                    }
                )
                pages.append(tab)
                updateEditButtonState()
            }
        )

        navigationItem.rightBarButtonItems = [
            incrementButton,
            decrementButton,
            editButton,
        ]
    }

    func willTransition(to pendingViewControllers: [UIViewController]) {
        logger.debug("willTransition: \(pendingViewControllers.compactMap(\.title))")
    }

    func didFinishTransition(_ pageViewController: Pager.PageViewController) {
        logger.debug("didFinishTransition")
    }
}

extension PageTabBarViewController {
    fileprivate var currentPageIndex: Int? {
        let width = collectionView.bounds.width
        guard width > 0 else { return nil }
        let value = collectionView.contentOffset.x / width
        guard value.isFinite else { return nil }
        let index = Int(value.rounded())
        return pages.indices.contains(index) ? index : nil
    }

    fileprivate func updateEditButtonState() {
        editButton.isEnabled = !pages.isEmpty
    }

    fileprivate func presentTitleEditor() {
        guard let index = currentPageIndex else { return }
        let page = pages[index]

        let alert = UIAlertController(title: "Edit Title", message: nil, preferredStyle: .alert)
        alert.addTextField { textField in
            textField.text = page.title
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
        guard pages.indices.contains(index) else { return }
        let page = pages[index]
        let viewController = page.viewController
        viewController.title = title
        if let childViewController = viewController as? ChildViewController {
            childViewController.label.text = title
        }

        let updatedPage = Page(
            title: title,
            identifier: page.identifier,
            viewControllerProvider: { _ in
                viewController
            }
        )
        pages[index] = updatedPage
    }
}

extension PageTabBarViewController {
    static func seededPages() -> [Page] {
        [
            Page(
                title: "Home",
                identifier: "home",
                viewControllerProvider: { page in
                    ChildViewController(text: page.title)
                }
            ),
            Page(
                title: "Table",
                identifier: "table",
                viewControllerProvider: { _ in
                    TableViewController(style: .plain)
                }
            ),
            Page(
                title: "Collection",
                identifier: "collection",
                viewControllerProvider: { _ in
                    CollectionViewController(style: .insetGrouped)
                }
            ),
        ]
    }
}
