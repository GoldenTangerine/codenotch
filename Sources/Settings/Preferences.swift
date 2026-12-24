/**
 @name: 应用偏好
 @Descripttion: 存储用户设置与显示栏位置。
 @version: 1.0.0
 @Author: sm
 @Date: 2026-09-08 14:12:37
 @LastEditTime: 2026-09-08 14:12:37
 @FilePath: Sources/Settings/Preferences.swift
 */
import Combine
import Foundation
import ServiceManagement
import os

/// What the user has chosen, kept in `UserDefaults`.
@MainActor
final class Preferences: ObservableObject {
    @Published var showsIdleNotch: Bool {
        didSet { defaults.set(showsIdleNotch, forKey: "showsIdleNotch") }
    }
    @Published var idleBotAppearance: BotAppearance {
        didSet {
            guard oldValue != idleBotAppearance else { return }
            idleBotSaveTimer?.invalidate()
            idleBotSaveTimer = nil
            var previous = oldValue
            previous.rgb = idleBotAppearance.rgb
            if previous == idleBotAppearance {
                // 颜色实时预览，停止拖动后合并保存；闭包不保留偏好对象。
                let save: @MainActor @Sendable () -> Void = { [defaults, appearance = idleBotAppearance] in
                    if let data = try? JSONEncoder().encode(appearance) {
                        defaults.set(data, forKey: "idleBotAppearance")
                    }
                }
                let timer = Timer(timeInterval: 0.25, repeats: false) { _ in
                    MainActor.assumeIsolated { save() }
                }
                idleBotSaveTimer = timer
                RunLoop.main.add(timer, forMode: .common)
            } else {
                persistIdleBotAppearance()
            }
        }
    }
    private var idleBotSaveTimer: Timer?

    func flushIdleBotAppearance() {
        let pending = idleBotSaveTimer?.isValid == true
        idleBotSaveTimer?.invalidate()
        idleBotSaveTimer = nil
        if pending { persistIdleBotAppearance() }
    }

    private func persistIdleBotAppearance() {
        if let data = try? JSONEncoder().encode(idleBotAppearance) {
            defaults.set(data, forKey: "idleBotAppearance")
        }
    }
    @Published private(set) var botAppearances: [String: BotAppearance] {
        didSet {
            if let data = try? JSONEncoder().encode(botAppearances) {
                defaults.set(data, forKey: "botAppearances")
            }
        }
    }

    func botAppearance(for id: String) -> BotAppearance { botAppearances[id] ?? BotAppearance() }

    func setBotAppearance(_ appearance: BotAppearance, for id: String) {
        guard botAppearance(for: id) != appearance else { return }
        botAppearances[id] = appearance
    }

    @Published var codexRolloutCompletionEnabled: Bool {
        didSet { defaults.set(codexRolloutCompletionEnabled, forKey: "codexRolloutCompletionEnabled") }
    }
    @Published var tooltipHeightMode: TooltipHeightMode {
        didSet { defaults.set(tooltipHeightMode.rawValue, forKey: "tooltipHeightMode") }
    }
    @Published var qoderRegion: Sites.QoderRegion {
        didSet { defaults.set(qoderRegion.rawValue, forKey: "qoderRegion") }
    }

    @Published var asksProviderOnLook: Bool {
        didSet { defaults.set(asksProviderOnLook, forKey: "asksProviderOnLook") }
    }

    @Published var hardwareNotchWings: Bool {
        didSet { defaults.set(hardwareNotchWings, forKey: "hardwareNotchWings") }
    }

    @Published var codeSwitchEnabled: Bool {
        didSet { defaults.set(codeSwitchEnabled, forKey: "codeSwitchEnabled") }
    }
    @Published var codeSwitchDisplayMode: CodeSwitchDisplayMode {
        didSet { defaults.set(codeSwitchDisplayMode.rawValue, forKey: "codeSwitchDisplayMode") }
    }
    static let codeSwitchQuotaRatiosKey = "codeSwitchQuotaRatiosEnabled"
    static let independentInnerRingKey = "independentInnerRing"
    static let dailyEstimateRingKey = "dailyEstimateRingEnabled"
    @Published var dailyEstimateRingEnabled: Bool {
        didSet { defaults.set(dailyEstimateRingEnabled, forKey: Self.dailyEstimateRingKey) }
    }
    @Published var independentInnerRing: Bool {
        didSet { defaults.set(independentInnerRing, forKey: Self.independentInnerRingKey) }
    }
    @Published var codeSwitchQuotaRatiosEnabled: Bool {
        didSet { defaults.set(codeSwitchQuotaRatiosEnabled, forKey: Self.codeSwitchQuotaRatiosKey) }
    }
    @Published var hiddenCodeSwitchProviders: Set<String> {
        didSet { defaults.set(hiddenCodeSwitchProviders.sorted(), forKey: "hiddenCodeSwitchProviders") }
    }
    @Published var hiddenCodeSwitchNames: [String: String] {
        didSet { defaults.set(hiddenCodeSwitchNames, forKey: "hiddenCodeSwitchNames") }
    }
    @Published private(set) var codeSwitchProviderOrder: [String] {
        didSet { defaults.set(codeSwitchProviderOrder, forKey: "codeSwitchProviderOrder") }
    }
    /// Providers the user has switched off. Stored as the *disconnected* set
    /// rather than the connected one, so a provider added in a later version is
    /// on by default instead of silently staying dark.
    ///
    /// Switching one off is not merely hiding it: the store stops fetching it,
    /// so its credential is never read at all.
    static let showUsagePaceKey = "showUsagePace"
    /// Codedock: the pill beside the Dock that types into a running Claude
    /// Code session. Off unless chosen — it floats over the desktop and asks
    /// for Accessibility, neither of which belongs to someone who has not.
    static let codedockKey = "codedockEnabled"
    /// Which side of the Dock Codedock sits on: "right" (the default) or "left".
    static let codedockSideKey = "codedockSide"
    /// Codedock's colour: "dark" (the default) or "dock", the Dock's glass.
    static let codedockLookKey = "codedockLook"
    /// Beside `showUsagePaceKey` rather than inside `Keys`: the tooltip card
    /// reads it straight from the store, and `Keys` is private.
    static let showsRemainingInNotchKey = "showsRemainingInNotch"

    /// Provider IDs that currently have a ring. Stored as the ones that are
    /// on, so a provider added later stays off until someone switches it on —
    /// Claude and Codex excepted, which still default on as a family.
    @Published var connectedProviders: Set<String> {
        didSet { defaults.set(Array(connectedProviders), forKey: Keys.connected) }
    }

    /// Every provider id this copy has already decided on, so a later version's
    /// new provider is recognised as new rather than as "never chosen".
    @Published private(set) var seenProviders: Set<String> {
        didSet { defaults.set(Array(seenProviders), forKey: Keys.seen) }
    }

    /// Loaded-model cells hide without stopping the shared runtime. Stored as
    /// the ones that are off: a model Ollama or LM Studio loads later stays
    /// visible until someone hides it. Providers cannot share this list —
    /// their on-list treats absence as off.
    @Published private(set) var disabledModels: Set<String> {
        didSet { defaults.set(Array(disabledModels), forKey: Keys.disabledModels) }
    }

    /// The old hidden-providers list, kept only until `reconcile` can invert it
    /// against the ids actually on this Mac.
    private var pendingHidden: Set<String>?

    @Published var ollamaMetricsEnabled: Bool {
        didSet { defaults.set(ollamaMetricsEnabled, forKey: Keys.ollamaMetricsEnabled) }
    }

    @Published var ollamaEndpoint: String {
        didSet { defaults.set(ollamaEndpoint, forKey: Keys.ollamaEndpoint) }
    }

    /// Where LM Studio's server answers. Defaults to the port LM Studio's own
    /// settings name, so a server moved off 1234 is found without typing.
    @Published var phoneLinkEnabled: Bool {
        didSet { defaults.set(phoneLinkEnabled, forKey: Keys.phoneLinkEnabled) }
    }

    @Published var phoneLinkPort: Int {
        didSet { defaults.set(phoneLinkPort, forKey: Keys.phoneLinkPort) }
    }


    @Published var lmstudioEndpoint: String {
        didSet { defaults.set(lmstudioEndpoint, forKey: Keys.lmstudioEndpoint) }
    }

    @Published var omlxEndpoint: String {
        didSet { defaults.set(omlxEndpoint, forKey: Keys.omlxEndpoint) }
    }

    /// User-configured custom OpenAI-compatible endpoints.
    @Published var customEndpoints: [CustomEndpoint] {
        didSet {
            let stored = Self.storedCustomEndpoints(defaults: defaults)
            // 数组写入包含未编辑的端点，必须一并保留它们在后台产生的新采样。
            let mergedEndpoints = customEndpoints.map { endpoint in
                guard let previous = oldValue.first(where: { $0.id == endpoint.id }),
                      let latest = stored.first(where: { $0.id == endpoint.id }),
                      Self.sameEndpointUsageSource(endpoint, latest) else { return endpoint }
                var merged = endpoint
                if endpoint.currentTokensUsedM == previous.currentTokensUsedM { merged.currentTokensUsedM = latest.currentTokensUsedM }
                if endpoint.usageHistory == previous.usageHistory { merged.usageHistory = latest.usageHistory }
                if endpoint.currentSpendUSD == previous.currentSpendUSD { merged.currentSpendUSD = latest.currentSpendUSD }
                return merged
            }
            if mergedEndpoints != customEndpoints { customEndpoints = mergedEndpoints }
            if let data = try? JSONEncoder().encode(customEndpoints) {
                defaults.set(data, forKey: Keys.customEndpoints)
            }
        }
    }

    /// User-configured coding accounts on other machines, reached over SSH.
    @Published var remoteHosts: [RemoteHost] {
        didSet {
            if let data = try? JSONEncoder().encode(remoteHosts) {
                defaults.set(data, forKey: Keys.remoteHosts)
                defaults.removeObject(forKey: Keys.remoteClaudeHosts)
            }
        }
    }

    /// Secondary local account profiles explicitly added in Settings.
    @Published var configuredProfiles: [ConfiguredProfile] {
        didSet {
            if let data = try? JSONEncoder().encode(configuredProfiles) {
                defaults.set(data, forKey: Keys.configuredProfiles)
            }
        }
    }

    /// Providers whose threshold alerts are muted. Stored as the muted set so
    /// a provider added later alerts by default. Connection is stored the
    /// other way: the ones that are on.
    @Published var mutedAlertProviders: Set<String> {
        didSet { defaults.set(Array(mutedAlertProviders), forKey: Keys.mutedAlerts) }
    }

    /// Names given to accounts in Settings, by provider id. Only the ones
    /// set: an account with no entry keeps the name its provider gives.
    @Published var accountNicknames: [String: String] {
        didSet { defaults.set(accountNicknames, forKey: Keys.accountNicknames) }
    }

    /// The order the user has dragged the rings into, as provider ids.
    ///
    /// Stored as the ids actually placed rather than as every id known at the
    /// time: providers are discovered at launch — Claude Code contributes one
    /// per `~/.claude-<slug>` — so an exhaustive list written today is wrong
    /// the moment a profile appears. `ProviderOrder` reconciles the two,
    /// forgivingly in both directions.
    ///
    /// Empty means never chosen, which is not the same as having chosen the
    /// order the app ships with: keeping them distinct is what lets a later
    /// version change the built-in order for everyone who never had an opinion.
    @Published var providerOrder: [String] {
        didSet { defaults.set(providerOrder, forKey: Keys.order) }
    }

    /// How much of itself the notch shows at rest.
    @Published var notchVisibility: NotchVisibility {
        didSet { defaults.set(notchVisibility.rawValue, forKey: Keys.visibility) }
    }

    static func normalizedHoverDelay(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return (min(1, max(0, value)) * 20).rounded() / 20
    }

    @Published var notchHoverDelay: Double {
        didSet {
            let normalized = Self.normalizedHoverDelay(notchHoverDelay)
            if notchHoverDelay != normalized { notchHoverDelay = normalized }
            defaults.set(notchHoverDelay, forKey: Keys.hoverDelay)
        }
    }

    @Published var notchTriggerHeight: Int {
        didSet {
            let clamped = NotchTriggerHeight.clamp(notchTriggerHeight)
            if notchTriggerHeight != clamped { notchTriggerHeight = clamped }
            defaults.set(notchTriggerHeight, forKey: Keys.triggerHeight)
        }
    }

