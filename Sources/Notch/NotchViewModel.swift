/**
 @name: 显示栏视图模型
 @Descripttion: 维护显示状态及显示栏和详情卡布局数据。
 @version: 1.0.0
 @Author: sm
 @Date: 2026-09-08 14:12:37
 @LastEditTime: 2026-09-08 14:12:37
 @FilePath: Sources/Notch/NotchViewModel.swift
 */
import SwiftUI
import Combine

@MainActor
final class NotchViewModel: ObservableObject {
    @Published var botAppearances: [String: BotAppearance] = [:] {
        didSet { pruneCollapsedPlayback() }
    }
    static let idleBotID = "codenotch:collapsed-idle-bot"
    @Published var idleBotAppearance = BotAppearance() {
        didSet { pruneCollapsedPlayback() }
    }

    private func pruneCollapsedPlayback() {
        var retained = Set(botAppearances.filter { $0.value.enabled }.keys)
        if idleBotAppearance.enabled, !snapshots.isEmpty { retained.insert(Self.idleBotID) }
        collapsedPlayback.retainProviders(retained)
    }

    func collapsedBotPresentation(for provider: CollapsedProvider) -> BotPresentation? {
        if collapsedProviders.isEmpty, idleBotAppearance.enabled {
            guard BotMarkLibrary.available != nil else { return nil }
            return BotPresentation(id: Self.idleBotID, brand: ProviderGlyph.third.rawValue,
                                   appearance: idleBotAppearance, active: true,
                                   gazeBias: 7, pointerRegion: botPointerRegion(),
                                   lastActivity: botLastActivity, globallyBusy: botGloballyBusy)
        }
        return botPresentation(for: provider.snapshot, activityOverride: provider.activity, active: true)
    }
    @Published var botEvents: [String: BotAnimationEvent] = [:]
    @Published var botLastActivity: Date?
    @Published var botGloballyBusy = false
    private struct BotPointerLayout: Equatable {
        let edge: NotchEdge
        let rect: CGRect
        let scale: CGFloat
        let joining: HardwareNotch?
        let wings: Bool
    }
    private var botPointerLayout: BotPointerLayout?
    private var botPointerPath: CGPath?

    private func botPointerRegion() -> CGPath {
        let rect = NotchPlacement(edge: edge, panelSize: panelSize).rect(
            along: usesHardwareWings ? cellWing.lead : slack,
            across: 0, length: shapeLength * sizeScale, depth: notchDepth * sizeScale)
        let layout = BotPointerLayout(edge: edge, rect: rect, scale: sizeScale, joining: joinedNotch,
                                      wings: usesHardwareWings)
        if layout == botPointerLayout, let botPointerPath { return botPointerPath }
        let path = notchShape(for: cellWing).renderedPath(in: rect, scale: sizeScale).cgPath
        botPointerLayout = layout
        botPointerPath = path
        return path
    }

    func botPresentation(for snapshot: ProviderSnapshot, activityOverride: ActivitySummary? = nil,
                         active: Bool? = nil, appearanceOverride: BotAppearance? = nil) -> BotPresentation? {
        let appearance = appearanceOverride ?? botAppearances[snapshot.providerID] ?? BotAppearance()
        guard appearance.enabled, BotMarkLibrary.available != nil else { return nil }
        let activity = (activityOverride ?? activity(for: snapshot))?.state
        let quota = IndependentQuotaRing.originalQuotas(in: snapshot)
        let spent = snapshot.block != nil || (quota.usedFraction ?? 0) >= 1
            || snapshot.linked?.provider.effectiveQuotaState == "exhausted"
        return BotPresentation(
            id: snapshot.providerID, brand: snapshot.icon?.value ?? snapshot.glyph.rawValue,
            appearance: appearance,
            mood: BotPresentation.mood(activity: activity, refreshing: isRefreshing(snapshot),
                                      spent: spent, hasReading: snapshot.hasReading),
            waiting: activity == .waiting, active: active ?? isExpanded,
            gazeBias: 7,
            gaze: edge == .left ? .right : edge == .right ? .left : .ahead,
            pointerRegion: botPointerRegion(),
            event: botEvents[snapshot.id] ?? botEvents[snapshot.providerID],
            lastActivity: botLastActivity, globallyBusy: botGloballyBusy)
    }

    // 两端入口统一移入右键菜单，绘制和热区必须同时关闭。
    // 保留默认隐藏，用户可独立恢复设置入口。
    @Published var settingsHandlePreferred = false
    /// Dock 风格悬浮时没有喇叭口可挂手柄，绘制和热区一并关闭；用户偏好保持不变。
    var showsSettingsHandle: Bool {
        get { settingsHandlePreferred && showsHandles }
        set { settingsHandlePreferred = newValue }
    }
    @Published var snapshots: [ProviderSnapshot] = [] { didSet { invalidateCollapsedProviders() } }
    @Published var tooltipHeightMode: TooltipHeightMode = .standard
    @Published var fullTooltipHeightLimit: CGFloat = NotchLayout.defaultMaxCardHeight
    @Published private(set) var tooltipHeights: [String: CGFloat] = [:]
    var onTooltipHeightChange: (() -> Void)?

    func recordTooltipHeight(_ height: CGFloat, for snapshot: ProviderSnapshot, activity: ActivitySummary?) {
        guard tooltipHeightMode == .full, hoveredSnapshot == snapshot,
              self.activity(for: snapshot.id) == activity, height.isFinite, height > 0 else { return }
        let rounded = height.rounded(.up)
        guard tooltipHeights[snapshot.id] != rounded else { return }
        tooltipHeights[snapshot.id] = rounded
        onTooltipHeightChange?()
    }

    func tooltipHeight(for snapshot: ProviderSnapshot) -> CGFloat {
        if snapshot.isTasks { return TasksCard.height() }
        if tooltipHeightMode == .full, let measured = tooltipHeights[snapshot.id] {
            return TooltipSizing.height(natural: measured, limit: fullTooltipHeightLimit)
        }
        let standard = NotchLayout.cardHeight(
            windowCount: snapshot.windows.count,
            groupCount: snapshot.windowGroupCount,
            moneyWindowCount: snapshot.windows.filter { $0.money != nil }.count,
            moneyResetCount: snapshot.windows.filter { $0.money != nil && $0.resetsAt != nil }.count,
            moneyProjectionCount: snapshot.windows.filter { $0.money != nil && $0.usageProjection(now: now) != nil }.count,
            usageDetailGroupCount: snapshot.usageDetail?.visibleGroups.count ?? 0,
            sessionCount: activity(for: snapshot.id)?.sessions.count ?? 0,
            sessionCap: sessionCap, statusMessage: snapshot.statusMessage,
            blockMessage: snapshot.block?.summary(now: now), linked: snapshot.linked != nil,
            hasTokenUsage: snapshot.tokenUsage != nil, hasPlan: snapshot.plan != nil,
            hasResetCredits: snapshot.resetCredits != nil, localModelName: snapshot.localModel?.name,
            showsLocalPerformance: snapshot.showsLocalPerformance,
            localLedgerRows: snapshot.localLedgerRowCount, compactRowCount: snapshot.compactRowCount,
            showsDeepSeekPricing: deepSeekPricingEnabled, costRows: costRows(for: snapshot),
            typographyScale: typographyScale)
        guard tooltipHeightMode == .full else { return standard }
        return TooltipSizing.height(natural: standard, limit: fullTooltipHeightLimit)
    }

    func replaceSnapshots(_ next: [ProviderSnapshot]) {
        let hoveredID = hoveredSnapshot?.id
        snapshots = next
        let ids = Set(next.map(\.id))
        let retained = tooltipHeights.filter { ids.contains($0.key) }
        if retained.count != tooltipHeights.count { tooltipHeights = retained }
        hoveredIndex = hoveredID.flatMap { id in next.firstIndex { $0.id == id } }
        scrollStart = visibleStart
    }
    /// Per runtime, so Ollama's relay switching off clears its own readings
    /// and nobody else's.
    private var performances: [String: [String: LocalModelPerformance]] = [:]
    /// Per runtime for the same reason: each runtime's metrics replace their
    /// own ledger wholesale, so a single slot let the last one to report
    /// erase the others' tooltips.
    private var ledgers: [String: LocalTokenLedger] = [:]
    private var localMetricsEnabled = false

    /// The Ollama relay's own id; its readings are keyed by model name.
    static let ollamaSource = "ollama-local"

    func setLocalMetricsEnabled(_ enabled: Bool) {
        localMetricsEnabled = enabled
        if !enabled { performances[Self.ollamaSource] = nil; thinkingModels = [:] }
        snapshots = snapshots.map(decorated)
    }

