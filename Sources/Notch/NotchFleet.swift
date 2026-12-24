/**
 @name: 多屏显示栏管理
 @Descripttion: 同步各屏幕的显示栏数据、设置和拖动位置。
 @version: 1.0.0
 @Author: sm
 @Date: 2026-09-08 22:05:58
 @LastEditTime: 2026-09-08 22:05:58
 @FilePath: Sources/Notch/NotchFleet.swift
 */
import AppKit
import Combine
import SwiftUI

/// One notch per display: owns a `NotchWindowController` for each screen the
/// scope asks for and fans every reading, session and setting out to all of
/// them.
///
/// Each controller keeps its own model — hover, open state and screen size are
/// per-display facts, and sharing one model would unfold every notch when the
/// pointer reaches any of them. The fleet is the only thing that is shared: it
/// remembers the latest of everything so a controller created later (a display
/// plugged in at noon) starts with today's readings rather than empty rings.
@MainActor
final class NotchFleet {
    private var controllers: [NSNumber: NotchWindowController] = [:]
    private var cancellables = Set<AnyCancellable>()
    /// A model with no panel: what the menu bar's menu reads. Fed everything
    /// the displays' models are fed, so a model's line there is decorated —
    /// speed, context, phase, today's tokens — exactly as its cell is.
    let menuModel = NotchViewModel()
    /// Every model a reading has to reach.
    private var models: [NotchViewModel] { [menuModel] + controllers.values.map(\.model) }

    private(set) var scope: NotchScreenScope
    private var edge: NotchEdge
    private var visibility: NotchVisibility = .onHover
    private var keepsOpenWhileSessionActive = false
    /// The preference is on and any provider has a session busy or waiting on you.
    private var sessionActive: Bool {
        keepsOpenWhileSessionActive && sessions.values.joined().contains { $0.state == .busy || $0.state == .waiting }
    }

    private var snapshots: [ProviderSnapshot] = []
    private var activitySourceIDs: [String: String]?
    private var savedPosition: NotchPosition?
    var onPositionCommitted: ((NotchPosition) -> Void)?
    private(set) var thinkingModels: [String: Date] = [:]
    /// Per source, the way the view model keeps them: the Ollama relay and
    /// each runtime's metrics replace their own readings wholesale, and a
    /// second runtime reporting must not erase the first one's.
    private var performances: [String: [String: LocalModelPerformance]] = [:]
    private var localActivities: [String: [String: LocalModelActivity]] = [:]
    private var ledgers: [String: LocalTokenLedger] = [:]
    private var localMetricsEnabled = false

    func setLocalMetricsEnabled(_ enabled: Bool, now: Date = Date()) {
        localMetricsEnabled = enabled
        if !enabled { performances[NotchViewModel.ollamaSource] = nil; thinkingModels = [:] }
        if !enabled { recordBotActivity(source: .ollama, busy: false, now: now) }
        for model in models { model.setLocalMetricsEnabled(enabled) }
    }
    private var refreshing: Set<String> = []
    private var botAppearances: [String: BotAppearance] = [:]
    private var idleBotAppearance = BotAppearance()

    func apply(idleBotAppearance: BotAppearance) {
        self.idleBotAppearance = idleBotAppearance
        for model in models { model.idleBotAppearance = idleBotAppearance }
    }
    private var botActivity = BotActivityTimeline()
    private var botLastActivity: Date? { botActivity.lastActivity }
    private var botGloballyBusy: Bool { botActivity.isBusy }

    func recordBotActivity(_ sessions: [AgentSession], now: Date = Date()) {
        // 会话消失后保留已观测的活动；视图重建、路由和窗口数量不改变安静计时。
        recordBotActivity(source: .cli, busy: sessions.contains { $0.state == .busy },
                          latest: sessions.map(\.since).max(), now: now)
    }

    private func recordBotActivity(source: BotActivityTimeline.Source, busy: Bool,
                                   latest: Date? = nil, now: Date) {
        botActivity.record(source, busy: busy, latest: latest, now: now)
        for model in models {
            if model.botLastActivity != botLastActivity { model.botLastActivity = botLastActivity }
            if model.botGloballyBusy != botGloballyBusy { model.botGloballyBusy = botGloballyBusy }
        }
    }

    func apply(botAppearances: [String: BotAppearance]) {
        self.botAppearances = botAppearances
        for model in models { model.botAppearances = botAppearances }
    }