    /// When the notch folds away automatically.
    @Published var autoHideMode: AutoHideMode {
        didSet {
            defaults.set(autoHideMode.rawValue, forKey: Keys.autoHideMode)
            defaults.set(autoHideMode != .never, forKey: Keys.foldsForFullScreen)
            if foldsForFullScreen != (autoHideMode != .never) {
                foldsForFullScreen = (autoHideMode != .never)
            }
        }
    }

    /// Whether a frontmost full-screen app folds the notch away.
    /// Synchronized with `autoHideMode` for backward compatibility.
    @Published var foldsForFullScreen: Bool {
        didSet {
            defaults.set(foldsForFullScreen, forKey: Keys.foldsForFullScreen)
            if autoHideMode == .never && foldsForFullScreen {
                autoHideMode = .onFullscreen
            } else if autoHideMode != .never && !foldsForFullScreen {
                autoHideMode = .never
            }
        }
    }

    /// Which screen edge the notch is welded to.
    @Published var notchEdge: NotchEdge {
        didSet { defaults.set(notchEdge.rawValue, forKey: Keys.edge) }
    }

    var notchPosition: NotchPosition? {
        get {
            defaults.data(forKey: "notchPosition")
                .flatMap { try? JSONDecoder().decode(NotchPosition.self, from: $0) }
        }
        set {
            guard let newValue else { defaults.removeObject(forKey: "notchPosition"); return }
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            defaults.set(data, forKey: "notchPosition")
            if notchEdge != newValue.edge { notchEdge = newValue.edge }
        }
    }

    /// How large the notch is drawn, as one of three named sizes.
    ///
    /// Ignored while `usesCustomNotchScale` is on — the two are kept apart
    /// rather than collapsed into one number so that switching back to the
    /// presets returns to the preset you last chose, instead of to whichever
    /// preset happens to sit nearest the slider.
    @Published var notchSize: NotchSize {
        didSet { defaults.set(notchSize.rawValue, forKey: Keys.size) }
    }

    /// Whether the slider decides the size rather than the three presets.
    @Published var usesCustomNotchScale: Bool {
        didSet { defaults.set(usesCustomNotchScale, forKey: Keys.usesCustomSize) }
    }

    /// The slider's own multiplier, honoured only when the slider is in
    /// charge. Clamped on the way in: a value typed straight into `defaults`
    /// could otherwise shrink the notch to nothing or blow it off the screen.
    @Published var customNotchScale: Double {
        didSet {
            let clamped = min(max(customNotchScale, Self.customScaleRange.lowerBound),
                              Self.customScaleRange.upperBound)
            if clamped != customNotchScale { customNotchScale = clamped; return }
            defaults.set(customNotchScale, forKey: Keys.customSize)
        }
    }

    /// Where the slider may go. Wider than the presets at both ends, but not
    /// unbounded.
    ///
    /// The floor was three quarters, because below that the percentage under
    /// each ring stopped being readable — and that is the one thing the notch
    /// exists for. The reading is a setting of its own now (`showsNotchReadings`),
    /// so anyone who wants the notch smaller than the type allows can turn the
    /// type off and keep the rings, which read as colour and fill at any size.
    /// Half is as small as a ring stays legible as a ring.
    static let customScaleRange: ClosedRange<Double> = 0.5...1.5

    static let topAvoidanceRange: ClosedRange<Double> = -60...120
    @Published var isEditingNotchGeometry = false
    static let ringEdgeRange: ClosedRange<Double> = -40...80
    static let collapsedSideWidthRange: ClosedRange<Double> = 40...160
    static let defaultCollapsedSideWidth: Double = 64
    static let collapsedHeightRange: ClosedRange<Double> = -20...40
    @Published var isEditingCollapsedGeometry = false
    @Published var collapsedHeightAdjustment: Double {
        didSet {
            let clamped = Self.geometryValue(collapsedHeightAdjustment, in: Self.collapsedHeightRange)
            if collapsedHeightAdjustment != clamped { collapsedHeightAdjustment = clamped }
            defaults.set(clamped, forKey: "collapsedHeightAdjustment")
        }
    }
    static func normalizedCollapsedSideWidth(_ value: Double) -> Double {
        value.isFinite ? min(max(value, collapsedSideWidthRange.lowerBound), collapsedSideWidthRange.upperBound)
            : defaultCollapsedSideWidth
    }
    @Published var collapsedSideWidth: Double {
        didSet {
            let clamped = Self.normalizedCollapsedSideWidth(collapsedSideWidth)
            if collapsedSideWidth != clamped { collapsedSideWidth = clamped }
            defaults.set(clamped, forKey: "collapsedSideWidth")
        }
    }
    static func geometryValue(_ value: Double, in range: ClosedRange<Double>) -> Double {
        value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : 0
    }
    @Published var topAvoidanceAdjustment: Double {
        didSet {
            let clamped = Self.geometryValue(topAvoidanceAdjustment, in: Self.topAvoidanceRange)
            if topAvoidanceAdjustment != clamped { topAvoidanceAdjustment = clamped; return }
            defaults.set(topAvoidanceAdjustment, forKey: "topAvoidanceAdjustment")
        }
    }
    @Published var ringEdgeAdjustment: Double {
        didSet {
            let clamped = Self.geometryValue(ringEdgeAdjustment, in: Self.ringEdgeRange)
            if ringEdgeAdjustment != clamped { ringEdgeAdjustment = clamped; return }
            defaults.set(ringEdgeAdjustment, forKey: "ringEdgeAdjustment")
        }
    }

    /// What the notch is actually drawn at, whichever control is in charge.
    var notchScale: CGFloat {
        usesCustomNotchScale ? CGFloat(customNotchScale) : notchSize.scale
    }

    /// Configurable typography scaling for legibility on high-DPI and small displays.
    @Published var fontSizeOption: FontSizeOption {
        didSet { defaults.set(fontSizeOption.rawValue, forKey: Keys.fontSizeOption) }
    }

    var typographyScale: CGFloat { fontSizeOption.scale }

    /// The display the notch stays on, or the original focus-following behaviour.
    ///
    /// Only meaningful in `NotchScreenScope.main` — pinning a display and
    /// drawing on every display are two different questions, and this answers
    /// the first one. `all` ignores it entirely: there is no "the" display to
    /// pin when every one of them gets its own notch.
    @Published var displayPreference: DisplayPreference {
        didSet {
            switch displayPreference {
            case .followActiveWindow:
                defaults.removeObject(forKey: Keys.display)
            case .display(let id):
                defaults.set(id, forKey: Keys.display)
            }
        }
    }

    /// Which displays get a notch when more than one is connected.
    @Published var notchScope: NotchScreenScope {
        didSet { defaults.set(notchScope.rawValue, forKey: Keys.scope) }
    }

    /// The preferred limit window to show for Antigravity provider (automatic, 5h, or weekly).
    @Published var antigravityHeadlineLimit: AntigravityHeadlineLimit {
        didSet { defaults.set(antigravityHeadlineLimit.rawValue, forKey: Keys.antigravityHeadlineLimit) }
    }

    /// The preferred model group to show for Antigravity provider (Gemini or Claude and GPT models).
    @Published var antigravityHeadlineModel: AntigravityHeadlineModel {
        didSet { defaults.set(antigravityHeadlineModel.rawValue, forKey: Keys.antigravityHeadlineModel) }
    }

    /// Whether the Antigravity hover card also lists the model group the
    /// reader did not choose. Someone who only uses Gemini has no use for an
    /// untouched Claude and GPT allowance taking half the card.
    @Published var showAntigravityOtherModels: Bool {
        didSet { defaults.set(showAntigravityOtherModels, forKey: Keys.showAntigravityOtherModels) }
    }

    /// Where along that edge the notch sits, nudged from the centred default
    /// by ⌥-dragging the pill. One value per edge — moving it on the right
    /// should not silently relocate it on the top too — so this is read and
    /// written through `offset(for:)`/`setOffset(_:for:)` rather than exposed
    /// as a single published value the way the other settings are.
    func offset(for edge: NotchEdge) -> CGFloat {
        CGFloat(defaults.double(forKey: Self.offsetKey(for: edge)))
    }

    func setOffset(_ offset: CGFloat, for edge: NotchEdge) {
        defaults.set(Double(offset), forKey: Self.offsetKey(for: edge))
    }

    private static func offsetKey(for edge: NotchEdge) -> String { "notchOffset.\(edge.rawValue)" }

    @Published var resetTimeFormat: ResetTimeFormat {
        didSet { defaults.set(resetTimeFormat.rawValue, forKey: Keys.resetTimeFormat) }
    }

    @Published var showUsagePace: Bool {
        didSet { defaults.set(showUsagePace, forKey: Self.showUsagePaceKey) }
    }

    @Published var codedockEnabled: Bool {
        didSet { defaults.set(codedockEnabled, forKey: Self.codedockKey) }
    }

    @Published var codedockLook: String {
        didSet { defaults.set(codedockLook, forKey: Self.codedockLookKey) }
    }

    @Published var codedockOnLeft: Bool {
        didSet { defaults.set(codedockOnLeft ? "left" : "right", forKey: Self.codedockSideKey) }
    }

    /// Whether Claude's big ring shows the day's share of the weekly limit
    /// instead of the session. See `DailyPace`.
    @Published var claudeDailyPaceRing: Bool {
        didSet { defaults.set(claudeDailyPaceRing, forKey: Keys.claudeDailyPaceRing) }
    }

    /// The ring leads with the fullest limit a provider reports instead of the one it declares.
    @Published var fullestLimitHeadline: Bool {
        didSet { defaults.set(fullestLimitHeadline, forKey: Keys.fullestLimitHeadline) }
    }

    /// Whether Spark and code-review Codex windows appear in the hover card.
    /// On by default so a first launch shows them; the ring still follows
    /// the main Codex window either way.
    @Published var showCodexExtraLimits: Bool {
        didSet { defaults.set(showCodexExtraLimits, forKey: Keys.showCodexExtraLimits) }
    }

    /// Whether DeepSeek's current peak/off-peak billing phase is shown in its
    /// usage card. Enabled by default because the card's pricing rows are
    /// useful only when the rule is visible and understood.
    @Published var deepSeekPricingEnabled: Bool {
        didSet { defaults.set(deepSeekPricingEnabled, forKey: Keys.deepSeekPricingEnabled) }
    }

    /// The locally maintained DeepSeek billing rule. It is stored as one
    /// Codable value so adding another rule field does not scatter more keys
    /// through the preferences store.
    @Published var deepSeekPricingSchedule: DeepSeekPricing.Schedule {
        didSet {
            let normalized = deepSeekPricingSchedule.normalized
            if normalized != deepSeekPricingSchedule {
                deepSeekPricingSchedule = normalized
                return
            }
            guard let data = try? JSONEncoder().encode(deepSeekPricingSchedule) else { return }
            defaults.set(data, forKey: Keys.deepSeekPricingSchedule)
        }
    }

    func resetDeepSeekPricingSchedule() {
        deepSeekPricingSchedule = .current
    }

    /// How DeepSeek's indicator is displayed: current usable credit balance
    /// directly without lifetime spend percentage, or lifetime spend percentage.
    @Published var deepSeekDisplayMode: DeepSeekDisplayMode {
        didSet { defaults.set(deepSeekDisplayMode.rawValue, forKey: Keys.deepSeekDisplayMode) }
    }

    /// Whether the weekly limit gets a ring of its own, and where it sits.
    @Published var showsNotchReadings: Bool {
        didSet { defaults.set(showsNotchReadings, forKey: "showsNotchReadings") }
    }
    @Published var weeklyReading: Bool {
        didSet { defaults.set(weeklyReading, forKey: "weeklyReading") }
    }
    func nickname(for providerID: String) -> String? { accountNicknames[providerID] }

    /// Whether the notch reads what is left rather than what is spent: the
    /// figure under each ring, the arcs' sweep, and the card's bars and
    /// percentages.
    ///
    /// Off by default: used is what the notch has always drawn, and flipping
    /// it changes what every meter means. Bands still judge by what is
    /// spent — colour answers how bad, sweep answers how much — and the
    /// usage pace still compares spent against elapsed, which is the only
    /// comparison a deficit can be computed from.
    @Published var showsRemainingInNotch: Bool {
        didSet { defaults.set(showsRemainingInNotch, forKey: Self.showsRemainingInNotchKey) }
    }