    func updateSnapshots(_ providerSnapshots: [ProviderSnapshot]) {
        let next = ProviderOrder.cells(from: providerSnapshots, keeping: snapshots).map(decorated).map(Costs.decorate)
        replaceSnapshots(next)
    }

    func updatePerformances(_ measurements: [String: LocalModelPerformance],
                            source: String = NotchViewModel.ollamaSource) {
        performances[source] = measurements
        snapshots = snapshots.map(decorated)
    }

    /// Logged tokens per cell, read against `now` as it is drawn so "today"
    /// rolls over at midnight without a new line being written.
    func updateLedger(_ ledger: LocalTokenLedger, source: String = LMStudioMetrics.providerID) {
        ledgers[source] = ledger
        snapshots = snapshots.map(decorated)
    }

    private func decorated(_ snapshot: ProviderSnapshot) -> ProviderSnapshot {
        guard let model = snapshot.localModel else { return snapshot }
        var snapshot = snapshot
        let shows = localMetricsEnabled || snapshot.localRuntimeMeasuresSpeed
        snapshot.showsLocalPerformance = shows
        snapshot.localPerformance = shows
            ? performances[snapshot.providerID]?[Self.performanceKey(for: snapshot, model: model)] : nil
        snapshot.localLedger = ledgers[snapshot.providerID]?.summary(for: snapshot.id, now: now)
        snapshot.localContextFraction = snapshot.localLedger?.contextFraction(contextLength: model.contextLength)
        return snapshot
    }

    /// Ollama's relay knows a model by the name a client used, with Ollama's
    /// implicit `:latest`; everything else reports by notch cell id.
    static func performanceKey(for snapshot: ProviderSnapshot, model: LocalRuntimeReading.Model) -> String {
        snapshot.providerID == ollamaSource ? OllamaThinkingStream.modelKey(model.name) : snapshot.id
    }

    @Published var thinkingModels: [String: Date] = [:] { didSet { invalidateCollapsedProviders() } }
    /// What each local model instance is doing, keyed by cell id. Ollama's
    /// thinking relay reports through `thinkingModels`; every other runtime's
    /// state poll reports here, phase and queue included. The fleet hands over
    /// the union of all runtimes' maps; cell ids are namespaced per provider,
    /// so they never collide.
    @Published var localActivities: [String: LocalModelActivity] = [:] { didSet { invalidateCollapsedProviders() } }

    /// Live agent sessions, keyed by the provider they belong to. They surface
    /// inside that provider's own ring rather than as a cell of their own — one
    /// ring per provider, so nothing in the notch looks like a ring without
    /// being one.
    @Published var sessions: [String: [AgentSession]] = [:] { didSet { invalidateCollapsedProviders() } }
    @Published var activitySourceIDs: [String: String]? { didSet { invalidateCollapsedProviders() } }
    @Published var scrollStart = 0

    func visibleCount(_ count: Int) -> Int {
        let span = edge.isVertical ? screenUsableSize.height : screenUsableSize.width
        let available = (usesHardwareWings ? max(0, (span - (hardwareNotch?.width ?? 0)) / 2) : span) / sizeScale
        guard available > 0 else { return count }
        let slack = NotchLayout.slack(for: edge, maxCardHeight: NotchLayout.maxCardHeight(sessionCap: 0))
        let room = available - (usesHardwareWings ? NotchLayout.orbHotZone + gripReach : 2 * slack) - 2 * flare
            - NotchLayout.padStart(for: edge) - NotchLayout.padEnd(for: edge)
        let capacity = max(1, Int((room + preferredCellSpacing) / (cellAlong + preferredCellSpacing)))
        return min(count, capacity)
    }

    var visibleStart: Int { min(max(0, scrollStart), max(0, snapshots.count - visibleCount(snapshots.count))) }
    var visibleIndices: Range<Int> { visibleStart..<(visibleStart + visibleCount(snapshots.count)) }

    func scroll(by amount: Int) {
        let next = min(max(0, visibleStart + amount), max(0, snapshots.count - visibleCount(snapshots.count)))
        guard next != visibleStart else { return }
        hoveredIndex = nil
        scrollStart = next
    }

    /// Which cell the cursor is over, if any. Driven from the window controller
    /// rather than SwiftUI's `.onHover`: the panel ignores mouse events until
    /// the cursor is over it, so SwiftUI cannot see the crossing that turns
    /// event handling on in the first place.
    @Published var hoveredIndex: Int?
    /// Ticked on refresh so the "Resets in N min" copy stays honest.
    @Published var now: Date = Date()
    @Published var resetTimeFormat: ResetTimeFormat = .automatic

    /// Active usage reset notification event to present beside the notch.
    @Published var activeResetAlert: UsageResetEvent?

    func resetAlertIndex(for event: UsageResetEvent) -> Int? {
        snapshots.firstIndex { $0.id == event.providerID }
    }

    /// Whether the notch is open or folded away to its pill.
    @Published var isExpanded = false
    /// Clicked open, so it stays open until clicked shut again. A gesture,
    /// not a setting: it lasts as long as this session of looking at it.
    @Published var isPinned = false

    /// The standing choice from Settings — "Always show".
    ///
    /// Separate from `isPinned` because the two are not the same claim, and
    /// sharing one flag is what let a click on the bar undo a setting. Clicking
    /// toggles a pin; only Settings moves this.
    @Published var isAlwaysOn = false

    /// Providers with a fetch in flight, driven by the store.
    @Published var refreshing: Set<String> = []
    /// Bumped each time the settings orb is clicked, by either route.
    ///
    /// A count rather than a flag: the gear turns to `spins * 360`, so a
    /// second click while the first turn is still running carries on round
    /// instead of restarting from wherever it had got to.
    @Published var settingsSpins = 0

    @Published private(set) var refreshingCells: Set<String> = []

    func isRefreshing(_ snapshot: ProviderSnapshot) -> Bool {
        if snapshot.linked?.provider.loading == true { return true }
        return snapshot.localModel == nil
            ? refreshing.contains(snapshot.providerID)
            : refreshingCells.contains(snapshot.id)
    }

    func refresh(_ snapshot: ProviderSnapshot, using refreshProvider: (String) async -> Void) async {
        guard snapshot.localModel != nil else {
            await refreshProvider(snapshot.providerID)
            return
        }
        guard refreshingCells.insert(snapshot.id).inserted else { return }
        defer { refreshingCells.remove(snapshot.id) }
        // A shared inventory fetch is not activity in every loaded model.
        // Only the clicked cell presses in, even when it joins an existing poll.
        async let feedback: Void = Task.sleep(nanoseconds: 380_000_000)
        await refreshProvider(snapshot.providerID)
        _ = try? await feedback
    }
    /// The settings handle is under the cursor.
    @Published var isHoveringSettings = false
    /// The move handle is under the cursor.
    @Published var isHoveringMove = false
    /// Bumped each time the move handle is pressed, on the same counter
    /// pattern `settingsSpins` uses and for the same reason.
    @Published var moveSpins = 0
    /// Position editing is active from either entry point; keep the move handle armed.
    @Published var carry: Carry?
    @Published var handlesTuckedAway = false
    @Published var updatePrompt: UpdatePrompt?
    @Published var updatePending = false
    var onUpdateChoice: ((UpdateChoice) -> Void)?
    @Published var isMoving = false
    /// Which edge a release would land on. Nil before the pointer has moved
    /// far enough for a target to be meaningful.
    @Published var moveTarget: NotchEdge?
    /// A move finished on `edge`. The controller owns persisting it, for the
    /// same reason it owns `onReposition`: this type knows the geometry, not
    /// where preferences live.
    var onMove: ((NotchEdge) -> Void)?
    /// A direct SwiftUI tap on the settings orb, independent of the panel's
    /// own AppKit-level click routing (`NotchPanel.mouseDown` →
    /// `NotchWindowController.handleClick`). That path relies on the panel's
    /// `ignoresMouseEvents` toggle and a custom `hitTest` staying in exact
    /// agreement with this model's own geometry on every click; this gives
    /// the one action people actually get stuck without a second, ordinary
    /// route that only needs SwiftUI's own gesture recognition to work.
    var onOpenSettings: (() -> Void)?
    /// A tap on a session row in the tooltip: jump to the terminal tab the
    /// session runs in. Takes the session's pid; wired to `SessionFocus`.
    var onFocusSession: ((pid_t) -> Void)?
    /// Which screen edge the notch is welded to. Everything geometric reads
    /// this through `placement` rather than assuming an axis.
    @Published var edge: NotchEdge = .right
    @Published var isEditingPosition = false
    @Published var positionedLeading: CGFloat?
    @Published var tooltipAlongBounds: ClosedRange<CGFloat>?
    /// A user-chosen nudge along that edge, in screen points from the centred
    /// default — set live while ⌥-dragging the pill, and by
    /// `NotchGeometry.panelFrame` from there. Reset to whatever was stored for
    /// the new edge whenever `edge` changes; this type does not own that
    /// persistence, only the live value.
    @Published var alongOffset: CGFloat = 0
    /// What every measured distance is multiplied by before it reaches the
    /// screen — the Appearance size choice, as a number.
    ///
    /// Everything in this type stays in **unscaled** points, the size the
    /// design frame is drawn at, and so does `NotchLayout`. Scaling at the
    /// source would mean threading a factor through forty constants and
    /// leaving each one no longer comparable to the frame it is quoted from.
    /// The multiplication happens once, at the two places that touch the
    /// screen: the panel's frame and the drawn content.
    /// The size the user asked for. Read `sizeScale` to draw with — merged into
    /// the display's own notch, the hardware answers instead.
    @Published var requestedScale: CGFloat = 1

