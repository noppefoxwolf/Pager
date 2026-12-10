import Observation

/// Neutral model that owns the pager's tab state.
///
/// `PagerState` is the single source of truth for the tab list, the
/// fractional scroll position, and the settled selection. Neither `PageTabBarController` nor
/// `PageTabBar` owns this state; both project from the same model, so the
/// tab list is stored exactly once.
///
/// Update the tab list through `PageTabBarController.tabs` so the pager can
/// refresh its pages. `tabs` is therefore read-only from outside the module.
@MainActor
@Observable
public final class PagerState {
    /// The tabs currently shown by the pager and the tab bar.
    ///
    /// Set this through `PageTabBarController.tabs`; direct assignment is
    /// intentionally not part of the public API because the controller needs
    /// to refresh its pages when the list changes.
    public internal(set) var tabs: [PageTab]

    /// Fractional scroll position, in page units.
    ///
    /// The pager updates this while scrolling; the tab bar reads it to drive
    /// its indicator and selection progress.
    public var position: Double

    /// The ID of the settled (selected) page, maintained by
    /// `PageTabBarController`.
    ///
    /// Read-only: select pages imperatively with
    /// `PageTabBarController.selectTab(id:animated:)` and receive changes
    /// through the controller's delegate
    /// (`pageTabBarController(_:didSelect:)`). During a swipe, use
    /// `position` for the fractional progress; `selectedTabID` only
    /// changes on settle.
    @ObservationIgnored
    public internal(set) var selectedTabID: PageTab.ID?

    /// Selection request channel from the tab bar to the pager.
    ///
    /// `PageTabBarController` installs this handler when its view loads, and
    /// `PageTabBar` (through `PageTabBarProxy`) invokes it with the index of
    /// the tab the user selected. Consumers may also invoke it to request a
    /// selection programmatically, but should not replace the handler while
    /// the controller is in use.
    public var onSelect: ((Int) -> Void)?

    public init(tabs: [PageTab] = [], position: Double = 0) {
        self.tabs = tabs
        let clampedPosition = min(
            max(0, position),
            Double(max(0, tabs.count - 1))
        )
        self.position = clampedPosition
        let index = Int(clampedPosition.rounded())
        self.selectedTabID = tabs.indices.contains(index) ? tabs[index].id : nil
    }

    /// Updates `selectedTabID`. Used by the controller when the pager
    /// settles on a page.
    func syncSelectedTabID(_ id: PageTab.ID?) {
        selectedTabID = id
    }
}