    /// Whether a spent window shuts the rings beside it. A spent 5-hour with
    /// a healthy week, or the reverse, leaves rings that read usable and are
    /// not: with this on, both rings say shut instead — dark grey where the
    /// notch reads what is left, the red 100% earns where it reads spent.
    ///
    /// 本地默认关闭：开启前保持原有额度环外观。
    @Published var shutRingsWhenSpent: Bool {
        didSet { defaults.set(shutRingsWhenSpent, forKey: Keys.shutRingsWhenSpent) }
    }

    /// In what order the notch draws its rings: the manual arrangement
    /// dragging built, most remaining first, or quota expiring soonest
    /// first. See `RingOrder` for why it is one choice rather than two
    /// switches.
    ///
    /// Manual by default: the manual arrangement is what dragging built,
    /// and re-sorting unasked would strand it.
    @Published var ringOrder: RingOrder {
        didSet { defaults.set(ringOrder.rawValue, forKey: Keys.ringOrder) }
    }

    /// Whether accounts with nothing left to spend leave the notch: the
    /// headline window or the weekly allowance at 0% remaining. Stale
    /// readings stay — an old number is not proof the account is empty.
    ///
    /// Off by default: rings disappearing unasked would strand the manual
    /// arrangement, and an empty ring is still information about the account.
    @Published var hideDepletedAccounts: Bool {
        didSet { defaults.set(hideDepletedAccounts, forKey: Keys.hideDepletedAccounts) }
    }

    /// In "Show on hover", holds the notch open while any session is busy or
    /// waiting on you, and hands it back to the pointer once none is.
    @Published var keepOpenWhileSessionActive: Bool {
        didSet { defaults.set(keepOpenWhileSessionActive, forKey: Keys.keepOpenWhileSessionActive) }
    }

    @Published var weeklyRingDashed: Bool {
        didSet { defaults.set(weeklyRingDashed, forKey: Keys.weeklyRingDashed) }
    }

    @Published var weeklyRing: WeeklyRing {
        didSet { defaults.set(weeklyRing.rawValue, forKey: Keys.weeklyRing) }
    }

    @Published var amountRingStyle: AmountRingStyle {
        didSet { defaults.set(amountRingStyle.rawValue, forKey: Keys.amountRingStyle) }
    }

    /// Whether the move handle's arc is drawn above the notch.
    @Published var showsMoveHandle: Bool {
        didSet { defaults.set(showsMoveHandle, forKey: Keys.showsMoveHandle) }
    }

    @Published var showsSettingsHandle: Bool {
        didSet { defaults.set(showsSettingsHandle, forKey: Keys.showsSettingsHandle) }
    }

    /// The colour used for positive usage and active-work indicators.
    @Published var accentColor: AccentColorChoice {
        didSet { defaults.set(accentColor.rawValue, forKey: Keys.accentColor) }
    }

    /// The colour used for positive usage and active-work indicators.
    @Published var notchAccentColor: AccentColorChoice {
        didSet { defaults.set(notchAccentColor.rawValue, forKey: Keys.notchAccentColor) }
    }
    /// The material the expanded notch, tooltip and settings orb are painted with.
    @Published var notchSurfaceStyle: NotchSurfaceStyle {
        didSet { defaults.set(notchSurfaceStyle.rawValue, forKey: Keys.notchSurfaceStyle) }
    }

    @Published var watchLimit: Double {
        didSet {
            let clamped = min(max(watchLimit.isFinite ? watchLimit : 0.50, 0.01), criticalLimit - 0.01)
            if clamped != watchLimit { watchLimit = clamped }
            defaults.set(watchLimit, forKey: Keys.watchLimit)
        }
    }

    @Published var criticalLimit: Double {
        didSet {
            let clamped = min(max(criticalLimit.isFinite ? criticalLimit : 0.70, watchLimit + 0.01), 1.0)
            if clamped != criticalLimit { criticalLimit = clamped }
            defaults.set(criticalLimit, forKey: Keys.criticalLimit)
        }
    }

    /// Use the original discrete bands or a continuous green-to-red ramp.
    @Published var colorTransitionStyle: ColorTransitionStyle {
        didSet { defaults.set(colorTransitionStyle.rawValue, forKey: Keys.colorTransitionStyle) }
    }

    func resetUsageLimits() {
        watchLimit = 0.01
        criticalLimit = 0.70
        watchLimit = 0.50
    }

    /// Spinning arc or breathing disc — see `BusyIndicatorStyle`.
    @Published var busyIndicatorStyle: BusyIndicatorStyle {
        didSet { defaults.set(busyIndicatorStyle.rawValue, forKey: Keys.busyIndicatorStyle) }
    }

    /// The language the app itself speaks.
    ///
    /// `.system` follows the Mac. Written through `L10n.apply` so the store
    /// and the change notification stay a single write.
    @Published var language: AppLanguage {
        didSet {
            language.apply(to: defaults)
            defaults.set(language.rawValue, forKey: L10n.languageDefaultsKey)
            if defaults === UserDefaults.standard { L10n.apply(language) }
        }
    }

    /// Where the app itself shows up: Dock, menu bar, or nowhere.
    /// Where every notification goes: the notch, or a banner. One choice for
    /// all of them; which events notify stays a switch per event.
    @Published var notificationChannel: NotificationChannel {
        didSet { defaults.set(notificationChannel.rawValue, forKey: Keys.notificationChannel) }
    }

    /// Whether the menu bar item shows five-hour limits instead of its icon.
    ///
    /// Off unless switched on. The item is the way into an app that has left
    /// the Dock, and an update that swapped it for a readout several times as
    /// wide — pushing everything beside it along, and on a notched MacBook
    /// perhaps off the bar altogether — would be a change nobody asked for.
    @Published var showsLimitsInMenuBar: Bool {
        didSet { defaults.set(showsLimitsInMenuBar, forKey: Keys.showsLimitsInMenuBar) }
    }

    /// Whether providers with a weekly allowance add its compact ring to the
    /// existing limit readout. Off by default so upgrades keep the exact menu
    /// bar width and appearance they had before this setting existed.
    @Published var showsWeeklyLimitInMenuBar: Bool {
        didSet { defaults.set(showsWeeklyLimitInMenuBar, forKey: Keys.showsWeeklyLimitInMenuBar) }
    }

    /// What a plain click on the item does. `.menu` is what it has always
    /// done, and the menu stays a right-click away whatever is chosen: with
    /// the app out of the Dock the menu is the only way to Settings and Quit.
    @Published var menuBarClickAction: MenuBarClickAction {
        didSet { defaults.set(menuBarClickAction.rawValue, forKey: Keys.menuBarClickAction) }
    }

    /// How much of each reading the item prints. `.automatic` is the rule it
    /// has always followed — two readings with countdowns, shares alone past
    /// that — now answerable by whoever has to live with the width.
    @Published var menuBarReading: MenuBarReading {
        didSet { defaults.set(menuBarReading.rawValue, forKey: Keys.menuBarReading) }
    }

    /// Whether the menu bar presents text, compact markers, or usage bars.
    /// `.text` is the default because it preserves the original layout.
    @Published var menuBarVisualMode: MenuBarVisualMode {
        didSet { defaults.set(menuBarVisualMode.rawValue, forKey: Keys.menuBarVisualMode) }
    }

    /// How the item shows that an agent is working. `.pulse` is what it has
    /// always done, so an upgrade changes nothing; the other two exist because
    /// movement in the menu bar is not everyone's idea of an indicator, and
    /// stopping it used to mean turning Reduce Motion on for the whole Mac.
    @Published var menuBarActivityStyle: MenuBarActivityStyle {
        didSet { defaults.set(menuBarActivityStyle.rawValue, forKey: Keys.menuBarActivityStyle) }
    }

    /// The providers the menu bar summarises when it does, as ids. Nil until
    /// the first choice — see `MenuBarLimits` for what that reads as. From
    /// then on it is the ones that are on, so a provider that turns up later
    /// stays out of the bar until someone puts it there.
    ///
    /// Never written alongside `connectedProviders`: one is what the menu bar
    /// shows, the other what Codenotch reads, and `MenuBarLimits` says why the
    /// two stay apart.
    @Published private(set) var menuBarProviders: Set<String>? {
        didSet {
            if let menuBarProviders {
                defaults.set(menuBarProviders.sorted(), forKey: Keys.menuBarProviders)
            } else {
                defaults.removeObject(forKey: Keys.menuBarProviders)
            }
        }
    }

    /// Both halves of the menu bar choice, the way the status item takes them.
    var menuBarLimits: MenuBarLimits {
        MenuBarLimits(isOn: showsLimitsInMenuBar, chosen: menuBarProviders)
    }

    @Published var appPresence: AppPresence {
        didSet { defaults.set(appPresence.rawValue, forKey: Keys.presence) }
    }

    /// The language the app speaks from its next launch on.
    ///
    /// Backed directly by the `AppleLanguages` override in this app's own
    /// defaults domain rather than by a key of our own: System Settings writes
    /// the same key for a per-app language, so a choice made there is what the
    /// picker shows, and there is no second source to drift out of sync.

    /// The language choice as it stood when this process launched — what the
    /// running UI is actually speaking. `language` writes take effect on the
    /// next launch, so the settings page compares the two to know when to say
    /// so.
    let appliedLanguage: AppLanguage

    /// The defaults domain `language` reads its override from. The bundle id
    /// in the app; injectable because a test's scratch suite is its own
    /// domain, and nil there means "no override tracking".
    private let domainName: String?

    @Published var announceSessionStart: Bool {
        didSet { defaults.set(announceSessionStart, forKey: Keys.announceSessionStart) }
    }

    @Published var sessionStartPeekDuration: PeekDuration {
        didSet { defaults.set(sessionStartPeekDuration.rawValue, forKey: Keys.sessionStartPeekDuration) }
    }

    @Published var sessionStartSound: Bool {
        didSet { defaults.set(sessionStartSound, forKey: Keys.sessionStartSound) }
    }

    @Published var sessionStartSoundName: String {
        didSet { defaults.set(sessionStartSoundName, forKey: Keys.sessionStartSoundName) }
    }

    /// The providers whose card in the menu is opened out, as ids.
    ///
    /// Closed is the base state, and closed is not nothing: the card still
    /// carries what the limits say — the windows, their bars, the percentages,
    /// the resets, and a block if there is one. What the switch adds is
    /// everything the notch's tooltip carries besides: the live sessions, a
    /// local model's readings, Codex's unused resets and account activity,
    /// DeepSeek's usage breakdown.
    ///
    /// Presentation only, and per provider. Nothing here decides what is read
    /// or how often — the same distinction `menuBarProviders` keeps.
    @Published private(set) var expandedDetailProviders: Set<String> {
        didSet {
            guard expandedDetailProviders != oldValue else { return }
            defaults.set(expandedDetailProviders.sorted(), forKey: Keys.expandedDetailProviders)
        }
    }

    func isDetailExpanded(_ providerID: String) -> Bool {
        expandedDetailProviders.contains(providerID)
    }

    func setDetailExpanded(_ expanded: Bool, for providerID: String) {
        if expanded {
            expandedDetailProviders.insert(providerID)
        } else {
            expandedDetailProviders.remove(providerID)
        }
    }

    /// Open the notch for a few seconds when an agent stops working.
    ///
    /// On by default: the app already knows the moment a session ends, and a
    /// user who installed a thing that watches sessions is unlikely to want
    /// that particular fact kept from them. It is a peek, not a notification —
    /// nothing to dismiss, and it takes no focus.
    @Published var announceSessionEnd: Bool {
        didSet { defaults.set(announceSessionEnd, forKey: Keys.announceSessionEnd) }
    }

    /// How long that peek lasts.
    @Published var peekDuration: PeekDuration {
        didSet { defaults.set(peekDuration.rawValue, forKey: Keys.peekDuration) }
    }

    /// Sound the system alert alongside the peek.
    ///
    /// Separate from the peek because they fail differently: the peek is no use
    /// on another Space or behind a full-screen window, and the sound is no use
    /// in a meeting. Kept switchable on its own so neither one forces the
    /// other.
    @Published var sessionEndSound: Bool {
        didSet { defaults.set(sessionEndSound, forKey: Keys.sessionEndSound) }
    }

    @Published var sessionSoundVolume: Double {
        didSet {
            let normalized = SessionChime.normalizedVolume(sessionSoundVolume)
            if normalized != sessionSoundVolume {
                sessionSoundVolume = normalized
                return
            }
            defaults.set(sessionSoundVolume, forKey: Keys.sessionSoundVolume)
        }
    }