    /// **The scale the notch is drawn at**, which is the setting everywhere
    /// except against the hardware's own notch — see `mergedScale`.
    ///
    /// Computed rather than assigned, and every measurement in this file goes
    /// through it. Keeping the override in a second property and remembering to
    /// use it at each of thirty call sites is the same mistake as `notchShape`
    /// documents: one that is missed draws a shape at one scale with its
    /// contents laid out at another.
    var sizeScale: CGFloat {
        get { usesHardwareWings ? (hardwareNotch!.height + SideNotchShape.bezelBleed) / baseBodyDepth : requestedScale }
        set { requestedScale = newValue }
    }
    /// Mirrors the persisted Appearance choice so the separate notch window
    /// redraws immediately when Settings changes it.
    @Published var accentColor: AccentColorChoice = .system
    /// Whether a provider's weekly limit gets a ring of its own, and where.
    /// Mirrored here for the same reason `accentColor` is: the notch is a
    /// separate window, and it has to redraw the moment Settings changes this.
    @Published var weeklyRing: WeeklyRing = .off
    @Published var hardwareNotchWings = false
    @Published var showsNotchReadings = true
    @Published var weeklyReading = false
    var showsCellReading: Bool { showsNotchReadings && !readsAcrossHardware }
    @Published var isPreviewingExpandedGeometry = false
    @Published var independentInnerRing = false
    @Published var dailyEstimateRingEnabled = true
    @Published var codeSwitchQuotaRatiosEnabled = false

    var ringGrowth: CGFloat {
        independentInnerRing ? NotchLayout.independentRingGrowth : 0
    }
    var cellRingDiameter: CGFloat { NotchLayout.ringDiameter + ringGrowth }
    var baseBodyDepth: CGFloat { NotchLayout.bodyDepth(for: edge, ringGrowth: ringGrowth) }
    @Published var topAvoidanceAdjustment: CGFloat = 0
    @Published var ringEdgeAdjustment: CGFloat = 0
    @Published var collapsedSideWidth: CGFloat = 64
    @Published var collapsedHeightAdjustment: CGFloat = 0
    @Published var showsIdleNotch = true
    @Published var isPreviewingCollapsedGeometry = false
    @Published private(set) var collapsedProviderID: String?
    private var collapsedRotationStarted: Date?
    let collapsedPlayback = BotPlaybackStore()
    private var cachedCollapsedProviders: [CollapsedProvider]?
    private(set) var collapsedAggregationCount = 0

    private func invalidateCollapsedProviders() {
        cachedCollapsedProviders = nil
        if snapshots.isEmpty { collapsedPlayback.retainProviders([]) }
    }

    struct CollapsedProvider {
        let snapshot: ProviderSnapshot
        var activity: ActivitySummary
    }

    var collapsedProviders: [CollapsedProvider] {
        if let cachedCollapsedProviders { return cachedCollapsedProviders }
        collapsedAggregationCount += 1
        var result: [CollapsedProvider] = []
        var indices: [String: Int] = [:]
        for snapshot in snapshots {
            guard let activity = activity(for: snapshot),
                  activity.state == .working || activity.state == .waiting else { continue }
            if let index = indices[snapshot.providerID] {
                if activity.state == .waiting { result[index].activity = activity }
            } else {
                indices[snapshot.providerID] = result.count
                result.append(CollapsedProvider(snapshot: snapshot, activity: activity))
            }
        }
        cachedCollapsedProviders = result
        // 首个供应商随时可能回到空闲展示，保留其进度；其余只保留活动供应商。
        var retained = Set(indices.keys)
        if let first = snapshots.first { retained.insert(first.providerID) }
        if idleBotAppearance.enabled, !snapshots.isEmpty { retained.insert(Self.idleBotID) }
        collapsedPlayback.retainProviders(retained)
        return result
    }

    var canShowCollapsedSummary: Bool {
        edge == .top && hardwareNotch != nil && !snapshots.isEmpty
    }

    var hasCollapsedSummary: Bool {
        canShowCollapsedSummary
            && (isPreviewingCollapsedGeometry || showsIdleNotch || !collapsedProviders.isEmpty)
    }

    var showsCollapsedSummary: Bool { !isExpanded && hasCollapsedSummary }

    var collapsedProvider: CollapsedProvider? {
        let providers = collapsedProviders
        return providers.first { $0.snapshot.providerID == collapsedProviderID } ?? providers.first
            ?? snapshots.first.map { CollapsedProvider(snapshot: $0, activity: ActivitySummary(state: .idle)) }
    }

    // 复用窗口的低频轮询；隐藏或展开时清除截止时间，恢复后重新计满三秒。
    func updateCollapsedRotation(at date: Date, visible: Bool) {
        let providers = collapsedProviders
        if !providers.contains(where: { $0.snapshot.providerID == collapsedProviderID }) {
            let next = (providers.first?.snapshot ?? snapshots.first)?.providerID
            if collapsedProviderID != next { collapsedProviderID = next }
            collapsedRotationStarted = nil
        }
        guard visible, showsCollapsedSummary, providers.count > 1 else {
            collapsedRotationStarted = nil
            return
        }
        guard let started = collapsedRotationStarted else {
            collapsedRotationStarted = date
            return
        }
        guard date.timeIntervalSince(started) >= 3 else { return }
        let index = providers.firstIndex { $0.snapshot.providerID == collapsedProviderID } ?? 0
        collapsedProviderID = providers[(index + 1) % providers.count].snapshot.providerID
        collapsedRotationStarted = date
    }

    var resolvedCollapsedSideWidth: CGFloat {
        guard edge == .top, let hardwareNotch else { return 0 }
        let requested = CGFloat(Preferences.normalizedCollapsedSideWidth(Double(collapsedSideWidth)))
        guard screenSize.width > 0 else { return requested }
        return min(requested, max(0, (screenSize.width - hardwareNotch.width) / 2))
    }

    var resolvedCollapsedHeight: CGFloat {
        guard let hardwareNotch else { return 0 }
        let adjustment = CGFloat(Preferences.geometryValue(Double(collapsedHeightAdjustment),
                                                            in: Preferences.collapsedHeightRange))
        return max(16, hardwareNotch.height + adjustment)
    }

    var collapsedMarkSize: CGFloat {
        max(0, min(24, resolvedCollapsedHeight - 8, resolvedCollapsedSideWidth - 16))
    }

    // 三分之一处靠近实体刘海；最窄设置仍为图标和摄像头保留四点间隔。
    var collapsedMarkInset: CGFloat {
        min(resolvedCollapsedSideWidth / 2,
            max(resolvedCollapsedSideWidth / 3, collapsedMarkSize / 2 + 4))
    }
    var ringEdgePadding: CGFloat { usesHardwareWings ? 0 : max(0, ringEdgeAdjustment) / sizeScale }
    var ringEdgeOffset: CGFloat { usesHardwareWings ? 0 : min(0, ringEdgeAdjustment) / sizeScale }
    var bodyDepth: CGFloat { baseBodyDepth + (usesHardwareWings ? 0 : ringEdgePadding) }
    var cellAlong: CGFloat { NotchLayout.cellAlong(for: edge, ringGrowth: ringGrowth) }
    @Published var weeklyRingDashed: Bool = false
    @Published var amountRingStyle: AmountRingStyle = .single
    @Published var watchLimit: Double = 0.50
    @Published var criticalLimit: Double = 0.70
    /// Mirrors the persisted choice so every notch controller updates together.
    @Published var colorTransitionStyle: ColorTransitionStyle = .hardStep
    /// Whether the move handle is on the notch at all. Mirrored from Settings
    /// like `weeklyRing`; the floating dock slab draws neither handle.
    @Published var moveHandlePreferred = false
    var showsMoveHandle: Bool {
        get { moveHandlePreferred && showsHandles }
        set { moveHandlePreferred = newValue }
    }
    @Published var busyIndicatorStyle: BusyIndicatorStyle = .arc
    @Published var typographyScale: CGFloat = 1.0
    /// Mirrors the persisted Appearance choice so the separate notch window
    /// redraws immediately when Settings changes it.
    @Published var surfaceStyle: NotchSurfaceStyle = .glass
    /// The Mac's Reduce Transparency, mirrored by the controller. The model has
    /// to know because under it the dock style does not float, and that
    /// changes geometry, not only paint.
    @Published var reduceTransparency = false

