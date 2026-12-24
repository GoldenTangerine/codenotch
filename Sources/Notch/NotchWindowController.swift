/**
 @name: 显示栏窗口控制器
 @Descripttion: 管理显示栏定位和鼠标键盘交互。
 @version: 1.0.0
 @Author: sm
 @Date: 2026-09-08 14:12:37
 @LastEditTime: 2026-09-08 14:12:37
 @FilePath: Sources/Notch/NotchWindowController.swift
 */
import AppKit
import SwiftUI
import Combine

@MainActor
final class NotchWindowController {
    let model = NotchViewModel()
    var displayPreference: DisplayPreference = .followActiveWindow

    /// The panel's content view, so a test can check what SwiftUI is and is not
    /// allowed to reach.
    var panelContentViewForTesting: NSView? { panel?.contentView }

    /// What AppKit settled on, for tests that need to see the panel move and
    /// fade rather than take our word for it.
    var panelFrameForTesting: CGRect? { panel?.frame }
    var panelAlphaForTesting: CGFloat { panel?.alphaValue ?? 0 }
    /// Whether the panel is answering AppKit's private active-appearance
    /// question with yes — see `NotchPanel.claimsActiveAppearance`.
    var panelClaimsActiveAppearanceForTesting: Bool { panel?.claimsActiveAppearance ?? false }

    /// Hooked up by the app delegate; drives the menu's "Refresh now".
    var onRefresh: (() -> Void)?
    var onLook: (() -> Void)?
    /// One "Sign in to …" item per provider that needs a browser session.
    var signInItems: [(title: String, action: () -> Void)] = []
    /// Driven by the notch's own chrome.

    /// Refetch a single provider, asked for by clicking its ring.
    var onRefreshProvider: ((String) async -> Void)?
    /// Open the settings window, asked for by clicking the handle.
    var onOpenSettings: (() -> Void)?
    var onToggleKeepOpen: (() -> Void)?
    var onPositionCommitted: ((NotchPosition) -> Void)?
    private(set) var savedPosition: NotchPosition?
    private var previewPosition: NotchPosition?
    private var editOriginalEdge: NotchEdge = .right
    private var editWasExpanded = false
    private weak var previousKeyWindow: NSWindow?
    private var previousApplication: NSRunningApplication?
    private var dragStart: CGPoint?
    /// 抓取点：条身内记半长比例，手柄上记离手柄的距离，拖动中按当前条身还原，合并或离开实体刘海时手柄仍停在鼠标下。
    private struct DragGrab { var share: CGFloat = 0; var beyond: CGFloat = 0 }
    private var dragGrab = DragGrab()
    private var didDrag = false
    private var accumulatedScroll: CGFloat = 0

    private var activePosition: NotchPosition {
        previewPosition ?? savedPosition ?? NotchPosition(edge: model.edge)
    }

    private var selectedScreen: NSScreen? {
        if let previewPosition { return NSScreen.notchScreen(for: previewPosition) }
        if let assignedScreen, NSScreen.screens.contains(where: { $0 === assignedScreen }) {
            return assignedScreen
        }
        if savedPosition?.displayID == nil {
            return NotchGeometry.preferredScreen(from: NSScreen.screens, preference: displayPreference)
        }
        return NSScreen.notchScreen(for: activePosition)
    }

    func restore(position: NotchPosition?) {
        savedPosition = position
        if let position { model.edge = position.edge }
    }
    /// An ⌥-drag on the pill settled at a new `model.alongOffset`. The
    /// controller only holds the live value; persisting it per edge is
    /// Preferences' job, the same division `apply(edge:)` already keeps.
    var onReposition: ((CGFloat) -> Void)?
    /// A move settled on a new edge. The fleet owns writing that to
    /// preferences, for the same reason it owns `onReposition`.
    var onMoveToEdge: ((NotchEdge) -> Void)?

    private var panel: NotchPanel?
    private var hostingView: NotchHostingView<NotchRootView>?
    private let mouseLocation: () -> CGPoint
    private let scheduleInteractionWork: (TimeInterval, DispatchWorkItem) -> Void

    init(panel: NotchPanel? = nil, mouseLocation: @escaping () -> CGPoint = { NSEvent.mouseLocation },
         scheduleInteractionWork: @escaping (TimeInterval, DispatchWorkItem) -> Void = { delay, work in
             DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
         }) {
        self.panel = panel
        self.mouseLocation = mouseLocation
        self.scheduleInteractionWork = scheduleInteractionWork
        panel?.onPointerEvent = { [weak self] in self?.cursorMoved() }
    }

    /// The display this notch belongs to. Nil follows the menu-bar screen,
    /// which is what a single-controller setup did before the fleet existed —
    /// so leaving it unset changes nothing.
    var assignedScreen: NSScreen?
    private var cancellables = Set<AnyCancellable>()
    private var mouseMonitors: [Any] = []
    private var clearHoverWork: DispatchWorkItem?
    private var clockTimer: Timer?
    private var cursorTimer: Timer?
    private var collapsedActivitySleeping = false
    var isPreviewingCollapsedGeometry: Bool { model.isPreviewingCollapsedGeometry }
    private var isEditingCollapsedGeometry = false
    private var collapsedPreviewWork: DispatchWorkItem?

    private func updateCollapsedActivity() {
        if isPreviewingCollapsedGeometry && !model.canShowCollapsedSummary { endCollapsedPreview() }
        let visible = !collapsedActivitySleeping && panel?.isVisible == true
            && panel?.occlusionState.contains(.visible) == true
        model.updateCollapsedRotation(at: Date(), visible: visible)
    }
    private var hoverDelay: TimeInterval = 0
    private var unfoldWork: DispatchWorkItem?
    private var hoverDelayElapsed = false

    private func cancelPendingUnfold() {
        unfoldWork?.cancel()
        unfoldWork = nil
        hoverDelayElapsed = false
    }

    func apply(notchHoverDelay: Double) {
        hoverDelay = Preferences.normalizedHoverDelay(notchHoverDelay)
        cancelPendingUnfold()
        cursorMoved()
    }
    /// Full-screen state on its own, slower beat. See `startWatchingFullScreen`.
    private var fullScreenTimer: Timer?
    private var fullScreenFollowUp: DispatchWorkItem?
    static let fullScreenPollInterval: TimeInterval = 2

    /// Hover in is quick; hover out waits, because the pointer has to cross the
    /// gap between the notch and the card without the card vanishing under it.
    private let hoverGrace: TimeInterval = 0.25
    /// Longer than the hover grace: folding shut is a bigger movement than
    /// dismissing a tooltip, and doing it the instant the pointer strays feels
    /// twitchy rather than responsive.
    private let foldGrace: TimeInterval = 0.45
    private var foldWork: DispatchWorkItem?
    /// Folds the notch again after a peek, when nothing else is holding it open.
    private var peekWork: DispatchWorkItem?
    /// The session a peek is currently offering, and how long the offer lasts.
    ///
    /// A click on the open notch normally pins it or refetches a ring; while
    /// this is set and unexpired it jumps to the session instead. The expiry is
    /// what keeps the two apart — without it, the *next* click on the notch,
    /// minutes later and about something else, would still be raising a
    /// terminal window.
    private var pendingFocus: (pid: pid_t, until: Date, started: Double)?
    /// When the current peek's five seconds are up.
    ///
    /// The hover fold has to be told to leave it alone until then. Without
    /// this the cursor poll — which runs every 0.3s and asks "is the pointer on
    /// the notch?", to which the answer during a peek is almost always no —
    /// scheduled a fold immediately, and the notch opened and shut inside a
    /// second. A peek is not the pointer arriving, so the pointer leaving is
    /// not what should end it.
    private var peekUntil: Date?
    private var isEditingGeometry = false
    private var expandedPreviewWork: DispatchWorkItem?
    /// The standing visibility choice, so a peek never overrides Hidden.
    private var visibility: NotchVisibility = .onHover
    /// Set by the fleet: "Keep open while a session is active" is on and some
    /// session is busy or waiting. Kept apart from `isPinned` so a session
    /// ending never undoes a "Keep open" made by hand.
    private var sessionActive = false
    /// Only "Show on hover" honours it; the other two modes already decide.
    private var holdsForSession: Bool { sessionActive && visibility == .onHover }
    /// Whether we have pushed the pointing hand onto the cursor stack.
    private(set) var isPointing = false
    /// Option-drag moves the whole notch under the pointer. Hovering rings
    /// while that happens is accidental — the pointer necessarily crosses
    /// them as the panel follows it — so cursor tracking is suspended until
    /// the drag ends.
    private var isOptionDragging = false

    /// Determines whether a full-screen application window is active on this notch's display.
    /// Default implementation queries WindowServer and NSWorkspace; overridable for testing.
    lazy var isFullScreenActive: () -> Bool = { [weak self] in
        self?.fullScreenReading() ?? false
    }

    /// The last answer from WindowServer, and when it was asked.
    ///
    /// `cursorMoved` runs for every mouse event anywhere on screen, and the
    /// question behind this is `CGWindowListCopyWindowInfo` — a copy of every
    /// window's description. Asked afresh on each event it was nearly all of
    /// the app's CPU while the pointer moved. A reading younger than the
    /// cursor poll is as good as a new one: the poll would not have noticed
    /// the change any sooner. A space or app switch drops it, so those
    /// still answer at once.
    private var lastFullScreenReading: (at: Date, screen: NSScreen?, value: Bool)?
    static let fullScreenReadingLifetime: TimeInterval = fullScreenPollInterval

    private func fullScreenReading() -> Bool {
        let screen = currentScreen()
        let now = Date()
        if let last = lastFullScreenReading,
           last.screen === screen,
           now.timeIntervalSince(last.at) < Self.fullScreenReadingLifetime {
            return last.value
        }
        let value = FullScreenDetector.isFullScreenAppFrontmost(on: screen)
        lastFullScreenReading = (now, screen, value)
        return value
    }

    /// Determines whether an active application window overlaps this notch's frame on the screen edge.
    /// Default implementation queries WindowServer and NSWorkspace; overridable for testing.
    lazy var isWindowOverlapActive: () -> Bool = { [weak self] in
        guard let self, let panel = self.panel else { return false }
        let screen = self.currentScreen()
        let primaryHeight = NSScreen.screens.first?.frame.height ?? (screen?.frame.height ?? 0)
        let bounds = self.expandedNotchScreenBounds(primaryScreenHeight: primaryHeight)
        return FullScreenDetector.isWindowOverlapping(notchBounds: bounds, on: screen)
    }

    /// When the notch folds away automatically.
    var autoHideMode: AutoHideMode = .onFullscreen

    /// Whether a frontmost full-screen app may fold the notch at all.
    /// Backward-compatible proxy for `autoHideMode`.
    var foldsForFullScreen: Bool {
        get { autoHideMode != .never }
        set { autoHideMode = newValue ? .onFullscreen : .never }
    }

    /// Whether the notch should fold away for the currently active app or window.
    var shouldFoldForActiveAppOrWindow: Bool {
        switch autoHideMode {
        case .never:
            return false
        case .onFullscreen:
            return isFullScreenActive()
        case .onOverlap:
            return isFullScreenActive() || isWindowOverlapActive()
        }
    }

    /// The expanded notch body rect in panel coordinates.
    var expandedNotchRect: CGRect {
        let depth = NotchLayout.bodyDepth(for: model.edge) * model.sizeScale
        return placement.rect(
            along: model.slack,
            across: 0,
            length: model.shapeLength * model.sizeScale,
            depth: depth
        )
    }