    /// Which sound a finished turn makes.
    @Published var sessionEndSoundName: String {
        didSet { defaults.set(sessionEndSoundName, forKey: Keys.sessionEndSoundName) }
    }

    /// And which one a session blocked on you makes.
    ///
    /// A separate choice because the two say different things — one is "that's
    /// done", the other is "you are the hold-up" — and a single sound for both
    /// makes the second one easy to ignore.
    @Published var sessionBlockedSoundName: String {
        didSet { defaults.set(sessionBlockedSoundName, forKey: Keys.sessionBlockedSoundName) }
    }

    /// Show a notification modal from the notch when a provider's limit resets.
    @Published var announceUsageReset: Bool {
        didSet { defaults.set(announceUsageReset, forKey: Keys.announceUsageReset) }
    }

    /// Sound an alert alongside the usage reset notification modal.
    @Published var usageResetSound: Bool {
        didSet { defaults.set(usageResetSound, forKey: Keys.usageResetSound) }
    }

    /// Which sound a usage reset notification makes.
    @Published var usageResetSoundName: String {
        didSet { defaults.set(usageResetSoundName, forKey: Keys.usageResetSoundName) }
    }

    /// Show a notification modal from the notch when a provider's session limit is reached.
    @Published var announceSessionLimitReached: Bool {
        didSet { defaults.set(announceSessionLimitReached, forKey: Keys.announceSessionLimitReached) }
    }

    /// Show a notification modal from the notch when a provider's weekly limit is reached.
    @Published var announceWeeklyLimitReached: Bool {
        didSet { defaults.set(announceWeeklyLimitReached, forKey: Keys.announceWeeklyLimitReached) }
    }

    /// Sound an alert alongside the limit reached notification modal.
    @Published var limitReachedSound: Bool {
        didSet { defaults.set(limitReachedSound, forKey: Keys.limitReachedSound) }
    }

    /// Which sound a limit reached notification makes.
    @Published var limitReachedSoundName: String {
        didSet { defaults.set(limitReachedSoundName, forKey: Keys.limitReachedSoundName) }
    }

    /// The ceiling the Gemini API ring fills against, counted in tokens.
    ///
    /// In tokens rather than money because a bare `GEMINI_API_KEY` publishes no
    /// limit of any kind — there is nothing to read, so the ceiling has to come
    /// from the user — and because prices change under the app while a token
    /// stays a token. `nil` means no ceiling, which is the honest default: the
    /// key is billed per token with no cap.
    @Published var geminiAPIMonthlyTokenBudget: Int? {
        didSet {
            if let budget = geminiAPIMonthlyTokenBudget, budget > 0 {
                defaults.set(budget, forKey: Keys.geminiAPIMonthlyTokenBudget)
                manualPlanCeilings["gemini-api"] = budget
            } else {
                defaults.removeObject(forKey: Keys.geminiAPIMonthlyTokenBudget)
                manualPlanCeilings.removeValue(forKey: "gemini-api")
            }
        }
    }

    /// Global plan ceiling determination mode.
    @Published var planCeilingMode: PlanCeilingMode {
        didSet { defaults.set(planCeilingMode.rawValue, forKey: Keys.planCeilingMode) }
    }

    /// Warning threshold percentage for plan ceiling alerts (default 80%).
    @Published var ceilingWarningThreshold: Int {
        didSet { defaults.set(ceilingWarningThreshold, forKey: Keys.ceilingWarningThreshold) }
    }

    /// Per-provider manual plan ceilings.
    @Published var manualPlanCeilings: [String: Int] {
        didSet {
            if let data = try? JSONEncoder().encode(manualPlanCeilings) {
                defaults.set(data, forKey: Keys.manualPlanCeilings)
            }
        }
    }

    /// Per-provider observed peak usage counts.
    @Published var observedPeakUsage: [String: Int] {
        didSet {
            if let data = try? JSONEncoder().encode(observedPeakUsage) {
                defaults.set(data, forKey: Keys.observedPeakUsage)
            }
        }
    }

    /// Records observed usage to update peak usage when higher.
    func recordPeakUsage(providerID: String, used: Int) {
        guard used > 0 else { return }
        let current = observedPeakUsage[providerID] ?? 0
        if used > current {
            observedPeakUsage[providerID] = used
        }
    }

    /// Sets or clears a manual ceiling for a provider.
    func setManualCeiling(_ ceiling: Int?, for providerID: String) {
        if let ceiling, ceiling > 0 {
            manualPlanCeilings[providerID] = ceiling
        } else {
            manualPlanCeilings.removeValue(forKey: providerID)
        }
        if providerID == "gemini-api" {
            geminiAPIMonthlyTokenBudget = ceiling
        }
    }

    /// Calculates the effective ceiling and whether it is inferred.
    func effectiveCeiling(for providerID: String) -> (ceiling: Int?, isInferred: Bool) {
        let manual = manualPlanCeilings[providerID] ?? (providerID == "gemini-api" ? geminiAPIMonthlyTokenBudget : nil)
        let peak = observedPeakUsage[providerID] ?? 0
        let inferred = peak > 0 ? PlanCeiling.infer(from: peak) : nil

        switch planCeilingMode {
        case .manual:
            return (manual, false)
        case .inferred:
            return (inferred, true)
        case .hybrid:
            if let manual, manual > 0 {
                return (manual, false)
            } else if let inferred, inferred > 0 {
                return (inferred, true)
            } else {
                return (nil, false)
            }
        }
    }

    /// User-declared request/event limit for the manual provider.
    @Published var manualProviderLimit: Int? {
        didSet {
            if let limit = manualProviderLimit, limit > 0 {
                defaults.set(limit, forKey: Keys.manualProviderLimit)
            } else {
                defaults.removeObject(forKey: Keys.manualProviderLimit)
            }
        }
    }

    /// Reset window schedule identifier for the manual provider.
    @Published var manualProviderSchedule: String {
        didSet { defaults.set(manualProviderSchedule, forKey: Keys.manualProviderSchedule) }
    }

    /// Which MiniMax console the Coding Plan is read from.
    ///
    /// International and China mainland are different hosts, and a key issued
    /// on one is refused by the other. Absent means never chosen, which is
    /// international.
    @Published var minimaxRegion: MiniMaxRegion {
        didSet { defaults.set(minimaxRegion.rawValue, forKey: Keys.minimaxRegion) }
    }

    /// Where DeepSeek is read from: the Codenotch sign-in (balance, spend and
    /// usage detail) or an API key (balance only). Absent means the sign-in,
    /// which is what DeepSeek always used.
    @Published var deepSeekSource: DeepSeekSource {
        didSet { defaults.set(deepSeekSource.rawValue, forKey: Keys.deepSeekSource) }
    }

    /// The version whose changes have already been shown.
    ///
    /// Written when the What's New dialogue is dismissed rather than when it
    /// opens, so a crash in between cannot swallow the one launch it was going
    /// to appear on.
    @Published var lastSeenVersion: String? {
        didSet { defaults.set(lastSeenVersion, forKey: Keys.lastSeenVersion) }
    }

    @Published var launchAtLogin: Bool {
        didSet {
            guard launchAtLogin != Self.isRegisteredForLogin else { return }
            applyLaunchAtLogin()
        }
    }

    /// Set when the login-item request was refused, so the UI can say so rather
    /// than quietly flipping the switch back.
    @Published private(set) var launchAtLoginProblem: String?

    private let defaults: UserDefaults
    private enum Keys {
        /// The old off-list. Kept so a 1.9 install can invert it once.
        static let disconnected = "hiddenProviders"
        static let connected = "connectedProviders"
        static let seen = "seenProviders"
        static let disabledModels = "disabledModels"
        static let ollamaEndpoint = "ollamaEndpoint"
        static let phoneLinkEnabled = "phoneLinkEnabled"
        static let phoneLinkPort = "phoneLinkPort"

        static let lmstudioEndpoint = "lmstudioEndpoint"
        static let customEndpoints = "customEndpoints"
        static let omlxEndpoint = "omlxEndpoint"
        static let introducedOllama = "introducedOllama"
        static let migratedOllamaID = "migratedOllamaLocalID"
        static let ollamaMetricsEnabled = "ollamaMetricsEnabled"
        static let mutedAlerts = "mutedAlertProviders"
        static let accountNicknames = "accountNicknames"
        static let hasLaunched = "hasLaunchedBefore"
        static let visibility = "notchVisibility"
        static let triggerHeight = "notchTriggerHeight"
        static let hoverDelay = "notchHoverDelay"
        static let autoHideMode = "autoHideMode"
        static let foldsForFullScreen = "foldsForFullScreen"
        static let presence = "appPresence"
        static let notificationChannel = "notificationChannel"
        static let showsLimitsInMenuBar = "showsLimitsInMenuBar"
        static let showsWeeklyLimitInMenuBar = "showsWeeklyLimitInMenuBar"
        static let menuBarActivityStyle = "menuBarActivityStyle"
        static let menuBarReading = "menuBarReading"
        static let menuBarVisualMode = "menuBarVisualMode"
        static let menuBarClickAction = "menuBarClickAction"
        static let menuBarProviders = "menuBarProviders"
        static let expandedDetailProviders = "expandedDetailProviders"
        static let edge = "notchEdge"
        // A new key, so there is nothing under the old app name to migrate.
        static let size = "notchSize"
        static let usesCustomSize = "usesCustomNotchScale"
        static let customSize = "customNotchScale"
        static let fontSizeOption = "fontSizeOption"
        static let display = "notchDisplay"
        static let resetTimeFormat = "resetTimeFormat"
        static let scope = "notchScope"
        static let accentColor = "accentColor"
        static let notchAccentColor = "notchAccentColor"
        // A new key, so there is nothing under the old app name to migrate.
        static let weeklyRing = "weeklyRing"
        static let weeklyRingDashed = "weeklyRingDashed"
        static let amountRingStyle = "amountRingStyle"
        static let showsMoveHandle = "showsMoveHandle"
        static let showsSettingsHandle = "showsSettingsHandle"
        static let shutRingsWhenSpent = "shutRingsWhenSpent"
        static let autoOrderByRemaining = "autoOrderByRemaining"
        static let autoOrderByDeficit = "autoOrderByDeficit"
        static let ringOrder = "ringOrder"
        static let hideDepletedAccounts = "hideDepletedAccounts"
        static let keepOpenWhileSessionActive = "keepOpenWhileSessionActive"
        static let claudeDailyPaceRing = "claudeDailyPaceRing"
        static let notchSurfaceStyle = "notchSurfaceStyle"
        static let watchLimit = "watchLimit"
        static let criticalLimit = "criticalLimit"
        static let colorTransitionStyle = "colorTransitionStyle"
        static let busyIndicatorStyle = "busyIndicatorStyle"
        static let remoteHosts = "remoteHosts"
        static let configuredProfiles = "configuredProfiles"
        /// Entries written when remote hosts were Claude-only. Read once on
        /// the way to the new key, then dropped — the shapes match, and kinds
        /// default to Claude.
        static let remoteClaudeHosts = "remoteClaudeHosts"
        static let lastSeenVersion = "lastSeenVersion"
        static let order = "providerOrder"
        static let announceSessionEnd = "announceSessionEnd"
        static let announceSessionStart = "announceSessionStart"
        static let sessionStartPeekDuration = "sessionStartPeekDuration"
        static let sessionStartSound = "sessionStartSound"
        static let sessionStartSoundName = "sessionStartSoundName"
        static let sessionEndSound = "sessionEndSound"
        static let sessionSoundVolume = "sessionSoundVolume"
        static let peekDuration = "peekDuration"
        static let sessionEndSoundName = "sessionEndSoundName"
        static let sessionBlockedSoundName = "sessionBlockedSoundName"
        static let announceUsageReset = "announceUsageReset"
        static let usageResetSound = "usageResetSound"
        static let usageResetSoundName = "usageResetSoundName"
        static let announceSessionLimitReached = "announceSessionLimitReached"
        static let announceWeeklyLimitReached = "announceWeeklyLimitReached"
        static let limitReachedSound = "limitReachedSound"
        static let limitReachedSoundName = "limitReachedSoundName"
        /// A new key, so there is nothing under the old app name to migrate.
        static let geminiAPIMonthlyTokenBudget = "geminiAPIMonthlyTokenBudget"
        static let manualProviderLimit = "manualProviderLimit"
        static let manualProviderSchedule = "manualProviderSchedule"
        static let minimaxRegion = "minimaxRegion"
        static let fullestLimitHeadline = "fullestLimitHeadline"
        static let antigravityHeadlineLimit = "antigravityHeadlineLimit"
        static let antigravityHeadlineModel = "antigravityHeadlineModel"
        static let showAntigravityOtherModels = "showAntigravityOtherModels"
        static let deepSeekPricingEnabled = "deepSeekPricingEnabled"
        static let deepSeekPricingSchedule = "deepSeekPricingSchedule"
        static let deepSeekSource = "deepSeekSource"
        static let deepSeekDisplayMode = "deepSeekDisplayMode"
        static let showCodexExtraLimits = "showCodexExtraLimits"
        static let planCeilingMode = "planCeilingMode"
        static let ceilingWarningThreshold = "ceilingWarningThreshold"
        static let manualPlanCeilings = "manualPlanCeilings"
        static let observedPeakUsage = "observedPeakUsage"
    }

