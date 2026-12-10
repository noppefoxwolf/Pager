import CollectionViewDistributionalLayoutSwiftUI
import Observation
import SwiftUI

@MainActor
@Observable
public final class PageTabBarState {
    public var tabs: [PageTab] = []
    public var position: Double = 0
    public var onSelect: ((Int) -> Void)?

    /// The ID of the settled (selected) page.
    ///
    /// Two-way bindable: swiping or tapping updates it once the transition
    /// settles, and assigning a new ID scrolls the pager to that page.
    /// Assigning an ID that is not in `tabs` yet is kept as a pending
    /// selection and applied when the tabs arrive, which makes restoring a
    /// saved selection straightforward. During a swipe, use `position` for
    /// the fractional progress; `selectedTabID` only changes on settle.
    public var selectedTabID: PageTab.ID? {
        didSet {
            guard !isSyncingSelection, selectedTabID != oldValue else { return }
            guard let selectedTabID else { return }
            onSelectID?(selectedTabID)
        }
    }

    /// IDs of pages whose cells are currently visible, including both pages
    /// during a swipe transition. Maintained by `PageTabBarController`;
    /// observe it to reconcile per-page effects such as streaming.
    public internal(set) var visibleTabIDs: Set<PageTab.ID> = []

    @ObservationIgnored
    var onSelectID: ((PageTab.ID) -> Void)?

    @ObservationIgnored
    private var isSyncingSelection = false

    public init() {}

    /// Updates `selectedTabID` without triggering a scroll. Used by the
    /// controller when the pager itself settles on a page.
    func syncSelectedTabID(_ id: PageTab.ID?) {
        isSyncingSelection = true
        selectedTabID = id
        isSyncingSelection = false
    }
}

/// Proxy passed to custom tab item builders for selecting tabs and reading selection progress.
@MainActor
public struct PageTabBarProxy {
    private let state: PageTabBarState

    init(state: PageTabBarState) {
        self.state = state
    }

    public func select(_ tab: PageTab) {
        guard let index = state.tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        state.onSelect?(index)
    }

    public func select(id: PageTab.ID) {
        guard let index = state.tabs.firstIndex(where: { $0.id == id }) else { return }
        state.onSelect?(index)
    }

    public func select(at index: Int) {
        guard state.tabs.indices.contains(index) else { return }
        state.onSelect?(index)
    }

    public func selectionProgress(for tab: PageTab) -> Double {
        guard let index = state.tabs.firstIndex(where: { $0.id == tab.id }) else { return 0 }
        return max(0, min(1, 1 - abs(state.position - Double(index))))
    }
}

/// Default text label used by `PageTabBar` items.
@MainActor
public struct PageTabLabel: View {
    private let title: String
    private let selectionProgress: Double

    public init(_ title: String, selectionProgress: Double) {
        self.title = title
        self.selectionProgress = selectionProgress
    }

    public var body: some View {
        Text(title)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Color.secondary.mix(with: .primary, by: selectionProgress))
            .lineLimit(1)
            .padding(.horizontal, 2)
            .frame(maxHeight: .infinity)
    }
}

@MainActor
struct DefaultPageTabItem: View {
    let tab: PageTab
    let proxy: PageTabBarProxy

    var body: some View {
        Button {
            proxy.select(tab)
        } label: {
            PageTabLabel(tab.title, selectionProgress: proxy.selectionProgress(for: tab))
        }
        .buttonStyle(.plain)
    }
}

/// SwiftUI implementation of the page selector.
@MainActor
struct PageTabBarView<TabItem: View>: View {
    static var height: CGFloat { 34 }

    @Environment(PageTabBarState.self) private var state
    private let spacing: CGFloat = 10
    private let horizontalInset: CGFloat = 20
    private let tabItem: @MainActor (PageTab, PageTabBarProxy) -> TabItem
    @State private var intrinsicWidth: CGFloat = 0
    @State private var scrollMetrics = PageTabBarScrollMetrics()

    init(@ViewBuilder tabItem: @escaping @MainActor (PageTab, PageTabBarProxy) -> TabItem) {
        self.tabItem = tabItem
    }

