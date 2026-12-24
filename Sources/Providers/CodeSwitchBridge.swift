/**
 @name: Code Switch 联动
 @Descripttion: 读取专用展示快照并维护独立于本地查询的动态供应商。
 @version: 1.0.0
 @Author: sm
 @Date: 2026-09-08 17:00:00
 @LastEditTime: 2026-09-08 17:00:00
 @FilePath: Sources/Providers/CodeSwitchBridge.swift
 */
import Foundation
import Combine
import Darwin

struct CodeSwitchSnapshot: Codable {
    let version: Int
    let session: String
    let sequence: UInt64
    let heartbeatAt: Double
    let platforms: [CodeSwitchPlatform]
    var codenotch: CodeSwitchIntegrationInfo? = nil

    var heartbeat: Date { Date(timeIntervalSince1970: heartbeatAt / 1000) }
}

extension CodeSwitchSnapshot {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decode(Int.self, forKey: .version)
        session = try values.decode(String.self, forKey: .session)
        sequence = try values.decode(UInt64.self, forKey: .sequence)
        heartbeatAt = try values.decode(Double.self, forKey: .heartbeatAt)
        platforms = try values.decode([CodeSwitchPlatform].self, forKey: .platforms)
        // Optional protocol extensions must not invalidate a usable tray snapshot.
        codenotch = try? values.decode(CodeSwitchIntegrationInfo.self, forKey: .codenotch)
    }
}

struct CodeSwitchPlatform: Codable, Equatable {
    let platform: String
    let name: String
    let icon: String
    let error: Bool
    let providers: [CodeSwitchProvider]
    var sessionBindings: [CodeSwitchSessionBinding]? = nil
}

struct CodeSwitchSessionBinding: Codable, Equatable {
    let sessionKey: String
    let providerId: String
    let providerName: String
    let icon: String
    let sequence: UInt64
    let updatedAt: Double

    func snapshot(platform: CodeSwitchPlatform, retaining previous: ProviderSnapshot? = nil,
                  loading: Bool = false) -> ProviderSnapshot {
        CodeSwitchProvider(providerId: providerId, providerName: providerName, icon: icon,
                           // 绑定时间不是额度获取时间，沿用原供应商的获取时间，避免“多久前获取”被误报为刚刚。
                           activeRequests: 0, status: "session", loading: loading,
                           updatedAt: previous?.linked?.provider.updatedAt ?? 0,
                           quotas: previous?.linked?.provider.quotas ?? [], stats: previous?.linked?.provider.stats,
                           quotaState: previous?.linked?.provider.quotaState,
                           quotaAutoDisabled: previous?.linked?.provider.quotaAutoDisabled).snapshot(platform: platform)
    }
}

struct CodeSwitchSessionLink: Equatable {
    let platform: String
    let binding: CodeSwitchSessionBinding
    let snapshot: ProviderSnapshot
}

struct CodeSwitchProvider: Codable, Equatable {
    let providerId: String
    let providerName: String
    let icon: String
    let activeRequests: Int
    let status: String
    let loading: Bool
    let updatedAt: Double
    let quotas: [CodeSwitchQuota]
    let stats: CodeSwitchStats?
    var quotaState: String? = nil
    var quotaAutoDisabled: Bool? = nil

    var effectiveQuotaState: String {
        if quotaAutoDisabled == true { return "exhausted" }
        if let quotaState, ["available", "exhausted", "unknown"].contains(quotaState) { return quotaState }
        // 估算读数不是权威数据，与 Code Switch R 后端一致，不参与可用/耗尽判断。
        let valid = quotas.filter {
            !$0.isEstimated && ["progress", "balance"].contains($0.displayKind) && $0.invalidMessage?.isEmpty != false
                && $0.used.isFinite && $0.total.isFinite && $0.used >= 0 && $0.total >= 0
        }
        if valid.contains(where: { $0.unlimited != true && $0.total - $0.used <= 0 }) { return "exhausted" }
        return valid.isEmpty ? "unknown" : "available"
    }