    nonisolated static func storedDeepSeekDisplayMode(
        defaults: UserDefaults = .standard
    ) -> DeepSeekDisplayMode {
        guard let value = defaults.string(forKey: Keys.deepSeekDisplayMode),
              let mode = DeepSeekDisplayMode(rawValue: value)
        else { return .balance }
        return mode
    }

    /// The budget read straight from disk, off the main actor.
    ///
    /// The Gemini API provider is an actor and asks for this on every fetch, and
    /// `@Published` state is main-actor-isolated where `UserDefaults` is
    /// thread-safe — so the provider reads the store, not the object.
    nonisolated static func storedGeminiAPIMonthlyTokenBudget(
        defaults: UserDefaults = .standard
    ) -> Int? {
        guard let budget = defaults.object(forKey: Keys.geminiAPIMonthlyTokenBudget) as? Int,
              budget > 0
        else {
            // Also check manualPlanCeilings in case it was stored there
            let dict = storedManualPlanCeilings(defaults: defaults)
            if let budget = dict["gemini-api"], budget > 0 { return budget }
            return nil
        }
        return budget
    }

    nonisolated static func storedPlanCeilingMode(defaults: UserDefaults = .standard) -> PlanCeilingMode {
        guard let raw = defaults.string(forKey: Keys.planCeilingMode),
              let mode = PlanCeilingMode(rawValue: raw)
        else { return .hybrid }
        return mode
    }

    nonisolated static func storedCeilingWarningThreshold(defaults: UserDefaults = .standard) -> Int {
        let threshold = defaults.integer(forKey: Keys.ceilingWarningThreshold)
        return threshold > 0 ? threshold : 80
    }

    nonisolated static func storedManualPlanCeilings(defaults: UserDefaults = .standard) -> [String: Int] {
        guard let data = defaults.data(forKey: Keys.manualPlanCeilings),
              let dict = try? JSONDecoder().decode([String: Int].self, from: data)
        else { return [:] }
        return dict
    }

    nonisolated static func storedObservedPeakUsage(defaults: UserDefaults = .standard) -> [String: Int] {
        guard let data = defaults.data(forKey: Keys.observedPeakUsage),
              let dict = try? JSONDecoder().decode([String: Int].self, from: data)
        else { return [:] }
        return dict
    }

    nonisolated static func storedEffectiveCeiling(for providerID: String, defaults: UserDefaults = .standard) -> Int? {
        let mode = storedPlanCeilingMode(defaults: defaults)
        let manualDict = storedManualPlanCeilings(defaults: defaults)
        let manual = manualDict[providerID] ?? (providerID == "gemini-api" ? storedGeminiAPIMonthlyTokenBudget(defaults: defaults) : nil)
        let peaks = storedObservedPeakUsage(defaults: defaults)
        let peak = peaks[providerID] ?? 0
        let inferred = peak > 0 ? PlanCeiling.infer(from: peak) : nil

        switch mode {
        case .manual:
            return manual
        case .inferred:
            return inferred
        case .hybrid:
            return (manual != nil && manual! > 0) ? manual : inferred
        }
    }

    nonisolated static func storedManualProviderLimit(
        defaults: UserDefaults = .standard
    ) -> Int? {
        guard let limit = defaults.object(forKey: Keys.manualProviderLimit) as? Int,
              limit > 0
        else { return nil }
        return limit
    }

    nonisolated static func storedManualProviderSchedule(
        defaults: UserDefaults = .standard
    ) -> ManualResetSchedule {
        guard let raw = defaults.string(forKey: Keys.manualProviderSchedule),
              let schedule = ManualResetSchedule.from(identifier: raw)
        else { return .interval(3 * 3600) }
        return schedule
    }

    nonisolated static func storedAntigravityHeadlineLimit(
        defaults: UserDefaults = .standard
    ) -> AntigravityHeadlineLimit {
        guard let value = defaults.string(forKey: Keys.antigravityHeadlineLimit),
              let limit = AntigravityHeadlineLimit(rawValue: value)
        else { return .automatic }
        return limit
    }

    nonisolated static func storedAntigravityHeadlineModel(
        defaults: UserDefaults = .standard
    ) -> AntigravityHeadlineModel {
        guard let value = defaults.string(forKey: Keys.antigravityHeadlineModel),
              let model = AntigravityHeadlineModel(rawValue: value)
        else { return .gemini }
        return model
    }

    /// Read off the main actor for the same reason as
    /// `storedShowCodexExtraLimits`. Absent means on, the card as it was.
    nonisolated static func storedShowAntigravityOtherModels(
        defaults: UserDefaults = .standard
    ) -> Bool {
        defaults.object(forKey: Keys.showAntigravityOtherModels) as? Bool ?? true
    }

    /// Whether extra Codex windows (Spark, code review) are shown, read off
    /// the main actor.
    ///
    /// The Codex provider is an actor and asks for this on every fetch, and
    /// `@Published` state is main-actor-isolated where `UserDefaults` is
    /// thread-safe — so the provider reads the store, not the object. Absent
    /// means on: a first launch should show them. `bool(forKey:)` cannot stand
    /// in for that default — it answers false for a key that was never written.
    nonisolated static func storedShowCodexExtraLimits(
        defaults: UserDefaults = .standard
    ) -> Bool {
        defaults.object(forKey: Keys.showCodexExtraLimits) as? Bool ?? true
    }

    /// Remote hosts read straight from disk, off the main actor.
    ///
    /// Copy that only has a provider id — the tooltip's sign-in guidance —
    /// needs the `user@host` behind it, and `@Published` state is
    /// main-actor-isolated where `UserDefaults` is thread-safe.
    nonisolated static func storedRemoteHosts(
        defaults: UserDefaults = .standard
    ) -> [RemoteHost] {
        for key in [Keys.remoteHosts, Keys.remoteClaudeHosts] {
            if let data = defaults.data(forKey: key),
               let hosts = try? JSONDecoder().decode([RemoteHost].self, from: data) {
                return hosts
            }
        }
        return []
    }

    /// The DeepSeek source read straight from disk, off the main actor, for
    /// the same reason as the MiniMax region below.
    nonisolated static func storedDeepSeekSource(
        defaults: UserDefaults = .standard
    ) -> DeepSeekSource {
        DeepSeekSource(rawValue: defaults.string(forKey: Keys.deepSeekSource) ?? "") ?? .web
    }

    nonisolated static func storedConfiguredProfiles(
        defaults: UserDefaults = .standard
    ) -> [ConfiguredProfile] {
        guard let data = defaults.data(forKey: Keys.configuredProfiles),
              let profiles = try? JSONDecoder().decode([ConfiguredProfile].self, from: data)
        else { return [] }
        return profiles
    }

    /// The MiniMax region read straight from disk, off the main actor.
    ///
    /// The provider is an actor and asks for this on every fetch, and
    /// `@Published` state is main-actor-isolated where `UserDefaults` is
    /// thread-safe — so the provider reads the store, not the object.
    nonisolated static func storedMinimaxRegion(
        defaults: UserDefaults = .standard
    ) -> MiniMaxRegion {
        guard let value = defaults.string(forKey: Keys.minimaxRegion),
              let region = MiniMaxRegion(rawValue: value)
        else { return .international }
        return region
    }

    nonisolated static func storedCustomEndpoints(
        defaults: UserDefaults = .standard
    ) -> [CustomEndpoint] {
        guard let data = defaults.data(forKey: Keys.customEndpoints),
              let endpoints = try? JSONDecoder().decode([CustomEndpoint].self, from: data)
        else { return [] }
        return endpoints
    }

    private static func sameEndpointUsageSource(_ a: CustomEndpoint, _ b: CustomEndpoint) -> Bool {
        a.baseURL == b.baseURL && a.apiType == b.apiType && a.headerKey == b.headerKey
            && a.usageSource == b.usageSource && a.usagePreset == b.usagePreset
            && a.usageURL == b.usageURL && a.usageRecordsPath == b.usageRecordsPath
            && a.usageModelField == b.usageModelField && a.usageTokenField == b.usageTokenField
            && a.usageModelFilter == b.usageModelFilter && a.usageAuthentication == b.usageAuthentication
            && a.trackingUnit == b.trackingUnit
    }

    static func updateStoredCustomEndpoint(
        _ endpoint: CustomEndpoint,
        defaults: UserDefaults = .standard
    ) {
        var endpoints = storedCustomEndpoints(defaults: defaults)
        guard let index = endpoints.firstIndex(where: { $0.id == endpoint.id }) else { return }
        // 采样结束时用户可能已编辑或停用端点，只回填同一查询来源的读数。
        let latest = endpoints[index]
        guard latest.isEnabled, latest.baseURL == endpoint.baseURL,
              latest.apiType == endpoint.apiType, latest.headerKey == endpoint.headerKey,
              latest.usageSource == endpoint.usageSource, latest.usagePreset == endpoint.usagePreset,
              latest.usageURL == endpoint.usageURL, latest.usageRecordsPath == endpoint.usageRecordsPath,
              latest.usageModelField == endpoint.usageModelField, latest.usageTokenField == endpoint.usageTokenField,
              latest.usageModelFilter == endpoint.usageModelFilter,
              latest.usageAuthentication == endpoint.usageAuthentication,
              latest.trackingUnit == endpoint.trackingUnit else { return }
        endpoints[index].currentTokensUsedM = endpoint.currentTokensUsedM
        endpoints[index].usageHistory = endpoint.usageHistory
        if let data = try? JSONEncoder().encode(endpoints) {
            defaults.set(data, forKey: Keys.customEndpoints)
        }
    }

    /// True the very first time this copy runs, and never again.
    ///
    /// Deliberately *not* inferred from "there are no readings yet" — that is
    /// also true of someone who switched every provider off, and re-introducing
    /// them to the app every launch would be worse than never introducing them
    /// at all.
    let isFirstLaunch: Bool

    /// The bundle identifier before the app was renamed to Codenotch.
    ///
    /// A bundle id is the name of the defaults domain, so renaming the app
    /// silently moved every setting to a new, empty one — connection choices,
    /// the notch's mode, the archived readings, all apparently lost. Copying
    /// the old domain across once is the difference between a rename and what
    /// looks like a reset.
    private static let previousDomain = "com.vinz.usagenotch"

    static func migrateFromPreviousName(into defaults: UserDefaults = .standard,
                                        from domain: String = previousDomain) {
        // The emptiness test has to be about the object being written to, not
        // about `Bundle.main` — under test those are different domains, and the
        // first version happily copied real settings into a test's scratch
        // suite. `hasLaunched` is the sentinel: `Preferences.init` sets it, so
        // its absence means nothing has ever used this domain.
        guard defaults.object(forKey: Keys.hasLaunched) == nil,
              let old = defaults.persistentDomain(forName: domain), !old.isEmpty
        else { return }

        for (key, value) in old { defaults.set(value, forKey: key) }
        Log.usage.info("migrated \(old.count) settings from the previous app name")
    }

