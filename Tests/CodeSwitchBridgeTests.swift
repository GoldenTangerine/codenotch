/**
 @name: Code Switch 联动测试
 @Descripttion: 验证快照协议、离线隐藏、身份隔离与动态布局。
 @version: 1.0.0
 @Author: sm
 @Date: 2026-09-08 17:08:00
 @LastEditTime: 2026-09-08 17:08:00
 @FilePath: Tests/CodeSwitchBridgeTests.swift
 */
import XCTest
import AppKit
import SwiftUI
@testable import Codenotch

@MainActor
final class CodeSwitchBridgeTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_788_886_800)

    private func fixture(session: String = "one", sequence: UInt64 = 1, heartbeat: Date? = nil,
                         id: String = "42", version: Int = 1, loading: Bool = false) throws -> CodeSwitchSnapshot {
        let json = #"{"providerId":"42","providerName":"Shared","icon":"openai","activeRequests":2,"status":"active","loading":false,"updatedAt":1788886800000,"quotas":[{"key":"daily","used":3,"total":10,"active":true,"displayKind":"progress","valueMode":"currency"},{"key":"balance","used":0,"total":12.34,"active":true,"displayKind":"balance","valueMode":"currency"}],"stats":null}"#
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        object["providerId"] = id
        object["loading"] = loading
        let provider = try JSONDecoder().decode(CodeSwitchProvider.self, from: JSONSerialization.data(withJSONObject: object))
        return CodeSwitchSnapshot(version: version, session: session, sequence: sequence,
            heartbeatAt: (heartbeat ?? now).timeIntervalSince1970 * 1000,
            platforms: [CodeSwitchPlatform(platform: "codex", name: "Codex", icon: "openai", error: false, providers: [provider])])
    }

    func testQuotaAndBalanceMappingPreservesUnitsAndIdentity() throws {
        let source = try fixture()
        let provider = source.platforms[0].providers[0]
        let snapshot = provider.snapshot(platform: source.platforms[0])
        XCTAssertEqual(snapshot.windows[0].usedFraction, 0.3)
        XCTAssertEqual(snapshot.windows[0].quantity?.remaining, 7)
        XCTAssertNil(snapshot.windows[1].usedFraction)
        XCTAssertEqual(snapshot.windows[1].quantity?.remaining, 12.34)
        XCTAssertEqual(snapshot.windows[1].quantity?.unit, "USD")
        let other = CodeSwitchPlatform(platform: "claude", name: "Claude", icon: "claude", error: false, providers: [provider])
        XCTAssertNotEqual(snapshot.id, provider.snapshot(platform: other).id)
    }

    func testEstimateFieldsDecodeAndStayBackwardCompatible() throws {
        let legacy = #"{"key":"five_hour","used":30,"total":100,"active":true,"displayKind":"progress","nextReset":"2026-09-12T00:00:00Z"}"#
        let old = try JSONDecoder().decode(CodeSwitchQuota.self, from: Data(legacy.utf8))
        XCTAssertNil(old.sampledAt)
        XCTAssertNil(old.estimate)
        XCTAssertFalse(old.isEstimated)
        XCTAssertNil(old.window?.estimate)

        let aged = #"{"key":"five_hour","used":30,"total":100,"unit":"%","active":true,"displayKind":"progress","valueMode":"count","nextReset":"2026-09-12T00:00:00Z","sampledAt":1788886200000,"estimate":"aged"}"#
        let decoded = try JSONDecoder().decode(CodeSwitchQuota.self, from: Data(aged.utf8))
        XCTAssertEqual(decoded.sampledAt, 1_788_886_200_000)
        XCTAssertEqual(decoded.estimate, "aged")
        XCTAssertTrue(decoded.isEstimated)
        let estimate = try XCTUnwrap(decoded.window?.estimate)
        XCTAssertEqual(estimate.kind, .aged)
        XCTAssertEqual(estimate.sampledAt, Date(timeIntervalSince1970: 1_788_886_200))
        XCTAssertEqual(decoded.window?.usedFraction, 0.3)
        XCTAssertNotNil(decoded.window?.resetsAt)
        let again = try JSONDecoder().decode(CodeSwitchQuota.self, from: JSONEncoder().encode(decoded))
        XCTAssertEqual(again, decoded)

        // 新鲜采样带 sampledAt 但没有 estimate，或 estimate 为空串，都是权威读数。
        let freshTails = [",\"sampledAt\":1788886200000", ",\"sampledAt\":1788886200000,\"estimate\":\"\"",
                          ",\"estimate\":\"  \""]
        for tail in freshTails {
            let json = String(legacy.dropLast()) + tail + "}"
            let quota = try JSONDecoder().decode(CodeSwitchQuota.self, from: Data(json.utf8))
            XCTAssertFalse(quota.isEstimated)
            XCTAssertNil(quota.window?.estimate)
        }

        let projected = String(legacy.dropLast()) + ",\"estimate\":\"projected\"}"
        XCTAssertEqual(try JSONDecoder().decode(CodeSwitchQuota.self, from: Data(projected.utf8)).window?.estimate,
                       LimitEstimate(kind: .projected, sampledAt: nil))
        let reset = String(legacy.dropLast()) + ",\"estimate\":\"reset\"}"
        XCTAssertEqual(try JSONDecoder().decode(CodeSwitchQuota.self, from: Data(reset.utf8)).window?.estimate?.kind,
                       .reset)
        let unknown = String(legacy.dropLast()) + ",\"estimate\":\"future-kind\"}"
        XCTAssertEqual(try JSONDecoder().decode(CodeSwitchQuota.self, from: Data(unknown.utf8)).window?.estimate?.kind,
                       .estimated)
    }

    func testEstimateHintDescribesAgeAndProjection() {
        let english = Locale(identifier: "en")
        let chinese = Locale(identifier: "zh-Hans")
        let sampled = now.addingTimeInterval(-10 * 60)
        let aged = LimitEstimate(kind: .aged, sampledAt: sampled)
        XCTAssertEqual(aged.hint(now: now, locale: english), "Sampled 10 min ago, may be inaccurate")
        XCTAssertEqual(aged.hint(now: now, locale: chinese), "采样于 10 分钟前，读数可能不准确")
        XCTAssertEqual(LimitEstimate(kind: .aged, sampledAt: now.addingTimeInterval(-3 * 3600))
            .hint(now: now, locale: english), "Sampled 3 hr ago, may be inaccurate")
        XCTAssertEqual(LimitEstimate(kind: .aged, sampledAt: now.addingTimeInterval(-50 * 3600))
            .hint(now: now, locale: english), "Sampled 2 days ago, may be inaccurate")
        XCTAssertEqual(LimitEstimate(kind: .aged, sampledAt: nil).hint(now: now, locale: english),
                       "Sample is old, may be inaccurate")
        let projected = LimitEstimate(kind: .projected, sampledAt: sampled)
        XCTAssertEqual(projected.hint(now: now, locale: english), "Estimated locally, waiting for a new request")
        XCTAssertEqual(projected.hint(now: now, locale: chinese), "本地估算，等待新的请求")
        let reset = LimitEstimate(kind: .reset, sampledAt: sampled)
        XCTAssertEqual(reset.hint(now: now, locale: english), "Window reset, the countdown starts with the next request")
        XCTAssertEqual(reset.hint(now: now, locale: chinese), "窗口已重置，下次请求后开始计时")
        XCTAssertEqual(LimitEstimate(kind: .estimated, sampledAt: nil).hint(now: now, locale: chinese),
                       "估算读数，可能不准确")
    }

    func testEstimatedQuotaKeepsWindowButIsMarked() throws {
        var estimated = quota("five_hour")
        estimated.estimate = "projected"
        estimated.sampledAt = 1_788_886_200_000
        let snapshot = try snapshot(quotas: [estimated, quota("weekly")])
        XCTAssertEqual(snapshot.windows.count, 2)
        XCTAssertEqual(snapshot.windows[0].estimate?.kind, .projected)
        XCTAssertNil(snapshot.windows[1].estimate)
        XCTAssertEqual(snapshot.windows[0].usedFraction, 0.3)
        XCTAssertEqual(snapshot.windows[0].duration, 5 * 3600)
        // 估算标记随窗口一起归档，旧归档缺少该字段时仍可解码。
        let window = try XCTUnwrap(snapshot.windows.first)
        XCTAssertEqual(try JSONDecoder().decode(LimitWindow.self, from: JSONEncoder().encode(window)), window)
        let plain = try JSONEncoder().encode(LimitWindow(id: "x", label: "X", usedFraction: 0.1))
        XCTAssertNil(try JSONDecoder().decode(LimitWindow.self, from: plain).estimate)
    }

    func testDataFetchedAtPrefersNewestSampleOverQueryTime() throws {
        let queried = now.timeIntervalSince1970 * 1000
        func provider(_ quotas: [CodeSwitchQuota], updatedAt: Double = queried, loading: Bool = false) -> CodeSwitchProvider {
            CodeSwitchProvider(providerId: "42", providerName: "Shared", icon: "openai", activeRequests: 0,
                               status: "enabled", loading: loading, updatedAt: updatedAt, quotas: quotas, stats: nil)
        }
        // 非被动采样额度以 Code Switch R 查询时间为准。
        XCTAssertEqual(provider([quota("daily")]).dataFetchedAt, now)
        // 被动采样额度以最新的采样时间为准，而不是每次轮询都会刷新的查询时间。
        var older = quota("weekly")
        older.sampledAt = queried - 2 * 3600 * 1000
        var newer = quota("five_hour")
        newer.sampledAt = queried - 10 * 60 * 1000
        XCTAssertEqual(provider([older, newer]).dataFetchedAt, now.addingTimeInterval(-10 * 60))
        XCTAssertNil(provider([quota("daily")], loading: true).dataFetchedAt)
        XCTAssertNil(provider([quota("daily")], updatedAt: 0).dataFetchedAt)
        XCTAssertEqual(L10n.t("Fetched \(ElapsedCopy.ago(since: now.addingTimeInterval(-10 * 60), now: now, locale: Locale(identifier: "zh-Hans")))",
                              locale: Locale(identifier: "zh-Hans")), "10 分钟前获取")
        // 会话绑定沿用原供应商的获取时间，而不是绑定发生的时间。
        let platform = try fixture().platforms[0]
        let binding = CodeSwitchSessionBinding(sessionKey: String(repeating: "a", count: 64), providerId: "42",
                                               providerName: "Shared", icon: "openai", sequence: 1, updatedAt: queried + 60_000)
        let retained = provider([quota("daily")], updatedAt: queried - 5 * 60 * 1000).snapshot(platform: platform)
        XCTAssertEqual(binding.snapshot(platform: platform, retaining: retained).linked?.provider.dataFetchedAt,
                       now.addingTimeInterval(-5 * 60))
        XCTAssertNil(binding.snapshot(platform: platform).linked?.provider.dataFetchedAt)
    }

    func testProviderLoadingDrivesRefreshPresentation() throws {
        let source = try fixture(loading: true)
        let snapshot = source.platforms[0].providers[0].snapshot(platform: source.platforms[0])
        let model = NotchViewModel()
        XCTAssertTrue(model.isRefreshing(snapshot))
        let binding = CodeSwitchSessionBinding(sessionKey: String(repeating: "a", count: 64),
            providerId: "42", providerName: "Shared", icon: "openai", sequence: 1, updatedAt: 0)
        var platform = source.platforms[0]
        platform.sessionBindings = [binding]
        var state = CodeSwitchSnapshotState()
        state.accept(source, now: now, platforms: [platform])
        let bound = try XCTUnwrap(state.bindings[binding.sessionKey]?.snapshot)
        XCTAssertTrue(model.isRefreshing(bound))
        let missing = CodeSwitchPlatform(platform: platform.platform, name: platform.name, icon: platform.icon,
            error: false, providers: [], sessionBindings: [binding])
        state.accept(source, now: now, platforms: [missing])
        XCTAssertFalse(model.isRefreshing(try XCTUnwrap(state.bindings[binding.sessionKey]?.snapshot)))
    }

    func testManualRefreshTracksCompletionAndBackgroundPollingStaysQuiet() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("snapshot.json")
        try JSONEncoder().encode(fixture(heartbeat: Date())).write(to: file, options: .atomic)
        let bridge = CodeSwitchBridge(file: file)
        defer { bridge.stop() }
        bridge.setEnabled(true)
        await bridge.refresh(showActivity: false)?.value
        XCTAssertEqual(bridge.snapshots.count, 1)
        let background = bridge.refresh(showActivity: false)
        XCTAssertTrue(bridge.refreshing.isEmpty)
        let manual = bridge.refresh()
        XCTAssertEqual(bridge.refreshing, Set(bridge.snapshots.map(\.providerID)))
        XCTAssertFalse(bridge.refreshing.isEmpty)
        await background?.value
        await manual?.value
        XCTAssertTrue(bridge.refreshing.isEmpty)
        _ = bridge.refresh()
        bridge.stop()
        XCTAssertTrue(bridge.refreshing.isEmpty)
        XCTAssertNil(bridge.refresh())
    }

    func testInactiveQuotaDoesNotBecomeHeadlineReading() throws {
        let raw = #"{"key":"five_hour","used":0,"total":10,"active":false,"displayKind":"progress"}"#
        let quota = try JSONDecoder().decode(CodeSwitchQuota.self, from: Data(raw.utf8))
        XCTAssertNil(quota.window)
    }

    private func quota(_ key: String, kind: String = "progress", total: Double = 100,
                       unlimited: Bool = false, active: Bool = true) -> CodeSwitchQuota {
        CodeSwitchQuota(key: key, label: nil, used: 30, total: total, unlimited: unlimited,
                        nextReset: "2026-09-12T00:00:00Z", active: active, valueMode: nil,
                        unit: nil, extra: nil, invalidMessage: nil, displayKind: kind)
    }

    private func snapshot(quotas: [CodeSwitchQuota]) throws -> ProviderSnapshot {
        let platform = try fixture().platforms[0]
        let provider = CodeSwitchProvider(providerId: "periods", providerName: "Periods", icon: "openai",
            activeRequests: 0, status: "enabled", loading: false, updatedAt: 0, quotas: quotas, stats: nil)
        return provider.snapshot(platform: platform)
    }

    func testSecondaryRingUsesNextAvailablePeriod() throws {
        for keys in [["five_hour", "daily", "weekly"], ["daily", "weekly"], ["weekly", "monthly"]] {
            let snapshot = try snapshot(quotas: keys.map { quota($0) })
            XCTAssertEqual(snapshot.headline?.id, keys[0])
            XCTAssertEqual(snapshot.secondaryWindow?.id, keys[1])
            XCTAssertEqual(snapshot.secondaryWindow?.usedFraction, 0.3)
        }
        XCTAssertNil(try snapshot(quotas: [quota("weekly")]).secondaryWindow)
    }

    func testSecondaryRingSkipsUnusableAndDuplicateQuotas() throws {
        let snapshot = try snapshot(quotas: [quota("weekly"), quota("weekly"),
            quota("balance", kind: "balance"), quota("daily", unlimited: true),
            quota("five_hour", active: false), quota("daily", total: 0), quota("monthly")])
        XCTAssertEqual(snapshot.secondaryWindow?.id, "monthly")
    }

    func testTimedLinkedQuotasProvidePaceWithoutGuessingUnknownCycles() throws {
        for (key, duration) in [("five_hour", 18000.0), ("daily", 86400.0), ("weekly", 604800.0)] {
            let window = try XCTUnwrap(quota(key).window)
            XCTAssertEqual(window.duration, duration)
            let halfway = try XCTUnwrap(window.resetsAt).addingTimeInterval(-duration / 2)
            XCTAssertEqual(try XCTUnwrap(window.usagePace(now: halfway)).percentagePoints, -20, accuracy: 0.001)
        }
        for key in ["total", "custom"] {
            XCTAssertNil(quota(key).window?.usagePace(now: now))
        }
        XCTAssertNil(quota("weekly", kind: "balance").window?.usagePace(now: now))
        XCTAssertNil(quota("weekly", unlimited: true).window?.usagePace(now: now))
    }

    func testLinkedQuotasSortByPeriodAndMergeIdenticalKimiMonths() throws {
        let keys = ["custom", "kimi_month_code", "kimi_month_total", "weekly", "five_hour"]
        let merged = try snapshot(quotas: keys.map { quota($0) })
        XCTAssertEqual(merged.windows.map(\.id), ["five_hour", "weekly", "kimi_month_total", "custom"])
        XCTAssertEqual(merged.headline?.id, "five_hour")
        // 原始额度保持不变，供每日预算和耗尽判断使用。
        XCTAssertEqual(merged.linked?.provider.quotas.map(\.key), keys)
        XCTAssertEqual(CodeSwitchTableQuota.items(merged).map { $0.window?.id }, merged.windows.map(\.id))

        let distinct = try snapshot(quotas: [quota("kimi_month_code", total: 60), quota("kimi_month_total")])
        XCTAssertEqual(distinct.windows.map(\.id), ["kimi_month_total", "kimi_month_code"])
        XCTAssertEqual(distinct.windows.map(\.label), [L10n.t("Monthly limit"), L10n.t("Monthly code limit")])
        XCTAssertEqual(try snapshot(quotas: [quota("kimi_month_total"), quota("weekly")]).secondaryWindow?.id,
                       "kimi_month_total")
    }

    func testMonthlyDurationUsesPeriodStartOrRenewalDate() throws {
        func monthly(_ reset: String, start: String? = nil) -> CodeSwitchQuota {
            CodeSwitchQuota(key: "kimi_month_total", label: nil, used: 30, total: 100, unlimited: nil,
                            nextReset: reset, active: true, valueMode: "count", unit: "%", extra: nil,
                            invalidMessage: nil, displayKind: "progress", periodStart: start)
        }
        let day = 86_400.0
        XCTAssertEqual(monthly("2026-09-12T00:00:00Z").duration, 31 * day)
        XCTAssertEqual(monthly("2026-03-15T00:00:00+08:00").duration, 28 * day)
        // 2 月月末可能由 29、30 或 31 日截断而来，无法确定周期。
        XCTAssertNil(monthly("2026-02-28T00:00:00Z").duration)
        XCTAssertEqual(monthly("2026-02-28T00:00:00Z", start: "2026-01-31T00:00:00Z").duration, 28 * day)
        XCTAssertNil(monthly("invalid").duration)
    }

    func testNativeSecondaryRingFallsBackWhenWeeklyIsHeadline() {
        let snapshot = ProviderSnapshot(id: "native", displayName: "Native", glyph: .claude,
            fidelity: .official, status: .ok, windows: [
                LimitWindow(id: "weekly", label: "Weekly", usedFraction: 0.3, duration: 604800),
                LimitWindow(id: "monthly", label: "Monthly", usedFraction: 0.6, duration: 2592000)
            ], headlineID: "weekly", weeklyID: "weekly")
        XCTAssertEqual(snapshot.secondaryWindow?.id, "monthly")
    }

    func testRingDescriptionsIdentifyBothPeriodsAndRespectVisibility() throws {
        let snapshot = try snapshot(quotas: [quota("weekly"), quota("monthly")])
        let outer = ProviderCell(snapshot: snapshot, weeklyRing: .outside)
        let description = try XCTUnwrap(outer.quotaRingText)
        XCTAssertTrue(description.contains(L10n.t("Main ring")))
        XCTAssertTrue(description.contains(L10n.t("Outer ring")))
        XCTAssertTrue(description.contains(L10n.t("Weekly")))
        XCTAssertTrue(description.contains(L10n.t("Monthly")))
        XCTAssertTrue(outer.accessibilityText.contains(description))
        XCTAssertNil(ProviderCell(snapshot: snapshot, weeklyRing: .off).quotaRingText)
        XCTAssertNotNil(ProviderCell(snapshot: snapshot, weeklyRing: .inside).quotaRingText)
        let working = ActivitySummary(state: .working)
        XCTAssertNil(ProviderCell(snapshot: snapshot, activity: working, weeklyRing: .inside).quotaRingText)
        XCTAssertNotNil(ProviderCell(snapshot: snapshot, activity: working, weeklyRing: .outside).quotaRingText)
    }

    func testLinkedTooltipRespectsUsagePacePreference() throws {
        let snapshot = try snapshot(quotas: [quota("weekly")])
        let window = try XCTUnwrap(snapshot.headline)
        let testNow = try XCTUnwrap(window.resetsAt).addingTimeInterval(-604800)
        XCTAssertTrue(try XCTUnwrap(window.usagePace(now: testNow)).isDeficit)
        let domain = "CodeSwitchPaceTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        func deficitPixels(pace: Bool) throws -> Int {
            defaults.set(pace, forKey: Preferences.showUsagePaceKey)
            // 原生滚动区由 AppKit 绘制；避免 ImageRenderer 漏掉额度行。
            let host = NSHostingView(rootView: TooltipCard(snapshot: snapshot, now: testNow)
                .defaultAppStorage(defaults)
                .environment(\.colorScheme, .dark)
                .environment(\.codenotchReduceTransparency, true))
            host.frame = NSRect(origin: .zero, size: host.fittingSize)
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let orange = try XCTUnwrap(NSColor(Color.orange).usingColorSpace(.deviceRGB))
            var count = 0
            for x in 0..<bitmap.pixelsWide {
                for y in 0..<bitmap.pixelsHigh {
                    guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                          color.alphaComponent > 0.5, color.saturationComponent > 0.5 else { continue }
                    let hueDistance = abs(color.hueComponent - orange.hueComponent)
                    if min(hueDistance, 1 - hueDistance) < 0.04 { count += 1 }
                }
            }
            return count
        }
        let withoutPace = try deficitPixels(pace: false)
        XCTAssertGreaterThan(try deficitPixels(pace: true), withoutPace,
                             "Enabling pace must display the orange deficit text inside the scroll view")
        XCTAssertEqual(try deficitPixels(pace: false), withoutPace)
    }

    func testBrandIconAliasesAndPathValidation() {
        XCTAssertEqual(CodeSwitchIcon.resourceKey("DeepSeek"), "deepseek-color")
        XCTAssertEqual(CodeSwitchIcon.resourceKey("kimi"), "kimi-color")
        XCTAssertEqual(CodeSwitchIcon.resourceKey("volcengine"), "doubao-color")
        XCTAssertNil(CodeSwitchIcon.resourceKey("../../secret"))
        XCTAssertNil(CodeSwitchIcon.resourceKey(""))
    }

    func testKimiAppearanceVariantsRemainColoredAndUseSeparateCacheEntries() throws {
        XCTAssertTrue(CodeSwitchIcon.isKimi("code-switch: KIMI "))
        XCTAssertFalse(CodeSwitchIcon.isKimi("kimi"))
        XCTAssertFalse(CodeSwitchIcon.isKimi("code-switch:openai"))
        let dark = try XCTUnwrap(CodeSwitchIcon.image("code-switch:kimi"))
        let light = try XCTUnwrap(CodeSwitchIcon.image("code-switch:kimi", useLightVariant: true))
        XCTAssertFalse(dark.isTemplate)
        XCTAssertFalse(light.isTemplate)
        XCTAssertFalse(dark === light)
        XCTAssertEqual(dark.size, light.size)
        XCTAssertTrue(dark === CodeSwitchIcon.image("code-switch:kimi"))
    }

    func testLibraryVariantsLoadAndSelectionRoundTrips() throws {
        let names = CodeSwitchIcon.libraryIconNames()
        XCTAssertTrue(names.contains("openai"))
        XCTAssertTrue(names.contains("claude-color"))
        for name in names {
            XCTAssertNotNil(CodeSwitchIcon.image(CodeSwitchIcon.libraryPrefix + name), name)
        }
        XCTAssertTrue(try XCTUnwrap(CodeSwitchIcon.image("lobe:claude")).isTemplate)
        XCTAssertFalse(try XCTUnwrap(CodeSwitchIcon.image("lobe:claude-color")).isTemplate)
        XCTAssertNil(CodeSwitchIcon.image("lobe:../openai"))
        let selected = ProviderIcon(kind: .brand, value: "lobe:openai")
        XCTAssertEqual(try JSONDecoder().decode(ProviderIcon.self, from: JSONEncoder().encode(selected)), selected)
    }

    func testBrandRenderingPreservesTemplatesAndKimiColorStates() throws {
        for (value, stale) in [("code-switch:openai", false), ("lobe:openai", false),
                               ("lobe:kimi-color", false), ("lobe:kimi-color", true)] {
            let view = QueryIconView(icon: ProviderIcon(kind: .brand, value: value), fallback: .third,
                                     size: 64, isStale: stale, onDarkBackground: true)
                .foregroundStyle(.white).background(Color.black)
            let renderer = ImageRenderer(content: view)
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            var visible = 0
            var colored = 0
            for y in 0..<bitmap.pixelsHigh {
                for x in 0..<bitmap.pixelsWide {
                    let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                    if pixel.redComponent > 0.2 || pixel.greenComponent > 0.2 || pixel.blueComponent > 0.2 { visible += 1 }
                    if pixel.blueComponent - pixel.redComponent > 0.2 { colored += 1 }
                }
            }
            XCTAssertGreaterThan(visible, 100, value)
            if CodeSwitchIcon.isKimi(value) && !stale { XCTAssertGreaterThan(colored, 0) }
            else { XCTAssertEqual(colored, 0) }
        }
    }

    func testFixedPaletteIconsWithoutColorSuffixKeepTheirColors() throws {
        for name in ["lobehub"] {
            let image = try XCTUnwrap(CodeSwitchIcon.image("lobe:" + name))
            XCTAssertFalse(image.isTemplate, name)
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation)))
            var palettePixels = 0
            for y in 0..<bitmap.pixelsHigh {
                for x in 0..<bitmap.pixelsWide {
                    let pixel = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                    guard pixel.alphaComponent > 0.99 else { continue }
                    let components = [pixel.redComponent, pixel.greenComponent, pixel.blueComponent]
                    let chroma = components.max()! - components.min()!
                    if name == "lobehub" ? (pixel.redComponent > 0.1 && pixel.redComponent < 0.9) : chroma > 0.15 {
                        palettePixels += 1
                    }
                }
            }
            XCTAssertGreaterThan(palettePixels, 50, name)
        }
        XCTAssertTrue(try XCTUnwrap(CodeSwitchIcon.image("lobe:openai")).isTemplate)
        for name in ["rwkv", "crusoe", "cogvideo", "cogview"] {
            XCTAssertTrue(try XCTUnwrap(CodeSwitchIcon.image("lobe:" + name)).isTemplate)
        }
    }

    func testBrandSearchHandlesWordsCaseAndLegacySelections() {
        let matches = BrandIconOption.matching("  CLAUDE color  ")
        XCTAssertTrue(matches.contains { $0.id == "lobe:claude-color" })
        XCTAssertFalse(matches.contains { $0.id == "lobe:claude" })
        XCTAssertTrue(BrandIconOption.matching("codex").contains { $0.id == "openai" })
        XCTAssertEqual(BrandIconOption.matching("  ").count, BrandIconOption.all.count)
        XCTAssertTrue(BrandIconOption.matching("no-such-brand-xyz").isEmpty)
        XCTAssertEqual(Set(BrandIconOption.all.map(\.id)).count, BrandIconOption.all.count)
    }

    func testStalledHeartbeatHidesEvenWhenSameFileIsReadRepeatedly() throws {
        var state = CodeSwitchSnapshotState()
        let snapshot = try fixture()
        state.accept(snapshot, now: now)
        state.accept(snapshot, now: now.addingTimeInterval(2))
        XCTAssertEqual(state.snapshots.count, 1)
        state.accept(snapshot, now: now.addingTimeInterval(3.1))
        XCTAssertTrue(state.snapshots.isEmpty)
        state.accept(try fixture(sequence: 2, heartbeat: now.addingTimeInterval(4)), now: now.addingTimeInterval(4))
        XCTAssertEqual(state.snapshots.count, 1)
    }

    func testOldSessionAndOutOfOrderResultsCannotReplaceNewSupplier() throws {
        var state = CodeSwitchSnapshotState()
        state.accept(try fixture(sequence: 2), now: now)
        state.accept(try fixture(sequence: 1, id: "old"), now: now)
        XCTAssertTrue(state.snapshots[0].id.hasSuffix(":42"))
        state.accept(try fixture(session: "two", id: "new"), now: now)
        state.accept(try fixture(sequence: 99, id: "old"), now: now)
        XCTAssertTrue(state.snapshots[0].id.hasSuffix(":new"))
        state.accept(try fixture(session: "three", version: 2), now: now.addingTimeInterval(4))
        XCTAssertTrue(state.snapshots.isEmpty)
    }

    func testAtomicReplacementCorruptionAndDeletion() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("snapshot.json")
        let bridge = CodeSwitchBridge(file: file)
        defer { bridge.stop() }
        await bridge.poll(now: now)
        XCTAssertTrue(bridge.snapshots.isEmpty)
        try JSONEncoder().encode(fixture()).write(to: file, options: .atomic)
        await bridge.poll(now: now)
        XCTAssertEqual(bridge.snapshots.count, 1)
        try Data("broken".utf8).write(to: file, options: .atomic)
        await bridge.poll(now: now.addingTimeInterval(1))
        XCTAssertEqual(bridge.snapshots.count, 1)
        await bridge.poll(now: now.addingTimeInterval(4))
        XCTAssertTrue(bridge.snapshots.isEmpty)
        try JSONEncoder().encode(fixture(sequence: 2, heartbeat: now.addingTimeInterval(5))).write(to: file, options: .atomic)
        await bridge.poll(now: now.addingTimeInterval(5))
        XCTAssertEqual(bridge.snapshots.count, 1)
        try FileManager.default.removeItem(at: file)
        await bridge.poll(now: now.addingTimeInterval(5))
        XCTAssertTrue(bridge.snapshots.isEmpty)
    }

    func testOriginalProvidersStayFirstAndHoverFollowsIdentity() throws {
        let model = NotchViewModel()
        let local = ProviderSnapshot(id: "local", displayName: "Local", glyph: .claude, fidelity: .official, status: .ok, windows: [])
        let source = try fixture()
        let linked = source.platforms[0].providers[0].snapshot(platform: source.platforms[0])
        model.replaceSnapshots([local, linked])
        model.hoveredIndex = 1
        model.replaceSnapshots([local, localWithID("second"), linked])
        XCTAssertEqual(model.hoveredIndex, 2)
        XCTAssertEqual(model.snapshots.first?.id, "local")
        XCTAssertEqual(model.activity(for: linked.id)?.state, .working)
        model.replaceSnapshots([local])
        XCTAssertNil(model.hoveredIndex)
        XCTAssertEqual(model.visibleStart, 0)
    }

    private func localWithID(_ id: String) -> ProviderSnapshot {
        ProviderSnapshot(id: id, displayName: id, glyph: .claude, fidelity: .official, status: .ok, windows: [])
    }
}
