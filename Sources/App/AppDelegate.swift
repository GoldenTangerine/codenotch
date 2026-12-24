/**
 @name: 应用生命周期
 @Descripttion: 连接应用服务和用户设置。
 @version: 1.0.0
 @Author: sm
 @Date: 2026-09-08 14:12:37
 @LastEditTime: 2026-09-08 14:12:37
 @FilePath: Sources/App/AppDelegate.swift
 */
import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var notchFleet: NotchFleet?
    private var store: UsageStore?
    private var codeSwitch: CodeSwitchBridge?
    var phoneLinkServer: PhoneLinkServer?
    var phoneLinkServerStatus: PhoneLinkServerStatus?
    var phoneLinkPairing: PhoneLinkPairing?
    var phoneLinkRegistry: PhoneLinkRegistry?
    private var activityCoordinator: ActivityCoordinator?
    /// Codedock: the pill beside the Dock that types into a running Claude
    /// Code session. Only while the preference is on.
    private var dockChat: DockChatController?
    private var codedockMonitors: [(ClaudeProfile, ClaudeSessionMonitor)] = []

    /// Shows or takes away Codedock to match the preference, following the
    /// Claude sessions the monitors currently watch.
    @MainActor private func applyCodedock() {
        guard !isRunningTests, preferences?.codedockEnabled == true, let fleet = notchFleet else {
            dockChat?.close()
            dockChat = nil
            return
        }
        // The menu's model is fed every reading the notch is, so the pill
        // draws the very ring the notch does.
        if dockChat == nil { dockChat = DockChatController(usage: fleet.menuModel) }
        dockChat?.watch(codedockMonitors.map { (profile: $0.0, monitor: $0.1) })
    }
    private var openCodeActivityBridge: OpenCodeActivityBridge?
    /// OpenCode 桥接上报的自定义端点会话，按端点 ID 合入活动路由。
    private var openCodeSessions: [String: [AgentSession]] = [:]
    private var ollamaRelay: OllamaActivityRelay?
    private var lmstudioMetrics: LMStudioMetrics?
    private var omlxMetrics: OMLXMetrics?
    private var preferences: Preferences?
    private var catalog: QueryCatalog?
    private var settings: SettingsWindowController?
    private var whatsNew: WhatsNewWindowController?
    /// Held for the life of the app: releasing it stops the scheduled checks.
    private var updater: Updater?
    private var thresholdNotifier: ThresholdNotifier?
    private var resetWatcher: UsageResetWatcher?
    private var limitWatcher: UsageLimitWatcher?
    private var statusItem: StatusItemController?
    /// Keeps the Claude keychain token from ageing out on a Mac where the CLI
    /// is never run by hand. See `ClaudeTokenRefresher`.
    private var tokenRefresher: ClaudeTokenRefresher?
    private var cancellables = Set<AnyCancellable>()
    /// Turns the monitors' running commentary into the one event worth
    /// interrupting for: an agent that has just stopped working.
    private var completions = SessionCompletionWatcher()
    private let hookMonitor = HookSessionMonitor()
    private var hookSettings: HookSettings?
    private var nativeSessions: [String: [AgentSession]] = [:]
    private var localSnapshots: [ProviderSnapshot] = []
    /// 按每日节奏换算前判断的已耗尽本机账号，供“隐藏已耗尽账号”使用。
    private var depletedLocalIDs: Set<String> = []
    private var arrangedNotchSnapshots: [ProviderSnapshot]?
    private var activitySources: [String: String] = [:]
    private var activityRouting: ActivityRouting?
    private var pendingAnnouncements: [SessionCompletionWatcher.Event] = []
    private var announcementWork: DispatchWorkItem?
    private var waitingProtection: SessionCompletionWatcher.WaitingProtection?

    /// The unit bundle is hosted by this app, so `xcodebuild test` launches it
    /// for real. Without this guard every test run put a live request on the
    /// usage endpoint — which is both wrong on its own terms and, on an endpoint
    /// that rate-limits, actively harmful.
    private var isRunningTests: Bool { Runtime.isUnderTest }

    /// Quit any copy of Codenotch that was already running.
    ///
    /// Every notch is a window on the screen edge, so a second copy is not a
    /// harmless duplicate the way a second text editor is: it draws a second
    /// notch over the first, and a developer with a build in `DerivedData`, a
    /// staged release and `/Applications` could end up with the screen ringed
    /// by them. They are separate bundles at separate paths, so the system
    /// launches each as its own process rather than activating the one that is
    /// already up.
    ///
    /// The newcomer wins, deliberately. Quitting the *new* copy instead would
    /// be the wrong way round while developing: the whole point of launching a
    /// fresh build is to replace the one already running.
    ///
    /// Only strictly older instances are asked to go, which is what keeps two
    /// simultaneous launches from each terminating the other and leaving none.
    private static func retireOlderInstances() {
        guard let identifier = Bundle.main.bundleIdentifier else { return }
        let mine = ProcessInfo.processInfo.processIdentifier
        let launched = NSRunningApplication.current.launchDate ?? Date()
        for other in NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
        where other.processIdentifier != mine && (other.launchDate ?? .distantPast) < launched {
            Log.usage.info("retiring an older instance (pid \(other.processIdentifier, privacy: .public))")
            if !other.terminate() { other.forceTerminate() }
        }
    }

    /// The snapshots as the rings draw them: the vendor's own, with the weekly
    /// window leading where that is switched on, the fullest limit over that
    /// where it is, and the daily pace laid over both where it is. One place, so the notch and the phone agree on what a
    /// ring means. The menu bar and the alert watchers are deliberately fed the
    /// vendor's own order instead — see their sink.
    static func drawn(_ snapshots: [ProviderSnapshot], weekly: Bool, paced: Bool,
                      fullest: Bool = false)
    -> [ProviderSnapshot] {
        DailyPace.apply(
            to: FullestHeadline.apply(
                to: WeeklyHeadline.apply(to: snapshots, enabled: weekly),
                enabled: fullest),
            enabled: paced)
    }

    /// Every Claude Code configuration directory on this Mac — `~/.claude` and
    /// any `~/.claude-<slug>` — found at launch and again on a rescan. Each gets a usage
    /// provider and a session monitor of its own, keyed by the same id, so a
    /// work login's sessions spin the work ring and nobody else's.
    private var claudeProfiles = ClaudeProfile.discover()
    private var codexProfiles = CodexProfile.discover()
    private var commandCodeProfiles = CommandCodeProfile.discover()
    private var antigravityProfiles = AntigravityProfile.discover()
    private let grokProfiles = GrokProfile.discover()
    /// `~/.kiro-<slug>` homes kiro-cli is signed into, beside the real one.
    private let kiroProfiles = KiroProfile.discover()
    private var baseMonitors: [String: any AgentActivityMonitor] = [:]
    /// Held as concrete providers, not just handed to the store: the token
    /// refresher needs to ask one of them how long its token has left, and the
    /// protocol has no business carrying that.
    private var claudeProviders: [ClaudeOAuthProvider] = []
    /// MiniMax Platform sign-in sheet. Not a UsageProvider — that is MiniMaxProvider.
    private var miniMaxWeb: WebSessionProvider?
    private var manualProvider: ManualProvider?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Set here, not in the Info.plist: this call is applied at launch and
        // overrides `LSUIElement` either way. Removing the plist key alone left
        // the app registered as a UIElement with no Dock tile, which looked
        // exactly like the icon having failed to install. The user's choice
        // replaces this a moment later, once preferences exist.
        NSApp.setActivationPolicy(.regular)
        guard !isRunningTests else { return }
        Self.retireOlderInstances()
        ChannelNotifications.installPresenter()

        // Before Preferences reads anything, or the first launch flag and
        // every choice would be read from an empty domain.
        Preferences.migrateFromPreviousName()
        let preferences = Preferences()
        self.preferences = preferences
        claudeProfiles = ClaudeProfile.discover(configuredSlugs: preferences.configuredSlugs(for: .claude))
        codexProfiles = CodexProfile.discover(configuredSlugs: preferences.configuredSlugs(for: .codex))
        antigravityProfiles = AntigravityProfile.discover(configuredSlugs: preferences.configuredSlugs(for: .antigravity))
        commandCodeProfiles = CommandCodeProfile.discover(configuredSlugs: preferences.configuredSlugs(for: .commandCode))

        // One notch per display: the fleet owns a controller for each screen
        // the scope asks for and fans every reading out to all of them. The
        // stored edge goes in up front, before any panel is ever put up — the
        // sink below delivers on the next run loop turn, by which time the
        // notch would already have flashed on the default edge.
        let fleet = NotchFleet(scope: preferences.notchScope, edge: preferences.notchEdge)
        self.notchFleet = fleet
        preferences.$codedockEnabled
            .dropFirst()
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.applyCodedock() }
            .store(in: &cancellables)

        // `CODENOTCH_DEMO=1` puts the design frame's three providers and one
        // local model on screen with its numbers, for screenshots and for
        // eyeballing the layout.
        // The queued local model and the stale ring are there so the busy
        // indicator's two edge cases can be eyeballed.
        let isDemo = ProcessInfo.processInfo.environment["CODENOTCH_DEMO"] == "1"
        if isDemo {
            localSnapshots = Fixtures.snapshots()
            activitySources = Dictionary(uniqueKeysWithValues: localSnapshots.map { ($0.id, $0.id) })
            fleet.setSnapshots(localSnapshots)
            // 演示会话按原生 ID 写入，经活动路由映射到同名示例环。
            nativeSessions = Fixtures.sessions()
            fleet.setLocalActivities(Fixtures.localActivities())
        } else {
            // DeepSeek's Platform usage page is a browser-session provider:
            // login is explicit, stays in Codenotch's own WKWebView store, and
            // the page-local requests are refreshed only after that login.
            let deepSeek = WebSessionProvider(site: Sites.deepSeek)
            // 三者的额度只在各自控制台的登录会话里可读，默认关闭，启用后在应用内登录。
            let qianwen = WebSessionProvider(site: Sites.qianwen)
            let mimo = WebSessionProvider(site: Sites.mimo)
            let qwenAI = WebSessionProvider(site: Sites.qwenAI)
            let qoder = WebSessionProvider(site: Sites.qoder(region: preferences.qoderRegion))
            // MiniMax's ring is MiniMaxProvider. The sheet is the same kind of
            // WebView DeepSeek uses, but it must not join `webProviders`:
            // that list is only for standalone browser-backed providers, while
            // MiniMaxProvider owns the one MiniMax usage poll. Region is applied
            // here and again when Settings changes it, because the fetch URLs
            // live on the site.
            let miniMaxWeb = WebSessionProvider(site: Sites.minimax(region: preferences.minimaxRegion))
            self.miniMaxWeb = miniMaxWeb
            let miniMaxProvider = MiniMaxProvider(web: miniMaxWeb)
            // DeepSeek's ring is DeepSeekProvider, which reads either this
            // sign-in or an API key, so the WebView is not a ring of its own.
            let webProviders: [WebSessionProvider] = [qianwen, mimo, qwenAI, qoder]
            fleet.signInItems = [deepSeek, miniMaxWeb, qoder].map { provider in
                let name = provider.displayName
                return (title: L10n.t("Sign in to \(name)…"),
                        action: { [weak provider] in provider?.presentSignIn() })
            }

            // Cursor reads the editor's session, or cursor-agent's if the
            // editor is missing — never a browser one: signing into
            // cursor.com separately created a second, empty account.
            //
            // Built *after* preferences and told what is switched off, so the
            // very first list it draws already excludes them. Constructed first,
            // it drew every provider from the archive and only dropped the
            // switched-off ones once the binding below delivered.
            Log.usage.info("claude profiles: \(self.claudeProfiles.map(\.displayPath).joined(separator: ", "), privacy: .public)")
            Log.usage.info("codex profiles: \(self.codexProfiles.map(\.displayPath).joined(separator: ", "), privacy: .public)")
            Log.usage.info("antigravity profiles: \(self.antigravityProfiles.map(\.displayPath).joined(separator: ", "), privacy: .public)")
            // Named together rather than one by one: a name derived from the
            // signed-in address can collide with another profile's, and a lone
            // profile needs no name beyond "Claude" — only a caller holding
            // every profile can see either.
            //
            // Claude Desktop can be signed in to an account that has no
            // profile here, and so no ring (#509). Then the lone ring is not
            // the only account in use, and is named for its own.
            let desktopOnly = ClaudeDesktopSessionIndex().untrackedAccounts(among: claudeProfiles)
            if !desktopOnly.isEmpty {
                Log.usage.info("claude desktop: \(desktopOnly.count, privacy: .public) account(s) with no profile, so no ring; `CLAUDE_CONFIG_DIR=~/.claude-<name> claude` adds one")
            }
            let claudeNames = ClaudeProfile.displayNames(for: claudeProfiles,
                                                         anotherAccountInUse: !desktopOnly.isEmpty)
            let claudeProviders = claudeProfiles.map {
                ClaudeOAuthProvider(profile: $0, displayName: claudeNames[$0.id], loginCount: claudeProfiles.count)
            }
            self.claudeProviders = claudeProviders
            // 分段拼接：供应商数量多，单个表达式会超出编译器的类型推断时限。
            let manual = ManualProvider(
                limitProvider: { Preferences.storedManualProviderLimit() },
                scheduleProvider: { Preferences.storedManualProviderSchedule() }
            )
            self.manualProvider = manual
            var nativeProviders: [UsageProvider] = claudeProviders
            nativeProviders.append(CursorLocalProvider())
            nativeProviders += codexProfiles.map { CodexLocalProvider(profile: $0) as UsageProvider }
            nativeProviders += antigravityProfiles.map { AntigravityProvider(profile: $0) as UsageProvider }
            nativeProviders += [GLMProvider(), miniMaxProvider, GrokBotProvider(), DevinLocalProvider(),
                                DroidProvider(), OpenCodeProvider()] as [UsageProvider]
            nativeProviders += grokProfiles.map { GrokLocalProvider(profile: $0) as UsageProvider }
            nativeProviders += [GitHubCopilotProvider(), KimiProvider()] as [UsageProvider]
            nativeProviders += kiroProfiles.map { KiroProvider(profile: $0) as UsageProvider }
            nativeProviders += [AmpProvider(), ApifyProvider(), VeniceProvider(), KiloProvider(),
                                HiggsfieldProvider(), KreaProvider(), MistralProvider(),
                                MuseLocalProvider(),
                                OllamaLocalProvider(endpoint: URL(string: preferences.ollamaEndpoint)!),
                                LMStudioLocalProvider(endpoint: URL(string: preferences.lmstudioEndpoint)!),
                                OMLXLocalProvider(endpoint: URL(string: preferences.omlxEndpoint)!),
                                OllamaProvider()] as [UsageProvider]
            // A closure, not the value: the provider is an actor and
            // re-reads the budget on every fetch, so a ceiling typed
            // into Settings applies without a restart.
            nativeProviders.append(GeminiAPIProvider(budget: {
                Preferences.storedEffectiveCeiling(for: "gemini-api")
            }))
            nativeProviders += commandCodeProfiles.map { CommandCodeProvider(profile: $0) as UsageProvider }
            nativeProviders += [manual, DeepSeekProvider(web: deepSeek)] as [UsageProvider]
            nativeProviders += webProviders
            nativeProviders.append(TasksProvider())
            preferences.reconcile(discoveredIDs: nativeProviders.map(\.id))
            let catalog = QueryCatalog(providers: nativeProviders,
                disconnected: preferences.disconnectedIDs(among: nativeProviders.map(\.id)))
            preferences.reconcileCatalog(catalog.entries)
            let store = UsageStore(
                providers: catalog.providers(),
                disconnected: preferences.disconnectedIDs(among: catalog.entries.map(\.id)), configured: true,
                order: preferences.providerOrder
            )
            self.manualProvider?.onChanged = { [weak store] in
                Task { @MainActor in
                    _ = store?.refresh(providerID: "manual")
                }
            }
            let applyCatalog: (Set<String>) -> Void = { [weak self, weak catalog, weak store, weak fleet, weak preferences] invalidated in
                guard let catalog, let store, let preferences else { return }
                preferences.reconcileCatalog(catalog.entries)
                let disconnected = preferences.disconnectedIDs(among: catalog.entries.map(\.id) + store.knownIDs)
                store.reconfigure(providers: catalog.providers(), disconnected: disconnected, invalidated: invalidated)
                store.order = catalog.entries.map(\.id)
                    + preferences.providerOrder.filter { id in !catalog.entries.contains { $0.id == id } }
                fleet?.setActivitySourceIDs(Dictionary(uniqueKeysWithValues:
                    catalog.entries.filter { $0.usesLocalAccount }.map { ($0.id, $0.nativeID) }))
                self?.activitySources = Dictionary(uniqueKeysWithValues:
                    catalog.entries.filter { $0.usesLocalAccount }.map { ($0.id, $0.nativeID) })
                if let self {
                    CostAccountStore.shared.configure(entries: catalog.entries, claude: self.claudeProfiles,
                        codex: self.codexProfiles, disconnected: disconnected, linkedMode: preferences.codeSwitchEnabled,
                        nicknames: preferences.accountNicknames)
                }
                self?.updateActivityMonitoring()
                self?.updateActivity()
            }
            catalog.onChange = applyCatalog
            self.catalog = catalog
            CostAccountStore.shared.configure(entries: catalog.entries, claude: claudeProfiles,
                codex: codexProfiles, disconnected: store.disconnected, linkedMode: preferences.codeSwitchEnabled,
                nicknames: preferences.accountNicknames)
            var registeredEndpoints: [String: CustomEndpoint] = [:]
            preferences.$customEndpoints.removeDuplicates().receive(on: RunLoop.main)
                .sink { [weak store, weak preferences] endpoints in
                    guard let store, let preferences else { return }
                    let enabled = endpoints.filter(\.isEnabled)
                    let next = Dictionary(uniqueKeysWithValues: enabled.map { ($0.providerID, $0) })
                    let changed = Set(next.keys).union(registeredEndpoints.keys).filter { next[$0] != registeredEndpoints[$0] }
                    registeredEndpoints = next
                    store.registerCustomProviders(enabled.map { CustomEndpointProvider(endpoint: $0) },
                        invalidated: Set(changed),
                        disconnected: preferences.disconnectedIDs(among: store.knownIDs + Array(next.keys)))
                }.store(in: &cancellables)
            // 远程主机与自定义端点一样独立于查询目录注册；只重建连接参数变化的条目。
            // 以启动时的配置为起点，首次注册不清除已归档的远程读数。
            var registeredHosts = Dictionary(uniqueKeysWithValues: preferences.remoteHosts
                .filter { $0.isEnabled && $0.isConfigured }.map { ($0.providerID, $0) })
            preferences.$remoteHosts.removeDuplicates().receive(on: RunLoop.main)
                .sink { [weak store, weak preferences] hosts in
                    guard let store, let preferences else { return }
                    let active = hosts.filter { $0.isEnabled && $0.isConfigured }
                    let next = Dictionary(uniqueKeysWithValues: active.map { ($0.providerID, $0) })
                    let changed = Set(next.keys).union(registeredHosts.keys).filter { next[$0] != registeredHosts[$0] }
                    registeredHosts = next
                    store.registerRemoteProviders(active.map { $0.makeProvider() },
                        invalidated: Set(changed),
                        disconnected: preferences.disconnectedIDs(among: store.knownIDs + Array(next.keys)))
                }.store(in: &cancellables)
            qoder.onAuthenticated = { [weak catalog, weak store] in
                for id in catalog?.automaticEntryIDs(for: "qoder") ?? [] { store?.providerAuthenticationChanged(providerID: id) }
            }
            preferences.$qoderRegion.dropFirst().removeDuplicates().receive(on: RunLoop.main)
                .sink { [weak qoder, weak catalog, weak store] region in
                    guard let qoder else { return }
                    for id in catalog?.automaticEntryIDs(for: "qoder") ?? [] { store?.invalidateUsageSource(providerID: id) }
                    qoder.apply(site: Sites.qoder(region: region))
                    for id in catalog?.automaticEntryIDs(for: "qoder") ?? [] { store?.refresh(providerID: id) }
                }.store(in: &cancellables)
            preferences.$accountNicknames.removeDuplicates().receive(on: RunLoop.main)
                .sink { [weak self, weak catalog, weak store, weak preferences] nicknames in
                    guard let self, let catalog, let store, let preferences else { return }
                    store.nicknames = nicknames
                    CostAccountStore.shared.configure(entries: catalog.entries, claude: self.claudeProfiles,
                        codex: self.codexProfiles, disconnected: store.disconnected,
                        linkedMode: preferences.codeSwitchEnabled, nicknames: nicknames)
                }.store(in: &cancellables)
            for web in [qianwen, mimo, qwenAI] {
                web.onAuthenticated = { [weak catalog, weak store, id = web.id] in
                    for entry in catalog?.automaticEntryIDs(for: id) ?? [] {
                        store?.providerAuthenticationChanged(providerID: entry)
                    }
                }
            }
            preferences.$configuredProfiles.dropFirst().removeDuplicates().receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.rescanProfiles() }
                .store(in: &cancellables)
            Costs.attach(to: store)
            // 任务条目同样来自查询目录，按目录里的条目 ID 刷新。
            Tasks.attach(to: store, entryIDs: { [weak catalog] in
                catalog?.automaticEntryIDs(for: TasksProvider.providerID) ?? []
            })
            store.asksProviderOnLook = { [weak preferences] in preferences?.asksProviderOnLook ?? false }
            preferences.$codeSwitchEnabled.removeDuplicates().receive(on: RunLoop.main)
                .sink { [weak self, weak catalog, weak store] enabled in
                    guard let self, let catalog, let store else { return }
                    CostAccountStore.shared.configure(entries: catalog.entries, claude: self.claudeProfiles,
                        codex: self.codexProfiles, disconnected: store.disconnected, linkedMode: enabled,
                        nicknames: preferences.accountNicknames)
                }.store(in: &cancellables)

            fleet.setActivitySourceIDs(Dictionary(uniqueKeysWithValues:
                catalog.entries.filter { $0.usesLocalAccount }.map { ($0.id, $0.nativeID) }))
            activitySources = Dictionary(uniqueKeysWithValues:
                catalog.entries.filter { $0.usesLocalAccount }.map { ($0.id, $0.nativeID) })
            deepSeek.onAuthenticated = { [weak catalog, weak store] in
                for id in catalog?.automaticEntryIDs(for: "deepseek") ?? [] {
                    store?.providerAuthenticationChanged(providerID: id)
                }
            }
            miniMaxWeb.onAuthenticated = { [weak catalog, weak store] in
                for id in catalog?.automaticEntryIDs(for: "minimax") ?? [] {
                    store?.providerAuthenticationChanged(providerID: id)
                }
            }

            // The stored edge goes in before the panel is ever put up. The
            // sink below delivers on the next run loop turn, by which time the
            // notch has already been shown on the default edge — so without
            // this, every launch on any other edge opens with a flash of the
            // right-hand one and then crossfades away from it.
            fleet.apply(edge: preferences.notchEdge)
            fleet.restore(position: preferences.notchPosition)
            fleet.onPositionCommitted = { [weak preferences] position in
                preferences?.notchPosition = position
                preferences?.displayPreference = position.displayID.map(DisplayPreference.display) ?? .followActiveWindow
            }
            let updater = Updater()
            self.updater = updater
            updater.$prompt.receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(updatePrompt: $0) }.store(in: &cancellables)
            fleet.onUpdateChoice = { [weak updater] in updater?.respond($0) }
            Publishers.CombineLatest(updater.$pending, updater.$prompt)
                .map { $0 != nil && $1 == nil }.removeDuplicates().receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(updatePending: $0) }.store(in: &cancellables)
            updater.start()

            let hookSettings = HookSettings(monitor: hookMonitor)
            self.hookSettings = hookSettings
            let codeSwitch = CodeSwitchBridge()
            self.codeSwitch = codeSwitch
            let relay = OllamaActivityRelay()
            self.ollamaRelay = relay
            // A single publisher chain exceeds Swift's type-checking time limit.
            let relayPreferences = Publishers.CombineLatest3(
                preferences.$connectedProviders,
                preferences.$ollamaEndpoint,
                preferences.$ollamaMetricsEnabled)
            let relayConfiguration = relayPreferences.map { values in
                (enabled: values.0.contains("ollama-local") && values.2, endpoint: values.1)
            }.eraseToAnyPublisher()
            relayConfiguration
                .removeDuplicates { $0.enabled == $1.enabled && $0.endpoint == $1.endpoint }
                .receive(on: RunLoop.main)
                .sink { [weak relay, weak fleet] configuration in
                    fleet?.setLocalMetricsEnabled(configuration.enabled)
                    relay?.configure(enabled: configuration.enabled, endpoint: configuration.endpoint)
                }
                .store(in: &cancellables)
            relay.$thinkingModels
                .receive(on: RunLoop.main)
                .sink { [weak fleet, weak store] models in
                    let previous = fleet?.thinkingModels ?? [:]
                    fleet?.setThinkingModels(models)
                    if models.keys.contains(where: { previous[$0] == nil }) { store?.refresh(providerID: "ollama-local") }
                }
                .store(in: &cancellables)

            relay.$performances
                .receive(on: RunLoop.main)
                .sink { [weak fleet, weak store] measurements in
                    fleet?.setPerformances(measurements)
                    if !measurements.isEmpty { store?.refresh(providerID: "ollama-local") }
                }
                .store(in: &cancellables)

            // LM Studio needs no relay: its own socket says what each model is
            // doing and its own log says what every request cost. Monitoring
            // follows the provider's switch, and the address follows Settings.
            let lmstudio = LMStudioMetrics()
            self.lmstudioMetrics = lmstudio
            // Split like the relay's chain above, and for the same reason.
            let lmstudioPreferences = Publishers.CombineLatest(
                preferences.$connectedProviders, preferences.$lmstudioEndpoint)
            let lmstudioConfiguration = lmstudioPreferences.map { values in
                (enabled: values.0.contains(LMStudioMetrics.providerID), endpoint: values.1)
            }.eraseToAnyPublisher()
            lmstudioConfiguration
                .removeDuplicates { $0.enabled == $1.enabled && $0.endpoint == $1.endpoint }
                .receive(on: RunLoop.main)
                .sink { [weak lmstudio] configuration in
                    lmstudio?.configure(enabled: configuration.enabled, endpoint: configuration.endpoint)
                }
                .store(in: &cancellables)
            lmstudio.$activities
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.setLocalActivities($0, source: LMStudioMetrics.providerID) }
                .store(in: &cancellables)
            lmstudio.$performances
                .receive(on: RunLoop.main)
                .sink { [weak fleet, weak store] measurements in
                    fleet?.setPerformances(measurements, source: LMStudioMetrics.providerID)
                    if !measurements.isEmpty { store?.refresh(providerID: LMStudioMetrics.providerID) }
                }
                .store(in: &cancellables)
            lmstudio.$ledger
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.setLedger($0, source: LMStudioMetrics.providerID) }
                .store(in: &cancellables)

            // oMLX the same way: its admin activity endpoint says what each
            // model is doing, its server log says what every request cost.
            let omlx = OMLXMetrics()
            self.omlxMetrics = omlx
            // Split like the relay's chain above, and for the same reason.
            let omlxPreferences = Publishers.CombineLatest(
                preferences.$connectedProviders, preferences.$omlxEndpoint)
            let omlxConfiguration = omlxPreferences.map { values in
                (enabled: values.0.contains(OMLXMetrics.providerID), endpoint: values.1)
            }.eraseToAnyPublisher()
            omlxConfiguration
                .removeDuplicates { $0.enabled == $1.enabled && $0.endpoint == $1.endpoint }
                .receive(on: RunLoop.main)
                .sink { [weak omlx] configuration in
                    omlx?.configure(enabled: configuration.enabled, endpoint: configuration.endpoint)
                }
                .store(in: &cancellables)
            omlx.$activities
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.setLocalActivities($0, source: OMLXMetrics.providerID) }
                .store(in: &cancellables)
            omlx.$performances
                .receive(on: RunLoop.main)
                .sink { [weak fleet, weak store] measurements in
                    fleet?.setPerformances(measurements, source: OMLXMetrics.providerID)
                    if !measurements.isEmpty { store?.refresh(providerID: OMLXMetrics.providerID) }
                }
                .store(in: &cancellables)
            omlx.$ledger
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.setLedger($0, source: OMLXMetrics.providerID) }
                .store(in: &cancellables)

            let dir: URL
            if NSClassFromString("XCTestCase") != nil {
                dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            } else {
                let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                dir = appSupport.appendingPathComponent("Codenotch/phone-link", isDirectory: true)
            }
            let phoneSecretStore: PhoneLinkSecretStore = NSClassFromString("XCTestCase") != nil
                ? InMemoryPhoneLinkSecretStore()
                : PhoneLinkKeychainSecretStore()
            let phoneRegistry = PhoneLinkRegistry(directory: dir, secretStore: phoneSecretStore)
            let phonePairing = PhoneLinkPairing()
            let serverStatus = PhoneLinkServerStatus()
            self.phoneLinkRegistry = phoneRegistry
            self.phoneLinkPairing = phonePairing

            let server = PhoneLinkServer(
                pairing: phonePairing,
                registry: phoneRegistry,
                status: serverStatus,
                getSnapshot: { @Sendable [weak store, weak fleet, weak preferences] in
                    guard let store, let fleet, let preferences else { return nil }
                    let snap = await MainActor.run {
                        PhoneLinkSnapshotBuilder.current(store: store, fleet: fleet, preferences: preferences)
                    }
                    return try? JSONEncoder().encode(snap)
                },
                refreshAndGetSnapshot: { @Sendable [weak store, weak fleet, weak preferences] in
                    guard let store, let fleet, let preferences else { return nil }
                    await MainActor.run { store.refreshNow() }
                    for _ in 0..<20 {
                        let isRef = await MainActor.run { !store.refreshing.isEmpty }
                        if !isRef { break }
                        try? await Task.sleep(nanoseconds: 1_000_000_000)
                    }
                    let snap = await MainActor.run {
                        PhoneLinkSnapshotBuilder.current(store: store, fleet: fleet, preferences: preferences)
                    }
                    return try? JSONEncoder().encode(snap)
                }
            )
            self.phoneLinkServerStatus = serverStatus
            self.phoneLinkServer = server

            let settings = SettingsWindowController(
                preferences: preferences,
                // A closure so the sheet re-reads accounts each time it comes
                // forward; a snapshot here is what made a switched account keep
                // showing the old address until the app restarted.
                providers: { [weak store] in store?.providerSummaries ?? [] },
                updater: updater,
                signOut: { [weak store] in store?.signOut(providerID: $0) },
                signIn: { [weak store] in store?.signIn(providerID: $0) ?? false },
                switchAccount: { [weak store] in
                    store?.openAccountSource(providerID: $0, switching: true) ?? false
                },
                retry: { [weak store] in store?.reauthorize(providerID: $0) },
                // Both halves, because the stored nudge and the live one are
                // kept apart on purpose — clearing only the preference would
                // leave the notch where it is until the next edge change, and
                // moving only the panel would put it back on relaunch.
                resetPosition: { [weak fleet, weak preferences] in
                    preferences?.notchPosition = nil
                    fleet?.restore(position: nil)
                    preferences?.setOffset(0, for: preferences?.notchEdge ?? .right)
                    fleet?.apply(alongOffset: 0)
                },
                catalog: catalog, hooks: hookSettings, codeSwitch: codeSwitch,
                quit: { NSApp.terminate(nil) },
                previewResetAlert: { [weak self] in
                    self?.previewUsageResetAlert()
                },
                previewSessionLimitAlert: { [weak self] in
                    self?.previewSessionLimitAlert()
                },
                previewWeeklyLimitAlert: { [weak self] in
                    self?.previewWeeklyLimitAlert()
                },
                rescanProfiles: { [weak self] in
                    self?.rescanProfiles()
                },
                usageStore: store, botModel: fleet.menuModel, ollamaRelay: relay, lmstudioMetrics: lmstudio,
                omlxMetrics: omlx,
                phoneLinkPairing: phonePairing, phoneLinkRegistry: phoneRegistry, phoneLinkServerStatus: serverStatus
            )
            // The gear toggles; everything else that opens settings opens it.
            fleet.onOpenSettings = { [weak settings] in settings?.show() }
            // A session row answers where it runs by taking you there.
            fleet.onFocusSession = { pid in
                Task { _ = await SessionFocus.focus(pid: pid) }
            }
            self.settings = settings

            // What changed, once per version — including on a fresh install,
            // where it is the introduction.
            let whatsNew = WhatsNewWindowController(
                preferences: preferences, version: updater.currentVersion
            )
            self.whatsNew = whatsNew

            // An agent app has no dock icon and no window: installed and
            // launched, it shows four empty rings on a screen edge and no
            // reason to look at them. Once, on the very first run, it opens the
            // one place that explains what to connect.
            //
            // Sequenced behind What's New rather than beside it: two windows
            // arriving together is one to dismiss before you can read either.
            let introduce = { [weak settings] in
                guard preferences.isFirstLaunch else { return }
                settings?.show()
            }
            whatsNew.onDismiss = introduce
            if !whatsNew.showIfNeeded() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: introduce)
            }

            let statusItem = StatusItemController { [weak settings] in settings?.show() }
            self.statusItem = statusItem
            // The cards in the menu are drawn from the fleet's panel-less
            // model — the very snapshots and Appearance settings the notches
            // are handed. No provider is read to open the menu and no second
            // store is kept: the menu is another reader of the one the notch
            // already reads, which is what keeps the two from disagreeing.
            statusItem.model = fleet.menuModel
            // The menu's tick writes to the same preference Settings writes to,
            // and reads nothing back of its own: the sink below carries the new
            // value to the item, and Settings — a published property away —
            // redraws its own switch from it in the same breath.
            statusItem.onToggleLimits = { [weak preferences] in preferences?.showsLimitsInMenuBar = $0 }
            // A card's own switch, written back the same way: into Preferences,
            // and read back through the sink below. The controller keeps no
            // copy, so the switch and what the card draws cannot disagree.
            statusItem.onToggleDetail = { [weak preferences] id, expanded in
                preferences?.setDetailExpanded(expanded, for: id)
            }
            statusItem.expandedDetail = preferences.expandedDetailProviders
            // Read when the menu opens, so a model's line is as current as its cell.
            statusItem.cells = { [weak fleet] in fleet?.menuModel.snapshots ?? [] }
            statusItem.activity = { [weak fleet] in fleet?.menuModel.activity(for: $0) }
            // Handed over up front, like the notch's edge: the sink below
            // delivers a run loop turn later, and the item would otherwise go
            // up as one thing and then change its mind.
            statusItem.limits = preferences.menuBarLimits
            statusItem.resetTimeFormat = preferences.resetTimeFormat
            statusItem.showsWeeklyLimit = preferences.showsWeeklyLimitInMenuBar
            statusItem.showsRemaining = preferences.showsRemainingInNotch
            statusItem.hidesDepleted = preferences.hideDepletedAccounts
            statusItem.clickAction = preferences.menuBarClickAction
            statusItem.autoOrders = preferences.ringOrder == .remaining
            statusItem.reading = preferences.menuBarReading
            statusItem.visualMode = preferences.menuBarVisualMode
            statusItem.watchLimit = preferences.watchLimit
            statusItem.criticalLimit = preferences.criticalLimit
            statusItem.activityStyle = preferences.menuBarActivityStyle

            preferences.$appPresence
                .receive(on: RunLoop.main)
                .sink { presence in
                    NSApp.setActivationPolicy(presence.activationPolicy)
                    if presence.wantsStatusItem { statusItem.show() } else { statusItem.hide() }
                }
                .store(in: &cancellables)

            // What the item shows is presentation alone. It reaches the item and
            // nothing else — no provider is read, refreshed, or switched on or
            // off to answer it — and the item redraws from the readings it
            // already holds, so a change in Settings lands on the bar at once.
            Publishers.CombineLatest(preferences.$showsLimitsInMenuBar, preferences.$menuBarProviders)
                .map { MenuBarLimits(isOn: $0, chosen: $1) }
                .removeDuplicates()
                // Dispatch, not the run loop: switched from the menu's own
                // tick, this has to land while AppKit is still tracking that
                // menu, which the run loop's default mode would hold back.
                .receive(on: DispatchQueue.main)
                .sink { [weak statusItem] in statusItem?.limits = $0 }
                .store(in: &cancellables)

            // Dispatch, not the run loop, for the reason the limit switch
            // above gives: this lands while AppKit is still tracking the menu
            // the card is in, which is exactly when a card is opened.
            preferences.$expandedDetailProviders
                .removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak statusItem] in statusItem?.expandedDetail = $0 }
                .store(in: &cancellables)

            // Presentation only, like the parent limit switch: redraw from the
            // current snapshots immediately and never start another fetch.
            preferences.$showsWeeklyLimitInMenuBar
                .removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak statusItem] in statusItem?.showsWeeklyLimit = $0 }
                .store(in: &cancellables)

            // The notch's own two display choices, which the item's face now
            // answers as well. Presentation only, like everything above: the
            // same readings, read from the other end or one account shorter.
            preferences.$showsRemainingInNotch
                .removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak statusItem] in statusItem?.showsRemaining = $0 }
                .store(in: &cancellables)

            preferences.$hideDepletedAccounts
                .removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak statusItem] in statusItem?.hidesDepleted = $0 }
                .store(in: &cancellables)

            preferences.$menuBarClickAction
                .removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak statusItem] in statusItem?.clickAction = $0 }
                .store(in: &cancellables)

            preferences.$ringOrder
                .map { $0 == .remaining }
                .removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak statusItem] in statusItem?.autoOrders = $0 }
                .store(in: &cancellables)

            preferences.$menuBarReading
                .removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak statusItem] in statusItem?.reading = $0 }
                .store(in: &cancellables)

            preferences.$menuBarVisualMode
                .removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak statusItem] in statusItem?.visualMode = $0 }
                .store(in: &cancellables)

            preferences.$menuBarActivityStyle
                .removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak statusItem] in statusItem?.activityStyle = $0 }
                .store(in: &cancellables)

            preferences.$notchVisibility
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply($0) }
                .store(in: &cancellables)

            preferences.$notchHoverDelay
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(notchHoverDelay: $0) }
                .store(in: &cancellables)

            preferences.$notchTriggerHeight
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(notchTriggerHeight: $0) }
                .store(in: &cancellables)

            preferences.$topAvoidanceAdjustment.combineLatest(preferences.$ringEdgeAdjustment)
                .dropFirst()
                .receive(on: DispatchQueue.main)
                .sink { [weak fleet] top, ring in
                    fleet?.apply(topAvoidanceAdjustment: CGFloat(top), ringEdgeAdjustment: CGFloat(ring))
                    fleet?.previewGeometry()
                }
                .store(in: &cancellables)

            preferences.$collapsedSideWidth.combineLatest(preferences.$collapsedHeightAdjustment)
                .dropFirst()
                .receive(on: DispatchQueue.main)
                .sink { [weak fleet] width, height in
                    fleet?.apply(collapsedSideWidth: CGFloat(width))
                    fleet?.apply(collapsedHeightAdjustment: CGFloat(height))
                    fleet?.previewCollapsedGeometry()
                }
                .store(in: &cancellables)

            preferences.$isEditingCollapsedGeometry.removeDuplicates().dropFirst()
                .receive(on: DispatchQueue.main)
                .sink { [weak fleet] editing in fleet?.previewCollapsedGeometry(editing: editing) }
                .store(in: &cancellables)

            preferences.$isEditingNotchGeometry.removeDuplicates().dropFirst()
                .receive(on: DispatchQueue.main)
                .sink { [weak fleet] editing in fleet?.previewGeometry(editing: editing) }
                .store(in: &cancellables)

            preferences.$keepOpenWhileSessionActive
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(keepOpenWhileSessionActive: $0) }
                .store(in: &cancellables)

            preferences.$autoHideMode
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(autoHideMode: $0) }
                .store(in: &cancellables)

            preferences.$deepSeekPricingEnabled
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(deepSeekPricingEnabled: $0) }
                .store(in: &cancellables)

            preferences.$deepSeekPricingSchedule
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(deepSeekPricingSchedule: $0) }
                .store(in: &cancellables)

            preferences.$deepSeekDisplayMode
                .dropFirst()
                .removeDuplicates()
                .receive(on: RunLoop.main)
                .sink { [weak store, weak catalog] _ in
                    for id in catalog?.automaticEntryIDs(for: "deepseek") ?? [] { store?.refresh(providerID: id) }
                }
                .store(in: &cancellables)

            // The holiday check is a network request, so it runs only for
            // someone who has DeepSeek on and is shown its pricing. Received on
            // the run loop so `isConnected` reads the value just published.
            // 本地以查询条目区分账号，任一启用的 DeepSeek 自动条目即视为开启。
            Publishers.CombineLatest3(preferences.$deepSeekPricingEnabled,
                                      preferences.$deepSeekPricingSchedule,
                                      preferences.$connectedProviders)
                .receive(on: RunLoop.main)
                .sink { [weak preferences, weak catalog] enabled, schedule, _ in
                    let deepSeekOn = (catalog?.automaticEntryIDs(for: "deepseek") ?? [])
                        .contains { preferences?.isConnected($0) ?? false }
                    ChineseHolidays.shared.setActive(enabled && schedule.offPeakOnChineseHolidays && deepSeekOn)
                }
                .store(in: &cancellables)

            // The sign-in and a key can be different accounts, so the old
            // source's reading is discarded rather than shown under the new one.
            preferences.$deepSeekSource
                .dropFirst()
                .removeDuplicates()
                .receive(on: RunLoop.main)
                .sink { [weak store, weak catalog] _ in
                    // 与 MiniMax 切换区域一致：作废查询目录中 DeepSeek 条目的旧读数后重新读取。
                    store?.providerAccountChanged()
                    for id in catalog?.automaticEntryIDs(for: "deepseek") ?? [] {
                        store?.invalidateUsageSource(providerID: id)
                        store?.refresh(providerID: id)
                    }
                }
                .store(in: &cancellables)

            preferences.$minimaxRegion
                .dropFirst()
                .removeDuplicates()
                .receive(on: RunLoop.main)
                .sink { [weak miniMaxWeb, weak miniMaxProvider, weak catalog, weak store, weak preferences] region in
                    miniMaxWeb?.apply(site: Sites.minimax(region: region))
                    store?.providerAccountChanged()
                    let ids = catalog?.automaticEntryIDs(for: "minimax") ?? []
                    for id in ids { store?.invalidateUsageSource(providerID: id) }
                    Task { [weak miniMaxProvider, weak store, weak preferences] in
                        await miniMaxProvider?.regionDidChange()
                        guard preferences?.minimaxRegion == region else { return }
                        for id in ids { store?.refresh(providerID: id) }
                    }
                }
                .store(in: &cancellables)

            preferences.$notchEdge
                .receive(on: RunLoop.main)
                .sink { [weak fleet, weak preferences] edge in
                    // Read before `apply(edge:)` moves the panel, so the new
                    // edge's own remembered nudge is what it lands at rather
                    // than the old edge's carried over onto it.
                    fleet?.apply(alongOffset: preferences?.offset(for: edge) ?? 0)
                    fleet?.apply(edge: edge)
                }
                .store(in: &cancellables)

            // Three inputs, one answer: which control is in charge, and the
            // value each of them holds. Any of them changing has to re-ask
            // `notchScale` rather than trust the value it was handed, since
            // the preset and the slider each keep their own.
            //
            // `dropFirst` on each, because `@Published` publishes the value it
            // is given at init — without it every launch would open the notch
            // three times over before anyone had touched anything.
            Publishers.MergeMany(
                preferences.$notchSize.dropFirst().map { _ in () }.eraseToAnyPublisher(),
                preferences.$usesCustomNotchScale.dropFirst().map { _ in () }.eraseToAnyPublisher(),
                preferences.$customNotchScale.dropFirst().map { _ in () }.eraseToAnyPublisher()
            )
            // `DispatchQueue.main`, not `RunLoop.main`, and this is the one
            // subscription where the difference is visible. Combine's RunLoop
            // scheduler delivers in `.default` mode, which AppKit starves for
            // as long as a drag is in progress — the loop is in
            // `NSEventTrackingRunLoopMode` the whole time a slider is held. So
            // the notch sat unchanged until the mouse came up, then jumped.
            // Every `Timer` here is registered `forMode: .common` against the
            // same hazard; the scheduler offers no way to say that, and the
            // dispatch queue is not bound to run loop modes at all.
            .receive(on: DispatchQueue.main)
            .sink { [weak fleet, weak preferences] in
                guard let preferences, let fleet else { return }
                fleet.apply(scale: preferences.notchScale)
                // Resizing something you cannot see is guesswork. On the
                // hover setting the notch is folded away for as long as the
                // pointer is in Settings, which is exactly when the size is
                // being chosen — so it is opened for a moment to show what
                // just changed. Dragging the slider keeps re-arming this, so
                // it simply stays open until the drag stops. `peek` still
                // declines outright when the notch is set to Hide.
                fleet.peek(for: 1.2, focusing: nil)
            }
            .store(in: &cancellables)

            preferences.$notchScope
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(scope: $0) }
                .store(in: &cancellables)

            preferences.$displayPreference
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(displayPreference: $0) }
                .store(in: &cancellables)

            fleet.onReposition = { [weak preferences] offset in
                preferences?.setOffset(offset, for: preferences?.notchEdge ?? .right)
            }

            fleet.onToggleKeepOpen = { [weak preferences] in
                guard let prefs = preferences else { return }
                prefs.notchVisibility = (prefs.notchVisibility == .alwaysShow) ? .onHover : .alwaysShow
            }

            // Writing the preference is the whole of it: `notchEdge` is
            // `@Published` and the fleet already follows it, so the notch
            // relocates by the same path the Settings picker uses.
            fleet.onMoveToEdge = { [weak preferences] edge in
                preferences?.notchEdge = edge
            }

            preferences.$resetTimeFormat
                .receive(on: RunLoop.main)
                .sink { [weak fleet, weak statusItem] in
                    fleet?.apply(resetTimeFormat: $0)
                    statusItem?.resetTimeFormat = $0
                }
                .store(in: &cancellables)

            preferences.$tooltipHeightMode
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(tooltipHeightMode: $0) }
                .store(in: &cancellables)

            preferences.$codeSwitchEnabled.combineLatest(preferences.$codeSwitchDisplayMode)
                .sink { [weak codeSwitch] enabled, mode in codeSwitch?.configure(enabled: enabled, mode: mode) }
                .store(in: &cancellables)
            preferences.$showsMoveHandle
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(showsMoveHandle: $0) }
                .store(in: &cancellables)

            preferences.$showsSettingsHandle
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(showsSettingsHandle: $0) }
                .store(in: &cancellables)

            preferences.$watchLimit
                .combineLatest(preferences.$criticalLimit)
                .receive(on: RunLoop.main)
                .sink { [weak fleet, weak statusItem] watch, critical in
                    fleet?.apply(watchLimit: watch, criticalLimit: critical)
                    statusItem?.watchLimit = watch
                    statusItem?.criticalLimit = critical
                }
                .store(in: &cancellables)

            preferences.$showsRemainingInNotch
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(showsRemainingInNotch: $0) }
                .store(in: &cancellables)

            preferences.$shutRingsWhenSpent
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(shutRingsWhenSpent: $0) }
                .store(in: &cancellables)

            preferences.$weeklyRingDashed
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(weeklyRingDashed: $0) }
                .store(in: &cancellables)

            preferences.$amountRingStyle
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(amountRingStyle: $0) }
                .store(in: &cancellables)

            preferences.$colorTransitionStyle
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(colorTransitionStyle: $0) }
                .store(in: &cancellables)

            preferences.$showsNotchReadings
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(showsNotchReadings: $0) }
                .store(in: &cancellables)

            preferences.$weeklyReading
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(weeklyReading: $0) }
                .store(in: &cancellables)

            preferences.$weeklyRing
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(weeklyRing: $0) }
                .store(in: &cancellables)

            preferences.$independentInnerRing.combineLatest(preferences.$codeSwitchQuotaRatiosEnabled,
                                                            preferences.$dailyEstimateRingEnabled)
                .receive(on: RunLoop.main)
                .sink { [weak fleet, weak codeSwitch] independent, ratios, dailyEstimate in
                    fleet?.apply(independentInnerRing: independent, codeSwitchQuotaRatiosEnabled: ratios,
                                 dailyEstimateRingEnabled: dailyEstimate)
                    codeSwitch?.setDailyBudgetEnabled(ratios)
                }
                .store(in: &cancellables)

            preferences.$notchSurfaceStyle
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(surfaceStyle: $0) }
                .store(in: &cancellables)

            preferences.$busyIndicatorStyle
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(busyIndicatorStyle: $0) }
                .store(in: &cancellables)

            preferences.$fontSizeOption
                .receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(typographyScale: $0.scale) }
                .store(in: &cancellables)

            Publishers.CombineLatest(preferences.$connectedProviders, preferences.$disabledModels)
                .receive(on: RunLoop.main)
                .sink { [weak store, weak preferences, weak catalog] _, _ in
                    guard let store, let preferences, let catalog else { return }
                    let disconnected = preferences.disconnectedIDs(among: store.knownIDs)
                    store.disconnected = disconnected
                    for entry in catalog.entries where entry.enabled == disconnected.contains(entry.id) {
                        catalog.setEnabled(!disconnected.contains(entry.id), id: entry.id)
                    }
                }
                .store(in: &cancellables)

            preferences.$ollamaEndpoint
                .receive(on: RunLoop.main)
                .sink { [weak store] address in
                    guard let endpoint = try? OllamaEndpoint.parse(address) else { return }
                    store?.updateOllamaEndpoint(endpoint)
                }
                .store(in: &cancellables)

            preferences.$lmstudioEndpoint
                .receive(on: RunLoop.main)
                .sink { [weak store] address in
                    guard let endpoint = try? LMStudioEndpoint.parse(address) else { return }
                    store?.updateLMStudioEndpoint(endpoint)
                }
                .store(in: &cancellables)

            preferences.$omlxEndpoint
                .receive(on: RunLoop.main)
                .sink { [weak store] address in
                    guard let endpoint = try? OMLXEndpoint.parse(address) else { return }
                    store?.updateOMLXEndpoint(endpoint)
                }
                .store(in: &cancellables)

            preferences.$providerOrder
                .receive(on: RunLoop.main)
                .sink { [weak store] in store?.order = $0 }
                .store(in: &cancellables)

            // Redraw the Gemini API ring against the new ceiling.
            //
            // `dropFirst` because `@Published` publishes the value it is given
            // at init, and a refresh there would race the store's first poll.
            // `receive(on:)` because `@Published` emits in `willSet` — the hop
            // to the next run loop pass is what lets the `didSet` persist the
            // number before the provider's closure goes looking for it.
            preferences.$geminiAPIMonthlyTokenBudget
                .dropFirst()
                .receive(on: RunLoop.main)
                .sink { [weak store, weak catalog] _ in
                    for entry in catalog?.entries ?? [] where entry.usesLocalAccount && entry.nativeID == "gemini-api" {
                        store?.refresh(providerID: entry.id)
                    }
                }
                .store(in: &cancellables)

            preferences.$planCeilingMode
                .dropFirst()
                .receive(on: RunLoop.main)
                .sink { [weak store] _ in store?.refresh(providerID: "gemini-api") }
                .store(in: &cancellables)

            // Limit crossings become notifications here rather than inside
            // the store: the store fetches, the notifier decides what is
            // worth interrupting someone for, and neither needs to know the
            // other.
            let notifier = ThresholdNotifier(
                warningThreshold: { [weak preferences] in preferences?.ceilingWarningThreshold ?? 80 },
                isMuted: { [weak preferences] in preferences?.isMutedAlerts(for: $0) ?? false },
                deliver: { [weak self] in self?.announceThreshold($0) }
            )
            self.thresholdNotifier = notifier

            let resetWatcher = UsageResetWatcher(
                isMuted: { [weak preferences] in preferences?.isMutedAlerts(for: $0) ?? false },
                onReset: { [weak fleet] event in
                    MainActor.assumeIsolated { fleet?.animateBot(.limitReset, providerID: event.providerID) }
                },
                deliver: { [weak self] event in
                    MainActor.assumeIsolated {
                        self?.announceUsageReset(event: event)
                    }
                }
            )
            self.resetWatcher = resetWatcher

            let limitWatcher = UsageLimitWatcher(
                isMuted: { [weak preferences] in preferences?.isMutedAlerts(for: $0) ?? false },
                deliver: { [weak self] event in
                    MainActor.assumeIsolated {
                        self?.announceUsageLimit(event: event)
                    }
                }
            )
            self.limitWatcher = limitWatcher

            store.$notchSnapshots.combineLatest(codeSwitch.$snapshots, preferences.$claudeDailyPaceRing)
                .receive(on: RunLoop.main)
                .sink { [weak self] local, linked, paced in
                    // Before the derivations: the daily pace ring is advisory,
                    // not a spending gate, and judging off it would hide an
                    // account that overspent today's share while the session
                    // still has room.
                    self?.depletedLocalIDs = Set(local.filter(\.isDepleted).map(\.id))
                    let local = DailyPace.apply(to: local, enabled: paced)
                    let snapshots = local + linked.filter { self?.preferences?.hiddenCodeSwitchProviders.contains($0.id) != true }
                    self?.localSnapshots = local
                    self?.updateActivity()
                    // 任务环是“已完成 ÷ 全部”，不是供应商额度，清空或载入列表都不算额度重置。
                    let watched = snapshots.filter { !$0.isTasks }
                    notifier.observe(watched)
                    resetWatcher.observe(watched)
                    limitWatcher.observe(watched)
                    for snapshot in watched {
                        if let used = snapshot.headline?.used, used > 0 {
                            self?.preferences?.recordPeakUsage(providerID: snapshot.id, used: used)
                        }
                    }
                }
                .store(in: &cancellables)
            codeSwitch.$displayedSnapshots.dropFirst().receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.updateActivity() }
                .store(in: &cancellables)
            preferences.$hiddenCodeSwitchProviders.dropFirst().receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.updateActivity() }
                .store(in: &cancellables)
            preferences.$codeSwitchProviderOrder.dropFirst().receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.updateActivity() }
                .store(in: &cancellables)
            // 自动排序和隐藏只改变刘海中本机账号的显示，额度提醒与菜单栏仍使用完整读数。
            preferences.$ringOrder.combineLatest(preferences.$hideDepletedAccounts, preferences.$fullestLimitHeadline)
                .dropFirst().receive(on: RunLoop.main)
                .sink { [weak self] _, _, _ in self?.updateActivity() }
                .store(in: &cancellables)
            preferences.$botAppearances.receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(botAppearances: $0) }
                .store(in: &cancellables)
            preferences.$idleBotAppearance.removeDuplicates().receive(on: DispatchQueue.main)
                .sink { [weak fleet] in fleet?.apply(idleBotAppearance: $0) }
                .store(in: &cancellables)
            preferences.$hardwareNotchWings.removeDuplicates().receive(on: RunLoop.main)
                .sink { [weak fleet] in fleet?.apply(hardwareNotchWings: $0) }.store(in: &cancellables)
            preferences.$showsIdleNotch.removeDuplicates().receive(on: DispatchQueue.main)
                .sink { [weak fleet] in fleet?.apply(showsIdleNotch: $0) }
                .store(in: &cancellables)
            codeSwitch.$bindings.dropFirst().receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.updateActivity() }
                .store(in: &cancellables)
            store.start()
            fleet.onRefresh = { [weak store, weak codeSwitch] in
                store?.refreshNow()
                codeSwitch?.refresh()
            }
            fleet.onRefreshProvider = { [weak store, weak codeSwitch] id in
                if id.hasPrefix("code-switch:") { await codeSwitch?.refresh()?.value }
                else { await store?.refresh(providerID: id)?.value }
            }
            statusItem.onLook = { [weak store] in store?.refreshBecauseSomeoneIsLooking() }
            fleet.onLook = { [weak store] in store?.refreshBecauseSomeoneIsLooking() }
            // 菜单中的“全部刷新”需要等待本机与联动读数都完成后再结束“刷新中”状态。
            statusItem.onRefreshAll = { [weak store, weak codeSwitch] in
                // Somebody's own click, so it is not answered from anything held:
                // see `UsageFreshness.fromSource`.
                let local = store?.refreshNow(freshness: .fromSource)
                let linked = codeSwitch?.refresh()
                guard local != nil || linked != nil else { return nil }
                return Task { await local?.value; await linked?.value }
            }
            store.$refreshing.combineLatest(codeSwitch.$refreshing)
                .receive(on: RunLoop.main)
                .sink { [weak fleet] local, linked in fleet?.setRefreshing(local.union(linked)) }
                .store(in: &cancellables)

            // CODENOTCH_DISCOVER=<url> loads that page in the signed-in WebView
            // and logs the API calls it makes — for finding an undocumented
            // endpoint by watching the site rather than guessing at path names.
            if let target = ProcessInfo.processInfo.environment["CODENOTCH_DISCOVER"],
               let url = URL(string: target) {
                let provider = ([deepSeek] + webProviders).first(where: { url.host?.contains($0.id) == true })
                    ?? deepSeek
                Task {
                    let calls = await provider.recordCalls(on: url)
                    Log.usage.notice("discovered: \(calls.joined(separator: "  "), privacy: .public)")
                }
            }
            self.store = store
        }

        // What each agent is doing right now, so the notch can say whether it is
        // still working without you switching to it.
        baseMonitors = [
            "cursor": CursorActivityMonitor(),
            "gemini-api": GeminiAPIActivityMonitor(),
            "kimi": KimiActivityMonitor(),
        ]
        // Renewing the token runs the Claude command, which registers a session
        // of its own for the second it lives. Every Claude monitor is told to
        // step over that pid, so it never reaches the notch and never counts as
        // work in progress.
        //
        // Only the default profile is renewed. The command writes whichever
        // directory `CLAUDE_CONFIG_DIR` names, so a second profile would need
        // that passed through — behaviour nobody has been able to try on a Mac
        // with two of them, and an unverified guess is worse here than a ring
        // that ages the way it already does.
        if let defaultProvider = claudeProviders.first(where: { $0.profile.slug == nil }) {
            let refresher = ClaudeTokenRefresher(
                expiry: { await defaultProvider.tokenExpiry },
                reload: { await defaultProvider.reloadTokenExpiry() }
            )
            // The one place the failure becomes visible. The store carries the
            // fact; nothing here retries, and the warning clears itself the
            // moment a reading comes back.
            refresher.$outcome
                .receive(on: RunLoop.main)
                .sink { [weak self] outcome in
                    guard case .failed = outcome else { return }
                    self?.store?.reportRenewalFailed(providerID: defaultProvider.id)
                }
                .store(in: &cancellables)

            refresher.start()
            tokenRefresher = refresher
        }
        let monitors = buildMonitors(preferences: preferences)
        applyCodedock()
        let activity = ActivityCoordinator(monitors: monitors) { [weak self] id, sessions in
            guard let self else { return }
            self.nativeSessions[id] = sessions
            // The publisher delivers on the main run loop, but the
            // closure itself is nonisolated — the same assertion the
            // notch controller's timers make.
            MainActor.assumeIsolated { self.updateActivity() }
        }
        self.activityCoordinator = activity
        // Demo mode shows fixed sample data. A live monitor publishes on
        // subscribe, so its first emission (usually no sessions at all) would
        // overwrite the fixture sessions under the same provider id.
        if !isDemo {
            updateActivityMonitoring()
            preferences.$connectedProviders.combineLatest(preferences.$codeSwitchEnabled)
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.updateActivityMonitoring() }
                .store(in: &cancellables)

            // 自定义端点的 OpenCode 活动按端点 ID 单独保存，停用或删除端点时由桥接清空。
            let openCodeBridge = OpenCodeActivityBridge { [weak self] id, sessions in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if sessions.isEmpty { self.openCodeSessions.removeValue(forKey: id) }
                    else { self.openCodeSessions[id] = sessions }
                    self.updateActivity()
                }
            }
            self.openCodeActivityBridge = openCodeBridge
            Publishers.CombineLatest(preferences.$customEndpoints, preferences.$connectedProviders)
                .receive(on: RunLoop.main)
                .sink { [weak openCodeBridge] endpoints, enabled in
                    openCodeBridge?.configure(endpoints: endpoints, enabled: enabled)
                }
                .store(in: &cancellables)
        } else {
            updateActivity()
        }
        // Poll usage hard only while something is actually running.
        store?.isBusy = { [weak self] in
            self?.hookMonitor.state.merging(self?.nativeSessions ?? [:]).values.contains { $0.contains { $0.state == .busy } } ?? false
                || (self?.openCodeSessions.values.contains { $0.contains { $0.state == .busy } } ?? false)
                || (self?.lmstudioMetrics?.isBusy ?? false)
                || (self?.omlxMetrics?.isBusy ?? false)
        }
        hookMonitor.$state.dropFirst().receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateActivity() }
            .store(in: &cancellables)
        hookMonitor.start()

        // Applied last, right before the panel goes up: every one of these
        // calls a `NotchFleet.apply(...)` that can trigger `reconcile()` on
        // its own — `displayPreference` always does, being how the very
        // first controller gets created — and `reconcile()` copies the
        // fleet's callbacks (`onOpenSettings`, `onRefreshProvider`, ...) into
        // that controller at creation time, not through a live reference.
        // Calling any of these earlier, before those callbacks were set
        // above, silently built the one controller this app ever has with
        // every action wired to nothing: the panel still opened and rings
        // still drew, so there was nothing to notice except every click
        // doing exactly nothing. `fleet.show()`'s own reconcile only ever
        // repositions an existing controller — it does not re-copy them —
        // so this has to be the very last thing that can create one.

        preferences.$phoneLinkEnabled
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                guard PhoneLink.isAvailable, let self = self, let srv = self.phoneLinkServer else { return }
                Task { @MainActor in
                    if enabled {
                        self.phoneLinkServerStatus?.state = .starting
                        do {
                            let prefPort = self.preferences?.phoneLinkPort ?? 8788
                            let port = try await srv.start(port: prefPort)
                            self.preferences?.phoneLinkPort = port
                            self.phoneLinkServerStatus?.state = .ready(port: port)
                        } catch {
                            self.phoneLinkServerStatus?.state = .failed(error.localizedDescription)
                        }
                    } else {
                        await srv.stop()
                        self.phoneLinkServerStatus?.state = .off
                    }
                }
            }
            .store(in: &cancellables)
        fleet.apply(displayPreference: preferences.displayPreference)
        fleet.apply(alongOffset: preferences.offset(for: preferences.notchEdge))
        fleet.apply(scale: preferences.notchScale)
        fleet.apply(topAvoidanceAdjustment: CGFloat(preferences.topAvoidanceAdjustment),
                    ringEdgeAdjustment: CGFloat(preferences.ringEdgeAdjustment))
        fleet.apply(collapsedSideWidth: CGFloat(preferences.collapsedSideWidth))
        fleet.apply(collapsedHeightAdjustment: CGFloat(preferences.collapsedHeightAdjustment))
        fleet.apply(showsIdleNotch: preferences.showsIdleNotch)
        fleet.apply(hardwareNotchWings: preferences.hardwareNotchWings)
        fleet.apply(resetTimeFormat: preferences.resetTimeFormat)
        fleet.apply(tooltipHeightMode: preferences.tooltipHeightMode)
        Self.bindNotchAccentColor(preferences, to: fleet)
            .store(in: &cancellables)
        fleet.apply(weeklyRing: preferences.weeklyRing)
        fleet.apply(independentInnerRing: preferences.independentInnerRing,
                    codeSwitchQuotaRatiosEnabled: preferences.codeSwitchQuotaRatiosEnabled,
                    dailyEstimateRingEnabled: preferences.dailyEstimateRingEnabled)
        fleet.apply(watchLimit: preferences.watchLimit, criticalLimit: preferences.criticalLimit)
        fleet.apply(colorTransitionStyle: preferences.colorTransitionStyle)
        fleet.apply(busyIndicatorStyle: preferences.busyIndicatorStyle)
        fleet.apply(typographyScale: preferences.fontSizeOption.scale)
        fleet.apply(weeklyRingDashed: preferences.weeklyRingDashed)
        fleet.apply(amountRingStyle: preferences.amountRingStyle)
        fleet.apply(showsMoveHandle: preferences.showsMoveHandle)
        fleet.apply(showsSettingsHandle: preferences.showsSettingsHandle)
        fleet.apply(showsRemainingInNotch: preferences.showsRemainingInNotch)
        fleet.apply(shutRingsWhenSpent: preferences.shutRingsWhenSpent)
        fleet.apply(autoHideMode: preferences.autoHideMode)
        fleet.apply(keepOpenWhileSessionActive: preferences.keepOpenWhileSessionActive)
        fleet.apply(surfaceStyle: preferences.notchSurfaceStyle)
        fleet.apply(deepSeekPricingEnabled: preferences.deepSeekPricingEnabled)
        fleet.apply(deepSeekPricingSchedule: preferences.deepSeekPricingSchedule)
        fleet.show()
    }

    // Apply the saved colour before any window is shown; subsequent changes
    // use the same binding in normal launches and the demo.
    static func bindNotchAccentColor(_ preferences: Preferences, to fleet: NotchFleet) -> AnyCancellable {
        fleet.apply(accentColor: preferences.notchAccentColor)
        return preferences.$notchAccentColor
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak fleet] in fleet?.apply(accentColor: $0) }
    }

    @MainActor
    private func buildMonitors(preferences: Preferences) -> [String: any AgentActivityMonitor] {
        var monitors = baseMonitors
        for profile in grokProfiles {
            monitors[profile.id] = GrokActivityMonitor(
                activeURL: profile.configDirectory.appendingPathComponent("active_sessions.json"),
                sessionsRoot: profile.configDirectory.appendingPathComponent("sessions")
            )
        }
        for profile in antigravityProfiles {
            monitors[profile.id] = AntigravityActivityMonitor(profile: profile)
        }
        var claudeMonitors: [ClaudeSessionMonitor] = []
        var claudeMonitorsByProfile: [(ClaudeProfile, ClaudeSessionMonitor)] = []
        for profile in claudeProfiles {
            let monitor = ClaudeSessionMonitor(
                directory: profile.sessionsDirectory,
                projects: profile.projectsDirectory
            )
            claudeMonitors.append(monitor)
            claudeMonitorsByProfile.append((profile, monitor))
            monitors[profile.id] = monitor
        }
        // Codedock talks to the Claude sessions these monitors find.
        codedockMonitors = claudeMonitorsByProfile

        // With one profile there is nothing to attribute: every session in the
        // directory is that account's, by definition. With two or more there
        // is, because the Claude desktop app files the sessions it hosts under
        // the *default* profile's directory whichever account it is signed in
        // to — so the second account's work spun the first account's ring, and
        // switching account in the app did not move it. See
        // `ClaudeSessionOwnership`.
        if claudeProfiles.count > 1 {
            let index = ClaudeDesktopSessionIndex()
            let directories = claudeProfiles.map(\.sessionsDirectory)
            var accounts: [String: String] = [:]
            var transcripts: [String: ClaudeTranscriptReader] = [:]
            for profile in claudeProfiles {
                let path = profile.sessionsDirectory.path
                if let account = profile.accountID() { accounts[path] = account }
                transcripts[path] = ClaudeTranscriptReader(projects: profile.projectsDirectory)
            }
            let profileIDs = Dictionary(uniqueKeysWithValues: claudeProfiles.map {
                ($0.sessionsDirectory.path, $0.id)
            })
            for (profile, monitor) in claudeMonitorsByProfile {
                var ownership = ClaudeSessionOwnership(
                    own: profile.sessionsDirectory,
                    directories: directories,
                    accounts: accounts,
                    transcripts: transcripts,
                    index: index
                )
                ownership.isShown = { [weak preferences] directory in
                    guard let preferences, let id = profileIDs[directory.path] else { return true }
                    return preferences.isConnected(id)
                }
                monitor.ownership = ownership
            }
            let named = accounts.count, total = claudeProfiles.count
            Log.sessions.info("claude session ownership: \(named, privacy: .public) of \(total, privacy: .public) profiles name an account")
        }
        for profile in codexProfiles {
            monitors[profile.id] = CodexActivityMonitor(profile: profile,
                usesRolloutCompletion: { [weak preferences] in
                    preferences?.codexRolloutCompletionEnabled ?? false
                })
        }

        // The `/usage` probe is a Claude Code process too, and files a session
        // for the seconds it runs. Every Claude monitor steps over it by pid
        // and by its scratch directory, whether or not a token refresher runs
        // below. Without this the probe showed as a `busy` session, vanished,
        // and was announced as a turn that finished.
        let refresher = tokenRefresher
        for monitor in claudeMonitors {
            monitor.ignoredPIDs = { [weak refresher] in
                var pids = ClaudeUsageCLI.runningPIDs
                if let pid = refresher?.launchedPID { pids.insert(pid) }
                return pids
            }
            monitor.ignoredWorkingDirectories = [ClaudeUsageCLI.scratchLocation().path]
        }
        return monitors
    }

    /// 重新发现本机账号目录与设置中添加的账号，无需重启即可更新查询目录、活动监听和费用归属。
    @MainActor
    func rescanProfiles() {
        guard let preferences, let catalog else { return }
        let newClaude = ClaudeProfile.discover(configuredSlugs: preferences.configuredSlugs(for: .claude))
        let newCodex = CodexProfile.discover(configuredSlugs: preferences.configuredSlugs(for: .codex))
        let newAntigravity = AntigravityProfile.discover(configuredSlugs: preferences.configuredSlugs(for: .antigravity))
        let newCommandCode = CommandCodeProfile.discover(configuredSlugs: preferences.configuredSlugs(for: .commandCode))
        guard newClaude.map(\.id) != claudeProfiles.map(\.id)
            || newCodex.map(\.id) != codexProfiles.map(\.id)
            || newAntigravity.map(\.id) != antigravityProfiles.map(\.id)
            || newCommandCode.map(\.id) != commandCodeProfiles.map(\.id)
            // 目录早已存在、条目曾被删除的账号，重新添加后也要恢复。
            || preferences.configuredProfiles.contains(where: { profile in
                !catalog.entries.contains { $0.nativeID == profile.id }
            }) else { return }
        claudeProfiles = newClaude
        codexProfiles = newCodex
        antigravityProfiles = newAntigravity
        commandCodeProfiles = newCommandCode

        let desktopOnly = ClaudeDesktopSessionIndex().untrackedAccounts(among: newClaude)
        let names = ClaudeProfile.displayNames(for: newClaude, anotherAccountInUse: !desktopOnly.isEmpty)
        // 账号数量决定能否引用本机估算，数量变化时需要重建；其余沿用原实例以保留凭据缓存和退避。
        let kept = newClaude.count == claudeProviders.count
            ? Dictionary(uniqueKeysWithValues: claudeProviders.map { ($0.id, $0) }) : [:]
        claudeProviders = newClaude.map { profile in
            let name = names[profile.id] ?? profile.displayName
            if let existing = kept[profile.id], existing.displayName == name { return existing }
            return ClaudeOAuthProvider(profile: profile, displayName: names[profile.id], loginCount: newClaude.count)
        }
        // 先换监听表再更新目录：目录变更会按新的账号来源启停监听。
        let monitors = buildMonitors(preferences: preferences)
        applyCodedock()
        activityCoordinator?.syncMonitors(monitors)
        catalog.syncProfiles(claudeProviders
            + newCodex.map { CodexLocalProvider(profile: $0) }
            + newAntigravity.map { AntigravityProvider(profile: $0) }
            + newCommandCode.map { CommandCodeProvider(profile: $0) },
            configured: Set(preferences.configuredProfiles.map(\.id)))
    }

    /// Open the notch, and make a noise, when something has just finished.
    ///
    /// The watcher is fed on every publication whether or not anything is
    /// switched on, because it is a difference engine: skipping a reading would
    /// leave it comparing against a state two changes old, and the *next*
    /// transition it reported would be one that never happened.
    ///
    /// Several sessions can land in the same reading — one turn ending often
    /// unblocks another — and that gets one peek and one chime rather than a
    /// chord. The newest is the one offered, since it is the one whose window
    /// you were most recently in.
    @MainActor
    private func announceCompletions(sessions: [String: [AgentSession]]) {
        let events = completions.absorb(sessions)
        for event in events where event.reason == .finished {
            let targets = activityRouting?.sessions.filter { _, live in
                live.contains { $0.id == event.session.id }
            }.map(\.key) ?? [event.providerID]
            for id in targets { notchFleet?.animateBot(.workFinished, providerID: id) }
        }
        guard !events.isEmpty else { return }
        pendingAnnouncements.append(contentsOf: events)
        guard announcementWork == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.deliverAnnouncement() }
        }
        announcementWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    private func updateActivityMonitoring() {
        guard let preferences, let activityCoordinator else { return }
        activityCoordinator.setConnected(preferences.connectedProviders, sources: activitySources,
                                         codeSwitchEnabled: preferences.codeSwitchEnabled)
    }

    private func updateActivity() {
        hookMonitor.reconcile(nativeSessions)
        // OpenCode 桥接的会话以自定义端点 ID 为来源，直接归属同 ID 的端点环。
        let merged = hookMonitor.state.merging(nativeSessions).merging(openCodeSessions) { native, _ in native }
        let sources = activitySources.merging(openCodeSessions.keys.map { ($0, $0) }) { current, _ in current }
        notchFleet?.recordBotActivity(merged.values.flatMap { $0 })
        let routing = ActivityRouting(local: localSnapshots, linked: codeSwitch?.displayedSnapshots ?? [],
                                      sources: sources, sessions: merged, bindings: codeSwitch?.bindings ?? [:],
                                      hiddenLinked: preferences?.hiddenCodeSwitchProviders ?? [],
                                      linkedOrder: preferences?.codeSwitchProviderOrder ?? [])
        if (activityRouting?.unmatched ?? [:]) != routing.unmatched {
            let summary = ActivityRouting.UnmatchedReason.allCases.map {
                "\($0.rawValue)=\(routing.unmatched[$0, default: 0])"
            }.joined(separator: " ")
            Log.sessions.notice("activity routing: \(summary, privacy: .public)")
        }
        if activityRouting?.sessions != routing.sessions {
            notchFleet?.setSessions(routing.sessions)
        }
        let arranged = ProviderOrder.arrangingLocal(routing.snapshots,
            hiding: preferences?.hideDepletedAccounts == true ? depletedLocalIDs : [],
            order: preferences?.ringOrder ?? .manual,
            leadingFullest: preferences?.fullestLimitHeadline == true)
        if arrangedNotchSnapshots != arranged {
            arrangedNotchSnapshots = arranged
            notchFleet?.setSnapshots(arranged)
        }
        // 设置列表保留全部供应商，机器人状态不受悬浮窗显示范围或隐藏设置过滤。
        let settingsRouting = ActivityRouting(local: localSnapshots, linked: codeSwitch?.snapshots ?? [],
            sources: sources, sessions: merged, bindings: codeSwitch?.bindings ?? [:])
        if let model = notchFleet?.menuModel, model.sessions != settingsRouting.sessions {
            model.sessions = settingsRouting.sessions
        }
        statusItem?.snapshots = routing.snapshots.filter { $0.localModel == nil }
            + (store?.snapshots.filter { $0.kind == .localRuntime } ?? [])
        for (id, previous) in activityRouting?.sessions ?? [:] where previous.contains(where: { $0.state == .busy }) {
            let busyIDs = Set(previous.filter { $0.state == .busy }.map(\.id))
            if routing.sessions[id]?.contains(where: { busyIDs.contains($0.id) && $0.state != .busy }) == true {
                store?.refreshBecauseWorkFinished(providerID: id)
            }
        }
        // 菜单栏图标的活动脉冲、等待红点与完成闪烁按路由后的会话驱动，
        // 与刘海同源（含 Code Switch R 联动）；会话消失的供应商补发空列表以停止脉冲。
        if let statusItem {
            let previous = activityRouting?.sessions ?? [:]
            for (id, sessions) in routing.sessions where previous[id] != sessions {
                statusItem.setActivity(providerID: id, sessions: sessions)
            }
            for id in previous.keys where routing.sessions[id] == nil {
                statusItem.setActivity(providerID: id, sessions: [])
            }
        }
        activityRouting = routing
        announceCompletions(sessions: merged)
    }

    private func deliverAnnouncement() {
        announcementWork = nil
        let events = pendingAnnouncements
        pendingAnnouncements.removeAll()
        guard let preferences, let fleet = notchFleet,
              let event = SessionCompletionWatcher.nextAnnouncement(events, sessions: activityRouting?.sessions ?? [:],
                  protecting: waitingProtection, enabled: {
                  let settings = preferences.announcementSettings(for: $0)
                  return settings.expand || settings.sound != nil
              }) else { return }
        Log.usage.info("session \(event.session.name, privacy: .public) \(String(describing: event.reason), privacy: .public)")

        let settings = preferences.announcementSettings(for: event.reason)
        let played = settings.sound.map { SessionChime.play($0, volume: preferences.sessionSoundVolume) } ?? false
        let displayed = settings.expand && fleet.peek(for: settings.duration,
                   focusing: event.session.processID, providerID: activityRouting?.providerID(for: event.session),
                   startedAt: event.session.processStartedAt)
        waitingProtection = .init(event: event, presented: displayed || played, duration: settings.duration)
    }

    /// A crossing is a banner on the Mac channel, as it always was; on the
    /// notch channel it is a card beside the notch, so choosing the notch
    /// really does keep Notification Center empty. The banner remains the
    /// fallback for a notch that cannot show the card (hidden).
    @MainActor
    private func announceThreshold(_ alert: ThresholdAlert) {
        // 用尽由 UsageLimitWatcher 按「额度用尽时」的开关单独提醒；这里再报一次
        // 既绕过了开关，开着时又会同一时刻弹两张卡，所以只保留 80% 预警。
        guard !alert.reachesLimit else { return }
        guard let preferences, let fleet = notchFleet,
              preferences.notificationChannel == .notch else {
            ThresholdAlerts.deliver(alert)
            return
        }
        var notice = UsageResetEvent(providerID: alert.providerID, providerName: alert.providerName,
                                     windowLabel: alert.windowLabel, glyph: alert.glyph,
                                     previousFraction: 0, currentFraction: Double(alert.usedPercent) / 100,
                                     resetsAt: alert.resetsAt)
        notice.noticeTitle = alert.threshold >= 100
            ? L10n.t("\(alert.providerName) limit reached")
            : L10n.t("\(alert.providerName) is at \(alert.usedPercent)%")
        notice.noticeSubtitle = alert.windowLabel
        notice.noticeStatus = L10n.t("\(alert.usedPercent)% used")
        if !fleet.showResetAlert(notice, duration: 6.0) {
            ThresholdAlerts.deliver(alert)
        }
    }

    /// The test from Settings, on whichever channel is chosen.
    @MainActor
    private func sendTestNotification() {
        guard let preferences, let fleet = notchFleet else { return }
        guard preferences.notificationChannel == .notch else {
            ChannelNotifications.test()
            return
        }
        if preferences.sessionEndSound { SessionChime.play(preferences.sessionEndSoundName, volume: preferences.sessionSoundVolume) }
        var notice = UsageResetEvent(providerID: "codenotch", providerName: "Codenotch",
                                     windowLabel: "", glyph: .claude,
                                     previousFraction: 0, currentFraction: 0, resetsAt: nil)
        notice.noticeTitle = L10n.t("Codenotch test")
        notice.noticeSubtitle = L10n.t("This is what one looks like.")
        notice.noticeStatus = ""
        fleet.showResetAlert(notice, duration: 5.0)
    }

    /// Open the notch and show a usage reset notification modal when a limit resets.
    @MainActor
    private func announceUsageReset(event: UsageResetEvent) {
        guard let preferences, let fleet = notchFleet else { return }
        Log.usage.info("usage reset for \(event.providerName, privacy: .public) (\(event.windowLabel, privacy: .public))")

        if preferences.usageResetSound {
            SessionChime.play(preferences.usageResetSoundName, volume: preferences.sessionSoundVolume)
        }
        guard preferences.announceUsageReset else { return }
        // The channel decides the form: a banner, or the notch's card with
        // the banner only where the notch cannot show it.
        if preferences.notificationChannel == .mac || !fleet.showResetAlert(event, duration: 5.0) {
            UsageAlertNotifications.deliver(event)
        }
    }

    @MainActor
    private func previewUsageResetAlert() {
        guard let preferences, let fleet = notchFleet else { return }
        let demo = UsageResetEvent(
            providerID: "claude",
            providerName: "Claude",
            windowLabel: "5-hour limit",
            glyph: .claude,
            previousFraction: 0.95,
            currentFraction: 0.00,
            resetsAt: Date().addingTimeInterval(5 * 3600)
        )
        if preferences.usageResetSound {
            SessionChime.play(preferences.usageResetSoundName, volume: preferences.sessionSoundVolume)
        }
        fleet.showResetAlert(demo, duration: 5.0)
    }

    /// Open the notch and show a usage limit reached notification modal when a limit is exhausted.
    @MainActor
    private func announceUsageLimit(event: UsageAlertEvent) {
        guard let preferences, let fleet = notchFleet else { return }

        let isAnnounceEnabled: Bool
        switch event.kind {
        case .sessionLimitReached:
            isAnnounceEnabled = preferences.announceSessionLimitReached
        case .weeklyLimitReached:
            isAnnounceEnabled = preferences.announceWeeklyLimitReached
        case .reset:
            isAnnounceEnabled = preferences.announceUsageReset
        }

        guard isAnnounceEnabled else { return }

        Log.usage.info("usage limit reached for \(event.providerName, privacy: .public) (\(event.windowLabel, privacy: .public))")

        if preferences.limitReachedSound {
            SessionChime.play(preferences.limitReachedSoundName, volume: preferences.sessionSoundVolume)
        }
        if preferences.notificationChannel == .mac || !fleet.showResetAlert(event, duration: 6.0) {
            UsageAlertNotifications.deliver(event)
        }
    }

    @MainActor
    private func previewSessionLimitAlert() {
        guard let preferences, let fleet = notchFleet else { return }
        let demo = UsageAlertEvent(
            kind: .sessionLimitReached,
            providerID: "claude",
            providerName: "Claude",
            windowLabel: "5-hour",
            glyph: .claude,
            previousFraction: 0.95,
            currentFraction: 1.00,
            resetsAt: Date().addingTimeInterval(45 * 60)
        )
        if preferences.limitReachedSound {
            SessionChime.play(preferences.limitReachedSoundName, volume: preferences.sessionSoundVolume)
        }
        fleet.showResetAlert(demo, duration: 6.0)
    }

    @MainActor
    private func previewWeeklyLimitAlert() {
        guard let preferences, let fleet = notchFleet else { return }
        let demo = UsageAlertEvent(
            kind: .weeklyLimitReached,
            providerID: "claude",
            providerName: "Claude",
            windowLabel: "Weekly",
            glyph: .claude,
            previousFraction: 0.98,
            currentFraction: 1.00,
            resetsAt: Date().addingTimeInterval(3 * 86400)
        )
        if preferences.limitReachedSound {
            SessionChime.play(preferences.limitReachedSoundName, volume: preferences.sessionSoundVolume)
        }
        fleet.showResetAlert(demo, duration: 6.0)
    }

    /// Closing the settings window must not take the app with it.
    ///
    /// The default for a Dock app is to quit once its last window closes, which
    /// here would kill the notch — the part that is actually the product —
    /// every time someone shut the settings they had just opened.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// The way back in when the notch is hidden.
    ///
    /// With no dock icon, no menu bar item and no notch on screen, there is
    /// otherwise nothing left to click — choosing Hide would be a one-way door.
    /// Launching the app again while it is already running lands here, so
    /// opening it from Applications or Spotlight reopens settings.
    func applicationShouldHandleReopen(_ sender: NSApplication,
                                       hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return true
    }

    @MainActor func openSettings() { settings?.show() }
    @MainActor func openConnectPhone() {
        guard PhoneLink.isAvailable, let pairing = phoneLinkPairing, let registry = phoneLinkRegistry, let status = phoneLinkServerStatus else { return }
        if preferences?.phoneLinkEnabled == false { preferences?.phoneLinkEnabled = true }
        PhoneLinkWindowController.shared.show(pairing: pairing, registry: registry, port: preferences?.phoneLinkPort ?? 8788, serverStatus: status)
    }

    func applicationWillTerminate(_ notification: Notification) {
        AntigravityBridge.owned.stop()
        preferences?.flushIdleBotAppearance()
        announcementWork?.cancel()
        hookMonitor.stop()
        codeSwitch?.stop()
        ollamaRelay?.configure(enabled: false, endpoint: OllamaEndpoint.defaultAddress)
        lmstudioMetrics?.stop()
        omlxMetrics?.stop()
        tokenRefresher?.stop()
        store?.stop()
        openCodeActivityBridge?.stop()
        activityCoordinator?.stop()
        notchFleet?.stop()
        Task { await phoneLinkServer?.stop() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task { @MainActor in
            await codeSwitch?.stopAndWait()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
