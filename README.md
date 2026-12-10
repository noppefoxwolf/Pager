# Pager

UIKit pager view controller with a scroll-synced tab bar and indicator, built on compositional layout and diffable data sources.

![](.github/sample.gif)

## Features
- Host any `UIViewController` per tab via `PageTab` providers; works inside navigation or tab stacks.
- Scroll-synced tab bar whose indicator width follows the current label; optional selection haptics.
- Shared tab bar state through `PageTabBarController.tabBarState`, including tab titles and transition progress.
- SSOT-friendly: stable page IDs, bindable `selectedTabID`, observable `visibleTabIDs`, title providers that project consumer state, and a Pager-owned view controller cache with prefetch/eviction policies.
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

## SSOT-style usage

When the consumer owns the page state (for example an `@Observable` pages model) and Pager should only project it:

```swift
@Observable final class PageState {
    let id = UUID()
    var displayTitle: String
    var isStreamingEnabled: Bool
    // ...
}

let tabs = pages.map { page in
    PageTab(
        id: page.id.uuidString,
        titleProvider: { page.displayTitle }   // no title copy inside Pager
    ) { _ in
        TimelineViewController(pageState: page)
    }
}
pager.tabs = tabs

// Selection is tracked by ID across reorders. Restore a saved selection:
pager.selectedTabID = savedPageID   // scrolls to that page
// Observe pager.tabBarState.selectedTabID / visibleTabIDs to reconcile
// per-page effects such as streaming:
let streamingPages = pager.tabBarState.visibleTabIDs

// Pager owns the loaded view controller cache; no side table needed:
let loaded = pager.viewController(forID: page.id.uuidString)
pager.prefetchDistance = 1          // load neighbor pages on settle
pager.evictionDistance = 2          // release far-away pages on settle
```

Delegate callbacks `pageTabBarController(_:didShow:)` / `didHide` report cell visibility, including both pages during a swipe. `selectedTabID` changes once a transition settles; use `tabBarState.position` for fractional swipe progress.

## Key types
- `PageTabBarController`: horizontally paged collection view controller exposing `tabs`, `tabBarState`, `tabContentInsets`, `selectedTabID`, `selectTab(id:animated:)`, `viewController(forID:)`, cache policies (`prefetchDistance` / `evictionDistance`), and `reloadData()`.
- `PageTab`: tab descriptor containing `title` (or a `titleProvider` projecting consumer state), stable `id`, and a `viewControllerProvider`.
- `PageTabBar`: UIKit `UIView & UIContentView` wrapping the SwiftUI tab bar; initialize it with `PageTabBarController.tabBarState`.
- `PageTabBarProxy`: proxy passed to `tabItem` builders for selecting tabs and reading selection progress.
- `PageTabLabel`: default styled text label for `PageTabBar` items.
- `PageTabBarState`: shared observable state used by `PageTabBarController` and `PageTabBar`, including bindable `selectedTabID` and observable `visibleTabIDs`.

## Examples
Open `Example/Example.xcodeproj` to try the interactive sample (dynamic tab add/remove, table/collection content). The preview GIF in `.github/sample.gif` was captured from this example.

## Testing
See `TESTING.md` for running the iOS simulator tests with `xcodebuild`.

## License
MIT - see the [LICENSE](LICENSE) file.