    /// The style actually drawn here: the chosen one resolved for this edge,
    /// after the fallbacks for an older Mac and for Reduce Transparency.
    var drawnSurfaceStyle: NotchSurfaceStyle {
        reduceTransparency ? .solid : surfaceStyle.resolved(on: edge).effective
    }

    /// The style the tooltip and cards are drawn with: the chosen one, not
    /// resolved for this edge, so with the dock style they look the same on
    /// the top edge as on the others. For every other style `resolved(on:)`
    /// is the identity, so this equals `drawnSurfaceStyle` there.
    var cardSurfaceStyle: NotchSurfaceStyle {
        reduceTransparency ? .solid : surfaceStyle.effective
    }

    /// Whether the notch is a slab floating clear of the screen edge — the one
    /// question every dock branch asks, so the edge, the macOS version and
    /// Reduce Transparency are each weighed in exactly one place.
    var floats: Bool { drawnSurfaceStyle.isDock }

    /// The clear strip between the screen edge and a floating slab, in screen
    /// points; zero for a notch welded to the bezel.
    var edgeGap: CGFloat { floats ? NotchLayout.dockGap : 0 }

    /// The settings orb and the move grip hang off a flare, and a floating
    /// slab has none, so it goes without them: Settings stays in the context
    /// menu and moving stays on ⌥-drag.
    var showsHandles: Bool { !floats }

    /// How much of each end the slab gives back, in design points. Open, the
    /// slab is the body alone — the length the two flares took is not slab;
    /// folded, the capsule is the whole resting pill.
    var slabTrim: CGFloat { floats && isExpanded ? flare : 0 }

    /// The slab's corner, in design points. The view clamps it to half the
    /// shorter side, which is what turns the folded slab into a capsule.
    var slabCornerRadius: CGFloat { NotchLayout.dockCornerRadius }

    /// Whether DeepSeek's billing phase rows are visible in its usage card.
    @Published var deepSeekPricingEnabled = true
    /// The rule used by the DeepSeek card, mirrored from Preferences so a
    /// settings change is reflected in every notch immediately.
    @Published var deepSeekPricingSchedule = DeepSeekPricing.Schedule.current
    /// The display's own notch, when this edge has to share the bezel with one.
    ///
    /// Set by the window controller from the screen the panel is on, because
    /// that is the only thing that knows which screen that is.
    @Published var hardwareNotch: HardwareNotch?
    @Published var notchTriggerHeight = NotchTriggerHeight.defaultValue
    /// Whether the notch reads what is left rather than what is spent.
    /// Mirrors the Appearance setting; the figure and the arcs' sweep follow
    /// it, the bands still judge by what is spent.
    @Published var showsRemainingInNotch = false
    /// Whether a spent window shuts the rings beside it. Mirrors the
    /// Appearance setting.
    @Published var shutRingsWhenSpent = false

    /// How much screen there is to spend on the panel.
    ///
    /// The tooltip's budget comes out of this: how many sessions a card can
    /// list before the panel holding it would run off the display. Zero until
    /// the controller says otherwise, which reads as "no screen known yet".
    @Published var screenSize: CGSize = .zero
    @Published var screenUsableSize: CGSize = .zero

    /// Visible slice of the panel along its edge, in local stack coordinates.
    @Published var visibleAlongRange: ClosedRange<CGFloat>?

    struct Neck: Equatable {
        /// Along the panel: the hole's wall nearest the bar, and the bar's end
        /// facing it. `side` is 1 when the bar is right of the wall, −1 left.
        var wall: CGFloat
        var tip: CGFloat
        var side: CGFloat
        /// Down from the top of the screen: the hole's foot, and the radius of
        /// its corner.
        var holeDepth: CGFloat
        var holeCorner: CGFloat
        /// The bar's foot, and its end: the flare's reach and the corner's.
        var barDepth: CGFloat
        var barFlare: CGFloat
        var barCorner: CGFloat
        /// How far it has been pulled apart, 0 where the two touch to 1 where
        /// it lets go.
        var apart: CGFloat
        /// How far the bar's end facing the hole has closed up square, and how
        /// much of the bar's dip there is — the same two numbers the bar is
        /// drawn with, easing on the same animation, so the strand always
        /// meets the bar's end as it actually is. Meeting the end it would
        /// have had, it left the bar's bottom corner poking out beneath it
        /// while the bar went in.
        var barJoin: CGFloat = 0
        var dipAmount: CGFloat = 0
    }

    // 本地居中展开保留实体刘海下方的避让与折叠活动区域。
    var joinedNotch: HardwareNotch? {
        guard !usesHardwareWings else { return nil }
        return hardwareNotch.map { HardwareNotch(width: $0.width / sizeScale, height: $0.height / sizeScale) }
    }
    var usesHardwareWings: Bool {
        hardwareNotchWings && edge == .top && hardwareNotch != nil && isExpanded
            && !isEditingPosition && !isPreviewingCollapsedGeometry && !isPreviewingExpandedGeometry
    }
    var readsAcrossHardware: Bool { usesHardwareWings && snapshots.count == 1 }
    var isFlushWithHardware: Bool { hardwareNotch != nil }
    var mergesWithCutout: Bool { hardwareNotch != nil }
    var staysOpen: Bool { isPinned || isAlwaysOn || isEditingPosition || updatePrompt != nil }
    var gripReach: CGFloat { NotchLayout.orbDiameter / 2 + NotchLayout.gripGap + NotchLayout.gripWidth / 2 }
    var gripRevealed: Bool { showsMoveHandle && (!showsSettingsHandle || isHoveringSettings || isHoveringMove || isMoving) }
    var notchMiddleAlong: CGFloat { slack + shapeLength * sizeScale / 2 }

    struct Wing: Identifiable, Equatable {
        var id: Int
        var lead: CGFloat
        var onTheLeft: Bool
        var carriesCells: Bool
        var length: CGFloat
        var depth: CGFloat
    }
    var wings: [Wing] {
        guard usesHardwareWings, let hardwareNotch else {
            return [Wing(id: 0, lead: slack + (shapeLength - notchLength) * sizeScale / 2,
                onTheLeft: false, carriesCells: true, length: notchLength * sizeScale, depth: notchDepth)]
        }
        let middle = panelSize.width / 2
        let overlap: CGFloat = 2
        let length = shapeLength * sizeScale
        let otherLength = readsAcrossHardware ? min(length, 96 * sizeScale) : length
        return [Wing(id: 1, lead: middle - hardwareNotch.width / 2 - otherLength + overlap,
                     onTheLeft: true, carriesCells: false, length: otherLength, depth: notchDepth),
                Wing(id: 0, lead: middle + hardwareNotch.width / 2 - overlap,
                     onTheLeft: false, carriesCells: true, length: length, depth: notchDepth)]
    }
    var cellWing: Wing { wings.first { $0.carriesCells }! }
    var handleWing: Wing {
        usesHardwareWings ? cellWing : Wing(id: 0, lead: slack, onTheLeft: false, carriesCells: true,
            length: shapeLength * sizeScale, depth: notchDepth)
    }
    func notchShape(for wing: Wing) -> SideNotchShape {
        var shape = SideNotchShape(edge: edge, joining: joinedNotch)
        if usesHardwareWings {
            shape.leadingJoin = wing.onTheLeft ? 0 : 1
            shape.trailingJoin = wing.onTheLeft ? 1 : 0
        }
        return shape
    }
    var drawnAlongExtent: CGFloat {
        guard usesHardwareWings, let first = wings.first, let last = wings.last else { return notchLength * sizeScale }
        return last.lead + last.length - first.lead
    }
    var neck: Neck? { nil }
    func ringAlong(index: Int, in wing: Wing) -> CGFloat { wing.lead + ringCenter(index: index) * sizeScale }
    func cardAlong(centredOn centre: CGFloat, length: CGFloat) -> CGFloat {
        guard let bounds = tooltipAlongBounds ?? visibleAlongRange else { return centre }
        let lower = bounds.lowerBound + length / 2, upper = bounds.upperBound - length / 2
        return lower <= upper ? min(max(centre, lower), upper) : (bounds.lowerBound + bounds.upperBound) / 2
    }
    func costRows(for snapshot: ProviderSnapshot) -> Int { CostSection.rowCount(for: snapshot) }

