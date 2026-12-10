# Pager

UIKit pager view controller with a scroll-synced tab bar and indicator, built on compositional layout and diffable data sources.

![](.github/sample.gif)

## Features
- Host any `UIViewController` per tab via `PageTab` providers; works inside navigation or tab stacks.
- Scroll-synced tab bar whose indicator width follows the current label; optional selection haptics.
- Shared tab bar state through `PageTabBarController.tabBarState`, including tab titles and transition progress.
- UIKit-idiomatic imperative API: stable page IDs, `selectTab(id:animated:)`, delegate callbacks for selection and page visibility, title providers pulled on `reloadTitles()`, and a Pager-owned view controller cache with prefetch/eviction policies.
- Safe rotation/resizing: keeps the current tab and indicator aligned on size changes.
- Customizable content insets per tab (`tabContentInsets`) for floating headers / safe areas.
- Targets iOS 18+ and visionOS 2+ (Swift tools 6.4).

## Installation (Swift Package Manager)
Add the package to Xcode or your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/noppefoxwolf/Pager.git", from: "0.1.0")
]
```

Then add `Pager` to your target dependencies.

## Compatibility note

On iOS 26 and later, the background blur of the navigation bar palette does not work correctly when `UIDesignRequiresCompatibility` is set to `true`. Set it to `false` (or remove the key) to use the palette background blur normally.

## Quick start
```swift
import Pager
import SwiftUI

final class PagesViewController: PageTabBarController {
    override func viewDidLoad() {
        super.viewDidLoad()

        let pageTabBar = PageTabBar(state: tabBarState)

        tabs = [
            PageTab(title: "Home", id: "home") { tab in
                UIHostingController(rootView: Text(tab.title))
            },
            PageTab(title: "List", id: "list") { _ in
                TableViewController(style: .plain)   // any UIViewController works
            }
        ]

        // Build the tab bar from the pager's shared state.
        // Place it beneath the navigation bar.
        let interaction = UIScrollEdgeElementContainerInteraction()
        interaction.scrollView = collectionView
        interaction.edge = .top
        pageTabBar.addInteraction(interaction)

        view.addSubview(pageTabBar)
        pageTabBar.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            pageTabBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            pageTabBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pageTabBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pageTabBar.heightAnchor.constraint(equalToConstant: 34)
        ])

        // Keep tab content clear of the tab bar
        tabContentInsets.top = 34
    }
}
```

`tabs` can be updated at runtime (append/remove) and the pager refreshes automatically through diffable data sources. The pager updates `tabBarState.position` while scrolling, and selecting a tab through `PageTabBar` scrolls the pager to the corresponding tab.

Pass SwiftUI content to `trailing` to add fixed items beside the scrolling tabs:

```swift
let pageTabBar = PageTabBar(state: tabBarState) {
    Button("Add", systemImage: "plus") {
        // Add a tab.
    }
    .labelStyle(.iconOnly)
}
```

The closure supports multiple views, including buttons and menus. The trailing content is placed using `safeAreaInset`. The scroll view extends beneath it, with a content inset that keeps the last tab accessible and a fade mask immediately before the trailing items. `PageTabBar(state:)` continues to show only the tabs.

Use `leading` for content at the other edge, either on its own or together with `trailing`:

```swift
let pageTabBar = PageTabBar(state: tabBarState) {
    Button("First Tab", systemImage: "backward.end") {
        tabBarState.onSelect?(0)
    }
    .labelStyle(.iconOnly)
} trailing: {
    Button("Add", systemImage: "plus") {
        // Add a tab.
    }
    .labelStyle(.iconOnly)
}