    func animateBot(_ kind: BotMarkEvent, providerID: String) {
        let event = BotAnimationEvent(kind: kind)
        for model in models where model.isExpanded {
            model.botEvents = model.botEvents.filter { Date().timeIntervalSince($0.value.occurredAt) < 7 }
            model.botEvents[providerID] = event
        }
    }
    /// Exposed read-only rather than private: completion-watching needs the
    /// merged dict after a fan-out, the same way it read `controller.model
    /// .sessions` before there was more than one controller.
    private(set) var sessions: [String: [AgentSession]] = [:]
    /// Which display a single, unassigned controller should sit on. Only
    /// consulted by `.mainDisplay` — every controller under `.allDisplays`
    /// already has its own `assignedScreen`, which wins over this in
    /// `NotchWindowController.currentScreen()`.
    private var displayPreference: DisplayPreference = .followActiveWindow
    private var resetTimeFormat: ResetTimeFormat = .automatic
    private var tooltipHeightMode: TooltipHeightMode = .standard
    private var accentColor: AccentColorChoice = .system
    private var notchTriggerHeight = NotchTriggerHeight.defaultValue
    private var notchHoverDelay: Double = 0
    private var busyIndicatorStyle: BusyIndicatorStyle = .arc
    private var typographyScale: CGFloat = 1.0
    /// One choice for the whole fleet, like the edge and the size: a weekly
    /// ring on one display and not another would read as a bug.
    private var weeklyRing: WeeklyRing = .off
    private var hardwareNotchWings = false
    private var independentInnerRing = false
    private var dailyEstimateRingEnabled = true
    private var topAvoidanceAdjustment: CGFloat = 0
    private var ringEdgeAdjustment: CGFloat = 0
    private var collapsedSideWidth: CGFloat = 64
    private var collapsedHeightAdjustment: CGFloat = 0
    private var showsIdleNotch = true
    private var isEditingCollapsedGeometry = false
    private var isEditingGeometry = false
    private var codeSwitchQuotaRatiosEnabled = false
    private var showsMoveHandle = false
    private var showsSettingsHandle = false
    private var watchLimit: Double = 0.50
    private var criticalLimit: Double = 0.70
    private var colorTransitionStyle: ColorTransitionStyle = .hardStep
    private var weeklyRingDashed = false
    private var amountRingStyle: AmountRingStyle = .single
    private var showsNotchReadings = true
    private var weeklyReading = false
    private var showsRemainingInNotch = false
    private var shutRingsWhenSpent = false
    private var autoHideMode: AutoHideMode = .onFullscreen
    private var foldsForFullScreen: Bool {
        get { autoHideMode != .never }
        set { autoHideMode = newValue ? .onFullscreen : .never }
    }
    private var surfaceStyle: NotchSurfaceStyle = .glass
    private var deepSeekPricingEnabled = true
    private var deepSeekPricingSchedule = DeepSeekPricing.Schedule.current
    /// The ⌥-drag nudge along the current edge. One value for the whole
    /// fleet, the same as `edge` itself — displays do not each get their own
    /// edge, so they do not each get their own nudge either.
    private var alongOffset: CGFloat = 0
    /// One size for the whole fleet, for the same reason the edge is: a notch
    /// that were larger on one display than another would read as a bug.
    private var scale: CGFloat = 1

    /// Hooked up by the app delegate; driven by the notch's own chrome.
    var onRefresh: (() -> Void)?
    /// Every notch reports a look through the same closure: the store spaces
    /// them, so two screens' notches opening together are one fetch.
    var onLook: (() -> Void)?
    var onRefreshProvider: ((String) async -> Void)?
    var onOpenSettings: (() -> Void)?
    var onToggleKeepOpen: (() -> Void)? {
        didSet {
            for controller in controllers.values { controller.onToggleKeepOpen = onToggleKeepOpen }
        }
    }
    /// The notch's answer to an update it offered.
    var onUpdateChoice: ((UpdateChoice) -> Void)?
    private var updatePrompt: UpdatePrompt?

    private var updatePending = false

    /// A newer version waiting — see `NotchViewModel.updatePending`.
    func apply(updatePending: Bool) {
        self.updatePending = updatePending
        for controller in controllers.values {
            controller.model.updatePending = updatePending
        }
    }