    /// 额度数据的实际获取时间：被动采样以最新的采样时间为准，其余以 Code Switch R 查询时间为准；
    /// 加载中或从未获取时返回 nil。
    var dataFetchedAt: Date? {
        guard !loading else { return nil }
        let sampled = quotas.compactMap { quota -> Double? in
            guard let value = quota.sampledAt, value.isFinite, value > 0 else { return nil }
            return value
        }.max()
        guard let millis = sampled ?? (updatedAt.isFinite && updatedAt > 0 ? updatedAt : nil) else { return nil }
        return Date(timeIntervalSince1970: millis / 1000)
    }

    /// 供展示的额度：周期从短到长排列，未知额度保持来源顺序并排在最后。
    /// Kimi 月总额度与月代码额度的读数、重置时间都一致时只保留月总额度；原始 `quotas` 不变。
    var displayQuotas: [CodeSwitchQuota] {
        let totals = quotas.filter { $0.key == CodeSwitchQuota.kimiMonthTotal }
        let visible = quotas.filter { quota in
            guard quota.key == CodeSwitchQuota.kimiMonthCode, totals.count == 1 else { return true }
            return !quota.showsSameReading(as: totals[0])
        }
        return visible.enumerated()
            .sorted { ($0.element.periodRank, $0.offset) < ($1.element.periodRank, $1.offset) }
            .map(\.element)
    }

    func snapshot(platform: CodeSwitchPlatform) -> ProviderSnapshot {
        let windows = displayQuotas.compactMap(\.window)
        // 排序后无上限的周期不能抢占主环，优先选择有实际进度的周期额度。
        let headline = windows.first {
            $0.usedFraction != nil && CodeSwitchQuota.periodOrder.contains($0.id)
        } ?? windows.first
        return ProviderSnapshot(
            id: "code-switch:\(platform.platform.utf8.count):\(platform.platform):\(providerId)",
            displayName: providerName,
            glyph: ProviderGlyph(rawValue: icon) ?? .third,
            fidelity: .derived,
            status: .ok,
            windows: windows,
            headlineID: headline?.id,
            weeklyID: windows.first(where: { $0.id == "weekly" })?.id,
            icon: ProviderIcon(kind: .brand, value: CodeSwitchIcon.prefix + icon),
            linked: CodeSwitchDetails(platform: platform.name, provider: self)
        )
    }
}

struct CodeSwitchQuota: Codable, Equatable {
    let key: String
    let label: String?
    let used: Double
    let total: Double
    let unlimited: Bool?
    let nextReset: String?
    let active: Bool
    let valueMode: String?
    let unit: String?
    let extra: String?
    let invalidMessage: String?
    let displayKind: String
    /// 被动采样的采样时间（Unix 毫秒）；仅被动采样项携带，旧版快照没有该字段。
    var sampledAt: Double? = nil
    /// `aged`：采样已超过 5 分钟；`projected`：固定周期窗口重置时间已过，本地顺延并将用量估为 0；
    /// `reset`：会话窗口已重置，用量估为 0，下一次请求后才有重置时间；
    /// 缺省或空串表示最新的权威读数。
    var estimate: String? = nil
    /// 当前周期的开始时间；仅部分供应商返回。
    var periodStart: String? = nil

    static let kimiMonthTotal = "kimi_month_total"
    static let kimiMonthCode = "kimi_month_code"
    static let periodOrder = ["five_hour", "daily", "weekly", "monthly", kimiMonthTotal, kimiMonthCode, "total"]

    var periodRank: Int { Self.periodOrder.firstIndex(of: key) ?? Self.periodOrder.count }

    func showsSameReading(as other: CodeSwitchQuota) -> Bool {
        guard let mine = window, let theirs = other.window,
              let used = mine.usedFraction, let otherUsed = theirs.usedFraction else { return false }
        return Percent.text(for: used) == Percent.text(for: otherUsed)
            && mine.resetsAt == theirs.resetsAt && mine.estimate == theirs.estimate
    }