let leadingOnly = PageTabBar(state: tabBarState, leading: {
    Text("Tabs")
})
```

Both edges use safe area insets, with 10 points of horizontal padding applied directly to the supplied content by default. Pass `leadingPadding` and `trailingPadding` to customize each edge independently:

```swift
let pageTabBar = PageTabBar(state: tabBarState, leadingPadding: 16, trailingPadding: 8) {
    Text("Tabs")
} trailing: {
    Button("Add", systemImage: "plus") {
        // Add a tab.
    }
    .labelStyle(.iconOnly)
}
```

Pass `tabItem` to customize each tab view using `PageTabBarProxy` (for example, to show a long-press `Menu` while keeping tap-to-select):

```swift
let pageTabBar = PageTabBar(state: tabBarState) { tab, proxy in
    Menu {
        Button("Rename", systemImage: "pencil") {
            // Rename tab.
        }
        Button("Close", systemImage: "xmark", role: .destructive) {
            // Close tab.
        }
    } label: {
        PageTabLabel(tab.title, selectionProgress: proxy.selectionProgress(for: tab))
    } primaryAction: {
        proxy.select(tab)
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
}
```

## Driving Pager from consumer state

Pager is a UIKit component: the consumer owns the page state, drives Pager
imperatively, and receives user actions through the delegate. There is no
reactive binding to keep in sync.

```swift
final class PagesViewController: PageTabBarController {
    // Consumer-owned state (the single source of truth) lives here or in a
    // model object; Pager only displays it.
    var pages: [Page] = [] {
        didSet { reloadTabs() }
    }

    func reloadTabs() {
        tabs = pages.map { page in
            PageTab(
                id: page.id,
                titleProvider: { page.displayTitle }
            ) { _ in
                PageViewController(page: page)
            }
        }
    }

    func restoreSelection(savedPageID: String) {
        // Selection is tracked by ID across reorders. Selecting an ID that
        // is not in `tabs` yet is kept as pending and applied when the tab
        // arrives.
        selectTab(id: savedPageID, animated: false)
    }

    func pageTitlesDidChange() {
        reloadTitles()   // pull titles from providers, like reloadData()
    }
}

extension PagesViewController: PageTabBarControllerDelegate {
    // User-driven selection (swipe / tab tap). Programmatic
    // selectTab(id:animated:) does not call this, matching
    // UICollectionView.selectItem(at:animated:scrollPosition:).
    func pageTabBarController(_ controller: PageTabBarController, didSelect tab: PageTab) {
        selectedPageID = tab.id   // write back into consumer state
    }

    // Page visibility, including both pages during a swipe.
    func pageTabBarController(_ controller: PageTabBarController, didShow tab: PageTab) {
        setPageVisible(true, id: tab.id)
    }

    func pageTabBarController(_ controller: PageTabBarController, didHide tab: PageTab) {
        setPageVisible(false, id: tab.id)
    }
}

// Pager owns the loaded view controller cache; no side table needed:
let loaded = pager.viewController(forID: page.id)
pager.prefetchDistance = 1          // load neighbor pages on settle
pager.evictionDistance = 2          // release far-away pages on settle
```

`selectedTabID` / `selectedTab` are read-only snapshots of the settled
selection; `tabBarState.position` gives fractional swipe progress, and
`tabBarState.visibleTabIDs` is a plain snapshot of the currently visible
pages.

## Key types
- `PageTabBarController`: horizontally paged collection view controller exposing `tabs`, `tabBarState`, `tabContentInsets`, read-only `selectedTabID` / `selectedTab`, `selectTab(id:animated:)`, `reloadTitles()`, `viewController(forID:)`, cache policies (`prefetchDistance` / `evictionDistance`), and `reloadData()`. Selection and visibility changes are reported through `PageTabBarControllerDelegate`.
- `PageTab`: tab descriptor containing `title` (or a `titleProvider` pulled on `reloadTitle()`), stable `id`, and a `viewControllerProvider`.
- `PageTabBar`: UIKit `UIView & UIContentView` wrapping the SwiftUI tab bar; initialize it with `PageTabBarController.tabBarState`.
- `PageTabBarProxy`: proxy passed to `tabItem` builders for selecting tabs and reading selection progress.
- `PageTabLabel`: default styled text label for `PageTabBar` items.
- `PageTabBarState`: shared state used by `PageTabBarController` and the SwiftUI `PageTabBar` (tabs and scroll position), plus read-only `selectedTabID` / `visibleTabIDs` snapshots maintained by the controller.

## Examples
Open `Example/Example.xcodeproj` to try the interactive sample (dynamic tab add/remove, table/collection content). The preview GIF in `.github/sample.gif` was captured from this example.

## Testing
See `TESTING.md` for running the iOS simulator tests with `xcodebuild`.

## License
MIT - see the [LICENSE](LICENSE) file.