    init(defaults: UserDefaults = .standard, domainName: String? = nil) {
        self.showsIdleNotch = defaults.object(forKey: "showsIdleNotch") as? Bool ?? true
        self.idleBotAppearance = defaults.data(forKey: "idleBotAppearance")
            .flatMap { try? JSONDecoder().decode(BotAppearance.self, from: $0) } ?? BotAppearance()
        self.botAppearances = defaults.data(forKey: "botAppearances")
            .flatMap { try? JSONDecoder().decode([String: BotAppearance].self, from: $0) } ?? [:]
        self.tooltipHeightMode = defaults.string(forKey: "tooltipHeightMode")
            .flatMap(TooltipHeightMode.init(rawValue:)) ?? .standard
        self.defaults = defaults
        self.qoderRegion = defaults.string(forKey: "qoderRegion").flatMap(Sites.QoderRegion.init(rawValue:)) ?? .global
        self.asksProviderOnLook = defaults.bool(forKey: "asksProviderOnLook")
        self.hardwareNotchWings = defaults.bool(forKey: "hardwareNotchWings")
        self.codeSwitchEnabled = defaults.object(forKey: "codeSwitchEnabled") as? Bool ?? true
        self.codeSwitchDisplayMode = defaults.string(forKey: "codeSwitchDisplayMode")
            .flatMap(CodeSwitchDisplayMode.init(rawValue:)) ?? .tray
        let hiddenCodeSwitchProviders = Set(defaults.stringArray(forKey: "hiddenCodeSwitchProviders") ?? [])
        self.hiddenCodeSwitchProviders = hiddenCodeSwitchProviders
        self.hiddenCodeSwitchNames = (defaults.dictionary(forKey: "hiddenCodeSwitchNames") as? [String: String] ?? [:])
            .filter { hiddenCodeSwitchProviders.contains($0.key) }
        self.codeSwitchProviderOrder = CodeSwitchProviderOrder.normalized(defaults.stringArray(forKey: "codeSwitchProviderOrder") ?? [])
        self.domainName = domainName ?? (defaults === UserDefaults.standard ? Bundle.main.bundleIdentifier : nil)
        self.isFirstLaunch = !defaults.bool(forKey: Keys.hasLaunched)
        defaults.set(true, forKey: Keys.hasLaunched)
        // Only the earlier local integration used this sentinel. Keep unrelated
        // provider IDs untouched when upgrading from upstream.
        if defaults.bool(forKey: Keys.introducedOllama),
           !defaults.bool(forKey: Keys.migratedOllamaID) {
            for key in [Keys.disconnected, Keys.order, Keys.mutedAlerts] {
                var seen = Set<String>()
                let migrated = (defaults.stringArray(forKey: key) ?? []).map { id in
                    if id == "ollama" { return "ollama-local" }
                    if id.hasPrefix("ollama:model:") {
                        return "ollama-local:model:" + id.dropFirst("ollama:model:".count)
                    }
                    return id
                }.filter { seen.insert($0).inserted }
                defaults.set(migrated, forKey: key)
            }
            defaults.set(true, forKey: Keys.migratedOllamaID)
        }
        let storedConnected = defaults.stringArray(forKey: Keys.connected)
        let storedSeen = Set(defaults.stringArray(forKey: Keys.seen) ?? [])
        let connected: Set<String>
        let seen: Set<String>
        let hidden: Set<String>?
        if let storedConnected {
            connected = Set(storedConnected)
            seen = storedSeen.isEmpty ? connected : storedSeen
            hidden = nil
        } else if defaults.object(forKey: Keys.disconnected) != nil {
            // An empty off-list is still a choice: everyone was on.
            hidden = Set(defaults.stringArray(forKey: Keys.disconnected) ?? [])
            connected = []
            seen = storedSeen
        } else if !self.isFirstLaunch || defaults.bool(forKey: Keys.introducedOllama) {
            // Launched before this key existed, and never hid anyone.
            hidden = []
            connected = []
            seen = storedSeen
        } else {
            hidden = nil
            connected = []
            seen = storedSeen
        }
        self.codexRolloutCompletionEnabled = defaults.bool(forKey: "codexRolloutCompletionEnabled")
        self.connectedProviders = connected.filter { !Self.isModelCell($0) }
        self.seenProviders = seen.filter { !Self.isModelCell($0) }
        self.pendingHidden = hidden
        let models: Set<String>
        if let storedDisabled = defaults.stringArray(forKey: Keys.disabledModels) {
            models = Set(storedDisabled)
        } else {
            // Model cells that lived on the old off-list stay off. Read the
            // leftover even after `connectedProviders` exists: an earlier
            // invert left those ids in `hiddenProviders` and then ignored them.
            let leftover = hidden ?? Set(defaults.stringArray(forKey: Keys.disconnected) ?? [])
            models = leftover.filter(Self.isModelCell)
        }
        self.disabledModels = models
        defaults.set(Array(models), forKey: Keys.disabledModels)
        let ollamaOn: Bool
        if storedConnected != nil {
            ollamaOn = connected.contains("ollama-local")
        } else if let hidden {
            ollamaOn = !hidden.contains("ollama-local")
        } else {
            ollamaOn = false
        }
        self.ollamaMetricsEnabled = defaults.object(forKey: Keys.ollamaMetricsEnabled) as? Bool
            ?? (defaults.bool(forKey: Keys.introducedOllama) && ollamaOn)
        self.ollamaEndpoint = (try? OllamaEndpoint.parse(
            defaults.string(forKey: Keys.ollamaEndpoint) ?? OllamaEndpoint.defaultAddress
        ).absoluteString) ?? OllamaEndpoint.defaultAddress
        // A stored choice wins; otherwise LM Studio's own configuration file
        // says where it listens, and 1234 is what it ships with.
        self.phoneLinkEnabled = defaults.object(forKey: Keys.phoneLinkEnabled) as? Bool ?? false
        self.phoneLinkPort = defaults.object(forKey: Keys.phoneLinkPort) as? Int ?? 8788

        self.lmstudioEndpoint = (try? LMStudioEndpoint.parse(
            defaults.string(forKey: Keys.lmstudioEndpoint)
                ?? LMStudioEndpoint.configuredAddress() ?? LMStudioEndpoint.defaultAddress
        ).absoluteString) ?? LMStudioEndpoint.defaultAddress
        self.customEndpoints = Self.storedCustomEndpoints(defaults: defaults)
        self.omlxEndpoint = (try? OMLXEndpoint.parse(
            defaults.string(forKey: Keys.omlxEndpoint)
                ?? OMLXEndpoint.configuredAddress() ?? OMLXEndpoint.defaultAddress
        ).absoluteString) ?? OMLXEndpoint.defaultAddress
        self.mutedAlertProviders = Set(defaults.stringArray(forKey: Keys.mutedAlerts) ?? [])
        self.accountNicknames = defaults.dictionary(forKey: Keys.accountNicknames) as? [String: String] ?? [:]
        // Absent means never chosen, which is the hover behaviour the app was
        // designed around — not hidden, which would make a fresh install look
        // like it failed to start.
        self.notchVisibility = defaults.string(forKey: Keys.visibility)
            .flatMap(NotchVisibility.init(rawValue:)) ?? .onHover
        self.notchHoverDelay = Self.normalizedHoverDelay(defaults.double(forKey: Keys.hoverDelay))
        self.notchTriggerHeight = NotchTriggerHeight.clamp(
            (defaults.object(forKey: Keys.triggerHeight) as? NSNumber)?.intValue ?? NotchTriggerHeight.defaultValue)
        // Auto-hide mode: defaults to .onFullscreen, preserving any legacy foldsForFullScreen choice.
        let storedAutoHide = defaults.string(forKey: Keys.autoHideMode)
            .flatMap(AutoHideMode.init(rawValue:))
        let legacyFolds = defaults.object(forKey: Keys.foldsForFullScreen) as? Bool
        let resolvedAutoHide = storedAutoHide ?? (legacyFolds.map { $0 ? .onFullscreen : .never } ?? .onFullscreen)
        self.autoHideMode = resolvedAutoHide
        self.foldsForFullScreen = resolvedAutoHide != .never
        // Absent means never chosen. The Dock is the default because it is the
        // findable one — a new user who cannot see the app anywhere has no way
        // to learn it is running.
        self.appPresence = defaults.string(forKey: Keys.presence)
            .flatMap(AppPresence.init(rawValue:)) ?? .dock
        // The notch, because that is what every earlier version did; a banner
        // is the choice of someone who found the notch too quiet.
        self.notificationChannel = defaults.string(forKey: Keys.notificationChannel)
            .flatMap(NotificationChannel.init(rawValue:)) ?? .notch
        // Absent means never chosen, which is the icon every earlier version
        // drew — see `showsLimitsInMenuBar`.
        self.showsLimitsInMenuBar = defaults.bool(forKey: Keys.showsLimitsInMenuBar)
        // Absent means an install from before this option, which must retain
        // its existing compact status-item presentation.
        self.showsWeeklyLimitInMenuBar = defaults.bool(forKey: Keys.showsWeeklyLimitInMenuBar)
        self.menuBarActivityStyle = defaults.string(forKey: Keys.menuBarActivityStyle)
            .flatMap(MenuBarActivityStyle.init(rawValue:)) ?? .pulse
        self.menuBarReading = defaults.string(forKey: Keys.menuBarReading)
            .flatMap(MenuBarReading.init(rawValue:)) ?? .automatic
        self.menuBarVisualMode = defaults.string(forKey: Keys.menuBarVisualMode)
            .flatMap(MenuBarVisualMode.init(rawValue:)) ?? .text
        self.menuBarClickAction = defaults.string(forKey: Keys.menuBarClickAction)
            .flatMap(MenuBarClickAction.init(rawValue:)) ?? .menu
        // Absent is kept distinct from empty: never chosen is not choosing none.
        self.menuBarProviders = defaults.stringArray(forKey: Keys.menuBarProviders).map(Set.init)
        self.expandedDetailProviders = Set(
            defaults.stringArray(forKey: Keys.expandedDetailProviders) ?? []
        )
        // The right edge is where the notch has always been, and it is the one
        // side of a Mac that no system chrome claims by default.
        self.notchEdge = defaults.string(forKey: Keys.edge)
            .flatMap(NotchEdge.init(rawValue:)) ?? .right
        // Medium is the design frame at 1:1, so an install that predates this
        // choice keeps exactly the notch it already had.
        self.notchSize = defaults.string(forKey: Keys.size)
            .flatMap(NotchSize.init(rawValue:)) ?? .medium
        // Absent means never chosen, and the presets are what every earlier
        // version had — so the slider is opt-in rather than the default.
        self.usesCustomNotchScale = defaults.bool(forKey: Keys.usesCustomSize)
        self.topAvoidanceAdjustment = Self.geometryValue(defaults.double(forKey: "topAvoidanceAdjustment"), in: Self.topAvoidanceRange)
        self.ringEdgeAdjustment = Self.geometryValue(defaults.double(forKey: "ringEdgeAdjustment"), in: Self.ringEdgeRange)
        self.collapsedSideWidth = Self.normalizedCollapsedSideWidth(
            (defaults.object(forKey: "collapsedSideWidth") as? Double) ?? Self.defaultCollapsedSideWidth)
        self.collapsedHeightAdjustment = Self.geometryValue(
            defaults.double(forKey: "collapsedHeightAdjustment"), in: Self.collapsedHeightRange)
        let stored = defaults.object(forKey: Keys.customSize) as? Double
        self.customNotchScale = stored.map {
            min(max($0, Self.customScaleRange.lowerBound), Self.customScaleRange.upperBound)
        } ?? 1
        self.fontSizeOption = defaults.string(forKey: Keys.fontSizeOption)
            .flatMap(FontSizeOption.init(rawValue:)) ?? .standard
        // What this launch is running in: the override as it stood before the
        // picker can touch it.
        self.appliedLanguage = AppLanguage.ownOverride(in: defaults, domainName: self.domainName) ?? .system
        let savedDisplay = defaults.data(forKey: "notchPosition")
            .flatMap { try? JSONDecoder().decode(NotchPosition.self, from: $0) }?.displayID
        self.displayPreference = (defaults.string(forKey: Keys.display) ?? savedDisplay)
            .map(DisplayPreference.display) ?? .followActiveWindow
        self.resetTimeFormat = defaults.string(forKey: Keys.resetTimeFormat)
            .flatMap(ResetTimeFormat.init(rawValue:)) ?? .automatic
        self.showUsagePace = defaults.bool(forKey: Self.showUsagePaceKey)
        self.codedockEnabled = defaults.bool(forKey: Self.codedockKey)
        self.codedockOnLeft = defaults.string(forKey: Self.codedockSideKey) == "left"
        self.codedockLook = defaults.string(forKey: Self.codedockLookKey) ?? "dark"
        // Off by default: it swaps what Claude's ring means, and that is a
        // choice for whoever budgets their week that way.
        self.claudeDailyPaceRing = defaults.bool(forKey: Keys.claudeDailyPaceRing)
        self.codeSwitchQuotaRatiosEnabled = defaults.bool(forKey: Self.codeSwitchQuotaRatiosKey)
        self.independentInnerRing = defaults.bool(forKey: Self.independentInnerRingKey)
        self.dailyEstimateRingEnabled = defaults.object(forKey: Self.dailyEstimateRingKey) as? Bool ?? true
        self.fullestLimitHeadline = defaults.bool(forKey: Keys.fullestLimitHeadline)
        self.showCodexExtraLimits = Self.storedShowCodexExtraLimits(defaults: defaults)
        self.deepSeekPricingEnabled = defaults.object(forKey: Keys.deepSeekPricingEnabled) as? Bool ?? true
        if let data = defaults.data(forKey: Keys.deepSeekPricingSchedule),
           let schedule = try? JSONDecoder().decode(DeepSeekPricing.Schedule.self, from: data) {
            self.deepSeekPricingSchedule = schedule.normalized
        } else {
            self.deepSeekPricingSchedule = .current
        }
        self.deepSeekDisplayMode = Self.storedDeepSeekDisplayMode(defaults: defaults)
        // Absent means never chosen. Main display only, because that is what a
        // single-panel setup always did — all-displays on a fresh install
        // would put notches where none were expected.
        self.notchScope = defaults.string(forKey: Keys.scope)
            .flatMap(NotchScreenScope.init(rawValue:)) ?? .mainDisplay
        self.antigravityHeadlineLimit = defaults.string(forKey: Keys.antigravityHeadlineLimit)
            .flatMap(AntigravityHeadlineLimit.init(rawValue:)) ?? .automatic
        self.antigravityHeadlineModel = defaults.string(forKey: Keys.antigravityHeadlineModel)
            .flatMap(AntigravityHeadlineModel.init(rawValue:)) ?? .gemini
        self.showAntigravityOtherModels = Self.storedShowAntigravityOtherModels(defaults: defaults)
        // Follow the Mac unless the user explicitly chooses a Codenotch colour.
        // Off by default: an extra arc in a 44pt circle is a change to how
        // every reading looks, and nobody asked for it on their behalf.
        self.showsNotchReadings = defaults.object(forKey: "showsNotchReadings") as? Bool ?? true
        self.weeklyReading = defaults.object(forKey: "weeklyReading") as? Bool ?? false
        self.weeklyRingDashed = defaults.object(forKey: Keys.weeklyRingDashed) as? Bool ?? false
        // Off by default: it swaps what every meter means, and that is a
        // choice for whoever budgets from the other end.
        self.showsRemainingInNotch = defaults.bool(forKey: Self.showsRemainingInNotchKey)
        // 本地默认关闭，避免改变已有额度环外观；用户开启后保持。
        self.shutRingsWhenSpent = defaults.object(forKey: Keys.shutRingsWhenSpent) as? Bool ?? false
        self.ringOrder = defaults.string(forKey: Keys.ringOrder).flatMap(RingOrder.init(rawValue:))
            // Migrated once from the two switches, which could both be on —
            // the deficit sort won then too, so it wins the migration.
            ?? (defaults.bool(forKey: Keys.autoOrderByDeficit) ? .deficit
                : defaults.bool(forKey: Keys.autoOrderByRemaining) ? .remaining : .manual)
        self.hideDepletedAccounts = defaults.bool(forKey: Keys.hideDepletedAccounts)
        self.keepOpenWhileSessionActive = defaults.bool(forKey: Keys.keepOpenWhileSessionActive)

        self.weeklyRing = defaults.string(forKey: Keys.weeklyRing)
            .flatMap(WeeklyRing.init(rawValue:)) ?? .off
        self.amountRingStyle = defaults.string(forKey: Keys.amountRingStyle)
            .flatMap(AmountRingStyle.init(rawValue:)) ?? .single
        // Preserve this fork's menu-based placement until the handle is enabled.
        self.showsMoveHandle = defaults.object(forKey: Keys.showsMoveHandle) as? Bool ?? false
        self.showsSettingsHandle = defaults.object(forKey: Keys.showsSettingsHandle) as? Bool ?? false
        self.accentColor = defaults.string(forKey: Keys.accentColor)
            .flatMap(AccentColorChoice.init(rawValue:)) ?? .system
        // Snapshot the shared choice once, before either picker can change it.
        // A stored but invalid notch choice falls back independently.
        let notchAccentColor: AccentColorChoice
        if defaults.object(forKey: Keys.notchAccentColor) == nil {
            notchAccentColor = defaults.string(forKey: Keys.accentColor)
                .flatMap(AccentColorChoice.init(rawValue:)) ?? .system
            defaults.set(notchAccentColor.rawValue, forKey: Keys.notchAccentColor)
        } else {
            notchAccentColor = defaults.string(forKey: Keys.notchAccentColor)
                .flatMap(AccentColorChoice.init(rawValue:)) ?? .system
        }
        self.notchAccentColor = notchAccentColor
        self.notchSurfaceStyle = defaults.string(forKey: Keys.notchSurfaceStyle)
            .flatMap(NotchSurfaceStyle.init(rawValue:)) ?? .glass
        let storedWatchLimit = defaults.object(forKey: Keys.watchLimit) as? Double ?? 0.50
        let storedCriticalLimit = defaults.object(forKey: Keys.criticalLimit) as? Double ?? 0.70
        // `didSet` does the clamping, and it does not run for these assignments,
        // so a stored pair that crossed over is repaired here instead.
        let critical = min(max(storedCriticalLimit.isFinite ? storedCriticalLimit : 0.70, 0.02), 1.0)
        self.criticalLimit = critical
        self.watchLimit = min(max(storedWatchLimit.isFinite ? storedWatchLimit : 0.50, 0.01), critical - 0.01)
        self.colorTransitionStyle = defaults.string(forKey: Keys.colorTransitionStyle)
            .flatMap(ColorTransitionStyle.init(rawValue:)) ?? .hardStep
        self.busyIndicatorStyle = defaults.string(forKey: Keys.busyIndicatorStyle)
            .flatMap(BusyIndicatorStyle.init(rawValue:)) ?? .arc
        // Absent means never chosen, which is follow-the-Mac.
        let language = defaults.string(forKey: L10n.languageDefaultsKey)
            .flatMap(AppLanguage.init(rawValue:)) ?? self.appliedLanguage
        self.language = language
        if defaults.string(forKey: L10n.languageDefaultsKey) == nil, language != .system {
            defaults.set(language.rawValue, forKey: L10n.languageDefaultsKey)
        }
        // Absent means nothing has been shown yet, which is true of a fresh
        // install — so the current release reads as new to it.
        self.lastSeenVersion = defaults.string(forKey: Keys.lastSeenVersion)
        // Absent means never chosen, so the rings keep the order the app ships
        // with until someone drags one.
        self.providerOrder = defaults.stringArray(forKey: Keys.order) ?? []
        self.announceSessionStart = defaults.object(forKey: Keys.announceSessionStart) as? Bool ?? true
        self.sessionStartPeekDuration = defaults.string(forKey: Keys.sessionStartPeekDuration)
            .flatMap(PeekDuration.init(rawValue:)) ?? .standard
        self.sessionStartSound = defaults.object(forKey: Keys.sessionStartSound) as? Bool ?? false
        self.sessionStartSoundName = defaults.string(forKey: Keys.sessionStartSoundName)
            ?? SessionChime.defaultStarted
        // Both default to on, so `bool(forKey:)` — which answers false for a
        // key that was never written — cannot stand in for the default.
        self.announceSessionEnd = defaults.object(forKey: Keys.announceSessionEnd) as? Bool ?? true
        self.sessionEndSound = defaults.object(forKey: Keys.sessionEndSound) as? Bool ?? true
        self.sessionSoundVolume = SessionChime.normalizedVolume(
            defaults.object(forKey: Keys.sessionSoundVolume) as? Double ?? 1)
        self.peekDuration = defaults.string(forKey: Keys.peekDuration)
            .flatMap(PeekDuration.init(rawValue:)) ?? .standard
        self.sessionEndSoundName = defaults.string(forKey: Keys.sessionEndSoundName)
            ?? SessionChime.defaultFinished
        self.sessionBlockedSoundName = defaults.string(forKey: Keys.sessionBlockedSoundName)
            ?? SessionChime.defaultBlocked
        self.announceUsageReset = defaults.object(forKey: Keys.announceUsageReset) as? Bool ?? true
        self.usageResetSound = defaults.object(forKey: Keys.usageResetSound) as? Bool ?? true
        self.usageResetSoundName = defaults.string(forKey: Keys.usageResetSoundName)
            ?? SessionChime.defaultFinished
        self.announceSessionLimitReached = defaults.object(forKey: Keys.announceSessionLimitReached) as? Bool ?? true
        self.announceWeeklyLimitReached = defaults.object(forKey: Keys.announceWeeklyLimitReached) as? Bool ?? true
        self.limitReachedSound = defaults.object(forKey: Keys.limitReachedSound) as? Bool ?? true
        self.limitReachedSoundName = defaults.string(forKey: Keys.limitReachedSoundName)
            ?? SessionChime.defaultBlocked
        self.geminiAPIMonthlyTokenBudget = Self.storedGeminiAPIMonthlyTokenBudget(defaults: defaults)
        self.planCeilingMode = Self.storedPlanCeilingMode(defaults: defaults)
        self.ceilingWarningThreshold = Self.storedCeilingWarningThreshold(defaults: defaults)
        self.manualPlanCeilings = Self.storedManualPlanCeilings(defaults: defaults)
        self.observedPeakUsage = Self.storedObservedPeakUsage(defaults: defaults)
        self.manualProviderLimit = Self.storedManualProviderLimit(defaults: defaults)
        self.manualProviderSchedule = defaults.string(forKey: Keys.manualProviderSchedule) ?? "3h"
        self.minimaxRegion = Self.storedMinimaxRegion(defaults: defaults)
        self.deepSeekSource = Self.storedDeepSeekSource(defaults: defaults)
        self.remoteHosts = Self.storedRemoteHosts(defaults: defaults)
        self.configuredProfiles = Self.storedConfiguredProfiles(defaults: defaults)
        // Read from the system rather than from our own store: the user can turn
        // this off in System Settings, and a remembered `true` would then be a lie.
        self.launchAtLogin = Self.isRegisteredForLogin
    }