    /// 非空的估算标记；权威读数返回 nil。
    private var estimateName: String? {
        let value = estimate?.trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value : nil
    }

    var isEstimated: Bool { estimateName != nil }

    var estimateInfo: LimitEstimate? {
        guard let name = estimateName else { return nil }
        let sampled = sampledAt.flatMap { $0.isFinite && $0 > 0 ? Date(timeIntervalSince1970: $0 / 1000) : nil }
        return LimitEstimate(kind: LimitEstimate.Kind(rawValue: name) ?? .estimated, sampledAt: sampled)
    }

    var title: String {
        switch key {
        case "five_hour": return L10n.t("5 hours")
        case "daily": return L10n.t("Daily")
        case "weekly": return L10n.t("Weekly")
        case "monthly": return L10n.t("Monthly")
        case Self.kimiMonthTotal: return L10n.t("Monthly limit")
        case Self.kimiMonthCode: return L10n.t("Monthly code limit")
        case "total": return L10n.t("Total")
        default: return label?.isEmpty == false ? label! : key
        }
    }

    var reset: Date? {
        guard let nextReset, !nextReset.isEmpty else { return nil }
        let key = (TimeZone.current.identifier + "|" + nextReset) as NSString
        if let cached = Self.resetCache.object(forKey: key) { return cached as Date }
        guard let date = Self.parseReset(nextReset) else { return nil }
        Self.resetCache.setObject(date as NSDate, forKey: key)
        return date
    }

    // NSCache 支持跨读取线程访问；限制条目数，避免不断变化的重置日期长期占用内存。
    private static let resetCache: NSCache<NSString, NSDate> = {
        let cache = NSCache<NSString, NSDate>()
        cache.countLimit = 512
        return cache
    }()

    private static func parseReset(_ nextReset: String) -> Date? {
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: nextReset) { return date }
        iso.formatOptions.insert(.withFractionalSeconds)
        if let date = iso.date(from: nextReset) { return date }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: nextReset) { return date }
        }
        return nil
    }

    var hasWindow: Bool {
        active && ["progress", "balance"].contains(displayKind) && invalidMessage?.isEmpty != false
            && used.isFinite && total.isFinite && used >= 0 && total >= 0
            && (displayKind == "balance" || unlimited == true || total == 0
                || Percent.roundedValue(for: used / total) != nil)
    }

    var duration: TimeInterval? {
        if let periodStart, let start = Self.parseReset(periodStart), let reset, reset > start {
            return reset.timeIntervalSince(start)
        }
        switch key {
        case "five_hour": return 5 * 3600
        case "daily": return 24 * 3600
        case "weekly": return 7 * 24 * 3600
        case "monthly", Self.kimiMonthTotal, Self.kimiMonthCode: return monthlyDuration
        default: return nil
        }
    }

    /// 按重置日期推算上一个续费日，与 Code Switch R 首页一致。
    /// 日期取自原始字符串以保留供应商时区；短月月末无法确定原续费日，返回 nil。
    private var monthlyDuration: TimeInterval? {
        guard reset != nil, let parts = nextReset?.prefix(10).split(separator: "-").map({ Int($0) }), parts.count == 3,
              let year = parts[0], let month = parts[1], let day = parts[2] else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let previous = calendar.date(byAdding: .month, value: -1, to: first),
              let monthDays = calendar.range(of: .day, in: .month, for: first)?.count,
              let priorDays = calendar.range(of: .day, in: .month, for: previous)?.count,
              !(day == monthDays && priorDays > monthDays) else { return nil }
        return TimeInterval(max(day, priorDays)) * 24 * 3600
    }

    var window: LimitWindow? {
        guard hasWindow else { return nil }
        let balance = displayKind == "balance"
        return LimitWindow(id: key, label: title,
            usedFraction: !balance && total > 0 && unlimited != true ? used / total : nil,
            resetsAt: active ? reset : nil,
            quantity: QuotaQuantity(remaining: max(0, total - used), used: balance ? nil : used,
                total: balance ? nil : total, unit: unit ?? (valueMode == "count" ? "" : "USD"),
                unlimited: unlimited == true), duration: duration, estimate: estimateInfo)
    }
}