    /// The bounding rect of the expanded notch on the screen edge, in CoreGraphics coordinates
    /// (origin at top-left of primary display).
    func expandedNotchScreenBounds(primaryScreenHeight: CGFloat) -> CGRect {
        guard let panel else { return .zero }
        let rect = expandedNotchRect
        let panelCGY = primaryScreenHeight - panel.frame.maxY
        return CGRect(
            x: panel.frame.minX + rect.minX,
            y: panelCGY + rect.minY,
            width: rect.width,
            height: rect.height
        )
    }

    /// When a full-screen app or overlapping window is active on the current space, auto-folds the notch.
    /// When returning to a non-overlapping desktop space with `isAlwaysOn`, restores the unfolded state.
    func handleActiveSpaceOrAppChange() {
        guard !isPreviewingCollapsedGeometry else { return }
        if shouldFoldForActiveAppOrWindow {
            if let panel {
                let local = localCursor(in: panel.frame)
                let overTooltip = model.hoveredIndex
                    .flatMap(tooltipRect(index:))
                    .map { model.isExpanded && $0.contains(local) } ?? false
                if isInLiveRegion(local) || overTooltip {
                    return
                }
            }
            foldForFullScreen()
        } else if (model.isAlwaysOn || model.isPinned || holdsForSession) && !model.isExpanded {
            withAnimation(NotchMotion.unfold) {
                model.isExpanded = true
            }
            updateInteractiveRects()
        }
    }

    /// Immediately folds the notch and clears pending hover timers when a full-screen app takes focus.
    func foldForFullScreen() {
        cancelPendingUnfold()
        if let peekUntil, peekUntil > Date() { return }
        foldWork?.cancel()
        foldWork = nil
        guard model.isExpanded else { return }
        withAnimation(NotchMotion.fold) {
            model.isExpanded = false
            model.hoveredIndex = nil
        }
        setPointing(false)
        updateInteractiveRects()
    }

    /// Re-evaluated on the spot rather than on the next cursor poll, so the
    /// notch answers the setting in the same beat.
    func apply(autoHideMode: AutoHideMode) {
        self.autoHideMode = autoHideMode
        if autoHideMode == .never {
            foldWork?.cancel()
            foldWork = nil
        }
        handleActiveSpaceOrAppChange()
    }

    /// Re-evaluated on the spot rather than on the next cursor poll, so the
    /// notch answers the setting in the same beat: switched off under a
    /// frontmost full-screen app, an always-on notch comes straight back.
    func apply(foldsForFullScreen: Bool) {
        apply(autoHideMode: foldsForFullScreen ? .onFullscreen : .never)
    }