    func addCustomEndpoint(_ endpoint: CustomEndpoint) {
        customEndpoints.append(endpoint)
        if endpoint.isEnabled { setConnected(true, for: endpoint.providerID) }
    }

    func updateCustomEndpoint(_ endpoint: CustomEndpoint) {
        if let idx = customEndpoints.firstIndex(where: { $0.id == endpoint.id }) {
            var merged = endpoint
            // Check latest stored endpoint in UserDefaults to merge latest readings if mapping hasn't changed
            let storedList = Self.storedCustomEndpoints(defaults: defaults)
            if let stored = storedList.first(where: { $0.id == endpoint.id }) {
                let mappingUnchanged = (stored.baseURL == endpoint.baseURL)
                    && (stored.apiType == endpoint.apiType)
                    && (stored.headerKey == endpoint.headerKey)
                    && (stored.usageAuthentication == endpoint.usageAuthentication)
                    && (stored.usageSource == endpoint.usageSource)
                    && (stored.usagePreset == endpoint.usagePreset)
                    && (stored.usageURL == endpoint.usageURL)
                    && (stored.usageRecordsPath == endpoint.usageRecordsPath)
                    && (stored.usageModelField == endpoint.usageModelField)
                    && (stored.usageTokenField == endpoint.usageTokenField)
                    && (stored.usageModelFilter == endpoint.usageModelFilter)
                    && (stored.trackingUnit == endpoint.trackingUnit)

                // If mapping is unchanged and user did not explicitly reset or edit readings:
                // When the editor loaded, it had stored (or earlier) readings. If the user didn't change them
                // in the editor, we preserve the latest stored readings that might have been sampled in the background.
                if mappingUnchanged {
                    if merged.currentTokensUsedM == customEndpoints[idx].currentTokensUsedM {
                        merged.currentTokensUsedM = stored.currentTokensUsedM
                    }
                    if merged.usageHistory == customEndpoints[idx].usageHistory {
                        merged.usageHistory = stored.usageHistory
                    }
                    if merged.currentSpendUSD == customEndpoints[idx].currentSpendUSD {
                        merged.currentSpendUSD = stored.currentSpendUSD
                    }
                }
            }
            customEndpoints[idx] = merged
            setConnected(merged.isEnabled, for: merged.providerID)
        }
    }