/// 联动额度的估算说明：读数仍会展示，但需要提示它不是最新的权威数据。
struct LimitEstimate: Codable, Equatable {
    enum Kind: String, Codable {
        case aged
        case projected
        /// 会话窗口（如 5 小时）已重置，下一次请求才开始计时，因此不提供倒计时。
        case reset
        /// 后端新增了本版本不认识的估算类型时的通用兜底。
        case estimated
    }

    let kind: Kind
    let sampledAt: Date?

    func hint(now: Date = Date(), locale: Locale = L10n.locale) -> String {
        switch kind {
        case .aged:
            guard let sampledAt else { return L10n.t("Sample is old, may be inaccurate", locale: locale) }
            return L10n.t("Sampled \(Self.ago(since: sampledAt, now: now, locale: locale)), may be inaccurate",
                          locale: locale)
        case .projected:
            return L10n.t("Estimated locally, waiting for a new request", locale: locale)
        case .reset:
            return L10n.t("Window reset, the countdown starts with the next request", locale: locale)
        case .estimated:
            return L10n.t("Estimated reading, may be inaccurate", locale: locale)
        }
    }

    /// 一天以内沿用分钟/小时文案，更久改用天数，避免出现“50 小时前”。
    private static func ago(since: Date, now: Date, locale: Locale) -> String {
        let days = Int(max(0, now.timeIntervalSince(since)) / 86_400)
        if days >= 1 { return L10n.t("\(days) days ago", locale: locale) }
        return ElapsedCopy.ago(since: since, now: now, locale: locale)
    }
}

struct CodeSwitchStats: Codable, Equatable {
    let totalRequests: Double
    let successfulRequests: Double
    let failedRequests: Double
    let successRate: Double
    let inputTokens: Double
    let outputTokens: Double
    let cacheReadTokens: Double
    let costTotal: Double
    let avgFirstTokenSec: Double
    let avgTokensPerSec: Double

    enum CodingKeys: String, CodingKey {
        case totalRequests = "total_requests", successfulRequests = "successful_requests"
        case failedRequests = "failed_requests", successRate = "success_rate"
        case inputTokens = "input_tokens", outputTokens = "output_tokens", cacheReadTokens = "cache_read_tokens"
        case costTotal = "cost_total", avgFirstTokenSec = "avg_first_token_sec", avgTokensPerSec = "avg_tokens_per_sec"
    }
}

struct CodeSwitchDetails: Equatable {
    let platform: String
    let provider: CodeSwitchProvider

    var activityText: String {
        if provider.status == "session" { return L10n.t("Session provider") }
        if provider.quotaAutoDisabled == true { return L10n.t("Automatically disabled by quota") }
        if provider.status == "enabled" { return L10n.t("Enabled provider") }
        return provider.status == "active"
            ? L10n.t("Calling · \(provider.activeRequests)")
            : L10n.t("Default provider")
    }
}

struct CodeSwitchSnapshotState {
    private(set) var snapshots: [ProviderSnapshot] = []
    private(set) var bindings: [String: CodeSwitchSessionLink] = [:]
    private var session: String?
    private var sequence: UInt64 = 0
    private var heartbeat: Date?
    private var retiredSessions: [String] = []
    private var lastPlatforms: [CodeSwitchPlatform]?

