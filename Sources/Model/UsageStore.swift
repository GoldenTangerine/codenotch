/**
 @name: 额度查询调度
 @Descripttion: 管理动态供应商、独立刷新及最近成功读数。
 @version: 1.0.0
 @Author: sm
 @Date: 2026-09-08 14:56:06
 @LastEditTime: 2026-09-08 14:56:06
 @FilePath: Sources/Model/UsageStore.swift
 */
import AppKit
import Combine
import os

/// Quota readings remain useful during transient failures. Clear local inventory
/// when the server cannot confirm which models are still loaded.
@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var snapshots: [ProviderSnapshot] = [] {
        didSet { updateNotchSnapshots() }
    }
    /// Settings and every display share the same ordered, visible model cells.
    @Published private(set) var notchSnapshots: [ProviderSnapshot] = []
    /// Providers with a fetch in flight, so the cell can show it happening.
    @Published private(set) var refreshing: Set<String> = []
    /// Providers whose last fetch was refused by macOS, cleared as soon as one
    /// succeeds. The settings row's only honest basis for offering to ask again.
    @Published private(set) var refusedAccess: Set<String> = []
    /// Providers whose saved login has aged out and could not be renewed.
    ///
    /// Kept beside `refusedAccess`, and for the same reason: it is a fact about
    /// the *credential*, not about the numbers on screen. An expired token
    /// leaves the last reading standing and still roughly true, so nothing in
    /// any snapshot says anything is wrong — which is exactly how a frozen
    /// reading went unnoticed for twelve hours. Reading it off the snapshot
    /// would reproduce the bug.
    @Published private(set) var needsRenewal: Set<String> = []
    /// Bumped when a provider's authentication state changes. Settings listens
    /// to this separately from usage snapshots so it can re-read account
    /// summaries without re-reading every credential on every polling pass.
    @Published private(set) var providerAccountRevision = 0

    private var providers: [UsageProvider]
    private var customProviders: [UsageProvider] = []
    private var remoteProviders: [UsageProvider] = []
    var nicknames: [String: String] = [:] {
        didSet { if nicknames != oldValue { snapshots = snapshots.map(named) } }
    }

    private func named(_ snapshot: ProviderSnapshot) -> ProviderSnapshot {
        var snapshot = snapshot
        snapshot.displayName = nicknames[snapshot.id]
            ?? providers.first(where: { $0.id == snapshot.id })?.displayName ?? snapshot.displayName
        return Costs.decorate(snapshot)
    }
    private var attempts: [String: Date] = [:]
    private var backoffs: [String: Date] = [:]
    private var isReconfiguring = false
    private var usesConfiguredSchedule: Bool
    /// A response belongs to the connection that started it. Checking only
    /// `disconnected` would accept an old response after a quick off/on toggle.
    /// Providers the user has switched off. They are not fetched at all — their
    /// credential is never read, which is the whole point of switching one off.
    /// Filtering the results afterwards would still touch the keychain.


    /// Provider ids plus any model cells currently on screen.
    var knownIDs: [String] {
        Array(Set(providers.map(\.id) + snapshots.map(\.id) + localModelSummaries.map(\.id)))
    }
    /// Provider IDs block fetching before credential access. Model IDs only hide
    /// their cells so disabling one model does not stop the shared runtime.
    @Published var disconnected: Set<String> = [] {
        didSet {
            guard !isReconfiguring else { return }
            guard disconnected != oldValue else { return }
            for id in disconnected.subtracting(oldValue) { cancelRefresh(providerID: id) }
            snapshots.removeAll { disconnected.contains($0.id) }
            refusedAccess.subtract(disconnected)
            // The remembered reading has to go as well. Dropping it from
            // `snapshots` alone left it in `lastGood`, which is written to the
            // archive wholesale on every fetch — so a switched-off provider was
            // remembered forever and rebuilt from the archive at the next
            // launch, ring and all.
            for id in disconnected { lastGood.removeValue(forKey: id) }
            persistArchive()
            for provider in providers where oldValue.contains(provider.id) && !disconnected.contains(provider.id) {
                publish(Self.placeholder(provider))
            }
            let changed = disconnected.symmetricDifference(oldValue)
            if providers.contains(where: { changed.contains($0.id) && $0.kind == .usage }) {
                refreshNow()
            } else if providers.contains(where: { changed.contains($0.id) && $0.kind == .localRuntime }) {
                refreshLocalRuntimes()
            }
        }
    }

    /// The order the user has put the rings in, as provider ids.
    ///
    /// Held here rather than at each consumer because there are two consumers —
    /// the notch reads `notchSnapshots`, settings reads `providerSummaries` — and
    /// they have to agree. Sorting each of them separately makes that agreement
    /// something two call sites have to keep remembering.
    @Published var order: [String] = [] {
        didSet {
            guard order != oldValue else { return }
            // Reordered in place, not refetched. The user has just dragged a
            // row and the rings have to follow now; re-reading every credential
            // to answer a question about layout would spend Claude's
            // rate-limit budget on nothing.
            snapshots = ProviderOrder.arrange(snapshots, by: order, id: \.id)
        }
    }

    /// `providers` in the user's order. Every read of `providers` that ends up
    /// on screen goes through this.
    private var orderedProviders: [UsageProvider] {
        ProviderOrder.arrange(providers, by: order, id: \.id)
    }

    /// Whether any provider is actively being used right now. Your usage cannot
    /// move while nothing is running, so polling hard through a quiet afternoon
    /// spends rate-limit budget to re-read a number that has not changed.
    var isBusy: () -> Bool = { false }
    var asksProviderOnLook: () -> Bool = { false }
    private var lastLook: Date?
    private var lastWorkFinished: [String: Date] = [:]

    private let refreshInterval: TimeInterval
    private let localRefreshInterval: TimeInterval
    /// How long a snapshot stays believable after its last successful fetch.
    ///
    /// Comfortably above `idleRefreshInterval`, on purpose. With the two equal,
    /// a ring dimmed the instant the *first* idle refresh attempt failed —
    /// which reads as "nothing is being read any more" when what actually
    /// happened is one attempt, five minutes ago, out of what will keep being
    /// tried every five minutes after. The margin buys room for a couple of
    /// those attempts to have genuinely failed before the ring says so; it
    /// must never fire merely because the idle schedule hasn't come round yet.
    private let staleAfter: TimeInterval
    /// How often to look when nothing is running.
    private let idleRefreshInterval: TimeInterval
    private var lastAttempt: Date?
    private let pollingNow: () -> Date

    private let archive: UsageArchive
    private var lastGood: [String: (snapshot: ProviderSnapshot, fetchedAt: Date)] = [:]
    private var archiveSaveTask: Task<Void, Never>?

    /// Coalesce a burst without postponing the write indefinitely during polling.
    private func scheduleArchiveSave() {
        guard archiveSaveTask == nil else { return }
        archiveSaveTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(250)) }
            catch { return }
            self?.persistArchive()
        }
    }

    private func persistArchive() {
        archiveSaveTask?.cancel()
        archiveSaveTask = nil
        archive.save(lastGood)
    }
    private var timer: Timer?
    private var localTimer: Timer?
    private var fetchTasks: [String: Task<Void, Never>] = [:]
    private var generations: [String: Int] = [:]
    private var refreshTask: Task<Void, Never>?
    /// Set synchronously before the task exists, so "is one already running"
    /// never depends on when the task body happens to start.
    private var isRefreshing = false
    private var wakeObserver: NSObjectProtocol?
    private var languageObserver: NSObjectProtocol?

    /// How long one pass gets before the store stops waiting for it.
    ///
    /// **Not a cancellation, and it cannot be one.** At the bottom of a Claude
    /// fetch is `SecItemCopyMatching`, which is synchronous and blocks its
    /// thread until macOS resolves the authorization prompt sitting in front of
    /// it. `Task.cancel()` sets a flag; it does not reach into a blocked C
    /// call. What the deadline buys is that *the store* stops waiting — which
    /// is the part that was broken.
    ///
    /// It happened for real: a keychain prompt went unanswered, the pass never
    /// returned, `isRefreshing` stayed true, and every tick after it logged
    /// "refresh skipped: one already in flight" for eighty minutes. The app
    /// looked alive and had silently stopped reading anything.
    ///
    /// The blocked read is not on the main actor — providers are actors, so it
    /// blocks one cooperative thread and the UI keeps running. Left to finish
    /// whenever it finishes; the provider's own entry in `generations` stops
    /// its late answer overwriting a newer one.
    private let refreshDeadline: TimeInterval
    private var deadlineTask: Task<Void, Never>?

    init(
        providers: [UsageProvider],
        refreshInterval: TimeInterval = 30,
        localRefreshInterval: TimeInterval = 1,
        idleRefreshInterval: TimeInterval = 5 * 60,
        staleAfter: TimeInterval = 15 * 60,
        // Thirty times a normal pass, which is a second or two. High enough
        // never to fire on a slow network, low enough that a wedged read costs
        // one tick rather than the rest of the day.
        refreshDeadline: TimeInterval = 60,
        archive: UsageArchive = UsageArchive(),
        disconnected: Set<String> = [],
        configured: Bool = false,
        order: [String] = [],
        pollingNow: @escaping () -> Date = Date.init
    ) {
        self.pollingNow = pollingNow
        self.providers = providers
        self.usesConfiguredSchedule = configured || providers.contains { $0 is ConfiguredUsageProvider }
        self.refreshInterval = refreshInterval
        self.localRefreshInterval = localRefreshInterval
        self.idleRefreshInterval = idleRefreshInterval
        self.staleAfter = staleAfter
        self.refreshDeadline = refreshDeadline
        self.archive = archive

        // Open on what we knew last time rather than on an empty ring; the
        // first fetch will either confirm it or replace it.
        // Set through the wrapper's storage, not `self.disconnected = …`.
        // `disconnected` is `@Published`, so a plain assignment here runs its
        // `didSet` — which saves `lastGood` to the archive. At this point
        // `lastGood` is still empty, so it wrote an empty archive and destroyed
        // every remembered reading on any launch with a provider switched off.
        _disconnected = Published(initialValue: disconnected)
        _order = Published(initialValue: order)
        lastGood = archive.load()
        for provider in providers where provider.kind == .localRuntime {
            lastGood.removeValue(forKey: provider.id)
        }
        // Pruned here as well as in `didSet`, because `didSet` cannot be relied
        // on to run: it guards against a no-op change, and the value the
        // preference binding delivers a moment later is usually identical to
        // the one passed in here. A provider switched off in a previous session
        // would then keep its archived reading indefinitely.
        if lastGood.keys.contains(where: disconnected.contains) {
            for id in disconnected { lastGood.removeValue(forKey: id) }
            archive.save(lastGood)
        }
        // Filtered here, not only in `didSet`. The store is built before the
        // preference reaches it, so an unfiltered first pass draws every
        // switched-off provider for as long as it takes the binding to arrive.
        snapshots = orderedProviders.filter { !disconnected.contains($0.id) }.compactMap { provider in
            if !provider.isVisibleWhenAbsent && provider.account() == nil {
                return nil
            }
            guard let remembered = lastGood[provider.id] else { return Self.placeholder(provider) }
            var snapshot = remembered.snapshot
            snapshot.status = .stale(since: remembered.fetchedAt)
            return (provider as? ConfiguredUsageProvider)?.decorate(snapshot) ?? snapshot
        }
        updateNotchSnapshots()
    }

    private func updateNotchSnapshots() {
        let cells = ProviderOrder.cells(from: snapshots, keeping: notchSnapshots)
        notchSnapshots = ProviderOrder.arrange(cells, by: order, id: \.id)
            .filter { !disconnected.contains($0.id) }
    }

    /// Model discovery does not need to re-read any cloud account's credential.
    var localModelSummaries: [ProviderSummary] {
        ProviderOrder.cells(from: snapshots, keeping: notchSnapshots).compactMap { cell in
            guard let model = cell.localModel else { return nil }
            let runtime = providers.first { $0.id == cell.providerID }?.displayName ?? cell.displayName
            return ProviderSummary(kind: .localRuntime, localModel: model,
                                   sourceProviderID: cell.providerID, runtimeName: runtime,
                                   id: cell.id, name: model.name, glyph: cell.glyph,
                                   account: nil, signIn: .guidance(L10n.t("Loaded in \(runtime).")))
        }
    }

    /// Enough to list the providers in settings without exposing them.
    var providerSummaries: [ProviderSummary] {
        let models = localModelSummaries
        let summaries = orderedProviders.flatMap { provider in
            let summary = ProviderSummary(kind: provider.kind, id: provider.id, name: provider.displayName,
                            glyph: provider.glyph,
                            customIconFilename: provider.customIconFilename,
                            account: disconnected.contains(provider.id) ? nil : provider.account(),
                            signIn: provider.signInRoute,
                            wasRefusedAccess: refusedAccess.contains(provider.id),
                            needsSignInRenewal: needsRenewal.contains(provider.id))
            return [summary] + models.filter { $0.sourceProviderID == provider.id }
        }
        return ProviderOrder.arrange(summaries, by: order, id: \.id)
    }

    func start() {
        if usesConfiguredSchedule { refreshDue() } else { refreshNow() }

        let timer = Timer(timeInterval: usesConfiguredSchedule ? 1 : refreshInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        let localTimer = Timer(timeInterval: localRefreshInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshLocalRuntimes() }
        }
        RunLoop.main.add(localTimer, forMode: .common)
        self.localTimer = localTimer

        // Waking up is the one moment the numbers are guaranteed to be wrong.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.usesConfiguredSchedule { self.refreshDue() } else { self.refreshNow() }
            }
        }

        // A window's `label` is display text a provider resolved while it was
        // parsing, and it is stored — archived to disk with the rest of the
        // reading. Everything else on a tooltip is computed as it is drawn and
        // so follows a language change immediately; the labels do not, and
        // stayed in the old language across a relaunch. Re-reading is what
        // rebuilds them, because it is the parse that names them.
        languageObserver = NotificationCenter.default.addObserver(
            forName: L10n.didChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.refreshNow() }
        }
    }

    func stop() {
        if archiveSaveTask != nil { persistArchive() }
        timer?.invalidate()
        timer = nil
        localTimer?.invalidate()
        localTimer = nil
        refreshTask?.cancel()
        for id in Array(fetchTasks.keys) { cancelRefresh(providerID: id) }
        deadlineTask?.cancel()
        deadlineTask = nil
        isRefreshing = false
        // Block-based observers are not removed by `removeObserver(self)`.
        if let languageObserver {
            NotificationCenter.default.removeObserver(languageObserver)
            self.languageObserver = nil
        }
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
    }

    /// Decides whether this tick is worth a request at all.
    private func tick() {
        if usesConfiguredSchedule { refreshDue(); return }
        let now = pollingNow()
        let waited = lastAttempt.map { now.timeIntervalSince($0) } ?? .greatestFiniteMagnitude
        guard Self.shouldRefresh(
            isBusy: isBusy(),
            sinceLastAttempt: waited,
            idleInterval: idleRefreshInterval,
            resetDue: Self.hasWindowRolledOver(in: snapshots, since: lastAttempt, at: now)
        ) else { return }
        refreshNow(freshness: isBusy() ? .live : .standard)
    }

    /// True when a window's `resetsAt` fell between the last attempt and now.
    ///
    /// That boundary is the one moment the numbers are certain to have moved,
    /// and it is the moment a reset alert is owed — waiting out the idle
    /// interval there is what made the alert arrive minutes late. It fires once
    /// per rollover: the refresh it asks for puts `lastAttempt` past the
    /// boundary, so the next tick no longer sees it.
    ///
    /// Pure, for the reason `shouldRefresh` is: the boundary it looks for is a
    /// date, and a test of it should not need a store or a clock.
    static func hasWindowRolledOver(in snapshots: [ProviderSnapshot], since last: Date?, at now: Date) -> Bool {
        guard let last else { return false }
        return snapshots.contains { snapshot in
            snapshot.windows.contains { window in
                guard let resetsAt = window.resetsAt else { return false }
                return resetsAt > last && resetsAt <= now
            }
        }
    }

    /// Poll at full rate while something is running or a window has just rolled
    /// over; otherwise wait out the idle interval. Pure, so the schedule can be
    /// tested without a clock.
    static func shouldRefresh(
        isBusy: Bool,
        sinceLastAttempt: TimeInterval,
        idleInterval: TimeInterval,
        resetDue: Bool = false
    ) -> Bool {
        isBusy || resetDue || sinceLastAttempt >= idleInterval
    }

    /// Starts a pass over every provider, or joins the one already running.
    ///
    /// Returns that pass for a caller that has to say when it is over — the
    /// menu's "Refresh all" reads "Refreshing…" until then. A pass wedged
    /// behind a keychain prompt can outlive `refreshDeadline`, so a caller
    /// waiting on it needs a way to stop waiting of its own.
    @discardableResult
    func refreshNow(freshness: UsageFreshness = .fromSource) -> Task<Void, Never>? {
        // 自定义查询周期下逐个条目刷新，返回一个等待全部条目完成的任务供菜单显示“刷新中”。
        if usesConfiguredSchedule {
            let passes = providers.compactMap { refresh(providerID: $0.id, freshness: freshness) }
            guard !passes.isEmpty else { return nil }
            return Task { for pass in passes { await pass.value } }
        }
        guard !isRefreshing else {
            Log.usage.notice("refresh skipped: one already in flight")
            return refreshTask
        }
        isRefreshing = true
        lastAttempt = pollingNow()
        let pass = Task { [weak self] in
            await self?.refresh(freshness: freshness)
            self?.finish()
        }
        refreshTask = pass
        armDeadline()
        return pass
    }

    /// Stops waiting for a pass that has not come back, so the next tick can
    /// run. Deliberately does not touch the pass itself — there is nothing here
    /// that could stop it.
    private func armDeadline() {
        let deadline = refreshDeadline
        deadlineTask?.cancel()
        deadlineTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(deadline * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.abandon()
        }
    }

    /// A pass came back. Clears the flag whatever the outcome — success, thrown
    /// error, or cancellation — because the one thing that must never happen is
    /// the flag outliving the work.
    ///
    /// `refreshing` is not this function's to clear: each provider's own task
    /// removes itself from it as it lands, so a second write here would only
    /// ever repeat what that one just did — or clear a cell that a
    /// single-provider refresh still genuinely owns.
    private func finish() {
        deadlineTask?.cancel()
        deadlineTask = nil
        isRefreshing = false
    }

    /// A pass outlived its deadline.
    ///
    /// Says so on the providers that never answered, using the same degrading
    /// path as any other failure: a remembered reading is re-shown and ages,
    /// and a provider with nothing to show says it got no response. Then frees
    /// the flag so the schedule resumes.
    private func abandon() {
        guard isRefreshing else { return }
        // Whatever is still in the task table never answered. The tasks are
        // left exactly where they are: a provider is an actor, so cancelling
        // one that is blocked inside a synchronous keychain call changes
        // nothing, and dropping it from the table would let the next pass
        // queue a second call behind the first — which is how one stuck
        // provider used to take all of them down.
        let stuck = fetchTasks.keys.sorted()
        Log.usage.error("refresh abandoned after \(self.refreshDeadline, format: .fixed(precision: 0))s; no answer from: \(stuck.joined(separator: ", "), privacy: .public)")
        for id in stuck {
            guard let provider = providers.first(where: { $0.id == id }) else { continue }
            // The same two outcomes any other failure has: a provider worth
            // showing without a reading ages in place, one that is not drops
            // out of the notch entirely.
            if let stale = degraded(provider: provider, error: UsageProviderError.timedOut) {
                publish(stale)
            } else {
                snapshots.removeAll { $0.id == id }
            }
            // Only the cells this pass gave up on. Clearing the whole set
            // would take the spinner off work a newer pass is genuinely still
            // doing — every other provider clears its own entry as it lands.
            refreshing.remove(id)
        }
        isRefreshing = false
    }

    func refresh(freshness: UsageFreshness = .standard) async {
        // The provider tasks below do not inherit this task's cancellation.
        guard !Task.isCancelled else { return }
        let tasks = orderedProviders.filter { !disconnected.contains($0.id) }.map {
            beginRefresh($0, freshness: freshness)
        }
        for task in tasks { await task.value }
        // Awaiting a full refresh also guarantees that a new store can restore it.
        if archiveSaveTask != nil { persistArchive() }
    }

    /// Refetch one provider, leaving the others alone.
    ///
    /// Deliberately not routed through `refreshNow`: asking one cell for a fresh
    /// reading should not spend every other provider's rate-limit budget, and
    /// Claude's in particular is easy to exhaust.
    @discardableResult
    func refresh(providerID: String, freshness: UsageFreshness = .fromSource) -> Task<Void, Never>? {
        guard let provider = providers.first(where: { $0.id == providerID }),
              !disconnected.contains(providerID) else { return nil }
        if let task = fetchTasks[providerID] { return task }
        if provider.kind == .usage { lastAttempt = pollingNow() }
        return beginRefresh(provider, freshness: freshness, holdIndicator: true)
    }

    /// 自动触发遵守条目的刷新开关；手动点击仍可按需查询。
    private func allowsAutomaticRefresh(_ provider: UsageProvider) -> Bool {
        guard !disconnected.contains(provider.id), provider.kind == .usage else { return false }
        guard let configured = provider as? ConfiguredUsageProvider else { return true }
        return configured.entry.enabled && configured.entry.schedule.enabled
    }

    func refreshBecauseSomeoneIsLooking() {
        let now = pollingNow()
        guard lastLook.map({ now.timeIntervalSince($0) >= 15 }) ?? true else { return }
        lastLook = now
        for provider in providers where allowsAutomaticRefresh(provider) {
            _ = refresh(providerID: provider.id, freshness: asksProviderOnLook() ? .fromSource : .live)
        }
    }

    func refreshBecauseWorkFinished(providerID: String) {
        guard let provider = providers.first(where: { $0.id == providerID }),
              allowsAutomaticRefresh(provider) else { return }
        let now = pollingNow()
        guard lastWorkFinished[providerID].map({ now.timeIntervalSince($0) >= 15 }) ?? true else { return }
        lastWorkFinished[providerID] = now
        _ = refresh(providerID: providerID, freshness: .live)
    }

    /// A changed account source makes an in-flight response and its archived
    /// reading belong to the previous source, even if the provider ID stays put.
    func invalidateUsageSource(providerID: String) {
        guard let provider = providers.first(where: { $0.id == providerID }) else { return }
        cancelRefresh(providerID: providerID)
        attempts[providerID] = nil
        backoffs[providerID] = nil
        archive.saveBackoffUntil(nil, providerID: providerID)
        lastGood[providerID] = nil
        archive.forget(providerID)
        if !disconnected.contains(providerID) { publish(Self.placeholder(provider)) }
    }

    func refreshLocalRuntimes() {
        for provider in providers where provider.kind == .localRuntime && !disconnected.contains(provider.id) {
            _ = beginRefresh(provider)
        }
    }

    private func underlyingProvider(_ id: String) -> UsageProvider? {
        guard let provider = providers.first(where: { $0.id == id }) else { return nil }
        return (provider as? ConfiguredUsageProvider)?.automatic ?? provider
    }

    func updateOllamaEndpoint(_ endpoint: URL) {
        guard let provider = underlyingProvider("ollama-local") as? OllamaLocalProvider,
              provider.endpoint != endpoint else { return }
        restart(provider) { provider.endpoint = endpoint }
    }

    func updateLMStudioEndpoint(_ endpoint: URL) {
        guard let provider = underlyingProvider(LMStudioMetrics.providerID) as? LMStudioLocalProvider,
              provider.endpoint != endpoint else { return }
        restart(provider) { provider.endpoint = endpoint }
    }

    func updateOMLXEndpoint(_ endpoint: URL) {
        guard let provider = underlyingProvider(OMLXIdentity.providerID) as? OMLXLocalProvider,
              provider.endpoint != endpoint else { return }
        restart(provider) { provider.endpoint = endpoint }
    }

    /// A changed address makes whatever the old one was about to answer
    /// untrue; the reading is cleared and the new address asked at once.
    private func restart(_ provider: UsageProvider, applying change: () -> Void) {
        cancelRefresh(providerID: provider.id)
        change()
        guard !disconnected.contains(provider.id) else { return }
        publish(Self.placeholder(provider))
        _ = beginRefresh(provider)
    }

    private func beginRefresh(_ provider: UsageProvider, freshness: UsageFreshness = .standard,
                              holdIndicator: Bool = false) -> Task<Void, Never> {
        if let task = fetchTasks[provider.id] { return task }
        if provider is ConfiguredUsageProvider,
           let until = backoffs[provider.id] ?? archive.loadBackoffUntil(providerID: provider.id), until > pollingNow() {
            backoffs[provider.id] = until
            if snapshots.contains(where: { $0.id == provider.id && $0.queryRetryAfter == until && $0.queryFailure != nil }) {
                return Task {}
            }
            publish(configuredFailure(provider: provider,
                error: UsageProviderError.rateLimited(retryAfter: until.timeIntervalSince(pollingNow()))))
            return Task {}
        }
        attempts[provider.id] = pollingNow()
        let generation = generations[provider.id, default: 0]
        refreshing.insert(provider.id)
        let task = Task { [weak self] in
            guard let self else { return }
            if let fresh = await snapshot(from: provider, generation: generation, freshness: freshness) {
                publish(fresh)
            } else if acceptsResult(from: provider, generation: generation) {
                snapshots.removeAll { $0.id == provider.id }
            }
            if holdIndicator { try? await Task.sleep(nanoseconds: 380_000_000) }
            guard generations[provider.id, default: 0] == generation else { return }
            attempts[provider.id] = pollingNow()
            refreshing.remove(provider.id)
            fetchTasks.removeValue(forKey: provider.id)
        }
        fetchTasks[provider.id] = task
        return task
    }

    private func cancelRefresh(providerID: String) {
        generations[providerID, default: 0] += 1
        fetchTasks.removeValue(forKey: providerID)?.cancel()
        refreshing.remove(providerID)
    }

    private func publish(_ snapshot: ProviderSnapshot) {
        guard !disconnected.contains(snapshot.id) else { return }
        var current = Dictionary(uniqueKeysWithValues: snapshots.map { ($0.id, $0) })
        current[snapshot.id] = named(snapshot).blockingSpentWeek()
        snapshots = orderedProviders.compactMap { disconnected.contains($0.id) ? nil : current[$0.id] }
    }

    /// Sign out of one provider: discard anything of its account that this app
    /// is holding, and stop reading it.
    ///
    /// Deliberately more than `disconnected` alone. Switching a provider off
    /// stops the *next* read; it leaves the last one archived, so the numbers
    /// come back on the next launch. Someone who presses Sign out means those
    /// numbers to be gone.
    ///
    /// What it cannot do is end the session at the vendor: for every provider
    /// shipping today the credential belongs to Claude Code, Cursor or Codex,
    /// and deleting their keychain item would sign the user out of an app they
    /// did not ask us to touch. `SignInRoute.signOutCaveat` says so on the row.
    func signOut(providerID: String) {
        guard let provider = providers.first(where: { $0.id == providerID }) else { return }
        cancelRefresh(providerID: providerID)
        refusedAccess.remove(providerID)
        snapshots.removeAll { $0.id == providerID }
        lastGood.removeValue(forKey: providerID)
        persistArchive()

        Task { await provider.signOut() }
    }

    /// Take the user to wherever this provider's account is signed into.
    ///
    /// Three different places, because the providers differ in what they own: a
    /// `WebSessionProvider` presents its own modal, Cursor and Codex hold the
    /// credential in their app so the app is launched, and Claude Code is a
    /// command with nothing to open — the row's guidance is all there is.
    /// Returns whether anything was actually opened, so the sheet can say so
    /// when nothing was.
    @discardableResult
    func signIn(providerID: String) -> Bool {
        guard let provider = providers.first(where: { $0.id == providerID }) else { return false }

        // Already holding a usable credential: connecting is the whole job, and
        // throwing up a sign-in window over a signed-in account is just noise.
        if provider.account() != nil {
            refresh(providerID: providerID)
            return true
        }

        return openAccountSource(providerID: providerID)
    }

    /// Tell consumers that a provider has just confirmed authentication. The
    /// refresh updates the notch; the revision updates Settings' account row.
    func providerAuthenticationChanged(providerID: String) {
        providerAccountRevision &+= 1
        refresh(providerID: providerID)
    }

    func providerAccountChanged() {
        providerAccountRevision &+= 1
    }

    /// Say that a provider's saved login needs renewing by hand.
    ///
    /// Called by `ClaudeTokenRefresher` when it tried and the expiry did not
    /// move. The store only carries the fact so Settings can show it; it starts
    /// nothing and retries nothing.
    func reportRenewalFailed(providerID: String) {
        guard !needsRenewal.contains(providerID) else { return }
        needsRenewal.insert(providerID)
        Log.usage.notice("\(providerID, privacy: .public): saved login needs renewing by hand")
    }

    /// Ask macOS for this provider's credential again.
    ///
    /// The remedy for a declined keychain prompt. Dropping the in-memory copy
    /// first is the part that matters: a plain refresh is served from the cache
    /// whenever the token is still valid, so the keychain is never touched and
    /// the prompt never returns — the button would appear to do nothing.
    func reauthorize(providerID: String) {
        providers.first { $0.id == providerID }?.forgetCachedCredential()
        if let miniMax = underlyingProvider(providerID) as? MiniMaxProvider {
            providerAccountChanged()
            let ids = providers.compactMap { provider -> String? in
                if let native = provider as? MiniMaxProvider, native === miniMax {
                    return provider.id
                }
                guard let configured = provider as? ConfiguredUsageProvider,
                      configured.entry.usesLocalAccount,
                      let automatic = configured.automatic as? MiniMaxProvider,
                      automatic === miniMax
                else { return nil }
                return provider.id
            }
            for id in ids { invalidateUsageSource(providerID: id) }
            Task {
                await miniMax.credentialsDidChange()
                for id in ids { refresh(providerID: id) }
            }
            return
        }
        refresh(providerID: providerID)
    }

    /// Take the user to where this provider's account is *changed*.
    ///
    /// Same destination as signing in, but unconditional: switching accounts is
    /// something you do while already signed in, so the shortcut `signIn` takes
    /// when a credential exists is exactly wrong here.
    ///
    /// Codenotch cannot switch the account itself. The credential belongs to
    /// Claude Code, Cursor or Codex, and the most this can honestly do is open
    /// the thing that owns it.
    @discardableResult
    func openAccountSource(providerID: String, switching: Bool = false) -> Bool {
        guard let provider = providers.first(where: { $0.id == providerID }) else { return false }

        switch provider.signInRoute {
        case .modal:
            if switching {
                provider.presentAccountSwitch()
            } else {
                provider.presentSignIn()
            }
            return true
        case .openApp(let bundleID, _):
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            else { return false }
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
            return true
        case .guidance:
            // Claude Code: nothing to open. The row's guidance is the whole
            // answer, so the sheet has to show it rather than pretend.
            return false
        case .command(let command, _, let install):
            // Without the tool there is nothing to run; the button opens its
            // install page instead, and the row's guidance says so.
            if let install, !TerminalCommand.isInstalled(command: command) {
                NSWorkspace.shared.open(install)
            } else {
                Self.ensureProfileDirectoryIfNeeded(for: provider)
                // By full path: found off the user's own PATH, the bare name
                // was "command not found" in the window it opened.
                TerminalCommand.run(TerminalCommand.resolved(command: command))
            }
            return true
        }
    }

    /// Creates the target profile directory before launching a CLI login
    /// command (`codex login`, `claude auth login`, `commandcode login`) so the
    /// tool never fails on a missing folder when signing into a new profile.
    private static func ensureProfileDirectoryIfNeeded(for configured: UsageProvider) {
        // 查询目录把内置供应商包了一层，需要取出实际读取账号的那一个。
        let provider = (configured as? ConfiguredUsageProvider)?.automatic ?? configured
        if let claude = provider as? ClaudeOAuthProvider, claude.profile.slug != nil {
            try? FileManager.default.createDirectory(at: claude.profile.configDirectory,
                                                     withIntermediateDirectories: true)
        } else if let codex = provider as? CodexLocalProvider, codex.profile.slug != nil {
            try? FileManager.default.createDirectory(at: codex.profile.configDirectory,
                                                     withIntermediateDirectories: true)
        } else if let commandCode = provider as? CommandCodeProvider, commandCode.profile.slug != nil {
            try? FileManager.default.createDirectory(
                at: commandCode.profile.configDirectory.appendingPathComponent(".commandcode"),
                withIntermediateDirectories: true
            )
        }
    }

    func reevaluate(providerID: String) {
        guard let provider = providers.first(where: { $0.id == providerID }) else { return }
        if let idx = snapshots.firstIndex(where: { $0.id == providerID }) {
            var snapshot = snapshots[idx]
            if let ag = ((provider as? ConfiguredUsageProvider)?.automatic ?? provider) as? AntigravityProvider {
                snapshot.headlineID = ag.resolveHeadlineID(for: snapshot.windows)
                snapshot.weeklyID = ag.resolveWeeklyID(for: snapshot.windows)
                snapshots[idx] = snapshot
                updateNotchSnapshots()
            }
        }
    }

    private func snapshot(from provider: UsageProvider, generation: Int,
                          freshness: UsageFreshness = .standard) async -> ProviderSnapshot? {
        // A scheduled task can be disconnected before it begins; avoid reading
        // its credential at all, as well as rejecting an obsolete response.
        guard acceptsResult(from: provider, generation: generation) else { return nil }
        do {
            var fresh = try await provider.fetchSnapshot(freshness: freshness)
            guard acceptsResult(from: provider, generation: generation) else { return nil }
            if let current = providers.first(where: { $0.id == provider.id }) as? ConfiguredUsageProvider {
                fresh = current.decorate(fresh)
            }
            if provider is ConfiguredUsageProvider {
                backoffs[provider.id] = nil
                archive.saveBackoffUntil(nil, providerID: provider.id)
            }
            // Model residency becomes untrue as soon as a server stops. It must
            // never use quota's last-good cache or survive an app relaunch.
            if provider.kind == .usage {
                lastGood[provider.id] = (fresh, Date())
                scheduleArchiveSave()
            }
            refusedAccess.remove(provider.id)
            // A reading that actually came back is proof the credential works,
            // whatever was thought a moment ago. The only way this clears —
            // there is no timer and nothing retries.
            needsRenewal.remove(provider.id)
            Log.usage.debug("\(provider.id, privacy: .public): \(fresh.windows.count) window(s)")
            return fresh
        } catch {
            guard acceptsResult(from: provider, generation: generation) else { return nil }
            if provider is ConfiguredUsageProvider {
                if case UsageProviderError.rateLimited(let delay) = error {
                    let until = Date().addingTimeInterval(max(1, delay))
                    backoffs[provider.id] = until
                    archive.saveBackoffUntil(until, providerID: provider.id)
                }
                let current = providers.first { $0.id == provider.id } ?? provider
                return configuredFailure(provider: current, error: error)
            }
            if provider.kind == .localRuntime {
                var empty = Self.placeholder(provider)
                empty.status = .error(error.localizedDescription)
                return empty
            }
            Log.usage.error("\(provider.id, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            return degraded(provider: provider, error: error)
        }
    }

    private func acceptsResult(from provider: UsageProvider, generation: Int) -> Bool {
        !Task.isCancelled && !disconnected.contains(provider.id)
            && providers.contains { $0.id == provider.id }
            && generations[provider.id, default: 0] == generation
    }

    /// A failed fetch never invents a number: it either re-shows the last good
    /// one marked stale, or shows the cell with no reading at all.
    private func degraded(provider: UsageProvider, error: Error) -> ProviderSnapshot? {
        if !provider.isVisibleWhenAbsent {
            lastGood[provider.id] = nil
            persistArchive()
            return nil
        }

        let status = Self.status(for: error)

        // Remembered apart from the snapshot on purpose. The snapshot answers
        // "how good are the numbers I am showing", and for a refusal the honest
        // answer is "still fine, just ageing" — which is why `supersedesHistory`
        // keeps the old reading and its status. That deliberately loses the one
        // fact the settings row needs: whether macOS let us in last time. Two
        // different questions, so two different places to keep the answer.
        if case .accessDenied = status {
            refusedAccess.insert(provider.id)
        } else {
            refusedAccess.remove(provider.id)
        }

        // Some failures are statements about the account rather than a hiccup:
        // signed out, or a plan that meters nothing. Re-showing an old reading
        // through one of those would present a number that is no longer true —
        // and, after an endpoint change, one that came from somewhere we no
        // longer read. So the remembered reading is dropped, not dimmed.
        if Self.supersedesHistory(status) {
            lastGood[provider.id] = nil
            persistArchive()
            var empty = Self.placeholder(provider)
            empty.status = status
            return empty
        }

        guard let previous = lastGood[provider.id] else {
            var empty = Self.placeholder(provider)
            empty.status = status
            return empty
        }

        // A stale-but-recent reading is still worth showing undimmed; past the
        // window it gets marked, and the ring dims.
        let age = Date().timeIntervalSince(previous.fetchedAt)
        var snapshot = previous.snapshot
        snapshot.status = age > staleAfter ? .stale(since: previous.fetchedAt) : previous.snapshot.status
        // A quota that is effectively exhausted (about 1% left or less) and is
        // now being rejected has, in practice, hit zero: the last successful
        // poll simply never reached 100%. Reflect that rather than leaving a
        // stuck 1% on screen. Muse is the case that trips this, but the rule
        // is general — a 429 at ~1% remaining means there is nothing left.
        if case UsageProviderError.rateLimited = error,
           let used = snapshot.headline?.usedFraction, used >= 0.99 {
            if let headlineID = snapshot.headlineID,
               let idx = snapshot.windows.firstIndex(where: { $0.id == headlineID }) {
                let w = snapshot.windows[idx]
                snapshot.windows[idx] = LimitWindow(id: w.id, group: w.group, label: w.label,
                    usedFraction: 1, remaining: w.remaining, used: w.used, usedText: w.usedText,
                    detail: w.detail, money: w.money, resetsAt: w.resetsAt, quantity: w.quantity,
                    duration: w.duration, bandOverride: w.bandOverride,
                    prefersUsedText: w.prefersUsedText, estimate: w.estimate)
            }
            if let weeklyID = snapshot.weeklyID, weeklyID != snapshot.headlineID,
               let idx = snapshot.windows.firstIndex(where: { $0.id == weeklyID }),
               let used = snapshot.windows[idx].usedFraction, used >= 0.99 {
                let w = snapshot.windows[idx]
                snapshot.windows[idx] = LimitWindow(id: w.id, group: w.group, label: w.label,
                    usedFraction: 1, remaining: w.remaining, used: w.used, usedText: w.usedText,
                    detail: w.detail, money: w.money, resetsAt: w.resetsAt, quantity: w.quantity,
                    duration: w.duration, bandOverride: w.bandOverride,
                    prefersUsedText: w.prefersUsedText, estimate: w.estimate)
            }
        }
        return snapshot
    }

    /// True when the new status makes any remembered reading untrue rather than
    /// merely old.
    static func supersedesHistory(_ status: ProviderStatus) -> Bool {
        switch status {
        case .needsAuth, .unsupported: return true
        // A refusal says nothing about the reading — the credential is there
        // and still valid, we were simply not let in to re-read it. Discarding
        // the last number would punish someone for pressing the wrong button.
        case .accessDenied:            return false
        // The account was not closed and the numbers were not wrong — the
        // owning app dropped its own token. Blanking the ring here is what
        // turned a recurring overnight glitch into apparent data loss.
        case .signedOutByOwner:        return false
        case .ok, .stale, .error:      return false
        }
    }

    /// Exposed for the tests: the store never invents a reading, so what a
    /// failure looks like is worth pinning down.
    static func statusForTesting(_ error: Error) -> ProviderStatus { status(for: error) }

    /// Exposed so a test can hold the shipped defaults to the margin they are
    /// supposed to keep, without re-typing the numbers on both sides.
    var staleAfterForTesting: TimeInterval { staleAfter }
    /// Exposed so a test can prove the flag was released rather than infer it
    /// from a second refresh happening to work.
    var isRefreshingForTesting: Bool { isRefreshing }
    var inFlightForTesting: Set<String> { Set(fetchTasks.keys) }
    var idleRefreshIntervalForTesting: TimeInterval { idleRefreshInterval }

    private static func status(for error: Error) -> ProviderStatus {
        switch error {
        case UsageProviderError.needsAuth:
            return .needsAuth
        case UsageProviderError.credentialExpired:
            // Ages the reading rather than discarding it: the number was true
            // when it was taken, and the token will refresh itself in the
            // ordinary course of using the app that owns it.
            return .stale(since: Date())
        case UsageProviderError.rateLimited:
            // Not an error the user can do anything about, and the last good
            // reading is still roughly true, so it reads as staleness.
            return .stale(since: Date())
        case UsageProviderError.signedOutByOwner:
            return .signedOutByOwner
        case UsageProviderError.accessDenied:
            return .accessDenied
        case UsageProviderError.timedOut:
            // Nothing is known about the account, so a remembered reading stays
            // and simply ages. `degraded` handles that; this is only what a
            // provider with nothing to show says.
            return .error("no response")
        case UsageProviderError.nothingMetered(let why):
            return .unsupported(why)
        case UsageProviderError.badResponse(let code):
            return .error("HTTP \(code)")
        case UsageProviderError.apiError(let name):
            // The server's own words. It is the only part of such a failure
            // that says what went wrong — the status is 200 either way.
            return .error(name)
        default:
            return .error((error as NSError).localizedDescription)
        }
    }

    private static func placeholder(_ provider: UsageProvider) -> ProviderSnapshot {
        let snapshot = ProviderSnapshot(
            id: provider.id,
            displayName: provider.displayName,
            glyph: provider.glyph,
            fidelity: .official,
            status: .stale(since: .distantPast),
            windows: [],
            kind: provider.kind
        )
        return (provider as? ConfiguredUsageProvider)?.decorate(snapshot) ?? snapshot
    }

    func reconfigure(providers next: [UsageProvider], disconnected nextDisconnected: Set<String>,
                     invalidated: Set<String>) {
        let next = next.filter { !$0.id.hasPrefix("custom-endpoint-") && !RemoteHost.isRemote(providerID: $0.id) }
            + customProviders + remoteProviders
        usesConfiguredSchedule = true
        let old = Dictionary(uniqueKeysWithValues: providers.map { ($0.id, $0) })
        let nextIDs = Set(next.map(\.id))
        let removed = Set(old.keys).subtracting(nextIDs)
        for provider in next {
            let before = (old[provider.id] as? ConfiguredUsageProvider)?.entry
            let after = (provider as? ConfiguredUsageProvider)?.entry
            let queryChanged = before.map { previous in
                after.map { !previous.sameQuery(as: $0) } ?? true
            } ?? (after != nil || old[provider.id] == nil)
            if queryChanged || before?.enabled != after?.enabled || invalidated.contains(provider.id) {
                cancelRefresh(providerID: provider.id)
                attempts[provider.id] = nil
            }
        }
        for id in removed.union(invalidated).union(nextDisconnected) {
            cancelRefresh(providerID: id)
            refusedAccess.remove(id)
            lastGood[id] = nil
            attempts[id] = nil
            backoffs[id] = nil
            if removed.contains(id) || invalidated.contains(id) {
                archive.saveBackoffUntil(nil, providerID: id)
            }
            archive.forget(id)
        }
        let previous = Dictionary(uniqueKeysWithValues: snapshots.map { ($0.id, $0) })
        providers = next
        isReconfiguring = true
        disconnected = nextDisconnected
        isReconfiguring = false
        snapshots = next.filter { !nextDisconnected.contains($0.id) }.map { provider in
            guard !invalidated.contains(provider.id), let snapshot = previous[provider.id] else {
                return Self.placeholder(provider)
            }
            return (provider as? ConfiguredUsageProvider)?.decorate(snapshot) ?? snapshot
        }
        for snapshot in snapshots {
            if let old = lastGood[snapshot.id] { lastGood[snapshot.id] = (snapshot, old.fetchedAt) }
        }
        persistArchive()
        refreshDue()
    }

    func refreshDue(now: Date? = nil) {
        let now = now ?? pollingNow()
        for provider in providers where provider.kind == .usage {
            let configured = provider as? ConfiguredUsageProvider
            let schedule = configured?.entry.schedule ?? QuerySchedule()
            guard configured?.entry.enabled != false, schedule.enabled,
                  now.timeIntervalSince(attempts[provider.id] ?? .distantPast) >= schedule.interval(busy: isBusy())
                    || Self.hasWindowRolledOver(in: snapshots.filter { $0.id == provider.id },
                                               since: attempts[provider.id], at: now) else { continue }
            refresh(providerID: provider.id, freshness: isBusy() ? .live : .standard)
        }
    }

    func registerCustomProviders(_ custom: [UsageProvider], invalidated: Set<String>? = nil,
                                 disconnected: Set<String>? = nil) {
        let changed = invalidated ?? Set(customProviders.map(\.id)).union(custom.map(\.id))
        customProviders = custom
        reconfigure(providers: providers, disconnected: disconnected ?? self.disconnected, invalidated: changed)
    }

    /// SSH 远程账号与自定义端点并列维护，目录重配时一并保留。
    func registerRemoteProviders(_ remote: [UsageProvider], invalidated: Set<String>? = nil,
                                 disconnected: Set<String>? = nil) {
        let changed = invalidated ?? Set(remoteProviders.map(\.id)).union(remote.map(\.id))
        remoteProviders = remote
        reconfigure(providers: providers, disconnected: disconnected ?? self.disconnected, invalidated: changed)
    }

    private func configuredFailure(provider: UsageProvider, error: Error) -> ProviderSnapshot {
        var snapshot = lastGood[provider.id]?.snapshot ?? Self.placeholder(provider)
        let message: String
        switch error {
        case UsageProviderError.needsAuth:
            message = (provider as? ConfiguredUsageProvider)?.entry.usesLocalAccount == true
                ? provider.signInRoute.explanation : L10n.t("Update this provider's credentials in Settings.")
        case UsageProviderError.accessDenied:
            refusedAccess.insert(provider.id)
            message = L10n.t("macOS denied credential access. Allow access in provider actions.")
        case UsageProviderError.credentialExpired:
            message = L10n.t("The saved token has expired.")
        case UsageProviderError.rateLimited: message = L10n.t("Rate limited. Waiting before retrying.")
        case UsageProviderError.badResponse(let status): message = "HTTP \(status)"
        case let error as QueryError: message = error.localizedDescription
        case is DecodingError: message = L10n.t("The provider returned an invalid response.")
        case let error as URLError: message = "Network error (\(error.code.rawValue))."
        default: message = L10n.t("Query failed.")
        }
        snapshot.queryFailure = message
        snapshot.queryRetryAfter = backoffs[provider.id]
        snapshot.status = snapshot.hasReading ? .stale(since: lastGood[provider.id]?.fetchedAt ?? Date()) : .error(message)
        return snapshot
    }
}