    /// An update to offer in the notch, or how its install is going; nil once
    /// answered or done.
    func apply(updatePrompt: UpdatePrompt?) {
        self.updatePrompt = updatePrompt
        for controller in controllers.values {
            controller.apply(updatePrompt: updatePrompt)
        }
    }

    /// Also given to `menuModel`, which has no controller to copy it from:
    /// the Detail panel draws the same session rows the notch does, and a row
    /// that takes you to its terminal in one place must do it in both.
    var onFocusSession: ((pid_t) -> Void)? {
        didSet { menuModel.onFocusSession = onFocusSession }
    }
    /// An ⌥-drag on any one panel settled at a new offset. Persisting it is
    /// Preferences' job, same division `apply(edge:)` already keeps.
    var onReposition: ((CGFloat) -> Void)?
    /// One "Sign in to …" item per provider that needs a browser session.
    var signInItems: [(title: String, action: () -> Void)] = []
    /// A move handle carried a notch to another edge. Persisting it is
    /// Preferences' job, the same division `onReposition` keeps.
    var onMoveToEdge: ((NotchEdge) -> Void)?

    /// What the fleet settled on, for tests that need to see panels come and
    /// go rather than take our word for it.
    var controllersForTesting: [NotchWindowController] { Array(controllers.values) }
    var controllersByDisplayKeyForTesting: [NSNumber: NotchWindowController] { controllers }

    init(scope: NotchScreenScope, edge: NotchEdge) {
        self.scope = scope
        self.edge = edge
    }

    /// Guards `apply(scope:)`/`apply(displayPreference:)` from reconciling
    /// before `show()` ever has: either one can otherwise build the fleet's
    /// first (and, for `.mainDisplay`, only) controller using whatever the
    /// app delegate has assigned to `onOpenSettings`/`onRefreshProvider`/etc.
    /// *so far* — nil, if either is called before that wiring runs — and
    /// `reconcile`'s own "keep the existing controller, just move it" fast
    /// path never revisits a controller's callbacks once made. A controller
    /// built with every action wired to nothing looks, from the screen,
    /// identical to a working one: it still opens, its rings still draw, and
    /// nothing about it says why every click does nothing.
    private var hasShown = false