    public var body: some View {
        let proxy = PageTabBarProxy(state: state)

        ScrollViewReader { scrollProxy in
            ScrollView(.horizontal) {
                DistributionalHStackLayout(
                    viewportWidth: scrollMetrics.viewportWidth,
                    spacing: spacing,
                    horizontalInset: horizontalInset
                ) {
                    ForEach(state.tabs) { tab in
                        tabItem(tab, proxy)
                            .anchorPreference(key: PageTabBoundsPreferenceKey.self, value: .bounds) {
                                [tab.id: $0]
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .id(tab.id)
                    }
                }
                .frame(minHeight: Self.height)
            }
            .scrollDisabled(intrinsicWidth <= scrollMetrics.viewportWidth)
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: PageTabBarScrollMetrics.self) { geometry in
                PageTabBarScrollMetrics(
                    viewportWidth: geometry.containerSize.width,
                    hasLeadingInset: geometry.contentInsets.leading > 0,
                    hasTrailingInset: geometry.contentInsets.trailing > 0
                )
            } action: { _, metrics in
                scrollMetrics = metrics
            }
            .coordinateSpace(name: PageTabBarCoordinateSpace.name)
            .overlayPreferenceValue(PageTabBoundsPreferenceKey.self) { bounds in
                PageTabBarIndicator(
                    bounds: bounds,
                    tabIDs: state.tabs.map(\.id),
                    position: state.position
                )
            }
            .onChange(of: selectedIndex) { _, index in
                guard let tabID = state.tabs[safe: index]?.id else { return }
                withAnimation(.snappy) {
                    scrollProxy.scrollTo(tabID, anchor: .center)
                }
            }
            .mask {
                PageTabBarEdgeMask(
                    isScrollable: intrinsicWidth > scrollMetrics.viewportWidth,
                    fadeWidth: horizontalInset,
                    hasLeadingInset: scrollMetrics.hasLeadingInset,
                    hasTrailingInset: scrollMetrics.hasTrailingInset
                )
            }
        }
        .background {
            PageTabBarIntrinsicContent(
                tabs: state.tabs,
                spacing: spacing,
                horizontalInset: horizontalInset,
                proxy: proxy,
                tabItem: tabItem
            )
        }
        .onPreferenceChange(PageTabBarIntrinsicWidthPreferenceKey.self) {
            intrinsicWidth = $0
        }
        .frame(height: Self.height)
        .sensorySelectionFeedback(trigger: selectedIndex)
    }

    private var selectedIndex: Int {
        guard !state.tabs.isEmpty else { return 0 }
        return min(state.tabs.count - 1, max(0, Int(state.position.rounded())))
    }
}

private extension View {
    @ViewBuilder
    func sensorySelectionFeedback<T: Equatable>(trigger: T) -> some View {
        if #available(iOS 17.0, visionOS 26.0, *) {
            sensoryFeedback(.selection, trigger: trigger)
        } else {
            self
        }
    }
}

@MainActor
private struct PageTabBarIntrinsicContent<TabItem: View>: View {
    let tabs: [PageTab]
    let spacing: CGFloat
    let horizontalInset: CGFloat
    let proxy: PageTabBarProxy
    let tabItem: @MainActor (PageTab, PageTabBarProxy) -> TabItem

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(tabs) { tab in
                tabItem(tab, proxy)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, horizontalInset)
        .hidden()
        .background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: PageTabBarIntrinsicWidthPreferenceKey.self,
                    value: proxy.size.width
                )
            }
        }
    }
}

private struct PageTabBarScrollMetrics: Equatable {
    // The reported viewport width already excludes the safe area.
    var viewportWidth: CGFloat = 0
    var hasLeadingInset = false
    var hasTrailingInset = false
}

private struct PageTabBarEdgeMask: View {
    let isScrollable: Bool
    let fadeWidth: CGFloat
    let hasLeadingInset: Bool
    let hasTrailingInset: Bool

    var body: some View {
        // The mask receives the same safe area as the scroll view. Its layout
        // already excludes the edge content; adding contentInsets here
        // would reserve that space a second time.
        HStack(spacing: 0) {
            if isScrollable || hasLeadingInset {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: fadeWidth)
            }
            Color.black.frame(maxWidth: .infinity)
            if isScrollable || hasTrailingInset {
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: fadeWidth)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct PageTabBarIntrinsicWidthPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct PageTabBoundsPreferenceKey: PreferenceKey {
    static let defaultValue: [PageTab.ID: Anchor<CGRect>] = [:]
    static func reduce(value: inout [PageTab.ID: Anchor<CGRect>], nextValue: () -> [PageTab.ID: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { old, _ in old })
    }
}

private enum PageTabBarCoordinateSpace {
    static let name = "Pager.PageTabBar"
}

private struct PageTabBarIndicator: View {
    let bounds: [PageTab.ID: Anchor<CGRect>]
    let tabIDs: [PageTab.ID]
    let position: Double

    var body: some View {
        GeometryReader { proxy in
            let frames = tabIDs.compactMap { id in bounds[id].map { proxy[$0] } }
            let lowerIndex = max(0, min(frames.count - 1, Int(floor(position))))
            let upperIndex = max(0, min(frames.count - 1, Int(ceil(position))))
            let progress = position - floor(position)
            if let start = frames[safe: lowerIndex], let end = frames[safe: upperIndex] {
                Capsule()
                    .fill(.tint)
                    .frame(width: start.width + (end.width - start.width) * progress, height: 2)
                    .position(
                        x: start.midX + (end.midX - start.midX) * progress,
                        y: proxy.size.height - 2
                    )
            }
        }
        .allowsHitTesting(false)
    }
}

private extension Collection {
    subscript(safe index: Index) -> Element? { indices.contains(index) ? self[index] : nil }
}
