# Pager

UIKit pager view controller with a scroll-synced tab bar and indicator, built on compositional layout and diffable data sources.

![](.github/sample.gif)

## Features
- Host any `UIViewController` per tab via `PageTab` providers; works inside navigation or tab stacks.
- Scroll-synced tab bar whose indicator width follows the current label; optional selection haptics.
- Shared pager state through `PageTabBarController.pagerState`: a neutral `PagerState` model owning the tab list, transition progress, and settled selection, projected by both the pager and the tab bar.
- State-central selection and visibility: write `pagerState.selectedTabID` to select a page, observe it (and `visibleTabIDs`) for changes.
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

        let pageTabBar = PageTabBar(pagerState: pagerState)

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

`tabs` can be updated at runtime (append/remove) and the pager refreshes automatically through diffable data sources. The tab list lives in `pagerState` (a `PagerState`), the single source of truth shared by the pager and the tab bar: write `pagerState.tabs` (or the forwarding `PageTabBarController.tabs`) and the pager projects the change. The pager writes back `pagerState.position` while scrolling (`position` is read-only for consumers; drive the pager through the selection instead), and selecting a tab through `PageTabBar` writes the selection into the model, which scrolls the pager. Tab IDs must be unique: if a tab list contains duplicate IDs, later duplicates are dropped (first occurrence wins) and a fault is logged.

Pass SwiftUI content to `trailing` to add fixed items beside the scrolling tabs:

```swift
let pageTabBar = PageTabBar(pagerState: pagerState) {
    Button("Add", systemImage: "plus") {
        // Add a tab.
    }
    .labelStyle(.iconOnly)
}
```

The closure supports multiple views, including buttons and menus. The trailing content is placed using `safeAreaInset`. The scroll view extends beneath it, with a content inset that keeps the last tab accessible and a fade mask immediately before the trailing items. `PageTabBar(pagerState:)` continues to show only the tabs.

Use `leading` for content at the other edge, either on its own or together with `trailing`:

```swift
let pageTabBar = PageTabBar(pagerState: pagerState) {
    Button("First Tab", systemImage: "backward.end") {
        if let first = pagerState.tabs.first {
            pagerState.selectedTabID = first.id
        }
    }
    .labelStyle(.iconOnly)
} trailing: {
    Button("Add", systemImage: "plus") {
        // Add a tab.
    }
    .labelStyle(.iconOnly)
}

let leadingOnly = PageTabBar(pagerState: pagerState, leading: {
    Text("Tabs")
})
```

Both edges use safe area insets, with 10 points of horizontal padding applied directly to the supplied content by default. Pass `leadingPadding` and `trailingPadding` to customize each edge independently:

```swift
let pageTabBar = PageTabBar(pagerState: pagerState, leadingPadding: 16, trailingPadding: 8) {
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
let pageTabBar = PageTabBar(pagerState: pagerState) { tab, proxy in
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

## Selection and visibility through state

`PagerState` is the single source of truth; the pager and the tab bar
are projections of it. Select a page by writing the model:

```swift
pagerState.selectedTabID = savedPageID  // restore selection
pagerState.selectedTabID = "list"
let currentID = pagerState.selectedTabID
```

Animation is decided by context: writing a selection while the pager
is visible animates the scroll, while a selection written before the
pager appears (restoring a saved selection) or applied when its tab
arrives is applied without animation.

Selection is tracked by ID across tab reorders. Writing an ID that is
not in `tabs` keeps it as a pending selection, applied when such a tab
arrives. Removing the selected tab likewise leaves the selection
pending — it is applied again if the tab returns, or replaced when a
new selection is written. When the user swipes, the pager
writes the settled page's ID back into `selectedTabID`, so observing
the model (for example from SwiftUI) is how selection changes are
received. `pagerState.visibleTabIDs` likewise holds the IDs of the
pages whose cells are currently visible, including both pages during
a swipe.

## Transition callbacks

`PageTabBarControllerDelegate` marks the start and end of page
transitions; selection and visibility themselves are observed on
`PagerState`. `willTransitionTo` is called once when a transition
toward a different page begins (an animated selection scroll, or the
end of a user drag whose target page differs from the selected page) —
not for cell display or prefetching. `didFinishTransitionTo` is
called once when settling changes the selection in the model (a swipe
to a different page) — not from `reloadData()` or tab-list changes,
not when a swipe returns to the already-selected page, and not when
settling on a selection already written into the model, which is
received by observing `PagerState` instead.

## Key types
- `PageTabBarController`: horizontally paged collection view controller exposing `tabs` (forwarded to the model), `pagerState`, `tabContentInsets`, and `reloadData()`. It observes the model and projects it; transition callbacks remain on `PageTabBarControllerDelegate`.
- `PageTab`: tab descriptor containing `title`, `id`, and a `viewControllerProvider`.
- `PageTabBar`: UIKit `UIView & UIContentView` wrapping the SwiftUI tab bar; initialize it with `PageTabBarController.pagerState`.
- `PageTabBarProxy`: proxy passed to `tabItem` builders for selecting tabs and reading selection progress.
- `PageTabLabel`: default styled text label for `PageTabBar` items.
- `PagerState`: neutral observable model owning the tab list, scroll position, selection (`selectedTabID`), and visibility (`visibleTabIDs`), shared by `PageTabBarController` and `PageTabBar`. Write it to drive the pager; observe it to react.

## Examples
Open `Example/Example.xcodeproj` to try the interactive sample (dynamic tab add/remove, table/collection content). The preview GIF in `.github/sample.gif` was captured from this example.

## Testing
See `TESTING.md` for running the iOS simulator tests with `xcodebuild`.

## License
MIT - see the [LICENSE](LICENSE) file.