    func show() {
        hasShown = true
        reconcile(screens: NSScreen.screens)
        NotificationCenter.default.publisher(
            for: NSApplication.didChangeScreenParametersNotification
        )
        .sink { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reconcile(screens: NSScreen.screens)
            }
        }
        .store(in: &cancellables)
    }

    func stop() {
        cancellables.removeAll()
        for id in controllers.keys {
            controllers[id]?.retire()
        }
        controllers.removeAll()
    }

    // MARK: - Settings

    func apply(scope: NotchScreenScope) {
        self.scope = scope
        guard hasShown else { return }
        reconcile(screens: NSScreen.screens)
    }

    func apply(edge: NotchEdge) {
        if self.edge != edge, var position = savedPosition {
            position.edge = edge
            position.fraction = 0.5
            savedPosition = position
        }
        self.edge = edge
        for controller in controllers.values {
            controller.apply(edge: edge)
        }
    }

    func apply(_ visibility: NotchVisibility) {
        self.visibility = visibility
        for controller in controllers.values {
            controller.apply(visibility)
        }
    }

    func apply(keepOpenWhileSessionActive: Bool) {
        keepsOpenWhileSessionActive = keepOpenWhileSessionActive
        let active = sessionActive
        for controller in controllers.values {
            controller.apply(sessionActive: active)
        }
    }

    /// Only `.mainDisplay` has a single, unassigned controller for this to
    /// mean anything to — reconciling picks it a screen using the new
    /// preference the same way it does on a screen-parameter change.
    func apply(displayPreference: DisplayPreference) {
        if self.displayPreference != displayPreference, var position = savedPosition {
            switch displayPreference {
            case .display(let id): position.displayID = id
            case .followActiveWindow: position.displayID = nil
            }
            savedPosition = position
            for controller in controllers.values { controller.restore(position: position) }
            onPositionCommitted?(position)
        }
        self.displayPreference = displayPreference
        guard hasShown else { return }
        reconcile(screens: NSScreen.screens)
    }

    /// Fanned to `models`, not to the controllers alone: `menuModel` is what
    /// the menu bar's menu and its Detail panel read, and a reset worded one
    /// way in the notch and another way in Detail is two answers to one
    /// setting. The same goes for every apply below that writes a *model*
    /// property rather than rebuilding a panel.
    func apply(resetTimeFormat: ResetTimeFormat) {
        self.resetTimeFormat = resetTimeFormat
        for model in models {
            model.resetTimeFormat = resetTimeFormat
        }
    }

    func apply(tooltipHeightMode: TooltipHeightMode) {
        self.tooltipHeightMode = tooltipHeightMode
        for controller in controllers.values {
            controller.apply(tooltipHeightMode: tooltipHeightMode)
        }
    }

    func apply(showsMoveHandle: Bool) {
        self.showsMoveHandle = showsMoveHandle
        for controller in controllers.values {
            controller.apply(showsMoveHandle: showsMoveHandle)
        }
    }

    func apply(showsSettingsHandle: Bool) {
        self.showsSettingsHandle = showsSettingsHandle
        for controller in controllers.values {
            controller.apply(showsSettingsHandle: showsSettingsHandle)
        }
    }

    func apply(autoHideMode: AutoHideMode) {
        self.autoHideMode = autoHideMode
        for controller in controllers.values {
            controller.apply(autoHideMode: autoHideMode)
        }
    }

    func apply(showsRemainingInNotch: Bool) {
        self.showsRemainingInNotch = showsRemainingInNotch
        // Straight onto the model: only figures and sweeps change, so the
        // window keeps its size and nothing relocates.
        for controller in controllers.values {
            controller.model.showsRemainingInNotch = showsRemainingInNotch
        }
    }

    func apply(shutRingsWhenSpent: Bool) {
        self.shutRingsWhenSpent = shutRingsWhenSpent
        // Straight onto the model: only ring colours change, so the
        // window keeps its size and nothing relocates.
        for controller in controllers.values {
            controller.model.shutRingsWhenSpent = shutRingsWhenSpent
        }
    }

    func apply(weeklyRingDashed: Bool) {
        self.weeklyRingDashed = weeklyRingDashed
        for model in models {
            model.weeklyRingDashed = weeklyRingDashed
        }
    }

    func apply(amountRingStyle: AmountRingStyle) {
        self.amountRingStyle = amountRingStyle
        for model in models {
            model.amountRingStyle = amountRingStyle
        }
    }

    func apply(hardwareNotchWings: Bool) {
        self.hardwareNotchWings = hardwareNotchWings
        for model in models { model.hardwareNotchWings = hardwareNotchWings }
        for controller in controllers.values { controller.relocate() }
    }

    func apply(foldsForFullScreen: Bool) {
        apply(autoHideMode: foldsForFullScreen ? .onFullscreen : .never)
    }

    func apply(weeklyRing: WeeklyRing) {
        self.weeklyRing = weeklyRing
        for model in models {
            model.weeklyRing = weeklyRing
        }
    }

    func apply(showsNotchReadings: Bool) {
        self.showsNotchReadings = showsNotchReadings
        for controller in controllers.values { controller.model.showsNotchReadings = showsNotchReadings }
    }

    func apply(weeklyReading: Bool) {
        self.weeklyReading = weeklyReading
        for controller in controllers.values { controller.model.weeklyReading = weeklyReading }
    }

    /// Fanned to `models` like the band limits below it, so the menu's cards
    /// and the notch's colour a bar by the same rule.
    func apply(colorTransitionStyle: ColorTransitionStyle) {
        self.colorTransitionStyle = colorTransitionStyle
        for model in models {
            model.colorTransitionStyle = colorTransitionStyle
        }
    }

    func apply(independentInnerRing: Bool, codeSwitchQuotaRatiosEnabled: Bool,
               dailyEstimateRingEnabled: Bool) {
        self.independentInnerRing = independentInnerRing
        self.codeSwitchQuotaRatiosEnabled = codeSwitchQuotaRatiosEnabled
        self.dailyEstimateRingEnabled = dailyEstimateRingEnabled
        for controller in controllers.values {
            controller.model.independentInnerRing = independentInnerRing
            controller.model.codeSwitchQuotaRatiosEnabled = codeSwitchQuotaRatiosEnabled
            controller.model.dailyEstimateRingEnabled = dailyEstimateRingEnabled
        }
    }

    /// The Watch and Critical thresholds from Appearance. One pair for every
    /// surface: the notch, and the Detail panel reading `menuModel`, colour a
    /// percentage by the same rule or they disagree about what is urgent.
    func apply(watchLimit: Double, criticalLimit: Double) {
        self.watchLimit = watchLimit
        self.criticalLimit = criticalLimit
        for model in models {
            model.watchLimit = watchLimit
            model.criticalLimit = criticalLimit
        }
    }

    func apply(busyIndicatorStyle: BusyIndicatorStyle) {
        self.busyIndicatorStyle = busyIndicatorStyle
        for controller in controllers.values {
            controller.model.busyIndicatorStyle = busyIndicatorStyle
        }
    }

    func apply(typographyScale: CGFloat) {
        self.typographyScale = typographyScale
        for controller in controllers.values {
            controller.model.typographyScale = typographyScale
        }
    }

    func apply(accentColor: AccentColorChoice) {
        self.accentColor = accentColor
        for model in models {
            model.accentColor = accentColor
        }
    }

    func apply(topAvoidanceAdjustment: CGFloat, ringEdgeAdjustment: CGFloat) {
        self.topAvoidanceAdjustment = CGFloat(Preferences.geometryValue(Double(topAvoidanceAdjustment), in: Preferences.topAvoidanceRange))
        self.ringEdgeAdjustment = CGFloat(Preferences.geometryValue(Double(ringEdgeAdjustment), in: Preferences.ringEdgeRange))
        for controller in controllers.values {
            controller.apply(topAvoidanceAdjustment: self.topAvoidanceAdjustment, ringEdgeAdjustment: self.ringEdgeAdjustment)
        }
    }

    func apply(collapsedSideWidth: CGFloat) {
        self.collapsedSideWidth = CGFloat(Preferences.normalizedCollapsedSideWidth(Double(collapsedSideWidth)))
        for controller in controllers.values {
            controller.apply(collapsedSideWidth: self.collapsedSideWidth)
        }
    }

    func previewGeometry(editing: Bool? = nil) {
        if let editing { isEditingGeometry = editing }
        for controller in controllers.values {
            controller.previewGeometry(editing: editing)
        }
    }

    func apply(collapsedHeightAdjustment: CGFloat) {
        self.collapsedHeightAdjustment = CGFloat(Preferences.geometryValue(
            Double(collapsedHeightAdjustment), in: Preferences.collapsedHeightRange))
        for controller in controllers.values {
            controller.apply(collapsedHeightAdjustment: self.collapsedHeightAdjustment)
        }
    }

    func apply(showsIdleNotch: Bool) {
        self.showsIdleNotch = showsIdleNotch
        for controller in controllers.values { controller.apply(showsIdleNotch: showsIdleNotch) }
    }

    func previewCollapsedGeometry(editing: Bool? = nil) {
        if let editing { isEditingCollapsedGeometry = editing }
        for controller in controllers.values {
            controller.previewCollapsedGeometry(editing: editing)
        }
    }

    func apply(notchHoverDelay: Double) {
        self.notchHoverDelay = Preferences.normalizedHoverDelay(notchHoverDelay)
        for controller in controllers.values {
            controller.apply(notchHoverDelay: self.notchHoverDelay)
        }
    }

    func apply(notchTriggerHeight: Int) {
        self.notchTriggerHeight = NotchTriggerHeight.clamp(notchTriggerHeight)
        for controller in controllers.values {
            controller.apply(notchTriggerHeight: self.notchTriggerHeight)
        }
    }

    func apply(surfaceStyle: NotchSurfaceStyle) {
        self.surfaceStyle = surfaceStyle
        for controller in controllers.values {
            controller.model.surfaceStyle = surfaceStyle
        }
    }

    func apply(deepSeekPricingEnabled: Bool) {
        self.deepSeekPricingEnabled = deepSeekPricingEnabled
        for model in models {
            model.deepSeekPricingEnabled = deepSeekPricingEnabled
        }
    }

    func apply(deepSeekPricingSchedule: DeepSeekPricing.Schedule) {
        self.deepSeekPricingSchedule = deepSeekPricingSchedule
        for model in models {
            model.deepSeekPricingSchedule = deepSeekPricingSchedule
        }
    }

    func apply(alongOffset: CGFloat) {
        self.alongOffset = alongOffset
        for controller in controllers.values {
            controller.apply(alongOffset: alongOffset)
        }
    }

    /// Through `controller.apply(size:)` rather than by setting the model
    /// directly, because the panel has to be rebuilt around the new size —
    /// the same division `apply(edge:)` keeps.
    func apply(scale: CGFloat) {
        self.scale = scale
        for controller in controllers.values {
            controller.apply(scale: scale)
        }
    }

    func restore(position: NotchPosition?) {
        savedPosition = position
        if let position {
            edge = position.edge
            displayPreference = position.displayID.map(DisplayPreference.display) ?? .followActiveWindow
        }
        for controller in controllers.values {
            controller.displayPreference = displayPreference
            controller.restore(position: position)
            controller.relocate()
        }
    }

    func setActivitySourceIDs(_ ids: [String: String]) {
        activitySourceIDs = ids
        for model in models { model.activitySourceIDs = ids }
    }

    // MARK: - Readings

    func setSnapshots(_ snapshots: [ProviderSnapshot], now: Date = Date()) {
        // A pure reorder (same rings, new order) glides: without the
        // animation the rings jump to their new places, which is what
        // enabling a sort looked like. Value changes ride unanimated, so a
        // poll that moves a number does not also move every ring.
        let oldIDs = self.snapshots.map(\.id)
        let newIDs = snapshots.map(\.id)
        let isReorder = oldIDs.count == newIDs.count
            && !oldIDs.isEmpty && Set(oldIDs) == Set(newIDs) && oldIDs != newIDs
        self.snapshots = snapshots
        recordBotActivity(source: .codeSwitch, busy: snapshots.contains {
            $0.linked.map { $0.provider.status == "active" && $0.provider.activeRequests > 0 } ?? false
        }, now: now)
        for model in models {
            if isReorder {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    model.updateSnapshots(snapshots)
                }
            } else {
                model.updateSnapshots(snapshots)
            }
            model.now = now
        }
    }

    func setThinkingModels(_ thinking: [String: Date], now: Date = Date()) {
        thinkingModels = thinking
        recordBotActivity(source: .ollama, busy: !thinking.isEmpty, latest: thinking.values.max(), now: now)
        for model in models {
            model.thinkingModels = thinking
        }
    }

    func setPerformances(_ measurements: [String: LocalModelPerformance],
                         source: String = NotchViewModel.ollamaSource) {
        performances[source] = measurements
        for model in models {
            model.updatePerformances(measurements, source: source)
        }
    }

    func setLocalActivities(_ activities: [String: LocalModelActivity],
                            source: String = LMStudioMetrics.providerID, now: Date = Date()) {
        localActivities[source] = activities
        // 机器人按运行时分别记录忙碌状态，避免一个运行时空闲时覆盖另一个。
        recordBotActivity(source: source == OMLXMetrics.providerID ? .omlx : .lmStudio, busy: !activities.isEmpty,
                          latest: activities.values.map(\.since).max(), now: now)
        let merged = mergedLocalActivities
        for model in models {
            model.localActivities = merged
        }
    }

    /// Cell ids carry their provider's prefix, so a plain union never lets one
    /// runtime's model shadow another's.
    private var mergedLocalActivities: [String: LocalModelActivity] {
        localActivities.values.reduce(into: [:]) { merged, activities in
            merged.merge(activities) { current, _ in current }
        }
    }

    func setLedger(_ ledger: LocalTokenLedger, source: String = LMStudioMetrics.providerID) {
        ledgers[source] = ledger
        for model in models {
            model.updateLedger(ledger, source: source)
        }
    }

    /// Opens every panel for a moment, because something happened — the same
    /// announcement on every display rather than only the one you happen to
    /// be looking at.
    @discardableResult
    func peek(for duration: TimeInterval, focusing pid: pid_t?, providerID: String? = nil, startedAt: Date? = nil) -> Bool {
        var displayed = false
        for controller in controllers.values {
            if controller.peek(for: duration, focusing: pid, providerID: providerID, startedAt: startedAt) {
                displayed = true
            }
        }
        return displayed
    }

    /// Shows a usage reset notification modal on every panel.
    /// Returns whether at least one notch had somewhere to show the card. With
    /// every notch hidden the alert would otherwise vanish without a trace.
    @discardableResult
    func showResetAlert(_ event: UsageResetEvent, duration: TimeInterval = 5.0) -> Bool {
        var shown = false
        for controller in controllers.values {
            shown = controller.showResetAlert(event, duration: duration) || shown
        }
        return shown
    }

    func setRefreshing(_ ids: Set<String>) {
        self.refreshing = ids
        for model in models {
            model.refreshing = ids
        }
    }

    func setSessions(providerID id: String, sessions live: [AgentSession]) {
        sessions[id] = live
        let now = Date()
        menuModel.sessions[id] = live
        menuModel.now = now
        for controller in controllers.values {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                controller.model.sessions[id] = live
            }
            controller.model.now = now
        }
        let active = sessionActive
        for controller in controllers.values {
            controller.apply(sessionActive: active)
        }
    }

    func setSessions(_ sessions: [String: [AgentSession]]) {
        self.sessions = sessions
        for model in models {
            model.sessions = sessions
            model.now = Date()
        }
    }

    // MARK: - Reconciliation

    /// Which notch a screen is, stable across polls while it stays connected.
    ///
    /// Every real display reports an `NSScreenNumber`; the fallback derives one
    /// from the origin so a screen without a number still gets a notch rather
    /// than none — at worst it is re-created when it moves.
    ///
    /// Nonisolated: pure computation on its argument, safe to call from anywhere.
    nonisolated static func key(for screen: NSScreen) -> NSNumber {
        if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return number
        }
        let origin = screen.frame.origin
        return NSNumber(value: Int(origin.x) * 31 + Int(origin.y))
    }

    /// Pure, so the add/remove maths can be tested without any displays: which
    /// keys to retire and which to create, in a stable order.
    ///
    /// Nonisolated: pure computation on its arguments, safe to call from anywhere.
    nonisolated static func planReconciliation(
        current: Set<NSNumber>, desired: [NSNumber]
    ) -> (remove: [NSNumber], add: [NSNumber]) {
        let want = Set(desired)
        let remove = current.subtracting(want).sorted { $0.intValue < $1.intValue }
        var seen = Set<NSNumber>()
        let add = desired.filter { want.contains($0) && !current.contains($0) && seen.insert($0).inserted }
        return (remove, add)
    }

    /// Exposed so a test can drive the fleet against the real screen list.
    func reconcileForTesting() {
        reconcile(screens: NSScreen.screens)
    }

    func reconcileForTesting(screens: [NSScreen]) {
        reconcile(screens: screens)
    }

    private func reconcile(screens: [NSScreen]) {
        let desired: [NSScreen]
        switch scope {
        case .mainDisplay:
            desired = NotchGeometry.preferredScreen(from: screens, preference: displayPreference).map { [$0] } ?? []
        case .allDisplays:
            desired = screens
        }
        let keys = desired.map(Self.key)
        // Screen numbers are unique per display; if they ever are not, fall
        // back to a single notch rather than keying two panels as one.
        guard Set(keys).count == keys.count else {
            for id in controllers.keys {
                controllers[id]?.retire()
            }
            controllers.removeAll()
            if let main = NotchGeometry.preferredScreen(from: screens, preference: displayPreference) {
                controllers[Self.key(for: main)] = makeController(on: main)
            }
            return
        }
        // The common case — one notch following the menu-bar screen — keeps
        // its controller and moves it, the way a single panel always did,
        // instead of tearing a panel down and building another.
        if scope == .mainDisplay, controllers.count == 1,
           !desired.isEmpty, let controller = controllers.values.first {
            controller.assignedScreen = nil
            controller.displayPreference = displayPreference
            controller.relocate()
            return
        }
        let plan = Self.planReconciliation(current: Set(controllers.keys), desired: keys)
        let additions = Set(plan.add)
        let removals = Set(plan.remove)
        for (screen, id) in zip(desired, keys)
        where !additions.contains(id) && !removals.contains(id) {
            guard let controller = controllers[id] else { continue }
            controller.displayPreference = displayPreference
            controller.assignedScreen = screen
            controller.relocate(on: screen)
        }
        for id in plan.remove {
            controllers[id]?.retire()
            controllers[id] = nil
        }
        for (screen, id) in zip(desired, keys) {
            controllers[id]?.assignedScreen = scope == .allDisplays ? screen : nil
        }
        for (screen, id) in zip(desired, keys) where plan.add.contains(id) {
            controllers[id] = makeController(on: screen)
        }
    }

    /// A controller that starts where every other one already is: same edge,
    /// same readings, same open state — a display plugged in at noon must not
    /// open on empty rings.
    private func makeController(on screen: NSScreen) -> NotchWindowController {
        let controller = NotchWindowController()
        controller.assignedScreen = scope == .allDisplays ? screen : nil
        controller.displayPreference = displayPreference
        controller.autoHideMode = autoHideMode
        controller.model.edge = edge
        controller.restore(position: savedPosition)
        controller.model.activitySourceIDs = activitySourceIDs
        controller.onPositionCommitted = { [weak self] position in
            guard let self else { return }
            self.restore(position: position)
            self.onPositionCommitted?(position)
        }
        controller.model.alongOffset = alongOffset
        // Set before `show()`, so a display plugged in later builds its panel
        // at the current size rather than at medium and resizing a beat later.
        controller.model.sizeScale = scale
        controller.model.topAvoidanceAdjustment = topAvoidanceAdjustment
        controller.model.ringEdgeAdjustment = ringEdgeAdjustment
        controller.model.collapsedSideWidth = collapsedSideWidth
        controller.model.collapsedHeightAdjustment = collapsedHeightAdjustment
        controller.model.showsIdleNotch = showsIdleNotch
        controller.model.resetTimeFormat = resetTimeFormat
        controller.model.botAppearances = botAppearances
        controller.model.idleBotAppearance = idleBotAppearance
        controller.model.botLastActivity = botLastActivity
        controller.model.botGloballyBusy = botGloballyBusy
        controller.model.tooltipHeightMode = tooltipHeightMode
        controller.model.accentColor = accentColor
        controller.model.notchTriggerHeight = notchTriggerHeight
        controller.apply(notchHoverDelay: notchHoverDelay)
        controller.model.weeklyRing = weeklyRing
        controller.model.hardwareNotchWings = hardwareNotchWings
        controller.model.showsNotchReadings = showsNotchReadings
        controller.model.weeklyReading = weeklyReading
        controller.model.independentInnerRing = independentInnerRing
        controller.model.dailyEstimateRingEnabled = dailyEstimateRingEnabled
        controller.model.codeSwitchQuotaRatiosEnabled = codeSwitchQuotaRatiosEnabled
        controller.model.watchLimit = watchLimit
        controller.model.criticalLimit = criticalLimit
        controller.model.colorTransitionStyle = colorTransitionStyle
        controller.model.busyIndicatorStyle = busyIndicatorStyle
        controller.model.typographyScale = typographyScale
        controller.model.weeklyRingDashed = weeklyRingDashed
        controller.model.amountRingStyle = amountRingStyle
        controller.model.showsMoveHandle = showsMoveHandle
        controller.model.showsSettingsHandle = showsSettingsHandle
        controller.model.showsRemainingInNotch = showsRemainingInNotch
        controller.model.shutRingsWhenSpent = shutRingsWhenSpent
        controller.model.surfaceStyle = surfaceStyle
        controller.model.deepSeekPricingEnabled = deepSeekPricingEnabled
        controller.model.deepSeekPricingSchedule = deepSeekPricingSchedule
        controller.onRefresh = onRefresh
        controller.onLook = { [weak self] in self?.onLook?() }
        controller.onRefreshProvider = onRefreshProvider
        controller.onOpenSettings = onOpenSettings
        controller.onToggleKeepOpen = onToggleKeepOpen
        controller.model.onOpenSettings = onOpenSettings
        controller.model.onFocusSession = onFocusSession
        controller.model.onUpdateChoice = { [weak self] in self?.onUpdateChoice?($0) }
        controller.apply(updatePrompt: updatePrompt)
        controller.model.updatePending = updatePending
        controller.onReposition = onReposition
        controller.onMoveToEdge = onMoveToEdge
        controller.signInItems = signInItems
        controller.model.updateSnapshots(snapshots)
        controller.model.thinkingModels = thinkingModels
        controller.model.localActivities = mergedLocalActivities
        controller.model.setLocalMetricsEnabled(localMetricsEnabled)
        for (source, measurements) in performances {
            controller.model.updatePerformances(measurements, source: source)
        }
        for (source, ledger) in ledgers {
            controller.model.updateLedger(ledger, source: source)
        }
        controller.model.refreshing = refreshing
        controller.model.sessions = sessions
        controller.model.now = Date()
        controller.apply(sessionActive: sessionActive)
        controller.show()
        controller.apply(visibility)
        if isEditingGeometry { controller.previewGeometry(editing: true) }
        if isEditingCollapsedGeometry { controller.previewCollapsedGeometry(editing: true) }
        return controller
    }
}