    private var cancellables = Set<AnyCancellable>()

    init() {
        CostModels.anyChange.receive(on: RunLoop.main).sink { [weak self] _ in
            guard let self else { return }
            self.tooltipHeights = [:]
            self.objectWillChange.send()
            self.onTooltipHeightChange?()
        }.store(in: &cancellables)
        // Language change leaves snapshots untouched; tick `now` so copy
        // already on screen is redrawn against the new catalog.
        NotificationCenter.default.publisher(for: L10n.didChange)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.now = Date() }
            }
            .store(in: &cancellables)
    }

    /// Take the notch geometry of whichever screen the panel is on.
    func adopt(screen: ScreenDescribing, joinsHardware: Bool = true) {
        let merging = edge == .top && joinsHardware ? screen.hardwareNotch : nil
        if hardwareNotch != merging { hardwareNotch = merging }
        // `frame`, not `visibleFrame`: the panel is centred on the full screen
        // and may sit under the menu bar, so the menu bar is not room lost.
        // Whether anything of this has been on screen yet.
        let settled = screenSize != .zero
        let size = screen.frameValue.size
        if screenSize != size { screenSize = size }
        let usable = screen.visibleFrameValue.size
        if screenUsableSize != usable { screenUsableSize = usable }
        let limit = TooltipSizing.heightLimit(on: screen, edge: edge, contentInset: contentInset,
                                             bodyDepth: bodyDepth, scale: sizeScale)
        if fullTooltipHeightLimit != limit { fullTooltipHeightLimit = limit }
    }

    /// **Whether the notch is drawn as one shape with the display's own hole.**
    ///
    /// Zero everywhere except a top notch merging with the display's own. There
    /// the shape runs up past the menu bar to meet the hardware, and that top
    /// band is a **hole in the screen** — anything drawn in it is not dimmed or
    /// clipped, it is simply not there. So the readings start below it.
    /// Exactly the hardware's height, and nothing on top of it: the readings
    /// then sit the frame's own `ringMargin` below the hardware's bottom edge,
    /// which is the same distance a ring sits from the bezel on every other
    /// placement. Adding a gap as well pads them twice and leaves them adrift
    /// of the notch they are supposed to belong to.
    var contentInset: CGFloat {
        // 避让值使用屏幕点数；逆向抵消视图缩放，避免小尺寸下内容进入实体刘海。
        guard edge == .top, !usesHardwareWings else { return 0 }
        return max(0, (hardwareNotch?.height ?? 0) + topAvoidanceAdjustment) / sizeScale
    }

    /// How much of each end of the bar the flare actually takes.
    var flare: CGFloat { NotchLayout.curlRadius }

    // 末端喇叭口实际绘制的半径：与实体刘海合并时 SideNotchShape 改用 bezelFillet 并受条身深度约束，设置半弧跟随此值。
    var drawnFlare: CGFloat {
        guard joinedNotch != nil else { return flare }
        let corner = min(drawnCornerRadius, notchDepth / 2)
        return max(0, min(NotchLayout.bezelFillet, notchDepth - corner))
    }

    /// The corner the shape actually draws at its far end.
    ///
    /// Not always `cornerRadius`: a bar drawn as the hardware notch caps it at
    /// the hardware's own rounding, so that the shape is the same at rest as it
    /// is open. Everything the orb does hangs off this rather than off the
    /// nominal figure — the orb traces the corner that is drawn, not the one
    /// that was asked for.
    var drawnCornerRadius: CGFloat {
        NotchLayout.cornerRadius
    }

    /// What the orb scales to as it folds away. Nestled in a flare it grows
    /// outward along the normal and is swallowed by the notch's black; hanging
    /// off a corner there is nothing to be swallowed by, so it draws in on
    /// itself and leaves by the fade.
    var orbMergeScale: CGFloat {
        orbHugsCorner ? 0.6 : NotchLayout.orbMergeScale
    }

    /// The circle the resting arc follows.
    var orbArcRadius: CGFloat {
        orbHugsCorner
            ? NotchLayout.orbConvexArcRadius(corner: drawnCornerRadius, scale: orbScale)
            : NotchLayout.orbArcRadius
    }

    // 静止半弧按实际喇叭口等比缩放：直接用小喇叭口减间距会被描边挤成一团，缩放后与外接屏的半弧同形。
    var orbRestScale: CGFloat {
        orbHugsCorner ? 1 : drawnFlare / flare
    }

    // 喇叭口小于齿轮按钮时，按钮按标准喇叭口的相对位置移到胶囊外侧，避免悬停时与胶囊重叠；半弧仍留在实际喇叭口内。
    private var orbShift: CGFloat {
        orbHugsCorner ? 0 : flare - drawnFlare
    }

    /// Extra length at each end of the body so the notch has something to open
    /// out *into*.
    ///
    /// A single ring makes a body about 117pt across; this Mac's notch is 220.
    /// Left alone the hardware would be wider than the bar it is supposed to
    /// grow into, which reads as a mistake. Matching it exactly is not enough
    /// either — a bar the same width as the notch is a straight column, and the
    /// notch appears not to have opened at all. So the floor is the notch plus
    /// a fillet's worth of opening at each side, and a corner's worth beyond
    /// that for the bar's own rounding to live in.
    var endSpread: CGFloat { endSpread(cellCount: snapshots.count) }

    func endSpread(cellCount: Int) -> CGFloat {
        guard !usesHardwareWings, let hardwareNotch else { return 0 }
        // Expressed against the whole shape, not just its body: with no flares
        // the drawn width *is* the shape's length, and that is what has to
        // clear the hardware.
        let drawn = NotchLayout.shapeLength(
            cellCount: visibleCount(cellCount), edge: edge, flare: flare,
            spacing: cellSpacing(cellCount: cellCount), ringGrowth: ringGrowth
        )
        let wanted = hardwareNotch.width + 2 * NotchLayout.cornerRadius
        return max(0, (wanted - drawn) / 2)
    }

    /// Where the settings orb sits.
    ///
    /// Ordinarily it is concentric with the far flare, one radius in from the
    /// bezel and level with the end of the shape. A flush bar has no flare, so
    /// it hugs the bar's own bottom-end corner from outside instead — same
    /// idea, turned inside out. Left where it was it becomes a dot on the
    /// bar's flat edge.
    var orbHugsCorner: Bool { false }

    /// How much of its drawn size the settings orb — and the move handle that
    /// mirrors it — keeps.
    ///
    /// Full size everywhere except beside the hardware. There the disc is very
    /// nearly as wide as the bar is deep, because every one of its numbers was
    /// chosen against a stack some 30pt deeper: hung off a 38pt strip at that
    /// size it reads as an arc floating in the wallpaper with nothing to hug,
    /// which is what it was doing. Shrinking the whole orb by the ratio of the
    /// two depths keeps the relationship — clear of the corner by `orbGap`,
    /// taken diagonally — and changes only how big it is.
    ///
    /// The corner it hangs off is deliberately not scaled by this. That one
    /// belongs to the hardware.
    /// Drawn a ring's size, because it sits in the same strip the rings do —
    /// the gear is their sibling there, not a fixture of a taller stack.
    var orbScale: CGFloat { 1 }

    var orbAlong: CGFloat {
        // Never into the hole: on the left of it, the settings handle hangs
        // off the copy's *leading* tip, which is its outer one there.
        guard orbHugsCorner else { return shapeLength + orbShift }
        return cornerCentreAlong
            + NotchLayout.orbCornerOffset(corner: drawnCornerRadius, scale: orbScale)
    }

    /// Reserve the full hit area even while only the resting arc is visible,
    /// so revealing the settings button cannot put it beyond the screen.
    var trailingExtent: CGFloat {
        let settings = showsSettingsHandle ? orbAlong + orbHotZone / 2 : shapeLength
        let move = showsMoveHandle ? moveAlong + orbHotZone / 2 : shapeLength
        return max(0, max(settings, move) - shapeLength)
    }

    /// The handle's reach, which has to follow the handle's size: a hot zone
    /// wider than the bar is deep sits over the rings and eats their clicks.
    var orbHotZone: CGFloat { NotchLayout.orbHotZone * orbScale }

    /// Where the move handle sits: the settings orb's position mirrored to the
    /// near end of the stack. Measured back from zero the same distance the
    /// orb sits past `shapeLength`, so the pair stay symmetric about the notch
    /// at every size and on every edge.
    var moveAlong: CGFloat {
        showsSettingsHandle ? orbAlong + gripReach : shapeLength - orbAlong
    }

    /// The mirror of `trailingExtent` at the near end — the room the move
    /// handle needs before the notch's own start.
    ///
    /// Nothing when the handle is switched off, unlike `trailingExtent`: the
    /// settings orb is always there to be revealed, but a hidden handle is
    /// hidden for the session. Reserving its room anyway kept the notch from
    /// sliding to the leading end of its edge, which is a place ⌥-drag is
    /// meant to reach.
    var leadingExtent: CGFloat {
        guard showsMoveHandle else { return 0 }
        return max(0, -moveAlong + orbHotZone / 2)
    }

    /// Where the bar's far corner actually turns, along the stack.
    ///
    /// Inset from the bar's end by the *flare* as well as by the corner's own
    /// radius — the shape's body starts a flare in from each end, and the
    /// corner is rounded off that body, not off the shape's outer bound.
    /// Leaving the flare out slid the arc a whole fillet down the bar, and the
    /// gap it is supposed to hold opened from 9pt at one end to 19pt at the
    /// other.
    var cornerCentreAlong: CGFloat {
        shapeLength - flare - drawnCornerRadius
    }

    var orbInset: CGFloat {
        // 喇叭口始终贴屏幕边缘绘制，不随 contentInset（顶部刘海高度 + 避让值）下移。
        guard orbHugsCorner else { return drawnFlare + orbShift }
        return contentInset + bodyDepth
            - drawnCornerRadius + NotchLayout.orbCornerOffset(corner: drawnCornerRadius)
    }

    /// The arc's radius and offset **as the orb's own view needs them**.
    ///
    /// That view is drawn inside `.scaleEffect(sizeScale * orbScale)`, so it
    /// scales everything handed to it. These two must not be scaled by
    /// `orbScale`: the arc is concentric with the bar's corner and one gap
    /// outside it, and that corner belongs to the hardware, not to the orb.
    /// Passed raw they were shrunk a second time and the arc drifted off the
    /// corner — which is what "the arc line is way too far" was.
    var orbArcRadiusInOrbSpace: CGFloat { orbArcRadius / max(orbScale, 0.0001) }
    var orbArcOffsetInOrbSpace: CGSize { divided(orbArcOffset) }
    var moveArcOffsetInOrbSpace: CGSize { divided(moveArcOffset) }

    private func divided(_ size: CGSize) -> CGSize {
        let by = max(orbScale, 0.0001)
        return CGSize(width: size.width / by, height: size.height / by)
    }

    var orbArcOffset: CGSize {
        guard orbHugsCorner else {
            // 半弧从按钮退回实际喇叭口圆心：沿条身后退、朝屏幕边缘上移各 orbShift。
            return CGSize(width: orbShift * (edge.outward.x - edge.alongDirection.x),
                          height: orbShift * (edge.outward.y - edge.alongDirection.y))
        }
        let inward = CGPoint(x: -edge.outward.x, y: -edge.outward.y)
        let back = -NotchLayout.orbCornerOffset(corner: drawnCornerRadius, scale: orbScale)
        return CGSize(width: back * (edge.alongDirection.x + inward.x),
                      height: back * (edge.alongDirection.y + inward.y))
    }

    /// `orbArcOffset` mirrored: the move handle hangs off the near corner, so
    /// its arc tucks back *forward* along the stack rather than backward.
    var moveArcOffset: CGSize {
        guard orbHugsCorner else { return .zero }
        let inward = CGPoint(x: -edge.outward.x, y: -edge.outward.y)
        let forward = NotchLayout.orbCornerOffset(corner: drawnCornerRadius, scale: orbScale)
        return CGSize(width: forward * (edge.alongDirection.x - inward.x),
                      height: forward * (edge.alongDirection.y - inward.y))
    }

    /// The centre of a ring measured across the notch, in stack space.
    ///
    /// One place, because there were two: the stacked layout centres a ring in
    /// `bodyDepth` below the hardware's band, and beside the hardware there is
    /// no band and the bar is the hole's own depth. Anything working the first
    /// formula out for itself lands below the bar entirely at most sizes.
    var ringAcross: CGFloat { contentInset + bodyDepth / 2 }

    /// The points the settings handle answers around: the button you are
    /// reaching for, and — where it has parted company with it — the arc you
    /// can actually see.
    var orbHandlePoints: [CGPoint] {
        guard showsSettingsHandle else { return [] }
        let button = CGPoint(x: orbAlong, y: orbInset)
        guard orbHugsCorner else {
            // 按钮移出喇叭口时，留在喇叭口内的半弧也要能唤醒按钮。
            return orbShift > 0 ? [CGPoint(x: shapeLength, y: drawnFlare), button] : [button]
        }

        let offset = NotchLayout.orbCornerOffset(corner: drawnCornerRadius)
        let arcCentre = CGPoint(x: orbAlong - offset, y: orbInset - offset)
        let reach = hypot(button.x - arcCentre.x, button.y - arcCentre.y)
        guard reach > 0 else { return [button] }
        // The middle of the quadrant, which is out from its centre in the same
        // direction the button went.
        let arcMid = CGPoint(
            x: arcCentre.x + orbArcRadius * (button.x - arcCentre.x) / reach,
            y: arcCentre.y + orbArcRadius * (button.y - arcCentre.y) / reach
        )
        return [arcMid, button]
    }

    /// Whether a point in stack space is on the settings handle.
    ///
    /// A circle around each of those points, rather than one box around the
    /// pair. The handle is a round thing in two places, and the bounding box of
    /// the two takes in a great deal of ground that is near neither — which is
    /// why the button used to appear well before the pointer reached the arc.
    func isOnOrbHandle(along: CGFloat, across: CGFloat, points: [CGPoint]? = nil) -> Bool {
        let radius = orbHotZone / 2
        return (points ?? orbHandlePoints).contains {
            hypot(along - $0.x, across - $0.y) <= radius
        }
    }

    /// The move handle's own points, mirroring `orbHandlePoints` at the near
    /// end of the stack.
    var moveHandlePoints: [CGPoint] {
        // No points, not merely no drawing. Every way of reaching the handle —
        // hover, a press, and the window's own click-through region — is
        // measured from these, so a hidden handle has to report none or it
        // leaves an invisible spot that still starts a move.
        showsMoveHandle ? [CGPoint(x: moveAlong, y: orbInset)] : []
    }

    func isOnMoveHandle(along: CGFloat, across: CGFloat) -> Bool {
        // 六点与齿轮的宽松命中圆会重叠；齿轮可见部分始终保留设置操作。
        if showsSettingsHandle && along < orbAlong + NotchLayout.orbDiameter / 2 + NotchLayout.gripGap / 2 {
            return false
        }
        let radius = orbHotZone / 2
        return moveHandlePoints.contains {
            hypot(along - $0.x, across - $0.y) <= radius
        }
    }


    /// Where the tooltip's tail tip sits, measured in from the bezel: just off
    /// the inner face of a shape that the extension has made deeper. A
    /// floating slab's inner face is the gap further in.
    var tooltipInset: CGFloat {
        notchDrawnDepth + edgeGap + NotchLayout.tailGap
    }

    /// How deep the notch body reaches on screen — the design-frame depth at
    /// the size it is actually drawn.
    ///
    /// Where the notch ends is where the tooltip begins, and the tooltip is not
    /// drawn at that size, so this is the seam between the two spaces rather
    /// than a measurement either of them owns.
    var notchDrawnDepth: CGFloat {
        (contentInset + bodyDepth) * sizeScale
    }

    /// The straight part of the shape, flares excluded.
    var bodyLength: CGFloat {
        NotchLayout.bodyLength(
            cellCount: visibleCount(snapshots.count), edge: edge, spacing: cellSpacing, ringGrowth: ringGrowth
        ) + 2 * endSpread
    }

    /// Distance along the stack to cell `index`'s ring centre, widening
    /// included so the readings stay in the middle of the bar.
    func ringCenter(index: Int) -> CGFloat {
        NotchLayout.ringCenter(index: index - visibleStart, edge: edge, flare: flare,
                              spacing: cellSpacing, ringGrowth: ringGrowth) + endSpread
    }

    var cellSpacing: CGFloat { cellSpacing(cellCount: snapshots.count) }
    var cellsLeadIn: CGFloat { flare + NotchLayout.padStart(for: edge) + endSpread }
    var cellPitch: CGFloat { cellAlong + cellSpacing }

    // 圆环增大的占位从供应商间的留白扣除，保持开关前后的排列密度。
    private var preferredCellSpacing: CGFloat { max(0, NotchLayout.cellSpacing - ringGrowth) }

    private func cellSpacing(cellCount: Int) -> CGFloat {
        guard edge.isVertical, screenSize.height > 0, cellCount > 1 else {
            return preferredCellSpacing
        }
        // Extra model cells spend the gaps first. Reserve the cards actually
        // present; assuming four quota windows for every local model overflows laptops.
        let slack = NotchLayout.slack(for: edge,
            maxCardHeight: snapshots.isEmpty ? NotchLayout.maxCardHeight(sessionCap: 0)
                : contentCardHeight(sessionCap: 0),
            notchScale: sizeScale)
        let packed = NotchLayout.shapeLength(cellCount: cellCount, edge: edge,
                                             flare: flare, spacing: 0, ringGrowth: ringGrowth)
        return min(preferredCellSpacing,
                   max(0, ((screenSize.height - 2 * slack) / sizeScale - packed) / CGFloat(cellCount - 1)))
    }

    /// A provider with no activity source gets none, rather than borrowing
    /// somebody else's.
    func activity(for snapshot: ProviderSnapshot) -> ActivitySummary? {
        // 设置列表也会显示未进入悬浮窗的联动供应商，直接使用该行的最新活动数据。
        if let linked = snapshot.linked {
            let live = sessions[snapshot.providerID] ?? []
            let summary = ActivitySummary(sessions: live)
            if summary?.state == .working || summary?.state == .waiting { return summary }
            if linked.provider.activeRequests > 0 && (!live.isEmpty || linked.provider.status == "active") {
                return ActivitySummary(state: .working)
            }
            return summary
        }
        guard let model = snapshot.localModel else { return activity(for: snapshot.providerID) }
        if let local = localActivities[snapshot.id] {
            return ActivitySummary(sessions: [AgentSession(id: snapshot.id, name: local.label,
                detail: snapshot.displayName, state: .busy, waitingFor: nil, since: local.since)],
                queued: local.queued, note: local.note)
        }
        guard let since = thinkingModels[OllamaThinkingStream.modelKey(model.name)] else { return nil }
        return ActivitySummary(sessions: [AgentSession(id: snapshot.id, name: L10n.t("Thinking"),
            detail: snapshot.displayName, state: .busy, waitingFor: nil, since: since)])
    }

    func activity(for providerID: String) -> ActivitySummary? {
        if let snapshot = snapshots.first(where: { $0.id == providerID }), snapshot.linked != nil {
            return activity(for: snapshot)
        }
        if let live = sessions[providerID], !live.isEmpty {
            return ActivitySummary(sessions: live)
        }
        if let activitySourceIDs {
            guard let source = activitySourceIDs[providerID] else { return nil }
            return ActivitySummary(sessions: sessions[source] ?? [])
        }
        return ActivitySummary(sessions: sessions[providerID] ?? [])
    }

    var hoveredSnapshot: ProviderSnapshot? {
        guard let hoveredIndex, snapshots.indices.contains(hoveredIndex) else { return nil }
        return snapshots[hoveredIndex]
    }

    var shapeLength: CGFloat { shapeLength(cellCount: snapshots.count) }

    var panelSize: CGSize { panelSize(cellCount: snapshots.count) }

    /// How stack space maps onto the panel right now.
    var placement: NotchPlacement { NotchPlacement(edge: edge, panelSize: panelSize) }

    /// Room at each end of the stack, for this edge.
    var slack: CGFloat { positionedLeading ?? slack(cellCount: snapshots.count) }

    func tooltipAlong(index: Int, length: CGFloat) -> CGFloat {
        let wanted = (usesHardwareWings ? cellWing.lead : slack) + ringCenter(index: index) * sizeScale
        guard let bounds = tooltipAlongBounds ?? visibleAlongRange else { return wanted }
        let lower = bounds.lowerBound + length / 2
        let upper = bounds.upperBound - length / 2
        return min(max(lower, upper), max(lower, wanted))
    }

    func tooltipAlongLength(for snapshot: ProviderSnapshot) -> CGFloat {
        edge.isVertical ? tooltipHeight(for: snapshot) : NotchLayout.cardWidth
    }

    func tooltipTailOffset(index: Int, snapshot: ProviderSnapshot) -> CGFloat {
        let length = tooltipAlongLength(for: snapshot)
        let offset = (usesHardwareWings ? cellWing.lead : slack) + ringCenter(index: index) * sizeScale - tooltipAlong(index: index, length: length)
        let limit = max(0, length / 2 - NotchLayout.cardCorner - NotchLayout.tailHeight / 2)
        return min(limit, max(-limit, offset))
    }

    func slack(cellCount: Int) -> CGFloat {
        let standard = NotchLayout.slack(for: edge,
                          maxCardHeight: maxCardHeight(cellCount: cellCount),
                          notchScale: sizeScale)
        guard edge == .top, let hardwareNotch else { return standard }
        // 按滑块上限预留透明空间，拖动宽度时无需反复调整窗口尺寸和锚点。
        let side = min(CGFloat(Preferences.collapsedSideWidthRange.upperBound),
                       screenSize.width > 0 ? max(0, (screenSize.width - hardwareNotch.width) / 2) : .infinity)
        let restingWidth = hardwareNotch.width + 2 * side
        return max(standard, (restingWidth - shapeLength(cellCount: cellCount) * sizeScale) / 2 + 8)
    }

    /// How many sessions a tooltip may list here before it has to summarise
    /// the rest — as many as this screen has room for.
    var sessionCap: Int { sessionCap(cellCount: snapshots.count) }

    private var hasTokenUsage: Bool {
        snapshots.contains { $0.tokenUsage != nil }
    }

    private var hasPlan: Bool {
        snapshots.contains { $0.plan != nil }
    }

    private var hasResetCredits: Bool {
        snapshots.contains(where: \.hasAvailableResetCredits)
    }

    func sessionCap(cellCount: Int) -> Int {
        guard screenSize != .zero else { return NotchLayout.defaultSessionCap }
        return NotchLayout.sessionsFitting(cardBudget: cardBudget(cellCount: cellCount),
                                           windowCount: NotchLayout.maxWindowCount,
                                           hasTokenUsage: hasTokenUsage,
                                           hasPlan: hasPlan,
                                           hasResetCredits: hasResetCredits)
    }

    private func contentCardHeight(sessionCap: Int) -> CGFloat {
        snapshots.map { snapshot in
            if snapshot.isTasks { return TasksCard.height() }
            return NotchLayout.cardHeight(windowCount: snapshot.windows.count,
                groupCount: Set(snapshot.windows.compactMap(\.group)).count,
                moneyWindowCount: snapshot.windows.filter { $0.money != nil }.count,
                moneyResetCount: snapshot.windows.filter { $0.money != nil && $0.resetsAt != nil }.count,
                moneyProjectionCount: snapshot.windows.filter { $0.money != nil && $0.usageProjection(now: now) != nil }.count,
                usageDetailGroupCount: snapshot.usageDetail?.visibleGroups.count ?? 0,
                sessionCount: snapshot.localModel == nil ? sessionCap + 1 : 0,
                sessionCap: sessionCap,
                statusMessage: snapshot.statusMessage,
                blockMessage: snapshot.block?.summary(now: now),
                hasTokenUsage: snapshot.tokenUsage != nil,
                hasPlan: snapshot.plan != nil,
                hasResetCredits: snapshot.hasAvailableResetCredits,
                localModelName: snapshot.localModel?.name,
                showsLocalPerformance: snapshot.showsLocalPerformance,
                localLedgerRows: snapshot.localLedgerRowCount,
                compactRowCount: snapshot.compactRowCount,
                showsDeepSeekPricing: deepSeekPricingEnabled, costRows: costRows(for: snapshot),
                typographyScale: typographyScale)
        }.max() ?? 0
    }

    func maxCardHeight(cellCount: Int) -> CGFloat {
        if tooltipHeightMode == .full { return fullTooltipHeightLimit }
        let cap = sessionCap(cellCount: cellCount)
        return snapshots.isEmpty
            ? NotchLayout.maxCardHeight(sessionCap: cap, hasTokenUsage: hasTokenUsage, hasPlan: hasPlan,
                                        hasResetCredits: hasResetCredits)
            : contentCardHeight(sessionCap: cap)
    }

    /// How tall the tallest card may be before the panel runs off the screen.
    ///
    /// Which way it runs out differs by orientation, because the card's height
    /// is spent on a different axis: along a side edge it is spent *along* the
    /// stack, half of it past each end, so the stack itself takes its share
    /// first. Along a horizontal edge the card hangs *inward* instead, and what
    /// it competes with is the depth already spent on the notch body and tail.
    /// The screen is measured in real points, and everything it is compared
    /// against here is unscaled. Dividing brings the screen into the same space
    /// rather than scaling the four constants below it: at `large` a card sized
    /// against the raw height would be drawn a quarter taller than it was
    /// budgeted for, and run off the bottom of a small display.
    private func cardBudget(cellCount: Int) -> CGFloat {
        if edge.isVertical {
            return (screenUsableSize.height > 0 ? screenUsableSize.height : screenSize.height) / sizeScale
                - shapeLength(cellCount: cellCount)
                - 2 * NotchLayout.cardCorner
        }
        return screenSize.height / sizeScale
            - contentInset
            - bodyDepth
            - edgeGap / sizeScale
            - NotchLayout.tailLength
            - NotchLayout.tailGap
    }

    /// The drawn extent of the notch body right now, along the stack.
    var notchLength: CGFloat {
        if isExpanded { return shapeLength }
        return restingLength
    }

    /// And across it. Merged into the hole this is the hole's own depth in both
    /// states — see `mergedScale`.
    var notchDepth: CGFloat {
        if isExpanded { return contentInset + bodyDepth }
        return restingDepth
    }

    /// What the notch folds away to, whether or not it is open right now —
    /// the hit region has to know that while the notch is still open.
    var restingLength: CGFloat {
        guard let hardwareNotch else { return NotchLayout.pillHeight }
        return (hardwareNotch.width + (hasCollapsedSummary ? 2 * resolvedCollapsedSideWidth : 0)) / sizeScale
    }
    var restingDepth: CGFloat {
        hardwareNotch.map { (hasCollapsedSummary ? resolvedCollapsedHeight : $0.height) / sizeScale }
            ?? NotchLayout.pillWidth
    }

    /// What wakes the folded notch, in panel points: the resting shape and a
    /// band around it, or the resting shape alone.
    ///
    /// The band is for the pill. A 10pt sliver on a screen edge is a fiddly
    /// target, and the only cost of surrounding it is that it opens a little
    /// eagerly. Joined to the hardware notch the band is a different matter:
    /// the notch is already a generous target, and a band around it reached
    /// 34pt *below* the menu bar — across the title bar of a window tiled
    /// against the centre of the screen, whose close, minimise and zoom
    /// buttons then opened the notch on approach and disappeared under it.
    var wakeLength: CGFloat { max(restingLength * sizeScale, wakeBand) }
    var wakeDepth: CGFloat {
        restingDepth * sizeScale + edgeGap + (mergesWithCutout ? 0 : wakeBand)
    }
    private var wakeBand: CGFloat { NotchLayout.pillHotZone }

    /// The drawn size of the notch body, in panel axes.
    var notchSize: CGSize {
        NotchPlacement.panelSize(edge: edge, length: notchLength, depth: notchDepth)
    }

    /// Sized from an explicit count rather than from `snapshots`.
    ///
    /// `@Published` notifies its subscribers in `willSet`, so a sink reacting to
    /// a change in the provider list still sees the *old* array if it reads the
    /// model back. Taking the count as an argument is the only way to be sure
    /// the panel is sized for the list that caused the change.
    func shapeLength(cellCount: Int) -> CGFloat {
        NotchLayout.shapeLength(cellCount: visibleCount(cellCount),
                                edge: edge, flare: flare,
                                spacing: cellSpacing(cellCount: cellCount), ringGrowth: ringGrowth)
            + 2 * endSpread(cellCount: cellCount)
    }

    private struct GuideLayoutKey: Equatable {
        let frame: CGRect
        let usable: CGRect
        let hardware: HardwareNotch?
        let scale: CGFloat
        let ringGrowth: CGFloat
        let topAdjustment: CGFloat
        let ringAdjustment: CGFloat
        let count: Int
        let snapshots: [ProviderSnapshot]
        let now: Date
        let tooltipMode: TooltipHeightMode
        let moveHandle: Bool
        let settingsHandle: Bool
    }
    private var guideLayoutKey: GuideLayoutKey?
    private var guideFrames: [NotchEdge: CGRect] = [:]

    /// Preview each centered landing with its own hardware and edge geometry.
    func centeredGuideFrames(on screen: ScreenDescribing, cellCount: Int) -> [NotchEdge: CGRect] {
        let key = GuideLayoutKey(frame: screen.frameValue, usable: screen.visibleFrameValue,
            hardware: screen.hardwareNotch, scale: sizeScale, ringGrowth: ringGrowth,
            topAdjustment: topAvoidanceAdjustment, ringAdjustment: ringEdgeAdjustment, count: cellCount, snapshots: snapshots,
            now: now, tooltipMode: tooltipHeightMode, moveHandle: showsMoveHandle, settingsHandle: showsSettingsHandle)
        if guideLayoutKey == key { return guideFrames }
        let preview = NotchViewModel()
        preview.now = now
        preview.sizeScale = sizeScale
        preview.topAvoidanceAdjustment = topAvoidanceAdjustment
        preview.ringEdgeAdjustment = ringEdgeAdjustment
        preview.snapshots = snapshots
        preview.independentInnerRing = independentInnerRing
        preview.dailyEstimateRingEnabled = dailyEstimateRingEnabled
        preview.codeSwitchQuotaRatiosEnabled = codeSwitchQuotaRatiosEnabled
        preview.tooltipHeightMode = tooltipHeightMode
        preview.showsMoveHandle = showsMoveHandle
        preview.showsSettingsHandle = showsSettingsHandle
        var frames: [NotchEdge: CGRect] = [:]
        for edge in NotchEdge.allCases {
            preview.edge = edge
            preview.adopt(screen: screen)
            let length = preview.shapeLength(cellCount: cellCount) * sizeScale
            let depth = preview.notchDrawnDepth
            let start = showsMoveHandle ? preview.leadingExtent * sizeScale : 0
            let end = showsSettingsHandle ? preview.trailingExtent * sizeScale : 0
            let size = NotchPlacement.panelSize(edge: edge, length: length + start + end, depth: depth)
            let layout = NotchPosition(edge: edge).layout(on: screen, panelSize: size,
                shapeLength: length, endClearance: end, startClearance: start)
            let local = NotchPlacement(edge: edge, panelSize: layout.frame.size)
                .rect(along: layout.leading, across: 0, length: length, depth: depth)
            frames[edge] = CGRect(x: layout.frame.minX + local.minX - screen.frameValue.minX,
                y: screen.frameValue.maxY - layout.frame.maxY + local.minY,
                width: local.width, height: local.height)
        }
        guideLayoutKey = key
        guideFrames = frames
        return frames
    }

    /// The panel as it lands on screen, size choice included.
    ///
    /// Two spaces, added rather than multiplied together: the notch is drawn at
    /// `sizeScale`, and the tooltip is drawn at one size whatever the notch is
    /// set to — its text has a legible size of its own, and shrinking the
    /// reading you opened the notch to read is the opposite of the point.
    ///
    /// So the notch's share scales and the card's share does not. Scaling the
    /// whole panel instead left the card cropped at the small end, where the
    /// panel had shrunk around a card that had not.
    func panelSize(cellCount: Int) -> CGSize {
        if usesHardwareWings, let hardwareNotch {
            let card = maxCardHeight(cellCount: cellCount)
            let width = hardwareNotch.width + 2 * shapeLength(cellCount: cellCount) * sizeScale + 2 * slack(cellCount: cellCount)
            return CGSize(width: min(screenSize.width > 0 ? screenSize.width : width, width),
                          height: notchDrawnDepth + NotchLayout.tooltipDepth(for: edge, maxCardHeight: card))
        }
        if tooltipHeightMode == .full, edge.isVertical, screenUsableSize.height > 0 {
            return CGSize(width: (contentInset + bodyDepth) * sizeScale + edgeGap
                          + NotchLayout.tooltipDepth(for: edge), height: screenUsableSize.height)
        }
        let card = maxCardHeight(cellCount: cellCount)
        return NotchPlacement.panelSize(
            edge: edge,
            length: shapeLength(cellCount: cellCount) * sizeScale
                + 2 * slack(cellCount: cellCount),
            depth: (contentInset + bodyDepth) * sizeScale + edgeGap
                + NotchLayout.tooltipDepth(for: edge, maxCardHeight: card)
        )
    }

    func standardPanelSize(cellCount: Int) -> CGSize {
        let cap = sessionCap(cellCount: cellCount)
        let card = snapshots.isEmpty ? NotchLayout.maxCardHeight(sessionCap: cap)
            : contentCardHeight(sessionCap: cap)
        return NotchPlacement.panelSize(edge: edge,
            length: shapeLength(cellCount: cellCount) * sizeScale
                + 2 * NotchLayout.slack(for: edge, maxCardHeight: card, notchScale: sizeScale),
            depth: (contentInset + bodyDepth) * sizeScale + edgeGap
                + NotchLayout.tooltipDepth(for: edge, maxCardHeight: card))
    }
}
