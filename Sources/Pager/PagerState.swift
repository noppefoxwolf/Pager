import Observation

/// Neutral model that owns the pager's state.
///
/// `PagerState` is the single source of truth for the tab list, the
/// fractional scroll position, the selection, and page visibility.
/// Neither `PageTabBarController` nor `PageTabBar` owns this state; both
/// project from the same model.
///
/// Drive the pager by writing to the model:
///
/// ```swift
/// pagerState.tabs = [homeTab, listTab]
/// pagerState.selectTab(id: "list", animated: true)
/// ```
///
/// The controller observes the model and scrolls to match, and writes
/// back `position`, `selectedTabID`, and `visibleTabIDs` as the user
/// swipes. Observe the model (for example from SwiftUI) to react to
/// selection and visibility changes.
@MainActor
@Observable
public final class PagerState {
    /// The tabs currently shown by the pager and the tab bar.
    ///
    /// Assigning a new list reloads the pager. Selection is tracked by
    /// tab ID, so reordering keeps the selected page; if the selected
    /// tab disappears from the list, selection falls back to the page at
    /// the current position (or `nil` when the list is empty).
    public var tabs: [PageTab]

    /// Fractional scroll position, in page units.
    ///
    /// The pager updates this while scrolling; the tab bar reads it to
    /// drive its indicator and selection progress.
    public var position: Double

    /// The ID of the selected page.
    ///
    /// Write an ID to select that page; the pager scrolls to it. The ID
    /// may reference a tab that is not in `tabs` yet — the selection is
    /// kept and applied when such a tab arrives, which makes restoring a
    /// saved selection straightforward. When the user swipes to another
    /// page, the pager writes the settled page's ID back here.
    ///
    /// Plain assignment animates the scroll. Use
    /// ``selectTab(id:animated:)`` to choose. Writing a new selection
    /// while a swipe is in flight interrupts the swipe and scrolls to
    /// the written page.
    public var selectedTabID: PageTab.ID?

    /// IDs of the pages whose cells are currently visible, including
    /// both pages during a swipe transition.
    ///
    /// Maintained by `PageTabBarController`; read-only for consumers.
    public internal(set) var visibleTabIDs: Set<PageTab.ID> = []

    /// Animation preference for the next selection change, recorded by
    /// ``selectTab(id:animated:)`` and consumed by the controller.
    @ObservationIgnored
    var nextSelectionAnimated = true

    public init(
        tabs: [PageTab] = [],
        position: Double = 0,
        selectedTabID: PageTab.ID? = nil
    ) {
        self.tabs = tabs
        let clampedPosition = min(
            max(0, position),
            Double(max(0, tabs.count - 1))
        )
        self.position = clampedPosition
        if let selectedTabID {
            self.selectedTabID = selectedTabID
        } else {
            let index = Int(clampedPosition.rounded())
            self.selectedTabID = tabs.indices.contains(index) ? tabs[index].id : nil
        }
    }

    /// The selected tab, if it is currently in `tabs`.
    public var selectedTab: PageTab? {
        guard let selectedTabID else { return nil }
        return tabs.first { $0.id == selectedTabID }
    }

    /// Selects the page with the given ID, scrolling to it with or
    /// without animation.
    ///
    /// The ID may reference a tab that is not in `tabs` yet; the
    /// selection is applied when such a tab arrives.
    public func selectTab(id: PageTab.ID, animated: Bool = true) {
        nextSelectionAnimated = animated
        selectedTabID = id
    }
}