    mutating func accept(_ snapshot: CodeSwitchSnapshot, now: Date, platforms selected: [CodeSwitchPlatform]? = nil) {
        guard snapshot.version == 1, !snapshot.session.isEmpty,
              snapshot.heartbeatAt.isFinite,
              (-1...3).contains(now.timeIntervalSince(snapshot.heartbeat)),
              !retiredSessions.contains(snapshot.session) else { expire(now: now); return }
        if session == snapshot.session {
            guard snapshot.sequence >= sequence else { expire(now: now); return }
        } else {
            if let heartbeat, snapshot.heartbeat < heartbeat { expire(now: now); return }
            if let session {
                retiredSessions.append(session)
                if retiredSessions.count > 16 { retiredSessions.removeFirst() }
            }
            session = snapshot.session
        }
        sequence = snapshot.sequence
        heartbeat = snapshot.heartbeat
        let platforms = selected ?? snapshot.platforms
        guard lastPlatforms != platforms else { return }
        lastPlatforms = platforms
        let previousBindings = bindings
        let previousSnapshots = snapshots
        let previousByID = Dictionary(previousSnapshots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        bindings.removeAll()
        for platform in platforms where !platform.error && ["claude", "codex"].contains(platform.platform) {
            let providers = Dictionary(platform.providers.map { ($0.providerId, $0) }, uniquingKeysWith: { first, _ in first })
            for binding in platform.sessionBindings ?? [] {
                guard binding.sessionKey.count == 64, binding.sessionKey.allSatisfy({ $0.isHexDigit }),
                      !binding.providerId.isEmpty, binding.updatedAt.isFinite,
                      binding.sequence > (bindings[binding.sessionKey]?.binding.sequence ?? 0) else { continue }
                let id = binding.snapshot(platform: platform).id
                let previous = providers[binding.providerId]?.snapshot(platform: platform)
                    ?? previousByID[id]
                    ?? previousBindings[binding.sessionKey].flatMap { $0.snapshot.id == id ? $0.snapshot : nil }
                bindings[binding.sessionKey] = CodeSwitchSessionLink(platform: platform.platform, binding: binding,
                    snapshot: binding.snapshot(platform: platform, retaining: previous,
                                               loading: providers[binding.providerId]?.loading ?? false))
            }
        }
        var seen = Set<String>()
        snapshots = platforms.filter { !$0.error }.flatMap { platform in
            platform.providers.compactMap { provider in
                guard !provider.providerId.isEmpty, provider.activeRequests >= 0,
                      ["active", "default", "enabled"].contains(provider.status) else { return nil }
                let item = provider.snapshot(platform: platform)
                return seen.insert(item.id).inserted ? item : nil
            }
        }
    }

    mutating func expire(now: Date, missing: Bool = false) {
        if missing || heartbeat == nil || !(-1...3).contains(now.timeIntervalSince(heartbeat!)) {
            snapshots = []
            bindings = [:]
            lastPlatforms = nil
        }
    }
}

@MainActor
final class CodeSwitchBridge: ObservableObject {
    @Published private(set) var snapshots: [ProviderSnapshot] = []
    @Published private(set) var displayedSnapshots: [ProviderSnapshot] = []
    @Published private(set) var refreshing: Set<String> = []
    private var trayIDs = Set<String>()
    @Published private(set) var bindings: [String: CodeSwitchSessionLink] = [:]
    private let file: URL
    private var timer: Timer?
    private var watcher: DispatchSourceFileSystemObject?
    @Published private(set) var connection: CodeSwitchConnection = .disabled
    private let reader: CodeSwitchReader
    private var running = false
    private var mode: CodeSwitchDisplayMode = .tray
    private var generation: UInt64 = 0
    private var readTask: Task<Void, Never>?
    private var pending = false
    private let dailyUsage: CodeSwitchDailyUsage
    private var dailyBudgetEnabled = false

    func setDailyBudgetEnabled(_ enabled: Bool) {
        guard dailyBudgetEnabled != enabled else { return }
        dailyBudgetEnabled = enabled
        refresh()
    }

