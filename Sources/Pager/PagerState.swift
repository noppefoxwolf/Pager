import Observation
import os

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
    /// tab ID, so reordering keeps the selected page. If the selected
    /// tab is not in the list — whether it has not arrived yet or was
    /// removed — the selection is kept pending until a tab with that ID
    /// appears or a new selection is written.
    ///
    /// Tab IDs must be unique. If the assigned list contains duplicate
    /// IDs, later duplicates are dropped (first occurrence wins) and a
    /// fault is logged, rather than trapping in the diffable data
    /// source.
    public var tabs: [PageTab] {
        didSet {
            let deduplicated = Self.deduplicated(tabs)
            if deduplicated.count != tabs.count {
                Self.logger.fault(
                    "Duplicate PageTab IDs in tabs; dropping later duplicates. Tab IDs must be unique."
                )
                tabs = deduplicated
            }
        }
    }

    /// Fractional scroll position, in page units.
    ///
    /// The pager updates this while scrolling; the tab bar reads it to
    /// drive its indicator and selection progress. Read-only for
    /// consumers: writing it would move the indicator without
    /// scrolling the pager. Drive the pager through ``selectedTabID``
    /// or ``selectTab(id:animated:)`` instead.
    public internal(set) var position: Double

    /// The ID of the selected page.
    ///
    /// Write an ID to select that page; the pager scrolls to it. The ID
    /// may reference a tab that is not in `tabs` — the selection is kept
    /// pending and applied when such a tab arrives, which makes
    /// restoring a saved selection straightforward. The same applies
    /// when the selected tab is removed: the selection stays pending
    /// until the tab returns or a new selection is written. When the
    /// user swipes to another page, the pager writes the settled page's
    /// ID back here, replacing any pending selection.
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

    /// Animation preference recorded by ``selectTab(id:animated:)``,
    /// scoped to the selection it was recorded for and consumed by the
    /// controller on the observation pass that applies that selection.
    /// Scoping it to an ID keeps a stale preference from leaking into
    /// a later, unrelated selection write.
    @ObservationIgnored
    var selectionAnimationIntent: (id: PageTab.ID, animated: Bool)?

    private static let logger = Logger(
        subsystem: "Pager",
        category: "PagerState"
    )

    /// Drops later tabs whose ID already appeared, keeping order.
    static func deduplicated(_ tabs: [PageTab]) -> [PageTab] {
        var seen: Set<PageTab.ID> = []
        return tabs.filter { seen.insert($0.id).inserted }
    }

    /// Consumes the recorded animation preference for `id`, if any.
    ///
    /// A preference recorded for a different ID is stale — a later
    /// plain ``selectedTabID`` assignment superseded it — and is
    /// discarded. Returns `nil` when no preference applies, meaning
    /// the caller should use its default.
    func consumeSelectionAnimationIntent(for id: PageTab.ID?) -> Bool? {
        guard let intent = selectionAnimationIntent else { return nil }
        guard intent.id == id else {
            selectionAnimationIntent = nil
            return nil
        }
        selectionAnimationIntent = nil
        return intent.animated
    }

    /// Creates a model with the given tabs, settled on the first page.
    ///
    /// To restore a saved selection, assign ``selectedTabID`` (or call
    /// ``selectTab(id:animated:)``) after initialization; it may be
    /// assigned before the controller's view loads, and may reference a
    /// tab that is not in `tabs` yet.
    public init(tabs: [PageTab] = []) {
        let tabs = Self.deduplicated(tabs)
        self.tabs = tabs
        self.position = 0
        self.selectedTabID = tabs.first?.id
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
        selectionAnimationIntent = (id: id, animated: animated)
        selectedTabID = id
    }
}