    func show() {
        model.onTooltipHeightChange = { [weak self] in
            self?.relocate()
            self?.updateInteractiveRects()
        }
        // Before the first relocate: whether the notch floats clear of the
        // bezel, and so how deep the panel is, depends on it.
        model.reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        relocate()
        panel?.onPointerEvent = { [weak self] in self?.cursorMoved() }
        startWatchingCursor()
        startWatchingFullScreen()
        startClock()

        NotificationCenter.default.publisher(
            for: NSApplication.didChangeScreenParametersNotification
        )
        .sink { [weak self] _ in
            MainActor.assumeIsolated {
                self?.finishPositionEditing(commit: false)
                self?.relocate()
            }
        }
        .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
            .sink { [weak self] _ in self?.finishPositionEditing(commit: false, restoreFocus: false) }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)
            .sink { [weak self] notification in
                guard let self, notification.object as? NSWindow === self.panel else { return }
                self.finishPositionEditing(commit: false, restoreFocus: false)
            }
            .store(in: &cancellables)
        // The keyboard going elsewhere (a click in another app) ends any
        // typing in the card, whatever the field's focus state last said.
        NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)
            .sink { [weak self] note in
                MainActor.assumeIsolated {
                    guard let self, let panel = self.panel, (note.object as? NSWindow) === panel else { return }
                    if TodoStore.shared.editing { TodoStore.shared.editing = false }
                }
            }
            .store(in: &cancellables)

        // While a tasks field is being typed in the card holds still; once it
        // is done the pointer decides again, and the keyboard goes back.
        TodoStore.shared.$editing
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] editing in
                MainActor.assumeIsolated {
                    guard let self, !editing else { return }
                    self.panel?.makeFirstResponder(nil)
                    self.cursorMoved()
                }
            }
            .store(in: &cancellables)

        // The tasks card changes shape on its own: "@" opens a list of
        // projects under the field, a tab has more rows, a focus block starts
        // or stops. None of that goes through the snapshots, so the panel is
        // re-measured here and the view told to draw again.
        Publishers.Merge4(
            TodoStore.shared.$layoutTick.map { _ in () }.eraseToAnyPublisher(),
            TodoStore.shared.$tab.map { _ in () }.eraseToAnyPublisher(),
            FocusStore.shared.$taskID.map { _ in () }.eraseToAnyPublisher(),
            FocusStore.shared.$isRunning.map { _ in () }.eraseToAnyPublisher())
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.model.objectWillChange.send()
                self.relocate()
                self.updateInteractiveRects()
            }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter.publisher(
            for: NSWorkspace.activeSpaceDidChangeNotification
        )
        .sink { [weak self] _ in
            MainActor.assumeIsolated { self?.fullScreenMayHaveChanged() }
        }
        .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter.publisher(
            for: NSWorkspace.didActivateApplicationNotification
        )
        .sink { [weak self] _ in
            MainActor.assumeIsolated { self?.fullScreenMayHaveChanged() }
        }
        .store(in: &cancellables)

        model.$hoveredIndex
            .receive(on: RunLoop.main)
            .sink { [weak self] index in
                MainActor.assumeIsolated {
                    self?.updateInteractiveRects()
                    if index != nil { self?.onLook?() }
                }
            }
            .store(in: &cancellables)

        // 活动来源不止会话；在 willSet 之后统一读取本地模型、联动请求和供应商列表。
        Publishers.MergeMany([
            model.$snapshots.map { _ in () }.eraseToAnyPublisher(),
            model.$sessions.map { _ in () }.eraseToAnyPublisher(),
            model.$thinkingModels.map { _ in () }.eraseToAnyPublisher(),
            model.$localActivities.map { _ in () }.eraseToAnyPublisher(),
            model.$activitySourceIDs.map { _ in () }.eraseToAnyPublisher(),
            model.$isExpanded.removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            model.$hardwareNotch.removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            model.$collapsedSideWidth.removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            model.$collapsedHeightAdjustment.removeDuplicates().map { _ in () }.eraseToAnyPublisher()
        ])
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateCollapsedActivity()
                if self?.model.hardwareNotchWings == true { self?.relocate() }
                self?.updateInteractiveRects()
            }
            .store(in: &cancellables)

        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            NSWorkspace.shared.notificationCenter.publisher(for: name)
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in
                    self?.collapsedActivitySleeping = name == NSWorkspace.willSleepNotification
                        || name == NSWorkspace.screensDidSleepNotification
                    self?.updateCollapsedActivity()
                }
                .store(in: &cancellables)
        }
        NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self, notification.object as? NSWindow === self.panel else { return }
                self.updateCollapsedActivity()
            }
            .store(in: &cancellables)

        model.$activeResetAlert
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.updateInteractiveRects() }
            }
            .store(in: &cancellables)

        model.$activeResetAlert
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.updateInteractiveRects() }
            }
            .store(in: &cancellables)

        // A model can gain speed rows without changing the cell count. Read
        // after Published's willSet so sizing sees the new card contents too.
        model.$snapshots
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.relocate() }
            .store(in: &cancellables)

        model.$independentInnerRing.combineLatest(model.$codeSwitchQuotaRatiosEnabled)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.relocate()
                self?.startClock()
            }
            .store(in: &cancellables)

        // No `receive(on:)`: the appearance has to be on the window before the
        // next draw, or the frame's hexes and the glass would be resolved
        // against the appearance the panel is about to stop having.
        model.$surfaceStyle
            .removeDuplicates()
            .sink { [weak self] style in
                MainActor.assumeIsolated { self?.applyPanelStyle(style) }
            }
            .store(in: &cancellables)

        // The dock style floats the notch clear of the bezel and drops the
        // handles' room, so the panel's size follows the style too. After
        // Published's willSet, unlike the sink above, so sizing sees the new one.
        model.$surfaceStyle
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.relocate() }
            .store(in: &cancellables)

        // 拖动、恢复位置和编辑提交都会直接改边；Dock 只在非顶部边悬浮，换边后同步面板外观。
        model.$edge
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.applyPanelStyle() }
            .store(in: &cancellables)

        // Reduce transparency resolves the glass styles to the solid one, so
        // turning it on or off in System Settings changes what the panel's
        // appearance has to be, and whether the dock style floats at all.
        // Nothing else republishes that: the style the model holds has not
        // changed.
        NSWorkspace.shared.notificationCenter.publisher(
            for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification
        )
        .sink { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.model.reduceTransparency =
                    NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
                self.applyPanelStyle()
                self.relocate()
            }
        }
        .store(in: &cancellables)
    }

    /// The single place panel-level style is applied: the appearance, and
    /// whether the panel claims active appearance so the dock style's slab is
    /// clear glass rather than frost. Called wherever `model.floats` can
    /// change — the style, Reduce transparency, the edge — and when the panel
    /// is made.
    ///
    /// `style` is for the style sink alone, which runs in Published's willSet
    /// while the model still holds the old style; this then works out what
    /// `NotchViewModel.drawnSurfaceStyle` is about to be.
    private func applyPanelStyle(_ style: NotchSurfaceStyle? = nil) {
        guard let panel else { return }
        let drawn = style.map {
            model.reduceTransparency ? .solid : $0.resolved(on: model.edge).effective
        } ?? model.drawnSurfaceStyle
        panel.appearance = drawn.panelAppearance(reduceTransparency: model.reduceTransparency)
        let claims = drawn.isDock
        guard panel.claimsActiveAppearance != claims else { return }
        panel.claimsActiveAppearance = claims
        // AppKit asks `_hasActiveAppearance` when it next resolves the views'
        // state, not when the answer changes; there is no public way to tell
        // it the answer did, so the views are marked dirty to make it ask.
        panel.contentView?.needsDisplay = true
        hostingView?.needsDisplay = true
    }

    func stop() {
        endCollapsedPreview(restore: false)
        model.updateCollapsedRotation(at: Date(), visible: false)
        model.collapsedPlayback.retainProviders([])
        cancelPendingUnfold()
        isEditingGeometry = false
        expandedPreviewWork?.cancel()
        expandedPreviewWork = nil
        model.isPreviewingExpandedGeometry = false
        pendingRelocate?.cancel()
        pendingRelocate = nil
        finishPositionEditing(commit: false)
        setPointing(false)
        panel?.onPointerEvent = nil
        hostingView?.pointingRects = []
        peekUntil = nil
        peekWork?.cancel()
        foldWork?.cancel()
        cursorTimer?.invalidate()
        cursorTimer = nil
        fullScreenTimer?.invalidate()
        fullScreenTimer = nil
        fullScreenFollowUp?.cancel()
        fullScreenFollowUp = nil
        clockTimer?.invalidate()
        mouseMonitors.forEach(NSEvent.removeMonitor)
        mouseMonitors.removeAll()
        cancellables.removeAll()
    }

    // MARK: - Placement

    /// The screen this notch lives on: its assigned display while that display
    /// is still connected, the menu-bar screen otherwise — so unplugging the
    /// display never strands the panel on a screen that no longer exists.
    /// Assigned first — the fleet has already picked this display for this
    /// controller, which is the whole point of there being more than one
    /// controller. `displayPreference` only comes into play once nothing has
    /// been assigned, which is the single-controller case `.mainDisplay`
    /// scope leaves it in.
    func currentScreen() -> NSScreen? {
        currentScreen(in: NSScreen.screens)
    }

    func currentScreen(in screens: [NSScreen]) -> NSScreen? {
        if let previewPosition { return NSScreen.notchScreen(for: previewPosition) }
        if let assigned = assignedScreen,
           screens.contains(where: { $0 === assigned }) {
            return assigned
        }
        return selectedScreen
    }

    func relocate(cellCount: Int? = nil) {
        guard let screen = currentScreen() else { cancelPendingUnfold(); return }
        relocate(on: screen, cellCount: cellCount)
    }

    func relocate(on screen: NSScreen, cellCount: Int? = nil) {
        model.adopt(screen: screen, joinsHardware: activePosition.joinsHardware)
        let size = model.panelSize(cellCount: cellCount ?? model.snapshots.count)
        let leadingExtent = model.showsMoveHandle ? model.leadingExtent * model.sizeScale : 0
        let trailingExtent = model.trailingExtent * model.sizeScale
        let frame: CGRect
        if model.usesHardwareWings {
            frame = CGRect(x: screen.frame.midX - size.width / 2,
                           y: screen.frame.maxY - size.height, width: size.width, height: size.height)
            model.positionedLeading = nil
            model.tooltipAlongBounds = nil
        } else if previewPosition != nil || savedPosition != nil {
            let layout = activePosition.layout(on: screen, panelSize: size,
                shapeLength: model.shapeLength(cellCount: cellCount ?? model.snapshots.count) * model.sizeScale,
                endClearance: trailingExtent, startClearance: leadingExtent)
            frame = layout.frame
            model.positionedLeading = layout.leading
            let usable = screen.visibleFrame
            let lower = model.edge.isVertical ? max(0, frame.maxY - usable.maxY) : max(0, usable.minX - frame.minX)
            let upper = model.edge.isVertical ? min(frame.height, frame.maxY - usable.minY) : min(frame.width, usable.maxX - frame.minX)
            model.tooltipAlongBounds = lower...max(lower, upper)
        } else if model.tooltipHeightMode == .full, model.edge.isVertical {
            let count = cellCount ?? model.snapshots.count
            let standardSize = model.standardPanelSize(cellCount: count)
            let standardSlack = (standardSize.height - model.shapeLength(cellCount: count) * model.sizeScale) / 2
            let standardFrame = NotchGeometry.panelFrame(for: screen, panelSize: standardSize,
                edge: model.edge, alongOffset: model.alongOffset, slack: standardSlack,
                trailingExtent: trailingExtent, leadingExtent: leadingExtent)
            let layout = TooltipSizing.sidePanelLayout(usable: screen.visibleFrame,
                standardFrame: standardFrame, standardSlack: standardSlack, size: size,
                shapeLength: model.shapeLength(cellCount: count) * model.sizeScale,
                leadingExtent: leadingExtent, trailingExtent: trailingExtent)
            frame = layout.frame
            model.positionedLeading = layout.leading
        } else {
            frame = NotchGeometry.panelFrame(for: screen, panelSize: size, edge: model.edge,
                alongOffset: model.alongOffset, slack: model.slack(cellCount: cellCount ?? model.snapshots.count),
                trailingExtent: trailingExtent, leadingExtent: leadingExtent)
            model.positionedLeading = nil
            model.tooltipAlongBounds = nil
        }
        if model.tooltipHeightMode == .full {
            let usable = screen.visibleFrame.insetBy(dx: TooltipSizing.screenMargin, dy: TooltipSizing.screenMargin)
            let lower = model.edge.isVertical ? max(0, frame.maxY - usable.maxY) : max(0, usable.minX - frame.minX)
            let upper = model.edge.isVertical ? min(frame.height, frame.maxY - usable.minY) : min(frame.width, usable.maxX - frame.minX)
            model.tooltipAlongBounds = lower...max(lower, upper)
        }

        if let panel {
            panel.setFrame(frame, display: true)
        } else {
            let panel = NotchPanel(contentRect: frame)
            // Held at once so its style is on it before SwiftUI first draws.
            self.panel = panel
            applyPanelStyle()
            let hosting = NotchHostingView(rootView: NotchRootView(model: model))
            panel.contextMenuProvider = { [weak self] in self?.contextMenu() }
            panel.onClick = { [weak self] point in self?.handleClick(at: point) }
            panel.onDoubleClick = { [weak self] point in self?.handleDoubleClick(at: point) }
            panel.onPointerEvent = { [weak self] in self?.cursorMoved() }
            panel.onDragStart = { [weak self] in self?.beginOptionDrag() }
            panel.onControlMouseDown = { [weak self] in self?.handleControlClick(at: $0) ?? false }
            panel.positionEventHandler = { [weak self] in self?.handlePositionEvent($0) ?? false }
            panel.onDrag = { [weak self] dx, dy in self?.dragged(dx: dx, dy: dy) }
            panel.onDragEnd = { [weak self] in self?.endOptionDrag() }

            // The hosting view goes *inside* a plain container rather than
            // being the content view itself.
            //
            // As the content view, SwiftUI gets a say in the window's frame: it
            // reports the content's ideal size, and this view's root is a
            // `GeometryReader`, whose ideal size is 10x10. On the side edges
            // that never surfaced. Turned horizontal, AppKit started walking
            // the window down toward it — 522pt of height to 266, to 10, to
            // zero — until nothing was drawn at all and the constraint pass
            // gave up and threw, taking the app with it.
            //
            // A container removes the channel instead of arguing with it. The
            // panel's size comes from `NotchGeometry` and from nowhere else,
            // which is what every hit region in this file already assumes.
            let container = NotchContainerView(frame: CGRect(origin: .zero, size: frame.size))
            container.autoresizingMask = [.width, .height]
            hosting.frame = container.bounds
            hosting.autoresizingMask = [.width, .height]
            container.addSubview(hosting)
            panel.contentView = container
            panel.ignoresMouseEvents = true
            if !Runtime.isUnderTest { panel.orderFrontRegardless() }
            self.hostingView = hosting
        }
        // Use the actual panel origin: near a corner its transparent padding
        // can extend offscreen, while the tooltip itself must stay visible.
        if let panel {
            let visible = panel.frame.intersection(screen.frame)
            let range: ClosedRange<CGFloat> = model.edge.isVertical
                ? (panel.frame.maxY - visible.maxY)...(panel.frame.maxY - visible.minY)
                : (visible.minX - panel.frame.minX)...(visible.maxX - panel.frame.minX)
            if model.visibleAlongRange != range { model.visibleAlongRange = range }
        }

        // The frame AppKit actually gave us, which is what the flush right-hand
        // edge depends on.
        if let panel {
            Log.usage.debug("panel \(NSStringFromRect(panel.frame), privacy: .public) on screen \(NSStringFromRect(screen.frame), privacy: .public)")
        }
        updateInteractiveRects()
        updatePositionGuides(on: screen, cellCount: cellCount ?? model.snapshots.count)
        // 数据刷新也会重算布局；鼠标仍在触发区时保留原计时，移出才取消。
        if unfoldWork != nil { cursorMoved() }
    }

    /// Feeds a raw pointer delta from an ⌥-drag into `model.alongOffset` and
    /// re-places the panel at once, so the pill tracks the cursor rather than
    /// catching up once the button lifts.
    ///
    /// Both deltas are used as `NSEvent` reports them, unflipped: `deltaY`
    /// positive is the pointer moving *down* the screen, `deltaX` positive is
    /// it moving *right*. `NotchGeometry` is written to match — it subtracts
    /// the offset from a vertical edge's y (which AppKit grows *up*, so
    /// subtracting more moves the pill down) and adds it to a horizontal
    /// edge's x — so no sign flip belongs here; adding one would make the
    /// pill run away from the cursor instead of following it.
    private func dragged(dx: CGFloat, dy: CGFloat) {
        guard let start = dragStart else { return }
        updatePositionDrag(to: mouseLocation(), from: start)
    }

    private func beginOptionDrag() {
        guard !isOptionDragging else { return }
        beginPositionEditing()
        guard model.isEditingPosition, let panel else { return }
        isOptionDragging = true
        dragStart = mouseLocation()
        let local = localCursor(in: panel.frame)
        dragGrab = grab(at: placement.along(of: local) - model.notchMiddleAlong)
        beginBorderTravel(at: mouseLocation())
        model.carry = Carry(at: Date(), fromHover: false)
    }

    private func endOptionDrag() {
        guard isOptionDragging else { return }
        isOptionDragging = false
        finishPositionEditing(commit: true)
        cursorMoved()
    }


    // MARK: - Hit regions

    /// The panel's real size, which AppKit may have rounded up from the one we
    /// asked for — and which the flush edge depends on.
    private var placement: NotchPlacement {
        NotchPlacement(edge: model.edge, panelSize: panel?.frame.size ?? model.panelSize)
    }

    /// The notch itself, in panel coordinates with a top-left origin. From the
    /// screen's edge even when the dock style floats it clear: the strip in
    /// between still belongs to the notch, so throwing the pointer at the edge
    /// keeps working.
    private var notchRect: CGRect {
        placement.rect(
            along: model.wings.first?.lead ?? model.slack,
            across: 0,
            length: model.drawnAlongExtent,
            depth: model.notchDepth * model.sizeScale + model.edgeGap
        )
    }

    /// What wakes the folded notch. Larger than the pill it surrounds, and
    /// exactly the hardware notch when it is joined to one — see
    /// `NotchViewModel.wakeLength` for both halves of that.
    private var pillRect: CGRect {
        // Whatever the resting shape is — the pill, or the display's own notch
        // when it is joining one — the region that wakes it is that plus a
        // generous band, because both are small targets on a screen edge.
        // 吸附真实刘海时使用用户指定的底边距离，普通胶囊保留宽松热区。
        return NotchGeometry.activationRect(
            placement: placement,
            slack: model.slack,
            shapeLength: model.shapeLength * model.sizeScale,
            restingLength: model.restingLength * model.sizeScale,
            restingDepth: model.restingDepth * model.sizeScale,
            hardwareNotch: model.hardwareNotch,
            triggerHeight: model.notchTriggerHeight
        )
    }

    private var collapsedSummaryRects: [CGRect] {
        guard model.hasCollapsedSummary, let hardware = model.hardwareNotch else { return [] }
        let width = model.resolvedCollapsedSideWidth
        let center = model.slack + model.shapeLength * model.sizeScale / 2
        var rects = [center - hardware.width / 2 - width, center + hardware.width / 2].map {
            placement.rect(along: $0, across: 0, length: width, depth: model.resolvedCollapsedHeight)
        }
        // 正高度在摄像头下方增加了可见黑色区域，这部分也必须能唤醒显示栏。
        if model.resolvedCollapsedHeight > hardware.height {
            rects.append(placement.rect(along: center - hardware.width / 2, across: hardware.height,
                length: hardware.width, depth: model.resolvedCollapsedHeight - hardware.height))
        }
        return rects
    }

    func apply(notchTriggerHeight: Int) {
        cancelPendingUnfold()
        model.notchTriggerHeight = NotchTriggerHeight.clamp(notchTriggerHeight)
        cursorMoved()
    }

    /// The handle's bounding box, for deciding whether the panel takes events
    /// at all. Whether a point is actually *on* the handle is a finer question
    /// than a box can answer — see `isOverHandle`.
    private var handleRects: [CGRect] {
        let side = NotchLayout.orbHotZone * model.sizeScale
        return (model.orbHandlePoints + (model.gripRevealed ? model.moveHandlePoints : [])).map { point -> CGRect in
            let centre = placement.point(along: model.handleWing.lead + point.x * model.sizeScale,
                                         across: point.y * model.sizeScale)
            return CGRect(x: centre.x - side / 2, y: centre.y - side / 2,
                          width: side, height: side)
        }
    }

    /// Whether the pointer is on the handle itself rather than merely inside
    /// the box that contains it.
    private func isOverHandle(_ local: CGPoint) -> Bool {
        guard model.showsSettingsHandle else { return false }
        // Back into the notch's own measurements, which is what `isOnOrbHandle`
        // is written in — the orb scales with the notch, so its hit test has to
        // be asked in the same space the shape was drawn in.
        return model.isOnOrbHandle(
            along: (placement.along(of: local) - model.handleWing.lead) / model.sizeScale,
            across: placement.across(of: local) / model.sizeScale
        )
    }

    /// Whether the pointer is on the move handle, asked in the same notch-own
    /// measurements `isOverHandle` uses.
    private func isOverMoveHandle(_ local: CGPoint) -> Bool {
        guard model.gripRevealed else { return false }
        return model.isOnMoveHandle(
            along: (placement.along(of: local) - model.handleWing.lead) / model.sizeScale,
            across: placement.across(of: local) / model.sizeScale
        )
    }

    /// The only region that takes the mouse. Everything else in the panel is a
    /// hole — which matters far more folded than open, since the point of
    /// folding away is to stop being in the way.
    private var liveRects: [CGRect] {
        guard !isPreviewingCollapsedGeometry else { return [] }
        guard model.isExpanded else { return [pillRect] + collapsedSummaryRects }
        // The orb hangs below the shape, so the live region is both together.
        // Keep separated targets separate: their enclosing rectangle includes empty desktop.
        // 活动提示可能宽于展开面板；保留唤醒区域，防止静止指针反复开合。
        return [notchRect] + collapsedSummaryRects + handleRects
    }

    private func isInLiveRegion(_ point: CGPoint) -> Bool {
        liveRects.contains { $0.contains(point) }
    }

    /// The card, its tail, and the gap between the tail and the notch — so
    /// sliding the pointer off the notch and onto the card never leaves it.
    func tooltipRect(index: Int) -> CGRect? {
        guard model.snapshots.indices.contains(index) else { return nil }
        let snapshot = model.snapshots[index]
        let cardHeight = model.tooltipHeight(for: snapshot)
        // Across the stack the region is the card, its tail, and the gap the
        // pointer has to cross. Along it, the card's own extent.
        let cardAcross = model.edge.isVertical ? NotchLayout.cardWidth : cardHeight
        let cardAlong = model.edge.isVertical ? cardHeight : NotchLayout.cardWidth
        let centre = model.tooltipAlong(index: index, length: cardAlong)
        return placement.rect(
            along: centre - cardAlong / 2,
            // The card's own extent does not scale, and it begins where the
            // drawn notch ends — past the dock style's gap when it floats.
            across: model.notchDrawnDepth + model.edgeGap,
            length: cardAlong,
            depth: NotchLayout.tailGap + NotchLayout.tailLength + cardAcross
        )
    }

    private func resetCardRect(event: UsageResetEvent) -> CGRect? {
        let index = model.resetAlertIndex(for: event) ?? 0
        let cardAcross = model.edge.isVertical ? NotchLayout.cardWidth : UsageResetCard.cardHeight
        let cardAlong = model.edge.isVertical ? UsageResetCard.cardHeight : NotchLayout.cardWidth
        let centre = model.tooltipAlong(index: index, length: cardAlong)
        return placement.rect(
            along: centre - cardAlong / 2,
            across: model.notchDrawnDepth + model.edgeGap,
            length: cardAlong,
            depth: NotchLayout.tailGap + NotchLayout.tailLength + cardAcross
        )
    }

    private var updateCardRect: CGRect? {
        guard model.isExpanded, model.updatePrompt != nil else { return nil }
        let size = UpdateCard.size(for: model.edge.tooltipDirection)
        let across = model.edge.isVertical ? size.width : size.height
        let along = model.edge.isVertical ? size.height : size.width
        let centre = model.cardAlong(centredOn: model.notchMiddleAlong, length: along)
        return placement.rect(
            along: centre - along / 2,
            across: model.notchDrawnDepth + model.edgeGap,
            length: along,
            depth: NotchLayout.tailGap + NotchLayout.tailLength + across
        )
    }

    /// **An update offered, or installing**: the notch opens for it and stays
    /// open until it is answered — see `UpdateCard`.
    func apply(updatePrompt: UpdatePrompt?) {
        let arriving = model.updatePrompt == nil && updatePrompt != nil
        withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) {
            model.updatePrompt = updatePrompt
        }
        if arriving, visibility != .hidden, panel != nil {
            model.hoveredIndex = nil
            setExpanded(true)
        }
        updateInteractiveRects()
        // Answered: back to whatever the pointer says.
        if updatePrompt == nil { cursorMoved() }
    }

    private func updateInteractiveRects() {
        var rects = liveRects
        if let card = updateCardRect { rects.append(card) }
        if model.isExpanded, let event = model.activeResetAlert, let card = resetCardRect(event: event) {
            rects.append(card)
        }
        if model.isExpanded, let index = model.hoveredIndex, let card = tooltipRect(index: index) {
            rects.append(card)
        }
        hostingView?.interactiveRects = rects
        hostingView?.pointingRects = model.isExpanded && !model.isEditingPosition && !isOptionDragging
            && visibility != .hidden ? model.visibleIndices.map { cellRect(index: $0) } : []
        if let panel {
            // Runs for every mouse event on the screen. AppKit does not skip an
            // unchanged value: each assignment re-sends the window's event mask
            // and tags to WindowServer and flushes a layout pass.
            let ignores = dragStart == nil && !rects.contains { $0.contains(localCursor(in: panel.frame)) }
            if panel.ignoresMouseEvents != ignores {
                panel.ignoresMouseEvents = ignores
            }
        }
    }

    // MARK: - Cursor tracking

    /// A global monitor catches the outside-to-inside crossing while the panel
    /// is still ignoring events; a local one catches the way back out.
    ///
    /// A slow poll backs both of them up, because a cursor that never moves
    /// produces no events at all — so a notch that appears, resizes or is
    /// re-anchored underneath a parked pointer would otherwise sit there with
    /// stale hover state until the user jogged the mouse.
    /// A space or app switch: answered at once, and once more a moment later,
    /// because an app that has just come forward is often still animating
    /// into full screen when the notification arrives.
    private func fullScreenMayHaveChanged() {
        lastFullScreenReading = nil
        handleActiveSpaceOrAppChange()
        fullScreenFollowUp?.cancel()
        let followUp = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.lastFullScreenReading = nil
                self?.handleActiveSpaceOrAppChange()
            }
        }
        fullScreenFollowUp = followUp
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: followUp)
    }

    /// Full screen that posts no notification — a video going full screen in
    /// the browser already in front, a game sizing its window to the display —
    /// is only caught by asking, and asking is a WindowServer round trip.
    /// It rode the 0.3s cursor poll, which made it three of those a second
    /// for as long as the app ran. Every two seconds is soon enough for a
    /// fold nobody is waiting on, and switches are answered by the
    /// notifications above without waiting for it. (From #202.)
    private func startWatchingFullScreen() {
        let poll = Timer(timeInterval: Self.fullScreenPollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.foldsForFullScreen else { return }
                self.handleActiveSpaceOrAppChange()
            }
        }
        RunLoop.main.add(poll, forMode: .common)
        fullScreenTimer = poll
    }

    private func startWatchingCursor() {
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] event in
            guard let self, let panel = self.panel, self.model.isExpanded,
                  !self.model.isEditingPosition,
                  self.isInLiveRegion(self.localCursor(in: panel.frame)),
                  self.model.visibleCount(self.model.snapshots.count) < self.model.snapshots.count else { return event }
            let delta = abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX) ? event.scrollingDeltaY : event.scrollingDeltaX
            if event.hasPreciseScrollingDeltas {
                self.accumulatedScroll -= delta
                if abs(self.accumulatedScroll) >= 24 {
                    self.model.scroll(by: self.accumulatedScroll > 0 ? 1 : -1)
                    self.accumulatedScroll = 0
                }
            } else if delta != 0 { self.model.scroll(by: delta < 0 ? 1 : -1) }
            self.updateInteractiveRects()
            return nil
        }) { mouseMonitors.append(monitor) }
        let poll = Timer(timeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.updateCollapsedActivity()
                self?.cursorMoved()
            }
        }
        RunLoop.main.add(poll, forMode: .common)
        cursorTimer = poll

        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        let handler: (NSEvent) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.cursorMoved() }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: handler) {
            mouseMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events, handler: { event in
            handler(event)
            return event
        }) {
            mouseMonitors.append(local)
        }
    }

    private func localCursor(in frame: CGRect) -> CGPoint {
        let mouse = mouseLocation()
        return CGPoint(x: mouse.x - frame.minX, y: frame.maxY - mouse.y)
    }

    // Not private: tests drive the hover fold through it, the same way they
    // drive the event fold through handleActiveSpaceOrAppChange.
    func cursorMoved() {
        guard !isPreviewingCollapsedGeometry else { cancelPendingUnfold(); updateInteractiveRects(); return }
        guard !model.isEditingPosition else { cancelPendingUnfold(); updateInteractiveRects(); return }
        guard let panel, !isOptionDragging, visibility != .hidden else { cancelPendingUnfold(); return }
        let local = localCursor(in: panel.frame)
        // Typing in the tasks card: the pointer's wanderings do not fold it.
        // Reaching for another ring ends the typing and opens that card.
        if TodoStore.shared.editing, panel.isKeyWindow {
            let onOtherRing = model.isExpanded && cellIndex(at: local).map { index in
                model.snapshots.indices.contains(index) && !model.snapshots[index].isTasks
            } == true
            guard onOtherRing else { return }
            panel.makeFirstResponder(nil)
            TodoStore.shared.editing = false
        }
        let overTooltip = model.hoveredIndex
            .flatMap(tooltipRect(index:))
            .map { model.isExpanded && $0.contains(local) } ?? false
        // The fold setting gates this check as surely as the one in
        // handleActiveSpaceOrAppChange: left ungated, the hover fold out-votes
        // "Always show" under a full-screen app while the other path keeps
        // restoring it — the notch ends up folding on every poll.
        let wantsExpansion = isInLiveRegion(local) || overTooltip || updateCardRect?.contains(local) == true
        let waiting = wantsExpansion && !model.isExpanded && hoverDelay > 0 && !hoverDelayElapsed
        if waiting {
            if unfoldWork == nil {
                let work = DispatchWorkItem { [weak self] in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.unfoldWork = nil
                        self.hoverDelayElapsed = true
                        self.cursorMoved()
                    }
                }
                unfoldWork = work
                scheduleInteractionWork(hoverDelay, work)
            }
        } else {
            cancelPendingUnfold()
        }
        setExpanded(wantsExpansion && !waiting,
                    ignoreAlwaysOn: shouldFoldForActiveAppOrWindow)

        let providerTarget = model.isExpanded && model.updatePrompt == nil ? cellIndex(at: local) : nil
        var target: Int?
        if let providerTarget {
            target = providerTarget
        } else if model.isExpanded, let current = model.hoveredIndex,
                  let card = tooltipRect(index: current),
                  card.contains(local) {
            target = current
        }

        let overHandle = model.isExpanded && isOverHandle(local)
        // 先用上一帧的展开状态命中六点，避免从齿轮移到六点时入口提前收回。
        let overMove = model.isExpanded && isOverMoveHandle(local)
        if model.isHoveringSettings != overHandle {
            model.isHoveringSettings = overHandle
        }
        if model.isHoveringMove != overMove {
            model.isHoveringMove = overMove
        }
        setPointing(
            Self.wantsPointingHand(isExpanded: model.isExpanded, cellIndex: providerTarget)
                || overHandle || overMove
        )

        panel.allowsKeyboard = model.isExpanded
            && target.map { model.snapshots.indices.contains($0) && model.snapshots[$0].isTasks } == true
        if let target {
            clearHoverWork?.cancel()
            clearHoverWork = nil
            if model.hoveredIndex != target {
                withAnimation(.spring(response: 0.18, dampingFraction: 0.85)) {
                    model.hoveredIndex = target
                }
            }
        } else if model.hoveredIndex != nil, clearHoverWork == nil {
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.clearHoverWork = nil
                    withAnimation(.easeOut(duration: 0.18)) { self.model.hoveredIndex = nil }
                }
            }
            clearHoverWork = work
            scheduleInteractionWork(hoverGrace, work)
        }

        updateInteractiveRects()
    }

    /// Opens on contact, folds shut after a pause — unless it has been pinned
    /// open, in which case the pointer is not what decides.
    ///
    /// `ignoreAlwaysOn` is only read when it can change the outcome — a fold
    /// about to be scheduled on a notch that "Always show" would otherwise
    /// hold open — because answering it asks WindowServer.
    private func setExpanded(_ wanted: Bool, ignoreAlwaysOn: @autoclosure () -> Bool = false) {
        guard !isPreviewingCollapsedGeometry else { return }
        if wanted {
            model.handlesTuckedAway = false
            foldWork?.cancel()
            foldWork = nil
            guard !model.isExpanded else { return }
            withAnimation(NotchMotion.unfold) { model.isExpanded = true }
            onLook?()
            return
        }

        // A peek holds the notch open for its own duration; only after that
        // does the pointer get a say again.
        if model.updatePrompt != nil { return }
        if isEditingGeometry && visibility != .hidden { return }
        if let peekUntil, peekUntil > Date() { return }
        guard model.isExpanded, foldWork == nil, !model.isPinned, !holdsForSession else { return }
        // Pinned is settled above; what is left to decide is whether "Always
        // show" holds it, and only a frontmost full-screen app overrules that.
        let ignoresAlwaysOn = model.staysOpen && ignoreAlwaysOn()
        guard ignoresAlwaysOn || !model.staysOpen else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.foldWork = nil
                let stillHoldsOpen = (ignoresAlwaysOn ? self.model.isPinned : self.model.staysOpen) || self.holdsForSession
                guard !stillHoldsOpen else { return }
                withAnimation(NotchMotion.fold) {
                    self.model.isExpanded = false
                    self.model.hoveredIndex = nil
                }
                self.setPointing(false)
                self.updateInteractiveRects()
            }
        }
        foldWork = work
        model.handlesTuckedAway = true
        scheduleInteractionWork(foldGrace, work)
    }

    /// The rings are buttons, so they should say so.
    static func wantsPointingHand(isExpanded: Bool, cellIndex: Int?) -> Bool {
        isExpanded && cellIndex != nil
    }

    /// Pushed and popped rather than `set`, so leaving restores whatever cursor
    /// the app underneath had chosen. Setting `.arrow` on the way out would
    /// stamp an arrow over someone else's text caret.
    private func setPointing(_ wanted: Bool) {
        guard wanted != isPointing else {
            // 状态没有变化也可能被原生 cursorUpdate 或 SwiftUI 重建覆盖。
            if wanted, NSCursor.current != NSCursor.pointingHand {
                NSCursor.pointingHand.set()
            }
            return
        }
        isPointing = wanted
        if wanted {
            NSCursor.pointingHand.push()
        } else {
            NSCursor.pop()
        }
    }

    private func handleControlClick(at locationInWindow: CGPoint) -> Bool {
        guard !model.isEditingPosition, let panel else { return false }
        let local = CGPoint(x: locationInWindow.x, y: panel.frame.height - locationInWindow.y)
        // The handle sits inside the notch, so it has to be tested before the
        // cells — otherwise the cell band nearest the foot of the stack swallows
        // it and clicking the gear refetches a provider instead.
        // The move handle is tested before the settings orb and the cells for
        // the same reason the orb is: it sits over the stack, and whichever
        // band is nearest would otherwise swallow the press.
        if model.isExpanded, isOverMoveHandle(local) {
            model.moveSpins += 1
            beginMove(at: local)
            return true
        }
        if model.isExpanded, isOverHandle(local) {
            // The same turn the SwiftUI tap gives it, so the gear responds
            // however the click reached it — this path and the tap gesture
            // are two routes to one action.
            model.settingsSpins += 1
            onOpenSettings?()
            return true
        }
        return false
    }

    /// Two clicks on the Tasks ring open the list in the app that owns it.
    func handleDoubleClick(at locationInWindow: CGPoint) {
        guard let panel, model.isExpanded else { return }
        let local = CGPoint(x: locationInWindow.x, y: panel.frame.height - locationInWindow.y)
        guard !model.isEditingPosition,
              let index = cellIndex(at: local),
              model.snapshots.indices.contains(index),
              model.snapshots[index].isTasks else {
            // 其他位置的第二次点击仍按普通单击处理，保持原有的刷新与固定行为。
            return handleClick(at: locationInWindow)
        }
        Tasks.open()
    }

    /// A click on a ring refetches that provider; a click anywhere else on the
    /// open notch pins it. The ring is the more specific target, so it wins.
    func handleClick(at locationInWindow: CGPoint) {
        guard !model.isEditingPosition else { return }
        guard let panel else {
            setExpanded(true)
            return
        }
        // Use the event position even if the pointer has moved since the click.
        let local = CGPoint(x: locationInWindow.x, y: panel.frame.height - locationInWindow.y)

        if handleControlClick(at: locationInWindow) { return }
        // A peek is a question — "this one just finished, do you want it?" —
        // and the click that follows is the answer. It outranks pinning and
        // refetching for as long as the offer stands, and for no longer.
        //
        // Tested before the folded case below, not after: the grace period
        // outlives the peek by a couple of seconds precisely so that a hand
        // that arrived late still lands on the session, and answering it by
        // merely re-opening the notch would waste that click.
        if takePendingFocus() {
            peekWork?.cancel()
            peekWork = nil
            peekUntil = nil
            withAnimation(NotchMotion.fold) {
                model.isExpanded = false
                model.hoveredIndex = nil
            }
            setPointing(false)
            updateInteractiveRects()
            return
        }
        // Clicks on the tooltip card belong to whatever is drawn there — the
        // session rows take their own taps — and must not fall through to the
        // cell refetch or the pin toggle underneath.
        if model.isExpanded, let index = model.hoveredIndex,
           let card = tooltipRect(index: index), card.contains(local) {
            return
        }
        guard model.isExpanded else {
            // Opens it, the same as the pointer arriving would — it must not
            // also pin it. The pill's hot zone is deliberately generous, since
            // it is a small target on a screen edge, so a click aimed at
            // something else nearby can land here without the notch ever
            // having been seen open. Pinning is what a click on a notch that
            // is *already* open does; folding it back in later is exactly
            // the ordinary hover behaviour, which a plain `setExpanded` leaves
            // intact.
            setExpanded(true)
            return
        }
        if notchRect.contains(local),
           let index = cellIndex(at: local),
           model.snapshots.indices.contains(index) {
            if let onRefreshProvider {
                let snapshot = model.snapshots[index]
                Task { await model.refresh(snapshot, using: onRefreshProvider) }
            }
        }
        // Anything else on an open notch does nothing. A click here used to
        // pin it, which read as the notch locking itself: the rings are small
        // targets, a click aimed at one lands beside it easily, and `isPinned`
        // has no drawn state — so the notch simply stopped folding and nothing
        // on screen said why or how to undo it. Keep open is on the
        // right-click menu, where it is named and carries a checkmark.
    }

    func apply(tooltipHeightMode: TooltipHeightMode) {
        guard model.tooltipHeightMode != tooltipHeightMode else { return }
        model.tooltipHeightMode = tooltipHeightMode
        relocate()
    }

    /// Move the notch to another screen edge.
    ///
    /// It goes out where it was, crosses while there is nothing to see, and
    /// then **opens** where it now is — the same unfold hovering uses, so a
    /// move ends the way reaching for it does rather than with a bar appearing
    /// at full size.
    ///
    /// Changing the placement moves the panel, turns the shape on its side and
    /// relays the whole stack, all in one frame. Done in view that is a jump no
    /// animation can smooth over, and animating a panel across a corner looks
    /// like a bug rather than a choice — hence the crossing rather than a
    /// slide.
    /// A new size choice: set it, then rebuild the panel around it.
    ///
    /// Set-then-relocate rather than a subscription on `model.$sizeScale`,
    /// because `@Published` fires in `willSet` — a sink here would recompute
    /// the panel from the size that is being replaced. `apply(edge:)` is the
    /// same shape for the same reason.
    /// Recomputes the click-through region at once. The handle's hit points
    /// vanish with it, but the window only learns which of its pixels take the
    /// mouse when those regions are rebuilt; without this the spot where the
    /// handle was would keep catching clicks until something else moved.
    /// Rebuild immediately so the hidden handle also stops intercepting clicks.
    func apply(showsMoveHandle: Bool) {
        guard model.moveHandlePreferred != showsMoveHandle else { return }
        model.showsMoveHandle = showsMoveHandle
        if !showsMoveHandle { model.isHoveringMove = false }
        relocate()
        updateInteractiveRects()
    }

    func apply(alongOffset: CGFloat) {
        guard model.alongOffset != alongOffset else { return }
        model.alongOffset = alongOffset
        relocate()
    }

    func apply(showsSettingsHandle: Bool) {
        guard model.settingsHandlePreferred != showsSettingsHandle else { return }
        model.showsSettingsHandle = showsSettingsHandle
        if !showsSettingsHandle { model.isHoveringSettings = false }
        relocate()
    }

    func apply(topAvoidanceAdjustment: CGFloat, ringEdgeAdjustment: CGFloat) {
        guard model.topAvoidanceAdjustment != topAvoidanceAdjustment
            || model.ringEdgeAdjustment != ringEdgeAdjustment else { return }
        model.topAvoidanceAdjustment = topAvoidanceAdjustment
        model.ringEdgeAdjustment = ringEdgeAdjustment
        coalesceRelocate()
    }

    func apply(collapsedSideWidth: CGFloat) {
        guard model.collapsedSideWidth != collapsedSideWidth else { return }
        model.collapsedSideWidth = collapsedSideWidth
        updateInteractiveRects()
    }

    func apply(collapsedHeightAdjustment: CGFloat) {
        guard model.collapsedHeightAdjustment != collapsedHeightAdjustment else { return }
        model.collapsedHeightAdjustment = collapsedHeightAdjustment
        updateInteractiveRects()
    }

    func apply(showsIdleNotch: Bool) {
        guard model.showsIdleNotch != showsIdleNotch else { return }
        model.showsIdleNotch = showsIdleNotch
        if !showsIdleNotch, model.collapsedProviders.isEmpty { endCollapsedPreview() }
        if !model.isExpanded { cancelPendingUnfold() }
        updateCollapsedActivity()
        updateInteractiveRects()
    }

    func previewCollapsedGeometry(editing: Bool? = nil) {
        if editing == false { endCollapsedPreview(); return }
        guard model.canShowCollapsedSummary, !model.isEditingPosition, visibility != .hidden else { return }
        expandedPreviewWork?.cancel()
        expandedPreviewWork = nil
        model.isPreviewingExpandedGeometry = false
        isEditingGeometry = false
        if let editing { isEditingCollapsedGeometry = editing }
        collapsedPreviewWork?.cancel()
        collapsedPreviewWork = nil
        if !isPreviewingCollapsedGeometry {
            model.isPreviewingCollapsedGeometry = true
            cancelPendingUnfold()
            foldWork?.cancel()
            foldWork = nil
            clearHoverWork?.cancel()
            clearHoverWork = nil
            peekWork?.cancel()
            peekWork = nil
            peekUntil = nil
            if model.hoveredIndex != nil { model.hoveredIndex = nil }
            if model.isExpanded { model.isExpanded = false }
            setPointing(false)
            updateInteractiveRects()
        }
        guard !isEditingCollapsedGeometry else { return }
        // 键盘调节和重置也提供短暂预览；拖动期间则一直保持收起。
        let work = DispatchWorkItem { [weak self] in self?.endCollapsedPreview() }
        collapsedPreviewWork = work
        scheduleInteractionWork(1.2, work)
    }

    private func endCollapsedPreview(restore: Bool = true) {
        collapsedPreviewWork?.cancel()
        collapsedPreviewWork = nil
        isEditingCollapsedGeometry = false
        guard isPreviewingCollapsedGeometry else { return }
        model.isPreviewingCollapsedGeometry = false
        guard restore, visibility != .hidden else { return }
        model.isExpanded = model.isPinned || (model.isAlwaysOn && !shouldFoldForActiveAppOrWindow)
        cursorMoved()
        updateInteractiveRects()
    }

    func previewGeometry(editing: Bool? = nil) {
        guard !model.isEditingPosition, visibility != .hidden else { return }
        endCollapsedPreview(restore: false)
        expandedPreviewWork?.cancel()
        expandedPreviewWork = nil
        if let editing { isEditingGeometry = editing }
        model.isPreviewingExpandedGeometry = true
        relocate()
        guard peek(for: 1.2, focusing: nil) else { return }
        if isEditingGeometry {
            // 按住滑块但没有数值变化时，也要维持展开直到编辑结束。
            peekUntil = .distantFuture
            peekWork?.cancel()
            peekWork = nil
        } else {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.expandedPreviewWork = nil
                self.model.isPreviewingExpandedGeometry = false
                self.relocate()
                self.updateInteractiveRects()
            }
            expandedPreviewWork = work
            scheduleInteractionWork(1.2, work)
        }
    }

    func apply(scale: CGFloat) {
        // Against the setting, not against `sizeScale`: the hardware's own notch
        // answers that one, so comparing with it would drop every change the
        // user makes while the notch is merged — and the value still governs
        // every other edge it might be moved to.
        guard model.requestedScale != scale else { return }

        // A drag arrives as a stream of tiny deltas; a preset, or a switch
        // between the two controls, arrives as one large one.
        let isDrag = abs(scale - model.requestedScale) < Self.steppedScaleDelta

        // The drawn shape follows every tick — that part is a redraw and it is
        // cheap. Re-laying the *window* out is not: `relocate` recomputes the
        // panel size through `maxCardHeight` and the `sessionCap` search, then
        // asks the compositor to resize a full-height window. Sixty of those a
        // second is what makes a drag feel like it is pulling something heavy.
        model.requestedScale = scale
        if isDrag {
            coalesceRelocate()
        } else {
            pendingRelocate?.cancel()
            pendingRelocate = nil
            relocate()
            updateInteractiveRects()
        }
    }

    /// Above this, a size change was *chosen* rather than dragged. The
    /// smallest gap between two presets is 0.2 and a drag tick is a fraction
    /// of a percent, so there is a wide margin either way.
    private static let steppedScaleDelta: CGFloat = 0.05

    /// The window is re-laid out at most this often while a drag is in
    /// flight. The panel is larger than the notch by the whole tooltip slack,
    /// so it can be a tenth of a second out of date without anything showing.
    private static let relocateInterval: TimeInterval = 0.1

    /// Resize the window on a budget, and always once the drag has stopped.
    private func coalesceRelocate() {
        pendingRelocate?.cancel()
        pendingRelocate = nil
        let now = Date()
        if now.timeIntervalSince(lastRelocate) >= Self.relocateInterval {
            lastRelocate = now
            relocate()
            return
        }
        // Too soon. Replace any pending catch-up with one scheduled from now,
        // so a drag that stops mid-interval still ends up correctly sized.
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingRelocate = nil
            self.lastRelocate = Date()
            self.relocate()
            self.updateInteractiveRects()
        }
        pendingRelocate = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.relocateInterval,
                                      execute: work)
    }

    private var dropZones: DropZoneOverlay?
    var positionGuideWindowForTesting: NSWindow? { dropZones?.windowForTesting }
    var positionGuideTargetForTesting: NotchEdge? { dropZones?.targetForTesting }

    private var guideScreen: NSScreen?

    /// Both entry points share the same event stream, including Escape and mouse-up.
    private func beginMove(at local: CGPoint) {
        let grabbed = grab(at: placement.along(of: local) - model.cellWing.lead - model.shapeLength * model.sizeScale / 2)
        beginPositionEditing()
        guard model.isEditingPosition else { return }
        dragStart = mouseLocation()
        dragGrab = grabbed
        beginBorderTravel(at: mouseLocation())
        model.carry = Carry(at: Date(), fromHover: true)
    }

    private func updatePositionGuides(on screen: NSScreen, cellCount: Int) {
        guard model.isEditingPosition else { return }
        if guideScreen !== screen {
            dropZones?.hide()
            dropZones = DropZoneOverlay(screen: screen)
            guideScreen = screen
        }
        let frames = model.centeredGuideFrames(on: screen, cellCount: cellCount)
        let actualCenter = panel.map {
            CGPoint(x: $0.frame.minX + notchRect.midX - screen.frame.minX,
                    y: screen.frame.maxY - $0.frame.maxY + notchRect.midY)
        }
        let centered = frames[model.edge].map { guide in
            guard let actualCenter else { return false }
            return abs(model.edge.isVertical ? actualCenter.y - guide.midY : actualCenter.x - guide.midX) <= 1
        } ?? false
        dropZones?.show(target: activePosition.normalizedFraction == 0.5 && centered ? model.edge : nil,
                        frames: frames,
                        hardwareNotch: screen.hardwareNotch,
                        scale: model.sizeScale, accent: model.accentColor)
    }

    private var lastRelocate = Date.distantPast
    private var pendingRelocate: DispatchWorkItem?
    func apply(edge: NotchEdge) {
        endCollapsedPreview(restore: false)
        finishPositionEditing(commit: false)
        guard model.edge != edge else { return }
        guard let panel else {   // before there is anything on screen to fade
            model.edge = edge
            centerSavedPosition(on: edge)
            applyPanelStyle()
            relocate()
            return
        }

        let wasOpen = model.isExpanded
        model.hoveredIndex = nil
        setPointing(false)

        // Clicking through the picker starts a move before the last one has
        // landed, and a stale completion would drop the notch on an edge the
        // user has already moved on from.
        edgeChange += 1
        let change = edgeChange

        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.edgeCrossfade
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let panel = self.panel, change == self.edgeChange else { return }

                // Land folded, and at full strength: the opening *is* the
                // animation, and fading in underneath it would be two at once.
                self.model.edge = edge
                self.centerSavedPosition(on: edge)
                self.model.isExpanded = false
                self.applyPanelStyle()
                self.relocate()
                self.updateInteractiveRects()
                panel.alphaValue = 1

                guard wasOpen else { return }
                // A beat, then open. Not decoration: setting it shut and open
                // again inside one turn lets SwiftUI coalesce the pair, and the
                // notch arrives at full size having animated nothing.
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.arrivalBeat) {
                    MainActor.assumeIsolated {
                        guard change == self.edgeChange else { return }
                        withAnimation(NotchMotion.unfold) { self.model.isExpanded = true }
                        // The panel too. The relocate above ran while the notch
                        // was folded, and opening it here without another one
                        // left the window at the folded size: the shape centres
                        // on the panel it is in, so it sat some 19pt left of
                        // where the settings orb and the tooltip — both placed
                        // from `slack` — expected it. That is the arc drifting
                        // off the corner and the card pointing wide of its ring
                        // after an edge change, and only after one.
                        self.relocate()
                        self.updateInteractiveRects()
                    }
                }
            }
        }
    }

    func apply(displayPreference: DisplayPreference) {
        guard self.displayPreference != displayPreference else { return }
        self.displayPreference = displayPreference
        relocate()
    }

    /// Half the crossing, each way. Short: it is a settings change, not a
    /// flourish, and the notch should be back before you have looked up.
    private static let edgeCrossfade: TimeInterval = 0.16
    /// The pause between landing and opening.
    private static let arrivalBeat: TimeInterval = 0.05
    private var edgeChange = 0

    private func centerSavedPosition(on edge: NotchEdge) {
        guard let savedPosition else { return }
        let centered = NotchPosition(edge: edge, displayID: savedPosition.displayID)
        self.savedPosition = centered
        onPositionCommitted?(centered)
    }

    func apply(_ visibility: NotchVisibility) {
        endCollapsedPreview(restore: false)
        cancelPendingUnfold()
        finishPositionEditing(commit: false)
        self.visibility = visibility
        // A standing choice outranks a peek that happens to be in flight.
        peekWork?.cancel()
        peekWork = nil
        peekUntil = nil
        switch visibility {
        case .alwaysShow:
            if !Runtime.isUnderTest { panel?.orderFrontRegardless() }
            // Any pin made by hand is subsumed by the setting, exactly as it is
            // for the other two. Leaving it set would hold `handleActiveSpaceOrAppChange`
            // off for the rest of the session, so a pin made in hover mode would
            // silently disable the full-screen fold once Always show was chosen.
            model.isPinned = false
            model.isAlwaysOn = true
            foldWork?.cancel()
            foldWork = nil
            withAnimation(NotchMotion.unfold) { model.isExpanded = true }
        case .onHover:
            if !Runtime.isUnderTest { panel?.orderFrontRegardless() }
            model.isPinned = false
            model.isAlwaysOn = false
            // Fold now rather than waiting for the pointer to leave: it may
            // already be somewhere else, in which case nothing would arrive to
            // close it and "on hover" would look exactly like "always show".
            // An active session, with its setting on, is the one exception.
            withAnimation(holdsForSession ? NotchMotion.unfold : NotchMotion.fold) {
                model.isExpanded = holdsForSession
                model.hoveredIndex = nil
            }
        case .hidden:
            model.isPinned = false
            model.isAlwaysOn = false
            model.isExpanded = false
            model.hoveredIndex = nil
            // Ordered out rather than made transparent. An invisible panel that
            // still takes the screen edge would keep swallowing the pointer.
            panel?.orderOut(nil)
        }
        setPointing(false)
        updateInteractiveRects()
    }

    /// Opens the notch when a session becomes active, and lets the hover fold
    /// close it once none is. A no-op outside "Show on hover".
    func apply(sessionActive active: Bool) {
        guard active != sessionActive else { return }
        sessionActive = active
        guard visibility == .onHover else { return }
        if active {
            // Same path that restores "Always show": opens unless a
            // full-screen app or overlapping window says otherwise.
            handleActiveSpaceOrAppChange()
        } else {
            // Scheduled, not immediate: honours the pointer, a pin and a peek.
            setExpanded(false)
        }
        updateInteractiveRects()
    }

    // MARK: - Peeking

    /// Open the notch by itself for a moment, because something happened.
    ///
    /// Distinct from `setExpanded(true)`, which is the pointer arriving: this
    /// has no pointer to leave again, so it schedules its own close. The close
    /// checks the same two conditions the hover fold does — pinned open, or the
    /// pointer now resting on it — because a peek that arrives while you are
    /// already reading the notch must not yank it shut underneath you.
    ///
    /// `pid` is the agent's process, used only if the peek is clicked; nil
    /// leaves the click doing what it ordinarily does.
    @discardableResult
    func peek(for duration: TimeInterval, focusing pid: pid_t?, providerID: String? = nil, startedAt: Date? = nil) -> Bool {
        guard !isPreviewingCollapsedGeometry else { return false }
        guard !model.isEditingPosition else { return false }
        // Hidden is a standing choice that the notch is not to be on screen.
        // Something finishing is not grounds to overrule it — the chime still
        // sounds, which is the part that works with nothing visible.
        guard visibility != .hidden, let panel else {
            Log.usage.debug("peek skipped: notch hidden")
            return false
        }
        Log.usage.debug("peek for \(duration, privacy: .public)s, pid \(pid ?? -1, privacy: .public)")

        pendingFocus = nil
        if let pid, let actual = HookSocket.process(pid)?.started,
           startedAt == nil || abs(actual - startedAt!.timeIntervalSince1970) < 0.01 {
            pendingFocus = (pid: pid, until: Date().addingTimeInterval(duration + Self.focusGrace), started: actual)
        }
        if let providerID, let index = model.snapshots.firstIndex(where: { $0.id == providerID }) {
            if !model.visibleIndices.contains(index) { model.scrollStart = index }
            model.hoveredIndex = index
        }
        peekUntil = Date().addingTimeInterval(duration)

        if !Runtime.isUnderTest { panel.orderFrontRegardless() }
        foldWork?.cancel()
        foldWork = nil
        peekWork?.cancel()
        withAnimation(NotchMotion.unfold) { model.isExpanded = true }
        updateInteractiveRects()

        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let panel = self.panel else { return }
                self.peekWork = nil
                self.peekUntil = nil
                guard !self.model.staysOpen, !self.isEditingGeometry else { return }
                // Left open if the peek did its job and the pointer is already
                // there; the ordinary hover fold takes it from here.
                guard !self.isInLiveRegion(self.localCursor(in: panel.frame)) else { return }
                withAnimation(NotchMotion.fold) {
                    self.model.isExpanded = false
                    self.model.hoveredIndex = nil
                }
                self.setPointing(false)
                self.updateInteractiveRects()
                Log.usage.debug("peek folded")
            }
        }
        peekWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
        return true
    }

    /// Open the notch and show a usage reset notification modal card.
    ///
    /// Returns whether the card was actually shown: a hidden notch has nowhere
    /// to put it, and the caller owes the user another way of hearing about it.
    @discardableResult
    func showResetAlert(_ event: UsageResetEvent, duration: TimeInterval = 5.0) -> Bool {
        guard visibility != .hidden, let panel else {
            Log.usage.debug("reset alert skipped: notch hidden")
            return false
        }
        model.activeResetAlert = event
        peek(for: duration, focusing: nil)

        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.model.activeResetAlert == event {
                    withAnimation(.easeOut(duration: 0.18)) {
                        self.model.activeResetAlert = nil
                    }
                    self.updateInteractiveRects()
                }
            }
        }
        return true
    }

    /// How long after a peek folds a click still counts as answering it. Covers
    /// the reach for the mouse that started while the notch was still open.
    private static let focusGrace: TimeInterval = 2

    /// Raise the terminal the peeked session is running in, if the offer stands.
    private func takePendingFocus() -> Bool {
        guard let pending = pendingFocus, pending.until > Date() else {
            pendingFocus = nil
            return false
        }
        pendingFocus = nil
        guard let actual = HookSocket.process(pending.pid)?.started, abs(actual - pending.started) < 0.01 else { return false }
        // The same exact-tab jump a session row gives, not just the app.
        Task { _ = await SessionFocus.focus(pid: pending.pid) }
        return true
    }

    /// Tear down a controller whose display is gone: hide first so no panel
    /// lingers on a screen that no longer exists, then stop its timers and
    /// monitors — a retired controller that kept polling would relocate
    /// another display's panel underneath a parked pointer.
    func retire() {
        apply(.hidden)
        stop()
    }

    /// Clicking the open notch pins it, so it stays put while you read it.
    func togglePinned() {
        guard !model.isEditingPosition else { return }
        model.isPinned.toggle()
        if model.isPinned {
            foldWork?.cancel()
            foldWork = nil
            withAnimation(NotchMotion.unfold) { model.isExpanded = true }
        }
        updateInteractiveRects()
    }

    func cellRect(index: Int) -> CGRect {
        let diameter = model.cellRingDiameter
        let size = NotchLayout.cellSize(ringDiameter: diameter,
                                       isLocal: model.snapshots[index].localModel != nil)
        let labelExtent = size.height - diameter
        let scale = model.sizeScale
        // 标签始终位于圆环下方；侧边排列的 ringCenter 不是整个单元格的中心。
        let centre = placement.point(
            along: model.cellWing.lead + (model.ringCenter(index: index)
                + (model.edge.isVertical ? labelExtent / 2 : 0)) * scale,
            across: (model.contentInset + model.ringEdgePadding + model.ringEdgeOffset
                + model.baseBodyDepth / 2) * scale - SideNotchShape.bezelBleed)
        var rect = CGRect(x: centre.x - size.width * scale / 2,
                          y: centre.y - size.height * scale / 2,
                          width: size.width * scale, height: size.height * scale)
        // 普通外周环超出布局框，命中范围也要包含可见线条。
        if !model.independentInnerRing, model.weeklyRing == .outside,
           model.snapshots[index].secondaryWindow != nil {
            let radius = (NotchLayout.weeklyOutsideRadius + NotchLayout.weeklyRingStroke / 2) * scale
            let ringCentre = CGPoint(x: centre.x, y: centre.y - labelExtent * scale / 2)
            rect = rect.union(CGRect(x: ringCentre.x - radius, y: ringCentre.y - radius,
                                     width: 2 * radius, height: 2 * radius))
        }
        return rect.intersection(notchRect)
    }

    func cellIndex(at point: CGPoint) -> Int? {
        if model.readsAcrossHardware, let wing = model.wings.first(where: { !$0.carriesCells }),
           placement.rect(along: wing.lead, across: 0, length: wing.length,
                          depth: wing.depth * model.sizeScale).contains(point) { return 0 }
        // SwiftUI 按供应商顺序绘制，后绘制的外周环在重叠处应优先接收鼠标。
        return model.visibleIndices.reversed().first { cellRect(index: $0).contains(point) }
    }

    // MARK: - Position editing

    func beginPositionEditing() {
        endCollapsedPreview(restore: false)
        cancelPendingUnfold()
        guard !model.isEditingPosition, let panel, let screen = selectedScreen else { return }
        edgeChange += 1
        panel.alphaValue = 1
        foldWork?.cancel()
        foldWork = nil
        clearHoverWork?.cancel()
        clearHoverWork = nil
        peekWork?.cancel()
        peekWork = nil
        peekUntil = nil
        pendingFocus = nil
        setPointing(false)
        editOriginalEdge = model.edge
        editWasExpanded = model.isExpanded
        previousKeyWindow = NSApp.keyWindow
        previousApplication = NSWorkspace.shared.frontmostApplication
        previewPosition = activePosition
        previewPosition?.displayID = screen.notchDisplayID
        if savedPosition == nil, !model.isFlushWithHardware {
            let usable = screen.visibleFrame
            let center = model.slack + model.shapeLength * model.sizeScale / 2
            let fraction = model.edge.isVertical
                ? (usable.maxY - panel.frame.maxY + center) / max(1, usable.height)
                : (panel.frame.minX + center - usable.minX) / max(1, usable.width)
            previewPosition?.fraction = Double(min(1, max(0, fraction)))
        }
        model.hoveredIndex = nil
        model.isHoveringSettings = false
        model.isEditingPosition = true
        model.isMoving = true
        model.isExpanded = true
        panel.isEditingPosition = true
        // 双翼在编辑时回到本地布局，窗口和命中区域必须一起切换。
        relocate()
        dragGrab = DragGrab()
        NSCursor.openHand.push()
        panel.makeKey()
        updateInteractiveRects()
        updatePositionGuides(on: screen, cellCount: model.snapshots.count)
    }

    func finishPositionEditing(commit: Bool, restoreFocus: Bool = true) {
        guard model.isEditingPosition else { return }
        let committed = commit && didDrag ? previewPosition : nil
        model.isEditingPosition = false
        model.isMoving = false
        isOptionDragging = false
        endBorderTravel()
        model.carry = nil
        dropZones?.hide()
        dropZones = nil
        guideScreen = nil
        panel?.isEditingPosition = false
        dragStart = nil
        didDrag = false
        previewPosition = nil
        if let committed {
            savedPosition = committed
            model.edge = committed.edge
        } else {
            model.edge = editOriginalEdge
        }
        model.isExpanded = editWasExpanded || model.staysOpen
        NSCursor.pop()
        relocate()
        if let committed { onPositionCommitted?(committed) }
        if restoreFocus {
            previousKeyWindow?.makeKey()
            if let previousApplication, previousApplication.processIdentifier != ProcessInfo.processInfo.processIdentifier,
               NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier {
                previousApplication.activate(options: [])
            }
        }
        if panel?.isKeyWindow == true { panel?.resignKey() }
        previousKeyWindow = nil
        previousApplication = nil
        if committed != nil { cursorMoved() }
    }

    private func handlePositionEvent(_ event: NSEvent) -> Bool {
        guard model.isEditingPosition else { return false }
        switch event.type {
        case .keyDown:
            if event.keyCode == 53 { finishPositionEditing(commit: false) }
            return true
        case .leftMouseDown:
            guard let panel, isInLiveRegion(localCursor(in: panel.frame)) else { return false }
            dragStart = mouseLocation()
            dragGrab = grab(at: placement.along(of: localCursor(in: panel.frame)) - model.slack
                - model.shapeLength * model.sizeScale / 2)
            didDrag = false
            beginBorderTravel(at: mouseLocation())
            NSCursor.closedHand.set()
            return true
        case .leftMouseDragged:
            guard let dragStart else { return true }
            updatePositionDrag(to: mouseLocation(), from: dragStart)
            return true
        case .leftMouseUp:
            guard dragStart != nil else { return true }
            if didDrag { finishPositionEditing(commit: true) }
            else {
                dragStart = nil
                NSCursor.openHand.set()
                updateInteractiveRects()
            }
            return true
        case .rightMouseDown, .otherMouseDown, .scrollWheel:
            return true
        default:
            return false
        }
    }

    func updatePositionDrag(to point: CGPoint, from start: CGPoint) {
        guard model.isEditingPosition,
              didDrag || hypot(point.x - start.x, point.y - start.y) >= 4,
              let screen = NSScreen.notchScreen(at: point) else { return }
        didDrag = true
        NSCursor.closedHand.set()
        let old = activePosition
        var candidate = NotchPosition.snapped(to: point, on: screen,
                                             displayID: screen.notchDisplayID, previous: old)
        let border = borderPosition(at: point, on: screen, nearest: candidate.edge)
        let frame = screen.visibleFrame
        let track = BorderTrack(width: frame.width, height: frame.height)
        let placed = track.place(at: border)
        candidate.edge = placed.edge
        model.edge = candidate.edge
        let center = candidate.edge.isVertical
            ? CGPoint(x: point.x, y: frame.maxY - placed.along)
            : CGPoint(x: frame.minX + placed.along, y: point.y)
        // The pointer chooses the edge; the grab offset only chooses the position along it.
        candidate = candidate.movingAlong(to: center, on: screen, previous: old)
        previewPosition = candidate
        relocate()
        drawBorderPassage(at: border, on: screen)

    }

    static let cornerReach: CGFloat = 160

    /// 鼠标在边框轨道上的位置：投影到最近的边，鼠标走到哪条边胶囊就跟到哪条边。
    /// 靠近转角时渐变为顺着拐角滑过去，离开转角区时正好回到投影，两段衔接处不跳，也不累积偏移。
    static func follow(_ point: CGPoint, on track: BorderTrack, nearest: NotchEdge) -> CGFloat {
        let projected = track.position(on: nearest, of: point)
        for corner in BorderTrack.Corner.allCases {
            let (before, after) = BorderTrack.edges(of: corner)
            let toBefore = distance(to: before, of: point, on: track)
            let toAfter = distance(to: after, of: point, on: track)
            guard toBefore < cornerReach, toAfter < cornerReach else { continue }
            let turning = track.position(of: corner) + toBefore - toAfter
            var gap = projected - turning
            if gap > track.perimeter / 2 { gap -= track.perimeter }
            if gap < -track.perimeter / 2 { gap += track.perimeter }
            // 平方渐变：贴近转角时几乎完全顺着拐角走，对角线两侧换边的跳变也更小。
            let share = max(toBefore, toAfter) / cornerReach
            return track.wrapped(turning + gap * share * share)
        }
        return projected
    }

    /// How far a point in the screen's top-left-origin space is from `edge`.
    static func distance(to edge: NotchEdge, of point: CGPoint, on track: BorderTrack) -> CGFloat {
        switch edge {
        case .top:    return max(0, point.y)
        case .bottom: return max(0, track.height - point.y)
        case .left:   return max(0, point.x)
        case .right:  return max(0, track.width - point.x)
        }
    }

    private var travelScreen: NSScreen?
    private var passage: CornerPassageOverlay?

    /// 把抓取点相对条身中心的距离拆成比例或越过手柄的距离。
    private func grab(at offset: CGFloat) -> DragGrab {
        let half = model.shapeLength * model.sizeScale / 2
        guard half > 0 else { return DragGrab() }
        let sign: CGFloat = offset < 0 ? -1 : 1
        guard abs(offset) > half else { return DragGrab(share: offset / half) }
        let handle = (model.orbAlong - model.shapeLength / 2) * model.sizeScale
        return DragGrab(share: sign, beyond: sign * (abs(offset) - handle))
    }

    /// 按不合并刘海时的条身换算：合并时本就固定居中，吸附判断也不会随条身伸缩来回跳。
    private var liveDragGrab: CGFloat {
        let half = (model.shapeLength - 2 * model.endSpread) * model.sizeScale / 2
        return dragGrab.share * half + dragGrab.beyond
    }

    private func beginBorderTravel(at point: CGPoint) {
        endBorderTravel()
        travelScreen = NSScreen.notchScreen(at: point)
    }

    private func borderPosition(at point: CGPoint, on screen: NSScreen, nearest: NotchEdge) -> CGFloat {
        if travelScreen !== screen { beginBorderTravel(at: point) }
        let frame = screen.visibleFrame
        let track = BorderTrack(width: frame.width, height: frame.height)
        let local = CGPoint(x: point.x - frame.minX, y: frame.maxY - point.y)
        let place = Self.follow(local, on: track, nearest: nearest)
        // 抓取点沿条身方向换算到轨道方向：上、右边与轨道同向，下、左边相反。
        let edge = track.place(at: place).edge
        let forward: CGFloat = edge == .top || edge == .right ? 1 : -1
        return track.wrapped(place - forward * liveDragGrab)
    }

    private func endBorderTravel() {
        passage?.hide()
        passage = nil
        travelScreen = nil
        panel?.alphaValue = 1
    }

    private func drawBorderPassage(at place: CGFloat, on screen: NSScreen) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let frame = screen.visibleFrame
        let track = BorderTrack(width: frame.width, height: frame.height)
        let count = model.visibleIndices.count
        let scale = model.sizeScale
        func length(_ edge: NotchEdge) -> CGFloat {
            NotchLayout.shapeLength(cellCount: count, edge: edge, flare: model.flare,
                spacing: model.cellSpacing, ringGrowth: model.ringGrowth) * scale
        }
        var run = length(model.edge)
        guard var corner = track.corner(for: place, length: run) else {
            passage?.clear()
            panel?.alphaValue = 1
            return
        }
        let edges = BorderTrack.edges(of: corner.corner)
        let share = corner.after / max(run, 1)
        let turn = share * share * (3 - 2 * share)
        run = length(edges.before) + (length(edges.after) - length(edges.before)) * turn
        corner = track.corner(for: place, length: run) ?? corner
        let firstDepth = NotchLayout.bodyDepth(for: edges.before, ringGrowth: model.ringGrowth) * scale
        let lastDepth = NotchLayout.bodyDepth(for: edges.after, ringGrowth: model.ringGrowth) * scale
        let sign: CGFloat = model.edge == .top || model.edge == .right ? 1 : -1
        let rings = model.visibleIndices.enumerated().map { offset, index in
            let snapshot = model.snapshots[index]
            @MainActor func center(_ edge: NotchEdge) -> CGFloat {
                NotchLayout.ringCenter(index: offset, edge: edge, flare: model.flare,
                    spacing: model.cellSpacing, ringGrowth: model.ringGrowth) * scale - length(edge) / 2
            }
            let first = center(edges.before), last = center(edges.after)
            return PassageRing(id: snapshot.id, cell: ProviderCell(snapshot: snapshot,
                activity: model.activity(for: snapshot), isRefreshing: model.isRefreshing(snapshot),
                bot: model.botPresentation(for: snapshot), weeklyRing: model.weeklyRing,
                amountRingStyle: model.amountRingStyle,
                codeSwitchQuotaRatiosEnabled: model.codeSwitchQuotaRatiosEnabled,
                independentInnerRing: model.independentInnerRing,
                dailyEstimateRingEnabled: model.dailyEstimateRingEnabled, cellRingDiameter: model.cellRingDiameter,
                showsReading: model.showsNotchReadings, showsWeeklyReading: model.weeklyReading,
                now: model.now), offset: sign * (first + (last - first) * turn))
        }
        let overlay = passage ?? CornerPassageOverlay(screen: screen, frame: frame)
        passage = overlay
        overlay.show(CornerPassageView(track: track, corner: corner.corner,
            before: corner.before, after: corner.after, depth: firstDepth, depthAfter: lastDepth,
            bleed: SideNotchShape.bezelBleed, cornerRadius: model.drawnCornerRadius * scale,
            flare: model.flare * scale, place: place, rings: rings,
            ringInset: (firstDepth + (lastDepth - firstDepth) * turn) / 2,
            ringScale: scale, carry: model.showsMoveHandle && model.showsSettingsHandle ? model.carry : nil))
        panel?.alphaValue = 0
    }

    // MARK: - Odds and ends

    private func startClock() {
        clockTimer?.invalidate()
        // Keeps "Resets in N min" from going stale while the tooltip is open.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tickClock() }
        }
        RunLoop.main.add(timer, forMode: .common)
        clockTimer = timer
    }

    /// Publishes the time to the view, as often as the view has a use for it.
    ///
    /// `model.now` is `@Published` and every card is drawn against it, so
    /// setting it is a SwiftUI update of the whole notch. That is worth doing
    /// every second while a card is open and being read, and worth doing at the
    /// old thirty-second pace otherwise. Internal rather than private so a test
    /// can drive it directly.
    func tickClock() {
        let now = Date()
        // 联动每日预算在展开的环上随时间变化，展开且可见时仍逐秒刷新。
        let visibleBudget = model.isExpanded && model.codeSwitchQuotaRatiosEnabled
            && model.visibleIndices.contains { model.snapshots[$0].linked != nil }
        guard visibleBudget || Self.readsAsClock(hoveredIndex: model.hoveredIndex)
            || now.timeIntervalSince(model.now) >= 30 else { return }
        model.now = now
    }

    /// Whether a card is open and actually reading `model.now`. `isExpanded`
    /// is deliberately not part of this: under `alwaysShow` it holds true for
    /// the whole session, which published the clock every second forever.
    static func readsAsClock(hoveredIndex: Int?) -> Bool {
        hoveredIndex != nil
    }

    func contextMenu() -> NSMenu {
        Log.usage.debug("context menu opened")
        let menu = NSMenu()
        // AppKit otherwise decides enablement itself and overrules the line
        // below. Turning it off means every item has to say so for itself.
        menu.autoenablesItems = false
        let keepOpen = NSMenuItem(
            title: L10n.t("Keep open"),
            action: #selector(MenuActions.togglePinned(_:)),
            keyEquivalent: model.isPinned || model.isAlwaysOn ? "✓" : ""
        )
        keepOpen.keyEquivalentModifierMask = []
        keepOpen.target = menuActions
        keepOpen.isEnabled = true
        menu.addItem(keepOpen)
        let editPosition = NSMenuItem(
            title: L10n.t("Edit position"),
            action: #selector(MenuActions.editPosition(_:)), keyEquivalent: ""
        )
        editPosition.target = menuActions
        editPosition.isEnabled = !model.isEditingPosition
        menu.addItem(editPosition)
        let settings = NSMenuItem(
            title: L10n.t("Settings"),
            action: #selector(MenuActions.openSettings(_:)), keyEquivalent: ""
        )
        settings.target = menuActions
        settings.isEnabled = true
        menu.addItem(settings)
        menu.addItem(.separator())

        let refresh = NSMenuItem(
            title: L10n.t("Refresh now"),
            action: #selector(MenuActions.refreshNow(_:)),
            keyEquivalent: "r"
        )
        refresh.target = menuActions
        refresh.isEnabled = true
        menu.addItem(refresh)

        for (index, entry) in signInItems.enumerated() {
            let item = NSMenuItem(
                title: entry.title,
                action: #selector(MenuActions.signIn(_:)),
                keyEquivalent: ""
            )
            item.target = menuActions
            item.tag = index
            item.isEnabled = true
            menu.addItem(item)
        }

        menu.addItem(.separator())
        // Only with the Tasks ring in the notch: it is off by default, and a
        // focus timer is nothing to anyone who has not turned it on.
        if model.snapshots.contains(where: \.isTasks) {
            let focus = NSMenuItem(title: L10n.t("Focus…"), action: #selector(TasksMenuActions.openFocus(_:)), keyEquivalent: "")
            focus.target = TasksMenuActions.shared
            focus.isEnabled = true
            menu.addItem(focus)
        }
        menu.addItem(
            withTitle: L10n.t("Quit Codenotch"),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ).isEnabled = true
        return menu
    }

    private lazy var menuActions = MenuActions(
        refresh: { [weak self] in self?.onRefresh?() },
        signIn: { [weak self] index in self?.signInItems[safe: index]?.action() },
        togglePinned: { [weak self] in
            guard let self else { return }
            if let onToggleKeepOpen = self.onToggleKeepOpen { onToggleKeepOpen() }
            else { self.togglePinned() }
        },
        editPosition: { [weak self] in
            DispatchQueue.main.async { self?.beginPositionEditing() }
        },
        openSettings: { [weak self] in
            DispatchQueue.main.async { self?.onOpenSettings?() }
        }
    )
}


/// A menu item needs an Objective-C target, which a `@MainActor` Swift class
/// with closures cannot be directly.
final class MenuActions: NSObject {
    private let refresh: () -> Void
    private let signIn: (Int) -> Void
    private let pin: () -> Void
    private let edit: () -> Void
    private let settings: () -> Void

    init(
        refresh: @escaping () -> Void,
        signIn: @escaping (Int) -> Void,
        togglePinned: @escaping () -> Void,
        editPosition: @escaping () -> Void = {},
        openSettings: @escaping () -> Void = {}
    ) {
        self.refresh = refresh
        self.signIn = signIn
        self.pin = togglePinned
        self.edit = editPosition
        self.settings = openSettings
    }

    @objc func refreshNow(_ sender: Any?) { refresh() }
    @objc func togglePinned(_ sender: Any?) { pin() }
    @objc func editPosition(_ sender: Any?) { edit() }
    @objc func openSettings(_ sender: Any?) { settings() }

    @objc func signIn(_ sender: Any?) {
        guard let item = sender as? NSMenuItem else { return }
        signIn(item.tag)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