    init(file: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/code-switch/tray-snapshot-v1.json"),
         dailyUsage: CodeSwitchDailyUsage? = nil) {
        self.file = file
        reader = CodeSwitchReader(file: file)
        let production = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/code-switch/tray-snapshot-v1.json")
        self.dailyUsage = dailyUsage ?? CodeSwitchDailyUsage(defaults: file == production ? .standard : nil)
    }

    func setEnabled(_ enabled: Bool) { configure(enabled: enabled, mode: mode) }

    func configure(enabled: Bool, mode: CodeSwitchDisplayMode) {
        guard enabled != running || mode != self.mode else { return }
        if enabled && running {
            self.mode = mode
            updateDisplayedSnapshots()
            return
        }
        stop()
        self.mode = mode
        guard enabled else { return }
        running = true
        connection = .waiting
        refresh()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh(showActivity: false) }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func stop() {
        running = false
        refreshing = []
        timer?.invalidate()
        timer = nil
        watcher?.cancel()
        watcher = nil
        generation &+= 1
        let next = generation
        Task { await reader.reset(generation: next) }
        pending = false
        connection = .disabled
        if !snapshots.isEmpty { snapshots = [] }
        trayIDs = []
        if !displayedSnapshots.isEmpty { displayedSnapshots = [] }
        if !bindings.isEmpty { bindings = [:] }
    }

    @discardableResult
    func refresh(showActivity: Bool = true) -> Task<Void, Never>? {
        guard running else { return nil }
        if showActivity {
            refreshing.formUnion(snapshots.map(\.providerID))
            refreshing.formUnion(bindings.values.map { $0.snapshot.providerID })
        }
        if let readTask { pending = true; return readTask }
        readTask = Task { [weak self] in
            guard let self else { return }
            while self.running {
                self.pending = false
                await self.poll()
                if !self.pending { break }
            }
            self.readTask = nil
            self.refreshing = []
        }
        return readTask
    }

    func stopAndWait() async {
        stop()
        await reader.reset(generation: generation)
    }

    func poll(now: Date = Date()) async {
        if running && watcher == nil {
            let descriptor = open(file.deletingLastPathComponent().path, O_EVTONLY)
            if descriptor >= 0 {
                let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor,
                    eventMask: [.write, .rename, .delete], queue: .main)
                source.setEventHandler { [weak self] in
                    Task { @MainActor in
                        guard self?.running == true else { return }
                        if self?.watcher?.data.contains(.delete) == true || self?.watcher?.data.contains(.rename) == true {
                            self?.watcher?.cancel()
                            self?.watcher = nil
                        }
                        self?.refresh(showActivity: false)
                    }
                }
                source.setCancelHandler { close(descriptor) }
                watcher = source
                source.resume()
            }
        }
        let current = generation
        guard let result = await reader.read(now: now, mode: mode, generation: current),
              current == generation else { return }
        var observed = Set<String>()
        let raw = (result.snapshots + result.bindings.values.map(\.snapshot))
            .filter { observed.insert($0.id).inserted }
        let decorated = dailyBudgetEnabled ? dailyUsage.observe(raw, now: now) : raw
        let byID = Dictionary(decorated.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let nextBindings = result.bindings.mapValues {
            var snapshot = $0.snapshot
            snapshot.codeSwitchDailyUsage = byID[snapshot.id]?.codeSwitchDailyUsage
            return CodeSwitchSessionLink(platform: $0.platform, binding: $0.binding, snapshot: snapshot)
        }
        let nextSnapshots = result.snapshots.map { byID[$0.id] ?? $0 }
        if bindings != nextBindings { bindings = nextBindings }
        if snapshots != nextSnapshots { snapshots = nextSnapshots }
        trayIDs = result.trayIDs
        updateDisplayedSnapshots()
        if connection != result.connection { connection = result.connection }
    }

    private func updateDisplayedSnapshots() {
        let selected = snapshots.filter { mode.includes($0, trayIDs: trayIDs) }
        if displayedSnapshots != selected { displayedSnapshots = selected }
    }

    deinit {
        timer?.invalidate()
        watcher?.cancel()
    }
}
