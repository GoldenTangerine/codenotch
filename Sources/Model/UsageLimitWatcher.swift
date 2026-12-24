/**
 @name: 上游同步 · UsageLimitWatcher
 @Descripttion: 保留上游功能实现并兼容本地扩展。
 @version: 1.0.0
 @Author: sm
 @Date: 2026-09-14 09:43:04
 @LastEditTime: 2026-09-14 09:43:04
 @FilePath: Sources/Model/UsageLimitWatcher.swift
 */
import Foundation

/// Watches store snapshots and detects when a provider's session or weekly
/// limit reaches 100% (exhausted) or becomes blocked.
@MainActor
final class UsageLimitWatcher {
    private struct TrackedLimit {
        var windowID: String?
        var isExhausted: Bool = false
        var resetsAt: Date?
        var fraction: Double = 0
    }

    private struct ProviderLimitState {
        var session: TrackedLimit = TrackedLimit()
        var weekly: TrackedLimit = TrackedLimit()
    }

    private var states: [String: ProviderLimitState] = [:]
    private var linkedStates: [String: [String: TrackedLimit]] = [:]
    private let isMuted: (String) -> Bool
    private let deliver: (UsageAlertEvent) -> Void

    init(
        isMuted: @escaping (String) -> Bool = { _ in false },
        deliver: @escaping (UsageAlertEvent) -> Void = { _ in }
    ) {
        self.isMuted = isMuted
        self.deliver = deliver
    }

    func observe(_ snapshots: [ProviderSnapshot]) {
        for snapshot in snapshots {
            observe(snapshot)
        }
    }

    private func observe(_ snapshot: ProviderSnapshot) {
        if snapshot.linked != nil {
            observeLinked(snapshot)
            return
        }
        var state = states[snapshot.id] ?? ProviderLimitState()
        let isFirstObservation = states[snapshot.id] == nil

        // 1. Session limit (headline window)
        if let headline = snapshot.headline, let fraction = snapshot.usedFraction {
            let changedWindow = state.session.windowID != headline.id
            if changedWindow { state.session = TrackedLimit(windowID: headline.id) }
            // A block the spent week attached is the weekly alert's news, not
            // the session's: counting it here would fire a session card
            // claiming the session itself spent while it still shows room.
            let blockedBeyondWeekly = snapshot.block.map { !$0.isWeeklyExhaustion } ?? false
            // A headline with a band override has already said whether it
            // is spent, and its fraction is not a share used: a custom
            // endpoint showing what is left stores the remaining share there.
            // Read as a share used, a refilled budget announced "limit
            // reached" and a budget spent to nothing never did. The re-arm
            // follows the same rule, or a spent budget (fraction 0) would be
            // announced again on every refresh.
            let isExhausted = snapshot.headlineIsSpent || blockedBeyondWeekly
            let hasRoomAgain = headline.bandOverride.map { $0 != .exhausted } ?? (fraction < 0.95)

            let dateRolledOver = headline.resetsAt != nil
                && state.session.resetsAt != nil
                && headline.resetsAt != state.session.resetsAt
                && headline.resetsAt! > state.session.resetsAt!

            if !blockedBeyondWeekly && (dateRolledOver || hasRoomAgain) {
                state.session.isExhausted = false
            }

            if isExhausted && !state.session.isExhausted && !isFirstObservation && !changedWindow && !isMuted(snapshot.id) {
                state.session.isExhausted = true
                deliver(UsageAlertEvent(
                    kind: .sessionLimitReached,
                    providerID: snapshot.id,
                    providerName: snapshot.displayName,
                    windowLabel: headline.label,
                    glyph: snapshot.glyph,
                    previousFraction: state.session.fraction,
                    currentFraction: fraction,
                    resetsAt: headline.resetsAt
                ))
            } else if (isFirstObservation || changedWindow) && isExhausted {
                state.session.isExhausted = true
            }

            state.session.fraction = fraction
            state.session.resetsAt = headline.resetsAt
        }

        // 2. Weekly limit (secondary window)
        if let weekly = snapshot.weeklyWindow, let weeklyFraction = snapshot.weeklyFraction {
            let changedWindow = state.weekly.windowID != weekly.id
            if changedWindow { state.weekly = TrackedLimit(windowID: weekly.id) }
            let isWeeklyExhausted = weeklyFraction >= 1.0

            let dateRolledOver = weekly.resetsAt != nil
                && state.weekly.resetsAt != nil
                && weekly.resetsAt != state.weekly.resetsAt
                && weekly.resetsAt! > state.weekly.resetsAt!

            if dateRolledOver || weeklyFraction < 0.95 {
                state.weekly.isExhausted = false
            }

            if isWeeklyExhausted && !state.weekly.isExhausted && !isFirstObservation && !changedWindow && !isMuted(snapshot.id) {
                state.weekly.isExhausted = true
                deliver(UsageAlertEvent(
                    kind: .weeklyLimitReached,
                    providerID: snapshot.id,
                    providerName: snapshot.displayName,
                    windowLabel: weekly.label,
                    glyph: snapshot.glyph,
                    previousFraction: state.weekly.fraction,
                    currentFraction: weeklyFraction,
                    resetsAt: weekly.resetsAt
                ))
            } else if (isFirstObservation || changedWindow) && isWeeklyExhausted {
                state.weekly.isExhausted = true
            }

            state.weekly.fraction = weeklyFraction
            state.weekly.resetsAt = weekly.resetsAt
        }

        states[snapshot.id] = state
    }

    private func observeLinked(_ snapshot: ProviderSnapshot) {
        var states = linkedStates[snapshot.id] ?? [:]
        for window in snapshot.linkedAlertWindows {
            guard let fraction = window.usedFraction else { continue }
            let previous = states[window.id]
            var state = previous ?? TrackedLimit(windowID: window.id)
            let blocked = window.id == snapshot.headlineID && snapshot.block != nil
            let rolled = window.resetsAt.map { next in state.resetsAt.map { next > $0 } ?? false } ?? false
            if !blocked && (rolled || fraction < 0.95) { state.isExhausted = false }
            let exhausted = fraction >= 1 || blocked
            if exhausted && !state.isExhausted && previous != nil && !isMuted(snapshot.id) {
                deliver(UsageAlertEvent(kind: window.id == "weekly" ? .weeklyLimitReached : .sessionLimitReached,
                    providerID: snapshot.id, providerName: snapshot.displayName, windowLabel: window.label,
                    glyph: snapshot.glyph, previousFraction: state.fraction, currentFraction: fraction,
                    resetsAt: window.resetsAt, windowID: window.id))
            }
            // 静音期间的耗尽也记入状态，取消静音后不补发旧通知。
            if exhausted { state.isExhausted = true }
            state.fraction = fraction
            state.resetsAt = window.resetsAt
            states[window.id] = state
        }
        linkedStates[snapshot.id] = states
    }
}
