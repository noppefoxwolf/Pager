import Observation

/// Neutral model that owns the pager's tab state.
///
/// `PagerState` is the single source of truth for the tab list and the
/// fractional scroll position. Neither `PageTabBarController` nor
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
        self.position = min(
            max(0, position),
            Double(max(0, tabs.count - 1))
        )
    }
}

/// Former name of ``PagerState``.
///
/// The state is not specific to the tab bar: it is the neutral model shared
/// by the pager and the tab bar, so it was renamed to `PagerState`.
@available(*, deprecated, renamed: "PagerState")
public typealias PageTabBarState = PagerState