    func removeCustomEndpoint(id: String) {
        if let endpoint = customEndpoints.first(where: { $0.id == id }) {
            setConnected(false, for: endpoint.providerID)
            if let filename = endpoint.customIconFilename {
                CustomIconStore.deleteIcon(filename: filename)
            }
        }
        customEndpoints.removeAll { $0.id == id }
    }

    // MARK: Remote hosts

    func addRemoteHost(_ host: RemoteHost) {
        remoteHosts.append(host)
        if host.isEnabled {
            setConnected(true, for: host.providerID)
        }
    }

    func updateRemoteHost(_ host: RemoteHost) {
        if let idx = remoteHosts.firstIndex(where: { $0.id == host.id }) {
            remoteHosts[idx] = host
            setConnected(host.isEnabled, for: host.providerID)
        }
    }

    func removeRemoteHost(id: String) {
        if let host = remoteHosts.first(where: { $0.id == id }) {
            setConnected(false, for: host.providerID)
        }
        remoteHosts.removeAll { $0.id == id }
    }

    // MARK: Multi-account profiles

    func configuredSlugs(for family: ProfileFamily) -> Set<String> {
        Set(configuredProfiles.filter { $0.family == family }.map(\.slug))
    }

    /// Adds or re-activates a secondary account profile, creates its isolated
    /// directory on disk, connects its ring, and places it beside its family's
    /// existing accounts when a manual order is in use.
    @discardableResult
    func addProfile(family: ProfileFamily,
                    slug rawSlug: String,
                    home: URL = FileManager.default.homeDirectoryForCurrentUser,
                    createDirectory: Bool = true) -> ConfiguredProfile? {
        guard let slug = family.normalizeSlug(rawSlug) else { return nil }
        let profile = ConfiguredProfile(family: family, slug: slug)
        if createDirectory {
            try? profile.ensureDirectoryExists(home: home)
        }
        if !configuredProfiles.contains(profile) {
            configuredProfiles.append(profile)
        }
        setConnected(true, for: profile.id)
        if !providerOrder.isEmpty, !providerOrder.contains(profile.id) {
            var next = providerOrder
            if let lastSibling = next.lastIndex(where: { ProfileFamily.family(forProviderID: $0) == family }) {
                next.insert(profile.id, at: next.index(after: lastSibling))
            } else {
                next.append(profile.id)
            }
            providerOrder = next
        }
        return profile
    }

    /// Removes a secondary account profile from Settings, disconnects its ring,
    /// and forgets its custom nickname or order placement. Never deletes files
    /// on disk, preserving borrow-only credential discipline.
    func removeProfile(id: String) {
        guard ProfileFamily.isExtraProfile(providerID: id) else { return }
        setConnected(false, for: id)
        configuredProfiles.removeAll { $0.id == id }
        accountNicknames.removeValue(forKey: id)
        providerOrder.removeAll { $0 == id }
    }

    /// Switches the active seat for a provider family to `providerID`,
    /// connecting `providerID` and disconnecting any other local profiles in the
    /// same family while keeping the family's slot in `providerOrder`.
    func switchActiveProfile(to providerID: String, among knownIDs: [String]) {
        guard let family = ProfileFamily.family(forProviderID: providerID) else { return }
        let siblings = knownIDs.filter { ProfileFamily.family(forProviderID: $0) == family }
        guard !siblings.isEmpty else { return }

        if !providerOrder.isEmpty {
            let activeSiblings = siblings.filter { $0 != providerID && isConnected($0) }
            if let anchor = activeSiblings.first,
               let anchorIndex = providerOrder.firstIndex(of: anchor) {
                var next = providerOrder
                if let currentIndex = next.firstIndex(of: providerID) {
                    next.swapAt(anchorIndex, currentIndex)
                } else {
                    next[anchorIndex] = providerID
                    next.append(anchor)
                }
                providerOrder = next
            }
        }

        setConnected(true, for: providerID)
        for sibling in siblings where sibling != providerID {
            setConnected(false, for: sibling)
        }
    }

    func announcementSettings(for reason: SessionCompletionWatcher.Reason)
        -> (expand: Bool, duration: TimeInterval, sound: String?) {
        let isStart = reason == .started
        let soundEnabled = isStart ? sessionStartSound : sessionEndSound
        let soundName: String
        switch reason {
        case .started: soundName = sessionStartSoundName
        case .finished: soundName = sessionEndSoundName
        case .blocked: soundName = sessionBlockedSoundName
        }
        let sound = soundEnabled && sessionSoundVolume > 0 && SessionChime.url(for: soundName) != nil
            ? soundName : nil
        return (isStart ? announceSessionStart : announceSessionEnd,
                (isStart ? sessionStartPeekDuration : peekDuration).seconds, sound)
    }

    // MARK: Threshold alerts

    func isMutedAlerts(for providerID: String) -> Bool {
        mutedAlertProviders.contains(providerID)
    }

    func setAlertsMuted(_ muted: Bool, for providerID: String) {
        if muted {
            mutedAlertProviders.insert(providerID)
        } else {
            mutedAlertProviders.remove(providerID)
        }
    }

    /// Claude and Codex stay on for a first install and for a newly discovered
    /// profile. Everyone else starts off.
    static func isDefaultOnFamily(_ providerID: String) -> Bool {
        ClaudeProfile.isClaude(providerID: providerID)
            || CodexProfile.isCodex(providerID: providerID)
    }

    /// Model cells are `providerID:model:…`. A new loaded model is not a new
    /// provider, and absence on the provider on-list cannot mean on for these.
    static func isModelCell(_ id: String) -> Bool {
        id.contains(":model:")
    }

    func isConnected(_ providerID: String) -> Bool {
        if Self.isModelCell(providerID) {
            return !disabledModels.contains(providerID)
        }
        if defaults.object(forKey: Keys.connected) != nil {
            return connectedProviders.contains(providerID)
        }
        if let hidden = pendingHidden {
            // Absence from the old off-list means on for providers that
            // off-list could have named. MiniMax did not exist then, so
            // missing from it is not a choice to show it.
            if providerID == "minimax" { return false }
            return !hidden.contains(providerID)
        }
        return Self.isDefaultOnFamily(providerID)
    }

    func setConnected(_ connected: Bool, for providerID: String) {
        if Self.isModelCell(providerID) {
            if connected {
                disabledModels.remove(providerID)
            } else {
                disabledModels.insert(providerID)
            }
            return
        }
        if defaults.object(forKey: Keys.connected) == nil, let hidden = pendingHidden {
            let next = connected ? hidden.subtracting([providerID]) : hidden.union([providerID])
            pendingHidden = next
            defaults.set(Array(next), forKey: Keys.disconnected)
            seenProviders.insert(providerID)
            return
        }
        if defaults.object(forKey: Keys.connected) == nil {
            // First install: persist Claude and Codex as on, then apply this toggle.
            connectedProviders = ["claude", "codex"]
        }
        if connected {
            connectedProviders.insert(providerID)
        } else {
            connectedProviders.remove(providerID)
        }
        seenProviders.insert(providerID)
    }

    /// Fold this Mac's current provider ids into the stored on-list.
    ///
    /// First launch writes Claude and Codex. An upgrade from `hiddenProviders`
    /// inverts that off-list against `discoveredIDs`. After that, only a
    /// never-seen Claude or Codex id is added automatically. Model cells stay
    /// on `disabledModels` and are not inverted.
    func reconcile(discoveredIDs: [String]) {
        let discovered = Set(discoveredIDs.filter { !Self.isModelCell($0) })
        if defaults.object(forKey: Keys.connected) != nil {
            connectedProviders.subtract(connectedProviders.filter(Self.isModelCell))
            seenProviders.subtract(seenProviders.filter(Self.isModelCell))
            let novel = discovered.subtracting(seenProviders)
            for id in novel where Self.isDefaultOnFamily(id) {
                connectedProviders.insert(id)
            }
            seenProviders.formUnion(discovered)
            return
        }
        if let hidden = pendingHidden {
            // Invert the old off-list, then drop MiniMax: it did not exist
            // when that list was written, so absence from it is not "on".
            connectedProviders = discovered
                .subtracting(hidden.filter { !Self.isModelCell($0) })
                .subtracting(["minimax"])
            seenProviders = discovered
            pendingHidden = nil
            return
        }
        connectedProviders = Set(discovered.filter(Self.isDefaultOnFamily))
        seenProviders = discovered
    }

    /// The fork's saved query catalog owns account choices, including manual
    /// entries. Mirror it without treating a deleted account as newly discovered.
    // MARK: Menu bar

    /// Whether this provider is chosen for the menu bar. Says nothing about
    /// whether it is read — that is `isConnected`.
    func isInMenuBar(_ providerID: String) -> Bool {
        menuBarLimits.isChosen(providerID)
    }

    /// Put one provider in the menu bar or take it out. `listed` is every
    /// provider Settings is showing, which the first choice writes down.
    func setInMenuBar(_ shown: Bool, for providerID: String, among listed: [String]) {
        menuBarProviders = menuBarLimits.choosing(shown, providerID, among: listed).chosen
    }

    func reconcileCatalog(_ entries: [QueryEntry]) {
        let ids = Set(entries.map(\.id))
        let connected = connectedProviders.subtracting(ids)
            .union(entries.filter(\.enabled).map(\.id))
        if connected != connectedProviders { connectedProviders = connected }
        let seen = seenProviders.union(ids)
        if seen != seenProviders { seenProviders = seen }
    }

    /// What `UsageStore` still treats as the off-list, among ids it knows.
    func disconnectedIDs(among discovered: [String]) -> Set<String> {
        Set(discovered.filter { !isConnected($0) }).union(disabledModels)
    }

    /// Record a new order, keeping the ids that are not on this Mac today.
    ///
    /// Settings can only show what was discovered at launch, so writing its
    /// list verbatim would quietly forget where a Claude profile sat the moment
    /// its directory was moved away — and put it back at the end when it
    /// returned, for something the user never did.
    func setProviderOrder(_ ids: [String]) {
        providerOrder = ProviderOrder.remember(ids, keeping: providerOrder)
    }

    @discardableResult
    func moveCodeSwitchProvider(_ id: String, onto target: String,
                               placement: CodeSwitchProviderOrder.Placement, visible: [String]) -> Bool {
        guard let order = CodeSwitchProviderOrder.moving(id, onto: target, placement: placement,
                                                        visible: visible, remembered: codeSwitchProviderOrder),
              order != codeSwitchProviderOrder else { return false }
        codeSwitchProviderOrder = order
        return true
    }

    /// Forget everything this app has stored and quit.
    ///
    /// Deleting an app on macOS leaves `~/Library` untouched, so reinstalling
    /// brings back the old readings, the old connection choices and the old
    /// first-launch flag — which is exactly what makes a reinstall look broken.
    /// Nothing but the app itself can clean that up, so the app has to offer it.
    ///
    /// Not tied to uninstalling: a reinstall is indistinguishable from an
    /// update, and wiping data on every Sparkle update would be catastrophic.
    /// It has to be something the user asks for.
    static func eraseAllData() {
        try? QueryKeychain().removeAll()
        try? FileManager.default.removeItem(at: ProviderIcon.directory)
        let bundleID = Bundle.main.bundleIdentifier ?? "com.vinz.codenotch"
        UserDefaults.standard.removePersistentDomain(forName: bundleID)
        UserDefaults.standard.synchronize()

        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
        for relative in ["Caches/\(bundleID)",
                         "WebKit/\(bundleID)",
                         "HTTPStorages/\(bundleID)",
                         "HTTPStorages/\(bundleID).binarycookies",
                         "Saved Application State/\(bundleID).savedState"] {
            if let url = library?.appendingPathComponent(relative) {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    // MARK: - Login item

    static var isRegisteredForLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    private func applyLaunchAtLogin() {
        do {
            if launchAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginProblem = nil
        } catch {
            // Commonly refused for an app running from a build directory rather
            // than /Applications, which is worth saying plainly.
            Log.usage.error("launch at login failed: \(error.localizedDescription, privacy: .public)")
            launchAtLoginProblem = L10n.t("macOS refused this — try moving Codenotch to /Applications.")
            launchAtLogin = Self.isRegisteredForLogin
        }
    }
}
