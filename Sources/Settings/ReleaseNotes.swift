/**
 @name: 应用内更新记录
 @Descripttion: 提供各版本首次启动时展示的更新内容。
 @version: 1.0.0
 @Author: sm
 @Date: 2026-09-08 14:34:20
 @LastEditTime: 2026-09-08 14:34:20
 @FilePath: Sources/Settings/ReleaseNotes.swift
 */
import Foundation

/// What one release changed, in the app's own words.
struct ReleaseNote: Equatable {
    /// Matched against `CFBundleShortVersionString`, so it has to be exactly
    /// the string `MARKETING_VERSION` is set to.
    let version: String
    /// One line under the title. What this release is *about*.
    let headline: String
    let changes: [Change]

    /// A title carries the change; the detail is optional, so a small fix can
    /// be a single line rather than a line padded out to match its neighbours.
    struct Change: Equatable {
        let title: String
        let detail: String

        init(title: String, detail: String = "") {
            self.title = title
            self.detail = detail
        }
    }
}

/// The release history the app ships with.
///
/// Written here rather than fetched from the appcast: it has to be there on a
/// first launch with no network, and it belongs to the build it describes.
/// Bumping `MARKETING_VERSION` without adding an entry is caught by
/// `testTheCurrentVersionHasANote`.
enum ReleaseNotes {
    private static var local: [ReleaseNote] { [
        ReleaseNote(
            version: "1.29.1",
            headline: L10n.t("Smoother folding"),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("The notch folds straight to your set height"),
                    detail: L10n.t("It no longer shrinks past that height for a moment and springs back.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.29.0",
            headline: L10n.t("Codedock, tasks and more providers"),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Talk to Claude Code from beside the Dock"),
                    detail: L10n.t("Codedock shows a session's status and history, answers its questions and sends messages. Turn it on in Settings.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("A Tasks ring and a focus timer"),
                    detail: L10n.t("Today's tasks from Things 3, Reminders or Todoist, with focus time kept per project. Off by default.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("More providers and accounts"),
                    detail: L10n.t("Droid, Mistral, Venice, Qwen.ai and MiMo join the list, off by default. Add or rescan accounts in Settings without restarting.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("More ways to read the rings"),
                    detail: L10n.t("Lead with the fullest limit, see usage pace on the ring, change the font size, or keep the notch open while a session is active.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.25.3",
            headline: L10n.t("Clearer Kimi monthly quotas from Code Switch R"),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Linked quotas are named and sorted by period"),
                    detail: L10n.t("Matching Kimi monthly limits are merged, and monthly quotas now show usage pace.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.25.2",
            headline: L10n.t("Choose a ring style for balances and spending"),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Amounts use a thick full ring by default"),
                    detail: L10n.t("Choose solid and dashed outer rings under Amount ring style in Appearance settings.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.25.1",
            headline: L10n.t("Balance rings get a thin brand-colour circle"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Balance and spend readings draw a faint full ring instead of an empty grey track"))
            ]
        ),
        ReleaseNote(
            version: "1.25.0",
            headline: L10n.t("Upstream 1.25, a menu bar that does more"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Provider cards in the menu, a click action, usage bars and a pulse on working providers")),
                ReleaseNote.Change(title: L10n.t("Order rings by burn deficit or soonest expiry, and fold when a window covers the notch")),
                ReleaseNote.Change(title: L10n.t("Plan ceilings and an adjustable warning threshold")),
                ReleaseNote.Change(title: L10n.t("Add Higgsfield, Krea, a manual counter and DeepSeek API keys")),
                ReleaseNote.Change(title: L10n.t("Dragging Code Switch R providers reorders their rings"))
            ]
        ),
        ReleaseNote(
            version: "1.23.5",
            headline: L10n.t("Limit-reached alerts follow their switches"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Turning off limit-reached alerts also silences the 100% threshold alert")),
                ReleaseNote.Change(title: L10n.t("A spent limit shows a single card instead of two"))
            ]
        ),
        ReleaseNote(
            version: "1.23.4",
            headline: L10n.t("Show when Code Switch R quota data was fetched"),
            changes: [
                ReleaseNote.Change(title: L10n.t("The linked tooltip shows how long ago its quota data was fetched")),
                ReleaseNote.Change(title: L10n.t("Passive quotas use their latest sample time instead of the polling time"))
            ]
        ),
        ReleaseNote(
            version: "1.23.3",
            headline: L10n.t("Show reset 5-hour passive windows as waiting"),
            changes: [
                ReleaseNote.Change(title: L10n.t("A reset 5-hour window shows 0% with no countdown until the next request starts it")),
                ReleaseNote.Change(title: L10n.t("Weekly windows still move to the next reset as a local estimate"))
            ]
        ),
        ReleaseNote(
            version: "1.23.2",
            headline: L10n.t("Mark stale Code Switch R passive quota readings"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Passive quotas not sampled for over 5 minutes keep their reading and show when they were sampled")),
                ReleaseNote.Change(title: L10n.t("After a reset passes with no new request, the countdown moves to the next window as a local estimate")),
                ReleaseNote.Change(title: L10n.t("Estimated readings are dimmed and no longer count toward daily budgets or quota state"))
            ]
        ),
        ReleaseNote(
            version: "1.23.1",
            headline: L10n.t("Choose daily estimates or original quotas"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Turn off Show daily estimate under Independent inner ring to restore original account quotas")),
                ReleaseNote.Change(title: L10n.t("Keep ring sizes and outer ring styles while emphasizing the innermost quota ring")),
                ReleaseNote.Change(title: L10n.t("Daily estimates remain in the hover card and alerts keep their existing rules")),
                ReleaseNote.Change(title: L10n.t("Keep actual remaining quota readable when Claude daily pace is exhausted"))
            ]
        ),
        ReleaseNote(
            version: "1.23.0",
            headline: L10n.t("Upstream 1.23, remaining mode and a Dock style"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Show what is left instead of used, shut both rings when a window is spent, and auto-order or hide spent accounts on this Mac")),
                ReleaseNote.Change(title: L10n.t("Add a Dock style that floats the notch as glass on the left, right and bottom edges")),
                ReleaseNote.Change(title: L10n.t("Add oMLX, Muse, Grok Bot and Claude or Codex accounts on servers over SSH")),
                ReleaseNote.Change(title: L10n.t("Show OpenCode activity on custom endpoints and an optional breathing working indicator")),
                ReleaseNote.Change(title: L10n.t("Merge concurrent Claude requests within your query interval, and fold the Windows notch for full-screen apps"))
            ]
        ),
        ReleaseNote(
            version: "1.22.4",
            headline: L10n.t("Gear clear of the notch, dragging follows the pointer"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Move the hovered gear clear of the bar beside a hardware notch")),
                ReleaseNote.Change(title: L10n.t("Dragging keeps the notch under the pointer on the nearest edge"))
            ]
        ),
        ReleaseNote(
            version: "1.22.3",
            headline: L10n.t("Settings arc reads as an arc beside the hardware notch"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Scale the settings arc with the smaller flare instead of squeezing it into a dot")),
                ReleaseNote.Change(title: L10n.t("Keep the gear button full size while its arc scales"))
            ]
        ),
        ReleaseNote(
            version: "1.22.2",
            headline: L10n.t("Settings arc follows the flare at the top"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Keep the settings arc on the flare at the screen edge instead of below the hardware notch")),
                ReleaseNote.Change(title: L10n.t("Size the settings arc to the flare actually drawn beside a hardware notch"))
            ]
        ),
        ReleaseNote(
            version: "1.22.1",
            headline: L10n.t("Settings arc back in place at the top"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Tuck the settings arc back into the notch's far flare on Macs with a hardware notch"))
            ]
        ),
        ReleaseNote(
            version: "1.22.0",
            headline: L10n.t("Upstream 1.22, native costs and a liquid notch"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Add Qoder, Command Code accounts, Anthropic and Gemini endpoints and llama.cpp metrics from upstream 1.22")),
                ReleaseNote.Change(title: L10n.t("Estimate native Claude and Codex costs for confirmed accounts while keeping Code Switch R statistics")),
                ReleaseNote.Change(title: L10n.t("Refresh on hover and when a task ends, with reset countdowns in seconds")),
                ReleaseNote.Change(title: L10n.t("Drag the notch along the screen edge with a liquid animation; the wing layout stays off by default")),
                ReleaseNote.Change(title: L10n.t("Show available updates in the notch and check for updates on Windows"))
            ]
        ),
        ReleaseNote(
            version: "1.6.62",
            headline: L10n.t("Quota bars in expanded details"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Restore quota progress bars in Code Switch R details while keeping list summaries text-only")),
                ReleaseNote.Change(title: L10n.t("Keep actual percentages, status colors and reset times in expanded quotas"))
            ]
        ),
        ReleaseNote(
            version: "1.6.61",
            headline: L10n.t("Compact account and provider lists"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Keep quota values, robots and appearance controls together, with details last")),
                ReleaseNote.Change(title: L10n.t("Replace quota bars with text and keep percentages readable")),
                ReleaseNote.Change(title: L10n.t("Keep refresh and access warnings visible beside saved readings")),
                ReleaseNote.Change(title: L10n.t("Reduce repeated snapshot lookups and formatting while preserving shared animation clocks"))
            ]
        ),
        ReleaseNote(
            version: "1.6.57",
            headline: L10n.t("Active providers beside the hardware notch"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Rotate provider robots or icons and show the active provider count while collapsed")),
                ReleaseNote.Change(title: L10n.t("Adjust and save the width on each side of the notch")),
                ReleaseNote.Change(title: L10n.t("Resume robot animations between rotations and release finished providers from memory")),
                ReleaseNote.Change(title: L10n.t("Keep active calls counted after a session completes and make both side indicators respond to hover")),
                ReleaseNote.Change(title: L10n.t("Reuse activity calculations and reduce unnecessary interface updates"))
            ]
        ),
        ReleaseNote(
            version: "1.6.52",
            headline: L10n.t("Complete robot routines and reliable sleep"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Play all eight personalities' routines in order and keep work ribbons out of idle actions")),
                ReleaseNote.Change(title: L10n.t("Sleep without quota readings or after 20 minutes of inactivity")),
                ReleaseNote.Change(title: L10n.t("Track CLI, local model and Code Switch R activity together")),
                ReleaseNote.Change(title: L10n.t("Keep sleep states current with reduced motion and after restoring hidden views")),
                ReleaseNote.Change(title: L10n.t("Preserve complete eyes during animation and brighten Kimi's default blue")),
                ReleaseNote.Change(title: L10n.t("Reduce repeated animation calculations and unnecessary idle updates"))
            ]
        ),
        ReleaseNote(
            version: "1.6.51",
            headline: L10n.t("Smoother robot gaze and clearer expressions"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Look inward on the left and right edges, and forward at the top and bottom")),
                ReleaseNote.Change(title: L10n.t("Turn smoothly between edges and follow the pointer across the capsule center")),
                ReleaseNote.Change(title: L10n.t("Keep both eyes inside the face and prevent overlapping expressions")),
                ReleaseNote.Change(title: L10n.t("Improve reduced-motion gaze and reuse capsule hit regions")),
                ReleaseNote.Change(title: L10n.t("Clarify Chinese robot settings"))
            ]
        ),
        ReleaseNote(
            version: "1.6.49",
            headline: L10n.t("Less background work and more reliable usage readings"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Reduce repeated activity reads and fullscreen checks")),
                ReleaseNote.Change(title: L10n.t("Recover Codex readings after temporary database locks")),
                ReleaseNote.Change(title: L10n.t("Clarify Claude access requests and unavailable usage limits")),
                ReleaseNote.Change(title: L10n.t("Improve Ghostty tab focus, Kiro output parsing and Grok sign-in checks")),
                ReleaseNote.Change(title: L10n.t("Hide empty Codex reset details and correct translated formats"))
            ]
        ),
        ReleaseNote(
            version: "1.6.48",
            headline: L10n.t("Hover delay"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Set hover delay from 0.00 to 1.00 seconds in 0.05-second steps")),
                ReleaseNote.Change(title: L10n.t("Leaving cancels the delay; data refreshes preserve continuous hovering"))
            ]
        ),
        ReleaseNote(
            version: "1.6.44",
            headline: L10n.t("More appearance options and smoother activity tracking"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Add dark glass, adjustable usage colors and dashed secondary rings")),
                ReleaseNote.Change(title: L10n.t("Support Ukrainian and reduce idle activity monitoring")),
                ReleaseNote.Change(title: L10n.t("Prevent false completion notifications when reconnecting accounts")),
                ReleaseNote.Change(title: L10n.t("Keep multiple accounts, Code Switch R and independent inner rings"))
            ]
        ),
        ReleaseNote(
            version: "1.6.43",
            headline: L10n.t("Top avoidance height"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Automatically expand the capsule while adjusting height or ring spacing")),
                ReleaseNote.Change(title: L10n.t("Keep the preview open while dragging and for 1.2 seconds after release or reset"))
            ]
        ),
        ReleaseNote(
            version: "1.6.42",
            headline: L10n.t("Top avoidance height"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Keep content below the hardware notch at smaller sizes")),
                ReleaseNote.Change(title: L10n.t("Calibrate top avoidance and adjust ring spacing on every edge")),
                ReleaseNote.Change(title: L10n.t("Improve slider accessibility and combine window updates while dragging"))
            ]
        ),
        ReleaseNote(
            version: "1.6.41",
            headline: L10n.t("Independent inner ring"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Space all three rings evenly between their edges")),
                ReleaseNote.Change(title: L10n.t("Use the same middle layer for two rings without changing line widths"))
            ]
        ),
        ReleaseNote(
            version: "1.6.40",
            headline: L10n.t("Independent inner ring"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Bring two rings closer while keeping the daily budget inside")),
                ReleaseNote.Change(title: L10n.t("Keep three-ring positions and provider spacing unchanged"))
            ]
        ),
        ReleaseNote(
            version: "1.6.39",
            headline: L10n.t("Daily budget"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Use today's reported cost when daily quota usage is unavailable")),
                ReleaseNote.Change(title: L10n.t("Keep recorded daily use when statistics are temporarily unavailable")),
                ReleaseNote.Change(title: L10n.t("Stop reusing known old costs after a day or time zone change"))
            ]
        ),
        ReleaseNote(
            version: "1.6.38",
            headline: L10n.t("Daily budget"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Estimate daily availability from remaining quota and reset time")),
                ReleaseNote.Change(title: L10n.t("Track daily use across restarts and show available amounts in the tooltip")),
                ReleaseNote.Change(title: L10n.t("Keep all provider rings the same size with a stronger inner ring")),
                ReleaseNote.Change(title: L10n.t("Preserve daily readings during refresh and support unlimited daily counters"))
            ]
        ),
        ReleaseNote(
            version: "1.6.37",
            headline: L10n.t("Independent inner ring"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Keep quota rings and add daily pace or period ratio inside")),
                ReleaseNote.Change(title: L10n.t("Show the innermost reading below the ring")),
                ReleaseNote.Change(title: L10n.t("Keep full details on screen and preserve missing Claude session readings"))
            ]
        ),
        ReleaseNote(
            version: "1.6.36",
            headline: L10n.t("Code Switch R period ratio rings"),
            changes: [
                ReleaseNote.Change(title: L10n.t("Optionally show daily use against weekly limits and weekly use against monthly limits")),
                ReleaseNote.Change(title: L10n.t("Get alerts for each linked quota using its actual limit")),
                ReleaseNote.Change(title: L10n.t("Handle invalid quota values safely and reduce repeated ring calculations"))
            ]
        ),
        ReleaseNote(
            version: "1.6.35",
            headline: L10n.t("MiniMax plans and upstream updates with Code Switch R preserved."),
            changes: [
                ReleaseNote.Change(title: L10n.t("Read MiniMax plans using a saved key, Cookie or in-app sign-in")),
                ReleaseNote.Change(title: L10n.t("Switch MiniMax regions without reusing old readings or rate limits")),
                ReleaseNote.Change(title: L10n.t("Update Kiro while keeping Code Switch R sessions and Phone Link")),
                ReleaseNote.Change(title: L10n.t("Show Codex extra limits, Claude daily pace and DeepSeek pricing")),
                ReleaseNote.Change(title: L10n.t("Refresh limit alerts promptly and choose when to fold for full-screen apps"))
            ]
        ),
        ReleaseNote(
            version: "1.6.33",
            headline: L10n.t("Reliable background activity and complete German elapsed times."),
            changes: [
                ReleaseNote.Change(title: L10n.t("Keep Codex profile activity isolated during background polling")),
                ReleaseNote.Change(title: L10n.t("Show German elapsed times correctly for minutes and hours")),
                ReleaseNote.Change(title: L10n.t("Includes the provider, alert and Code Switch R improvements from 1.6.32"))
            ]
        ),
        ReleaseNote(
            version: "1.6.32",
            headline: L10n.t("More providers and reliable alerts, with Code Switch R integration preserved."),
            changes: [
                ReleaseNote.Change(title: L10n.t("Add Kimi, Kiro and phone link; new Kimi and Kiro accounts start disabled")),
                ReleaseNote.Change(title: L10n.t("Get quota reset and limit alerts, plus Claude daily pace for multiple accounts")),
                ReleaseNote.Change(title: L10n.t("Keep hooks as the default for Codex completion, with optional background log detection")),
                ReleaseNote.Change(title: L10n.t("Preserve Code Switch R session links, saved account choices and hidden models")),
                ReleaseNote.Change(title: L10n.t("Fix repeated alerts and shared sound volume, while keeping free positioning and independent handles"))
            ]
        ),
        ReleaseNote(
            version: "1.6.31",
            headline: L10n.t("Freely position the capsule with clearer center guides."),
            changes: [
                ReleaseNote.Change(title: L10n.t("Edit position from the menu or move handle, with free placement along every edge")),
                ReleaseNote.Change(title: L10n.t("Drag across displays, release to save, or press Escape to cancel")),
                ReleaseNote.Change(title: L10n.t("Snap to centered guides that stay aligned and visible at every size")),
                ReleaseNote.Change(title: L10n.t("Less repeated layout work while dragging, with side placement clear of the Dock"))
            ]
        ),
        ReleaseNote(
            version: "1.6.30",
            headline: L10n.t("Clearer Code Switch R statistics at a glance."),
            changes: [
                ReleaseNote.Change(title: L10n.t("Highlight numbers while keeping labels, currencies and units distinct")),
                ReleaseNote.Change(title: L10n.t("Aligned details adapt to narrow windows and long quota titles")),
                ReleaseNote.Change(title: L10n.t("Readable quota colors in light and dark appearance, with missing readings kept subtle"))
            ]
        ),
        ReleaseNote(
            version: "1.6.29",
            headline: L10n.t("Independent handles and more precise interaction."),
            changes: [
                ReleaseNote.Change(title: L10n.t("Enable the settings button independently below the move handle in Appearance")),
                ReleaseNote.Change(title: L10n.t("Handle arcs now follow the notch corners accurately")),
                ReleaseNote.Change(title: L10n.t("Settings clicks respond reliably, and transparent gaps let desktop clicks through"))
            ]
        ),
        ReleaseNote(
            version: "1.6.28",
            headline: L10n.t("Independent handles and more precise interaction."),
            changes: [
                ReleaseNote.Change(title: L10n.t("Enable the settings button independently below the move handle in Appearance")),
                ReleaseNote.Change(title: L10n.t("Handle arcs now follow the notch corners accurately")),
                ReleaseNote.Change(title: L10n.t("Settings clicks respond reliably, and transparent gaps let desktop clicks through"))
            ]
        ),
        ReleaseNote(
            version: "1.6.27",
            headline: L10n.t("Optional move handle and more reliable placement."),
            changes: [
                ReleaseNote.Change(title: L10n.t("Enable the move handle in Appearance settings")),
                ReleaseNote.Change(title: L10n.t("The move handle stays clickable when scaled and near screen edges")),
                ReleaseNote.Change(title: L10n.t("Completed refreshes now save readings before returning"))
            ]
        ),
        ReleaseNote(
            version: "1.6.26",
            headline: L10n.t("Optional move handle and more reliable placement."),
            changes: [
                ReleaseNote.Change(title: L10n.t("Enable the move handle in Appearance settings")),
                ReleaseNote.Change(title: L10n.t("The move handle stays clickable when scaled and near screen edges")),
                ReleaseNote.Change(title: L10n.t("Fewer repeated writes when saving provider readings"))
            ]
        ),
        ReleaseNote(
            version: "1.6.25",
            headline: L10n.t("Simpler controls and clearer quota rings."),
            changes: [
                ReleaseNote.Change(title: L10n.t("Open settings and edit position from the right-click menu")),
                ReleaseNote.Change(title: L10n.t("Drag placement now matches the visible bar")),
                ReleaseNote.Change(title: L10n.t("Show another quota period in the secondary ring")),
                ReleaseNote.Change(title: L10n.t("Usage pacing now supports linked 5-hour, daily and weekly quotas"))
            ]
        ),
        ReleaseNote(
            version: "1.6.24",
            headline: L10n.t("Simpler controls and clearer quota rings."),
            changes: [
                ReleaseNote.Change(title: L10n.t("Open settings and edit position from the right-click menu")),
                ReleaseNote.Change(title: L10n.t("Drag placement now matches the visible bar")),
                ReleaseNote.Change(title: L10n.t("Show another quota period in the secondary ring")),
                ReleaseNote.Change(title: L10n.t("Usage pacing now supports linked 5-hour, daily and weekly quotas"))
            ]
        ),
        ReleaseNote(
            version: "1.6.23",
            headline: L10n.t("More providers and clearer usage tracking."),
            changes: [
                ReleaseNote.Change(title: L10n.t("Weekly limits and usage pacing")),
                ReleaseNote.Change(title: L10n.t("DeepSeek, Devin, Command Code and local models")),
                ReleaseNote.Change(title: L10n.t("Glass appearance, notch sizing and more languages")),
                ReleaseNote.Change(title: L10n.t("Keep your Code Switch R integration and custom queries"))
            ]
        ),
        ReleaseNote(
            version: "1.6.19",
            headline: L10n.t("More control over linked provider visibility."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Choose from five display scopes"),
                    detail: L10n.t("Follow the tray, show all providers, or filter by remaining quota, exhausted quota or active requests. Settings keeps the complete list, including providers with unknown quota.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Include quota-disabled providers"),
                    detail: L10n.t("Code Switch R 2.11.22 sends enabled and quota-disabled providers across platforms without requiring proxy hosting. Manually disabled providers stay excluded.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Keep sessions and quota alerts visible"),
                    detail: L10n.t("Busy or waiting sessions can restore filtered suppliers without duplicate Codex placeholders. Manual hiding takes priority, and display filters no longer suppress quota alerts.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.18",
            headline: L10n.t("More control over linked provider visibility."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Choose from five display scopes"),
                    detail: L10n.t("Follow the tray, show all providers, or filter by remaining quota, exhausted quota or active requests. Settings keeps the complete list, including providers with unknown quota.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Include quota-disabled providers"),
                    detail: L10n.t("Code Switch R 2.11.22 sends enabled and quota-disabled providers across platforms without requiring proxy hosting. Manually disabled providers stay excluded.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Keep sessions and quota alerts visible"),
                    detail: L10n.t("Busy or waiting sessions can restore filtered suppliers without duplicate Codex placeholders. Manual hiding takes priority, and display filters no longer suppress quota alerts.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.17",
            headline: L10n.t("Visible provider icons and a searchable brand library."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Restore linked Codex icons"),
                    detail: L10n.t("OpenAI and other monochrome icons are visible on dark backgrounds again. Colored icons keep their original palette.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Find your brand icon"),
                    detail: L10n.t("Search 723 offline icon variants with previews and a selected indicator. Existing choices are preserved.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.16",
            headline: L10n.t("Clearer Kimi icons and reliable update sources."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Kimi stays visible on light and dark backgrounds"),
                    detail: L10n.t("The icon keeps its blue accent and original size. Missing or outdated readings use a consistent gray appearance in the notch, details and linked provider settings.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Updates from this repository"),
                    detail: L10n.t("Automatic updates use signed releases from GoldenTangerine/codenotch. If the old update address is unavailable, install this version manually once.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.15",
            headline: L10n.t("Arrange linked providers your way."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("One provider order across settings and the notch"),
                    detail: L10n.t("Drag linked providers to reorder them locally. Settings and the notch share the same default and saved order without changing Code Switch R priorities.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Clearer drag placement"),
                    detail: L10n.t("Wider handles and insertion lines make placement easier. Cancelling a drag clears its state, and search must be cleared before reordering.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Compact rows with room for details"),
                    detail: L10n.t("See requests, cost and the main quota at a glance, then expand for more. Resize Settings from its edges; the window remembers its size and position.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.14",
            headline: L10n.t("Arrange linked providers your way."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("One provider order across settings and the notch"),
                    detail: L10n.t("Drag linked providers to reorder them locally. Settings and the notch share the same default and saved order without changing Code Switch R priorities.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Clearer drag placement"),
                    detail: L10n.t("Wider handles and insertion lines make placement easier. Cancelling a drag clears its state, and search must be cleared before reordering.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Compact rows with room for details"),
                    detail: L10n.t("See requests, cost and the main quota at a glance, then expand for more. Resize Settings from its edges; the window remembers its size and position.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.13",
            headline: L10n.t("Compare your linked providers at a glance."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Provider statistics in one table"),
                    detail: L10n.t("Compare daily usage, latency, speed and quotas in Code Switch R settings. Search, hide or restore providers, and expand additional quotas when needed.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Current readings and consistent warnings"),
                    detail: L10n.t("Session-only providers no longer show cached data as current. Quotas use the same warning colors as the notch and highlight errors or the most-used allowance.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Restore all enabled providers"),
                    detail: L10n.t("Fix subscriptions that kept showing only tray providers. Code Switch R 2.11.21 also supports subscriptions from older Codenotch versions.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.12",
            headline: L10n.t("Choose your linked providers."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Customize Code Switch R integration"),
                    detail: L10n.t("Choose tray providers or all proxy-hosted, enabled providers. Search, hide and restore suppliers in the new settings page. Full mode requires Code Switch R 2.11.20.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Keep Codex questions on the right supplier"),
                    detail: L10n.t("Native sessions and hooks share their supplier identity. Empty duplicate entries disappear, and hiding linked suppliers preserves independent local accounts.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Prevent continuous refresh loops"),
                    detail: L10n.t("Automatic refresh waits after each attempt finishes. Credential reads share the query timeout, so a stalled read releases the refresh state and allows a retry.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.11",
            headline: L10n.t("Reliable refresh and session recovery."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Retry failed usage queries"),
                    detail: L10n.t("Timed-out queries no longer block another refresh. Successful retries restore the ring color, and the card shows refresh progress or the rate-limit retry time.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Keep activity on its supplier"),
                    detail: L10n.t("Recover supplier links when a session start event is missed. Unlinked CLI activity is labeled clearly. Update Code Switch R to 2.11.19 for packed session metadata support.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Recover waiting states safely"),
                    detail: L10n.t("Answers clear uniquely matched questions even when a call ID is missing or arrives later. Ambiguous parallel questions keep their waiting mark until the turn ends.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.10",
            headline: L10n.t("A simpler provider menu."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Drag to reorder providers"),
                    detail: L10n.t("In Accounts, reorder providers by dragging their handles. The duplicate move actions have been removed from the menu.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.9",
            headline: L10n.t("Start alerts and more sounds."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Alerts when a turn starts"),
                    detail: L10n.t("With CLI hooks installed, Claude Code and Codex can open the rings when you submit a message. Start alerts default to 5 seconds with sound off, with separate controls in Notifications.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Six new sounds and a smoother volume slider"),
                    detail: L10n.t("Choose from six bundled 8-bit sounds for start, finish and waiting alerts. The shared volume slider is now continuous, with a percentage and previews.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Waiting alerts keep your attention"),
                    detail: L10n.t("Start alerts from other sessions no longer interrupt a waiting alert during its set duration. Turn starts are also tracked more reliably when session details arrive later.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.8",
            headline: L10n.t("Separate colors for your interface and notch."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Choose each accent independently"),
                    detail: L10n.t("In Appearance, set Interface accent color for Settings and What's New, and Notch accent color for rings and detail cards.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Keep your existing colors"),
                    detail: L10n.t("Upgrading keeps your previous accent for both choices. Future changes are saved separately and take effect immediately.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Position editing matches your notch"),
                    detail: L10n.t("The outline shown while moving the notch now uses its accent color. Warning and error colors keep their existing meaning.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.7",
            headline: L10n.t("More room for provider details."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Choose your tooltip height"),
                    detail: L10n.t("In Appearance, choose Show all to fit every session, quota and available statistic. Default keeps the existing layout.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Fits your screen"),
                    detail: L10n.t("Bubbles grow with their content and scroll only when the screen cannot fit it all. Edge positioning and pointer interaction follow the new size.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Start each provider at the top"),
                    detail: L10n.t("Switching providers resets the bubble's scroll position. Refreshing the same provider keeps your place.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.6",
            headline: L10n.t("Notification sounds, at your volume."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Adjust notification volume"),
                    detail: L10n.t("Set a shared volume from 0 to 100% for notifications and previews. Your choice is saved without changing system volume.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Choose which events make a sound"),
                    detail: L10n.t("Choose Off for Finished or Waiting on you to silence that event while keeping its visual alert.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Hear your changes right away"),
                    detail: L10n.t("Changing a sound or finishing a volume adjustment plays a preview. Manual replay remains available, even when notification sounds are off.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.5",
            headline: L10n.t("CLI activity alerts, ready to install."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Claude Code and Codex CLI hooks"),
                    detail: L10n.t("Install hooks in Notifications to receive completion and waiting alerts. Click a session to return to its application. Codex also requires review in /hooks.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Waiting marks on every edge"),
                    detail: L10n.t("A question badge and amber breathing ring mark waiting sessions. Running keeps its spinner, and Code Switch R 2.11.17 can show the current supplier.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.4",
            headline: L10n.t("Know when your CLI needs you."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Claude Code and Codex CLI hooks"),
                    detail: L10n.t("Install hooks in Notifications to receive completion and waiting alerts. Click a session to return to its application. Codex also requires review in /hooks.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Waiting marks on every edge"),
                    detail: L10n.t("A question badge and amber breathing ring mark waiting sessions. Running keeps its spinner, and Code Switch R 2.11.17 can show the current supplier.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("More reliable activity tracking"),
                    detail: L10n.t("Improved approval recovery, parallel calls and supplier changes. Uninstall clears activity immediately, with fewer repeated updates and alerts.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.3",
            headline: L10n.t("A cleaner trigger height setting."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Clearer trigger height layout"),
                    detail: L10n.t("Removed the duplicate label and prevented wrapping. The number, pt unit and stepper stay vertically centered, with the number right-aligned.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.2",
            headline: L10n.t("Fewer accidental openings below your Mac's notch."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("A closer hover target"),
                    detail: L10n.t("When attached to the hardware notch, the default trigger boundary is now just 2pt below its bottom edge to reduce accidental openings over browser tabs.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Adjust the trigger height"),
                    detail: L10n.t("In Appearance, set Trigger height from -20 to +20pt. Positive values extend downward; negative values require moving further into the notch. Changes apply immediately and are saved.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.1",
            headline: L10n.t("Complete Chinese copy and clearer live request counts."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Chinese throughout the new features"),
                    detail: L10n.t("Settings, menus, notifications, provider guidance, session activity, reset countdowns and release history now use localized copy.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Live request counts stand out"),
                    detail: L10n.t("In Code Switch R details, Calling follows your accent color while the count stays bold green with monospaced digits.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.6.0",
            headline: L10n.t("More displays, providers and alerts, with your custom queries preserved."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Your custom providers stay with you"),
                    detail: L10n.t("Keep multiple accounts, manual credentials, query scripts, language settings and Code Switch R integration. Existing configurations can add Copilot and Gemini API from Add provider.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Drag to reorder the rings"),
                    detail: L10n.t("Settings keeps your configured providers and accounts; drag a provider row by its handle to change the order the notch draws them in.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Pin the notch to one display, or show it on every one"),
                    detail: L10n.t("A Displays picker in Appearance offers the main display or all of them; a second picker pins a single notch to a named screen.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("A ring says when it crosses 80% and 100%"),
                    detail: L10n.t("A system notification once per crossing, muted per provider from its own settings row.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("GitHub Copilot is a new ring"),
                    detail: L10n.t("Reads GitHub's Copilot quota endpoint using the GitHub CLI session already on the Mac.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Say when a session ends"),
                    detail: L10n.t("The notch opens itself for a few seconds and sounds a chime when an agent stops working or starts waiting on you; a click jumps to it.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("⌥-drag the pill along its edge"),
                    detail: L10n.t("Nudge it clear of another menu-bar app anchored to the same spot; remembered per edge.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Choose an accent colour"),
                    detail: L10n.t("The device accent by default, or a fixed colour for the ring's positive state — the amber and red warning colours stay fixed regardless.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("A countdown instead of a reset date"),
                    detail: L10n.t("Appearance's Reset time picker can show \"Resets in 3h 20m\" instead of a date and time.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Read Cursor from cursor-agent, and enterprise plans correctly"),
                    detail: L10n.t("A CLI-only Cursor login now gets a ring, and enterprise/team plans read their real usage instead of reporting nothing to meter.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Fewer keychain prompts for Claude and Antigravity"),
                    detail: L10n.t("Claude reads its own CLI's /usage first, touching the keychain only as a fallback; Antigravity's language server is asked before it.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Sub-1% usage no longer reads as 0%"),
                    detail: L10n.t("A reading under one percent shows a tenth (\"<0.1%\") instead of rounding to nothing.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Contributors can build without Xcode signing"),
                    detail: L10n.t("make build and make test sign themselves automatically when the maintainer's certificate isn't present, and CI now runs the suite on every push and pull request.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.5.8",
            headline: L10n.t("Follow your active Code Switch R providers."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Live tray providers"),
                    detail: L10n.t("Active providers appear after your local entries, with the default provider shown when idle. Requires Code Switch R v2.11.16 or later on the same Mac.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Quotas, balances and daily usage"),
                    detail: L10n.t("Hover to inspect quota periods, request activity and statistics, with offline brand icons and explicit inactive periods.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Automatic connection recovery"),
                    detail: L10n.t("Linked entries hide when Code Switch R stops and return when it reconnects. Disable integration in Settings at any time.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.5.7",
            headline: L10n.t("Custom provider queries with reliable refresh status."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Manage providers and manual queries"),
                    detail: L10n.t("Add accounts with independent credentials, icons, query scripts and refresh settings.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Refresh indicators recover correctly"),
                    detail: L10n.t("Signing out no longer leaves a spinner running. An older request cannot clear the indicator for a newer refresh.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Updated release history"),
                    detail: L10n.t("The in-app update history now includes the provider query features and these fixes.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.5.6",
            headline: L10n.t("Manage providers and query quotas with your own credentials."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Your providers and accounts"),
                    detail: L10n.t("Add, reorder and customize providers, with separate credentials and icons for each account.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Manual credentials and query scripts"),
                    detail: L10n.t("Use API keys, access tokens or cookies with built-in queries, presets or custom JavaScript.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Independent refresh settings"),
                    detail: L10n.t("Choose a primary metric, refresh intervals and timeout for each query. Failed refreshes keep the last successful reading.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.5.5",
            headline: L10n.t("Put the notch where you need it, on any display."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Drag to position"),
                    detail: L10n.t("Choose Edit position from the right-click menu, then drag to any screen edge. Release to save, or press Escape to cancel.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Your display and position are remembered"),
                    detail: L10n.t("Move between displays and restore the same position after relaunch. Disconnecting a display temporarily moves the notch to the main display.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Fits the corners and the camera notch"),
                    detail: L10n.t("Details stay visible near corners. The top centre snaps to the camera notch; other top positions stay below the menu bar.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.5.0",
            headline: L10n.t("Two more providers, and a live account plan that was silently dropped."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Grok is a new ring"),
                    detail: L10n.t("SuperGrok's weekly Grok Build allowance, read from the same billing endpoint the CLI uses, with the session in ~/.grok/auth.json.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("OpenCode's Go plan is a new ring"),
                    detail: L10n.t("Reads the Go plan's official usage endpoint with the key OpenCode itself stores on sign-in — no second sign-in.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("A real Codex account went unmetered"),
                    detail: L10n.t("Codex's live reading only recognised a 5-hour and a 7-day window. A free-plan account's real limit was a 30-day one, which fell through unnoticed and showed as nothing metered on an account that was genuinely tracked.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Switching a provider off now really stops it"),
                    detail: L10n.t("Opening Settings could still read a switched-off provider's account, and a reply already in flight could restore a reading you had just asked it to forget.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Contributors can build without a certificate"),
                    detail: L10n.t("make build and make test now sign themselves automatically when the maintainer's Developer ID isn't present — no Apple account needed to work on this.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.4.1",
            headline: L10n.t("Waking from sleep no longer erases a reading."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("A ring survives waking your Mac"),
                    detail: L10n.t("A brief window right after sleep, where macOS won't allow a keychain prompt yet, was mistaken for being signed out — which erased the reading and left \"waiting for the first reading\" on screen. It now ages the number instead of throwing it away, and picks back up on its own.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.4.0",
            headline: L10n.t("Two more accounts, four community fixes, and honest duplicates."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Multiple Claude Code accounts"),
                    detail: L10n.t("Keep a work login apart with CLAUDE_CONFIG_DIR? It now gets its own ring, its own limits, and its own row in Settings, beside your personal one.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("GLM added"),
                    detail: L10n.t("Z.ai's Coding Plan reads live now too, with a key borrowed from whichever tool already holds one.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("A stuck Claude ring recovers on its own"),
                    detail: L10n.t("One momentary failure — the Mac waking from sleep, most often — used to lock the ring until the app restarted. It now clears itself on the next check.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Cursor sessions stop reporting work that already ended"),
                    detail: L10n.t("A crashed or abandoned chat could read as \"still working\" for a day or more. It now notices when the writing has actually stopped.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("A months-old duplicate can no longer win"),
                    detail: L10n.t("Claude Code files a new keychain entry on every token rotation. An account signed in for a while could pick an old, expired one at random and show \"waiting for the first reading\" forever.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("A stray click no longer pins the notch open"),
                    detail: L10n.t("Clicking near the screen edge before the notch had even opened could leave it stuck open with nothing on screen explaining why.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.3.0",
            headline: L10n.t("Codex reads live, and Always show stays on."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Codex is read live instead of from a log"),
                    detail: L10n.t("The figure came from a file Codex writes during a turn, so it was as old as the last time you used it — three days stale in one case. Codenotch now asks Codex itself, and matches its own panel.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("The Codex ring notices the desktop app"),
                    detail: L10n.t("It only ever watched the files the CLI and the VS Code extension write, so work done in the desktop app never made it spin.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Always show no longer turns itself off"),
                    detail: L10n.t("Clicking the notch toggled the same flag the setting used, so a stray click quietly put it back to showing on hover.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Far fewer keychain prompts"),
                    detail: L10n.t("Once a token expired, every check went back to the keychain — a prompt a minute. It now reads the secret only when the owning app has changed it, and never retries a refusal on a timer.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("A paused limit is shown as paused"),
                    detail: L10n.t("Some limits are reached while the headline still shows room. The ring reads as spent and says when it lifts.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Long messages are no longer cut off"),
                    detail: L10n.t("A tooltip with something to explain reserved one line for it however much it said.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.2.0",
            headline: L10n.t("Every session, and a tooltip that fits on the screen."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Tooltips are no longer cut off"),
                    detail: L10n.t("A card is centred on the ring it belongs to, so the first and last providers threw half of it past the end of the panel — and what fell off was the title. The panel now keeps room for it.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("As many sessions as your screen can hold"),
                    detail: L10n.t("The list was capped at four whatever you were running on. It is now solved for the display: ten on a large one, and \"and N more\" only when there is genuinely no room for the rest.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("The ones that need you come first"),
                    detail: L10n.t("Waiting, then busy, then idle — so if anything is summarised away, it is what matters least.")
                )
            ]
        ),
        ReleaseNote(
            version: "1.1.0",
            headline: L10n.t("Antigravity's real numbers, and a switch that stays off."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Antigravity shows its actual quota"),
                    detail: L10n.t("Google will not answer Codenotch directly, so it asks Antigravity's own language server instead — the same place Antigravity's usage panel gets its figure.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Usage reads both ways"),
                    detail: L10n.t("\"12% used · 88% left\", so a reading lines up with whichever end your vendor happens to show.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("A way back from a declined keychain prompt"),
                    detail: L10n.t("Declining no longer looks like being signed out, and Allow access… asks macOS again.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Switching a provider off now sticks"),
                    detail: L10n.t("It stopped being read but its last reading was kept, so the ring came back at the next launch.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Distant resets show a date"),
                    detail: L10n.t("A limit renewing in four weeks said \"Mon\", which read as this Monday. It says \"28 Sep\".")
                )
            ]
        ),
        ReleaseNote(
            version: "1.0.0",
            headline: L10n.t("The first release."),
            changes: [
                ReleaseNote.Change(
                    title: L10n.t("Put the notch anywhere"),
                    detail: L10n.t("Right, left, top or bottom. It keeps clear of the Dock and the menu bar, and follows when the Dock moves.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("It joins your Mac's own notch"),
                    detail: L10n.t("On the top edge it takes the hardware's shape, so the two read as one rather than as a bar parked underneath.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Claude, Cursor, Codex and Gemini"),
                    detail: L10n.t("Each read from the tool already signed in on this Mac. Codenotch never asks for a password.")
                ),
                ReleaseNote.Change(
                    title: L10n.t("Choose where Codenotch appears"),
                    detail: L10n.t("In the Dock, in the menu bar, or nowhere at all.")
                )
            ]
        )
    ] }
    private static var upstream: [ReleaseNote] {
        [
            ReleaseNote(
                version: "1.17.1",
                headline: L10n.t("Your own endpoints, 한국어 and Oʻzbekcha, and a notch that knows whose account it is."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Your own endpoints"),
                        detail: L10n.t("Add any OpenAI-compatible endpoint and give it a ring: a name, an icon, a colour, a monthly budget in dollars or tokens, and a live check that says whether it is actually answering. The key goes to the keychain. A scan finds the usual local ports, so a model running on this Mac does not have to be typed in.")
                    )
                ]
            ),
            ReleaseNote(
                version: "1.17.0",
                headline: L10n.t("Your own endpoints, 한국어 and Oʻzbekcha, and a notch that knows whose account it is."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Your own endpoints"),
                        detail: L10n.t("Add any OpenAI-compatible endpoint and give it a ring: a name, an icon, a colour, a monthly budget in dollars or tokens, and a live check that says whether it is actually answering. The key goes to the keychain. A scan finds the usual local ports, so a model running on this Mac does not have to be typed in.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Amp"),
                        detail: L10n.t("A ring for the Amp CLI, read from the sign-in it already has.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("한국어 and Oʻzbekcha"),
                        detail: L10n.t("Korean is the most completely translated language in the app, on the Mac and on Windows. Uzbek joins in Latin script. The release notes you are reading were the last thing missing from several languages, and are now in the catalogue too.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Rings that know whose account they are"),
                        detail: L10n.t("A Claude ring is named after the account behind it rather than the folder it was found in, a session the desktop app hosts is drawn against the account that owns it, and every Codex conversation is named and counted separately. You can rename any account, and the new name is used everywhere at once.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Quieter"),
                        detail: L10n.t("Opening Codenotch no longer announces a limit that was reached long before: a reading kept from last time is no longer mistaken for something that just happened. Clicking the notch to hold it open lasts the session rather than for good, so the full-screen fold is never disabled behind your back.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("The menu bar shows more"),
                        detail: L10n.t("Weekly usage beside the five-hour window, and its own switch reachable from the menu bar itself.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A lighter Windows notch"),
                        detail: L10n.t("A Theme row — System, Light or Dark — that the notch, the settings window and the drag overlay all follow. Português (Brasil) joins the Windows port, and the move handle stays on screen while you drag it.")
                    ),
                ]
            ),
            ReleaseNote(
                version: "1.16.0",
                headline: L10n.t("Windows updates itself, five-hour limits in the menu bar, and a notch you can fold away."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Five-hour limits in the menu bar"),
                        detail: L10n.t("Off until you ask for it: choose which accounts to show and the menu bar carries their session share and countdown, beside the notch rather than instead of it.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Every Antigravity account"),
                        detail: L10n.t("More than one Antigravity profile now reads, each with its own ring and its own answer to a keychain prompt.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Clearer glass"),
                        detail: L10n.t("Tooltip copy keeps its footing on Liquid Glass in dark mode, where a pale desktop behind it used to wash the secondary lines out.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Windows keeps itself up to date"),
                        detail: L10n.t("It looks for a new version shortly after it starts and can install one for you, checking the download's signature first. Until now a Windows install stayed on the build it was installed from.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A Windows notch that moves"),
                        detail: L10n.t("Carry it between monitors by its handle, slide it along an edge with Alt held down, and fold it to a pill when it is not in use, as Show on hover does on the Mac.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Z.AI and every Claude account on Windows"),
                        detail: L10n.t("A ring for the Z.AI Coding Plan, one for each Claude account rather than only the default one, and Claude sign-in from the card itself.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("日本語, and Russian notch placement"),
                        detail: L10n.t("The release notes read in Japanese, and the Windows notch placement settings in Russian.")
                    ),
                ]
            ),
            ReleaseNote(
                version: "1.15.0",
                headline: L10n.t("QianwenAI reads again, fewer false alerts, and a steadier Windows notch."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("QianwenAI reads again"),
                        detail: L10n.t("The ring no longer answers \"HTTP 0\" on every refresh, and says so plainly when QianwenAI refuses a request.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Only real resets"),
                        detail: L10n.t("A countdown that drifts by a few seconds no longer announces a reset, while a real one still does.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Grok, even headless"),
                        detail: L10n.t("Grok shows as working during grok -p runs, not only in its own window.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("The Windows notch stays clear of the taskbar"),
                        detail: L10n.t("It sits inside the work area and finds its edge again when the taskbar moves, and its rings dim when a reading is old, with rounded ends, as on the Mac.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Smaller fixes"),
                        detail: L10n.t("Checking for updates can no longer hang on \"Checking…\", a small context reading still draws an arc, Claude's account file is only read again when it changes, and the Traditional Chinese uses Taiwan's own words.")
                    ),
                ]
            ),
            ReleaseNote(
                version: "1.14.0",
                headline: L10n.t("A new Settings, QianwenAI, Traditional Chinese, and a Windows notch you can carry to any edge."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("A new Settings"),
                        detail: L10n.t("Dark and quiet, with a title over every pane, the providers' own logos, and DeepSeek, Ollama and LM Studio folded under Accounts. Everything answers the pointer, and an Update button appears beside the version when there is one.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("QianwenAI"),
                        detail: L10n.t("A ring for QianwenAI's Token Plan, signed into from Codenotch.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("繁體中文, and every language complete"),
                        detail: L10n.t("Traditional Chinese on the Mac and Windows, picked up automatically in Taiwan and Hong Kong, and Simplified Chinese and Ukrainian now cover every string.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("The Windows notch, carried anywhere"),
                        detail: L10n.t("Drag it by its handle to any edge, open Settings from its orb, click a ring to read it again or right-click for more, and the hover card stays clear of the taskbar.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Fresh logos"),
                        detail: L10n.t("MiniMax, QianwenAI, Z.ai, Kimi, OpenCode and Command Code now show their own marks.")
                    ),
                ]
            ),
            ReleaseNote(
                version: "1.13.1",
                headline: L10n.t("Fixes a crash on Chinese Macs, and a Deny on the keychain question now means no."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("No more crash in Simplified Chinese"),
                        detail: L10n.t("With the app in 简体中文, a provider past 80% crashed Codenotch a few seconds after launch. Every translation is now checked for this.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Deny means no"),
                        detail: L10n.t("Answering Deny when macOS asks about a saved login now stops Codenotch reading that account from any source, until you choose Allow access… again.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Fewer file access prompts"),
                        detail: L10n.t("Renewing Claude's login no longer starts your MCP servers and hooks, and Kimi sessions are matched without looking inside your folders, so macOS no longer asks about Documents, Desktop or network volumes on Codenotch's behalf.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Smaller fixes"),
                        detail: L10n.t("Kiro reads usage from newer kiro-cli versions, GLM Start Plan says why it has no usage, a Claude account with no published limits says so instead of waiting, and the Windows notch clears a stuck waiting card after a day.")
                    ),
                ]
            ),
            ReleaseNote(
                version: "1.13.0",
                headline: L10n.t("Much lighter on your battery, Grok and screen edges on Windows, and a Windows Settings window that opens again."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Lighter on the battery"),
                        detail: L10n.t("Codenotch idles at a fraction of the CPU it used, and moving the pointer costs less than half as much. The working spinner is drawn by the system instead of redrawing the notch every frame, and full-screen apps are checked every two seconds rather than on every movement.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Windows Settings opens again"),
                        detail: L10n.t("In 1.12.0 the Settings window on Windows opened empty. It is fixed, and a check now stops that kind of mistake from shipping.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Grok, any screen edge, and readings in the tray on Windows"),
                        detail: L10n.t("Grok joins the Windows notch, the notch can sit on any edge of any monitor, and the tray menu shows each provider's readings.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Ghostty tabs"),
                        detail: L10n.t("Clicking a session running in Ghostty selects its tab rather than only bringing Ghostty forward.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Smaller fixes"),
                        detail: L10n.t("Codex sessions are read from the end of the file instead of all of it, the Codex card hides an empty reset-credits section, and a Claude token on Windows that fails to renew is retried instead of freezing the card.")
                    ),
                ]
            ),
            ReleaseNote(
                version: "1.12.0",
                headline: L10n.t("An installer for Windows, Ukrainian, Dark glass, and limits you set yourself."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Codenotch for Windows, installable"),
                        detail: L10n.t("Every release now carries Codenotch-Setup.exe, which installs for the current user without administrator rights. It is not signed yet, so Windows asks once. The port also gains the Mac's settings window, Small, Medium and Large sizes, a ring for the weekly limit, and Chinese, Japanese, Korean and Ukrainian.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Українська"),
                        detail: L10n.t("A seventh language, on the Mac and on Windows.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Dark glass"),
                        detail: L10n.t("A third surface for the notch, dark whatever the Mac's appearance is set to.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Your own watch and critical limits"),
                        detail: L10n.t("The points where a ring turns amber and red are yours to move, and the weekly ring can be dashed.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Quieter in the background"),
                        detail: L10n.t("A provider you have switched off is no longer watched at all, sessions are read from the end of the file rather than the whole of it, and the notch no longer folds on hover when folding for full-screen apps is off.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Windows keeps its Claude reading"),
                        detail: L10n.t("An expired token is renewed rather than read as a rate limit, the notch no longer takes focus, and it holds still when Windows animation effects are off.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Japanese, complete"),
                        detail: L10n.t("Every string in the app now has a Japanese translation, and fifty-five strings that newer features never got are translated too.")
                    ),
                ]
            ),
            ReleaseNote(
                version: "1.11.0",
                headline: L10n.t("Kiro and MiniMax, German, a daily pace ring for Claude, and a switch for folding over full-screen apps."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Kiro and MiniMax"),
                        detail: L10n.t("Kiro reads the kiro-cli sign-in already on this Mac. MiniMax signs in from Codenotch, with a choice of international or China region.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Deutsch"),
                        detail: L10n.t("German joins the app's languages, and the limit and reset notifications are now in Simplified Chinese too.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A daily pace ring for Claude"),
                        detail: L10n.t("Optionally, Claude's main ring shows today's share of the weekly limit, a seventh a day, with the session moving to the thin ring.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Codex's extra limits"),
                        detail: L10n.t("The hover card lists Spark and code review when your account has them, and Appearance can hide them.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Fold for full-screen apps"),
                        detail: L10n.t("The automatic fold over full-screen apps can now be switched off, for anyone whose maximised windows kept folding the notch.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("DeepSeek pricing windows"),
                        detail: L10n.t("Peak and off-peak hours are fully configurable, and signing in picks up DeepSeek's login more reliably.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Alerts on time"),
                        detail: L10n.t("Usage refreshes the moment a limit window rolls over, so reset and limit alerts arrive when they happen, even without a notch on screen.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Smaller fixes"),
                        detail: L10n.t("New providers stay off until you switch them on, the recenter button gives clearer feedback, hovering is ignored while Option-dragging, the Codex completion sound keeps its setting, and the Windows rings and hover card match the Mac's.")
                    ),
                ]
            ),
            ReleaseNote(
                version: "1.10.0",
                headline: L10n.t("Tells you when a limit resets or runs out, speaks Russian, and reads Kimi."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("A card when a limit resets, and when one runs out"),
                        detail: L10n.t("The notch slides out a card the moment a provider's limit rolls over, and again when a session or weekly limit reaches 100%. Notifications in Settings chooses which of those you want, with an optional chime.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Kimi"),
                        detail: L10n.t("Its weekly and 5-hour limits, the sessions it is running, and clicking one now raises the exact terminal tab it is in rather than only the app.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Русский"),
                        detail: L10n.t("A fifth language, on the Mac and on Windows.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Quit from Settings"),
                        detail: L10n.t("A quit action in the Settings sidebar, for when the menu bar icon is switched off.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A web page cannot reach Codenotch's local servers"),
                        detail: L10n.t("The Ollama relay and the Windows event server now refuse browser requests from other sites, and raw responses are kept out of the system log. Reading DeepSeek also checks the page's address exactly, where a lookalike domain could have passed before.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Windows"),
                        detail: L10n.t("Diagnostics print the shape of a value rather than the value, so nothing sensitive lands in a report, and the port's build is checked on every change.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Smaller fixes"),
                        detail: L10n.t("The move handle lines up with the camera housing, and more of Settings is translated into Simplified Chinese.")
                    ),
                ]
            ),
            ReleaseNote(
                version: "1.9.0",
                headline: L10n.t("LM Studio, DeepSeek and Devin, Japanese and Portuguese, and no more keychain password on a timer."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("LM Studio"),
                        detail: L10n.t("Loaded models, whether each is thinking or queued, generation speed, how full its context is, and a daily ledger of the tokens it used. Read from LM Studio on this Mac.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("DeepSeek and Devin"),
                        detail: L10n.t("DeepSeek's platform balance and spend, with a card of daily usage, and Devin's usage.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("日本語 and Português (Brasil)"),
                        detail: L10n.t("Two more languages, and the language picker is now a menu so all of them fit.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("The keychain password stops coming back"),
                        detail: L10n.t("Claude Code and Antigravity recreate their saved logins in a way macOS will not let an Always Allow outlast, so the password dialogue kept returning. Background refreshes no longer show it at all; Allow access in Settings is the one place it can still appear.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Carry the notch to another edge"),
                        detail: L10n.t("Hold the arc above the notch and drop it on any edge. Appearance can hide the arc if you would rather not see it.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("More on the hover card"),
                        detail: L10n.t("The account's plan under the title, and Codex rate-limit resets you have not used yet.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A Claude login that Claude Code empties keeps its reading"),
                        detail: L10n.t("After Claude Code updates itself it can clear every profile's saved login at once. The last numbers now stay, dimmed, instead of vanishing.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Antigravity reads the same numbers from every source"),
                        detail: L10n.t("Its local server and Google's own endpoint are read by one parser, so the ring does not change depending on which answered. In automatic mode an exhausted limit only leads when every limit is exhausted.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Gemini API counts OpenCode and Hermes"),
                        detail: L10n.t("Turns made through OpenCode and Hermes now count toward the Gemini API ring.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Smaller fixes"),
                        detail: L10n.t("Recentre moves the notch at once; full-screen auto-fold accounts for the camera housing; and a rate-limit wait no longer costs a whole extra refresh.")
                    ),
                ]
            ),
            ReleaseNote(
                version: "1.8.0",
                headline: L10n.t("A second ring for the week, Liquid Glass, French, and Claude Desktop read straight from its own cache."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("The week gets a ring of its own"),
                        detail: L10n.t("A second arc, inside the headline ring or outside it, for providers that publish a weekly limit as well as a session one. Off by default; Appearance has the switch.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Liquid Glass"),
                        detail: L10n.t("The open notch, its tooltip and the settings orb take the system's own glass surface, so they refract what is behind them instead of sitting on it. Reduce Transparency turns it solid.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Français"),
                        detail: L10n.t("A third language in Appearance, alongside English and 简体中文.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Claude Desktop usage, read from its own cache"),
                        detail: L10n.t("A third way to read a Claude account, used when the CLI and the token cannot answer. Nothing is sent anywhere: the cache is on this Mac and is only decompressed.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Claude Code found where npm puts it"),
                        detail: L10n.t("An install under nvm, Volta or pnpm is discovered like any other, which also restores the background sign-in renewal for those setups.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("No more transcript folders left behind"),
                        detail: L10n.t("Reading Claude usage ran in a fresh directory every poll, and Claude Code filed a transcript folder for each one. It now runs from a single place, in print mode, writing no session at all.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Reset times follow the Mac's clock"),
                        detail: L10n.t("A 24-hour Mac gets 24-hour reset times instead of AM and PM.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A finished session says so"),
                        detail: L10n.t("Agent sessions carry a success state, so a run that has completed reads differently from one still going.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Antigravity: choose which limit leads"),
                        detail: L10n.t("The headline ring can follow a named limit rather than whichever happens to be tightest, and a CLI-only install counts as a real account.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Only the hardware notch wakes a notch joined to it"),
                        detail: L10n.t("A notch merged with the camera housing no longer wakes from a pointer anywhere along the whole top edge.")
                    ),
                ]
            ),
            ReleaseNote(
                version: "1.7.0",
                headline: L10n.t("Speaks Chinese, watches local models think, and stays welded to the edge."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("简体中文"),
                        detail: L10n.t("A Language picker in Appearance: follow the Mac, or hold the app to English or Simplified Chinese whatever the Mac is set to. Copy added since the translation was written falls back to English rather than going blank.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Ollama models show thinking and generation speed"),
                        detail: L10n.t("Each loaded model gets its own cell, with the tokens per second of its last response and a mark while it is thinking. The measurement is taken locally and nothing about a prompt leaves the machine.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Claude Code sessions started from the desktop app are counted"),
                        detail: L10n.t("A session launched from Claude for Mac now reaches the notch like any other. The sign-in also renews itself in the background, so a ring stops ageing out after a week of use.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("The notch is welded to the screen edge"),
                        detail: L10n.t("No hairline of wallpaper behind it at any size, and it stays anchored while the size slider is dragged instead of drifting and catching up at the end.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Set the size by slider as well as by preset"),
                        detail: L10n.t("Three named sizes for a decision made for you, or a slider when you have a particular size in mind.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("The notch folds away for a full-screen app"),
                        detail: L10n.t("Whatever is frontmost and full-screen gets the whole screen; the notch comes back when you leave it.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("The settings gear is a toggle"),
                        detail: L10n.t("It turns and presses in as it is clicked, and a second click closes Settings rather than doing nothing.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Cursor stops showing work that finished months ago"),
                        detail: L10n.t("Finished background agents were leaving the ring amber indefinitely. Only a real, current chat counts as waiting now.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Antigravity reads a CLI-only install"),
                        detail: L10n.t("An install with no desktop app is a real account rather than a missing one, and its daily quota is read directly.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A ready-made download, no Xcode needed"),
                        detail: L10n.t("Every build now produces an app bundle you can run, so trying Codenotch no longer starts with a developer setup.")
                    ),
                ]
            ),
            ReleaseNote(
                version: "1.6.0",
                headline: L10n.t("Reorder the rings, pick a display, and get told when a limit is close."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Drag to reorder the rings"),
                        detail: L10n.t("Settings splits into Connected and Not connected; drag a connected row by its handle to change the order the notch draws them in.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Pin the notch to one display, or show it on every one"),
                        detail: L10n.t("A Displays picker in Appearance offers the main display or all of them; a second picker pins a single notch to a named screen.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A ring says when it crosses 80% and 100%"),
                        detail: L10n.t("A system notification once per crossing, muted per provider from its own settings row.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("GitHub Copilot is a new ring"),
                        detail: L10n.t("Reads GitHub's Copilot quota endpoint using the GitHub CLI session already on the Mac.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Say when a session ends"),
                        detail: L10n.t("The notch opens itself for a few seconds and sounds a chime when an agent stops working or starts waiting on you; a click jumps to it.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("⌥-drag the pill along its edge"),
                        detail: L10n.t("Nudge it clear of another menu-bar app anchored to the same spot; remembered per edge.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Choose an accent colour"),
                        detail: L10n.t("The device accent by default, or a fixed colour for the ring's positive state — the amber and red warning colours stay fixed regardless.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A countdown instead of a reset date"),
                        detail: L10n.t("Appearance's Reset time picker can show \"Resets in 3h 20m\" instead of a date and time.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Read Cursor from cursor-agent, and enterprise plans correctly"),
                        detail: L10n.t("A CLI-only Cursor login now gets a ring, and enterprise/team plans read their real usage instead of reporting nothing to meter.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Fewer keychain prompts for Claude and Antigravity"),
                        detail: L10n.t("Claude reads its own CLI's /usage first, touching the keychain only as a fallback; Antigravity's language server is asked before it.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Sub-1% usage no longer reads as 0%"),
                        detail: L10n.t("A reading under one percent shows a tenth (\"<0.1%\") instead of rounding to nothing.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Contributors can build without Xcode signing"),
                        detail: L10n.t("make build and make test sign themselves automatically when the maintainer's certificate isn't present, and CI now runs the suite on every push and pull request.")
                    )
                ]
            ),
            ReleaseNote(
                version: "1.5.0",
                headline: L10n.t("Two more providers, and a live account plan that was silently dropped."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Grok is a new ring"),
                        detail: L10n.t("SuperGrok's weekly Grok Build allowance, read from the same billing endpoint the CLI uses, with the session in ~/.grok/auth.json.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("OpenCode's Go plan is a new ring"),
                        detail: L10n.t("Reads the Go plan's official usage endpoint with the key OpenCode itself stores on sign-in — no second sign-in.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A real Codex account went unmetered"),
                        detail: L10n.t("Codex's live reading only recognised a 5-hour and a 7-day window. A free-plan account's real limit was a 30-day one, which fell through unnoticed and showed as nothing metered on an account that was genuinely tracked.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Switching a provider off now really stops it"),
                        detail: L10n.t("Opening Settings could still read a switched-off provider's account, and a reply already in flight could restore a reading you had just asked it to forget.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Contributors can build without a certificate"),
                        detail: L10n.t("make build and make test now sign themselves automatically when the maintainer's Developer ID isn't present — no Apple account needed to work on this.")
                    )
                ]
            ),
            ReleaseNote(
                version: "1.4.1",
                headline: L10n.t("Waking from sleep no longer erases a reading."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("A ring survives waking your Mac"),
                        detail: L10n.t("A brief window right after sleep, where macOS won't allow a keychain prompt yet, was mistaken for being signed out — which erased the reading and left \"waiting for the first reading\" on screen. It now ages the number instead of throwing it away, and picks back up on its own.")
                    )
                ]
            ),
            ReleaseNote(
                version: "1.4.0",
                headline: L10n.t("Two more accounts, four community fixes, and honest duplicates."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Multiple Claude Code accounts"),
                        detail: L10n.t("Keep a work login apart with CLAUDE_CONFIG_DIR? It now gets its own ring, its own limits, and its own row in Settings, beside your personal one.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("GLM added"),
                        detail: L10n.t("Z.ai's Coding Plan reads live now too, with a key borrowed from whichever tool already holds one.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A stuck Claude ring recovers on its own"),
                        detail: L10n.t("One momentary failure — the Mac waking from sleep, most often — used to lock the ring until the app restarted. It now clears itself on the next check.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Cursor sessions stop reporting work that already ended"),
                        detail: L10n.t("A crashed or abandoned chat could read as \"still working\" for a day or more. It now notices when the writing has actually stopped.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A months-old duplicate can no longer win"),
                        detail: L10n.t("Claude Code files a new keychain entry on every token rotation. An account signed in for a while could pick an old, expired one at random and show \"waiting for the first reading\" forever.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A stray click no longer pins the notch open"),
                        detail: L10n.t("Clicking near the screen edge before the notch had even opened could leave it stuck open with nothing on screen explaining why.")
                    )
                ]
            ),
            ReleaseNote(
                version: "1.3.0",
                headline: L10n.t("Codex reads live, and Always show stays on."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Codex is read live instead of from a log"),
                        detail: L10n.t("The figure came from a file Codex writes during a turn, so it was as old as the last time you used it — three days stale in one case. Codenotch now asks Codex itself, and matches its own panel.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("The Codex ring notices the desktop app"),
                        detail: L10n.t("It only ever watched the files the CLI and the VS Code extension write, so work done in the desktop app never made it spin.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Always show no longer turns itself off"),
                        detail: L10n.t("Clicking the notch toggled the same flag the setting used, so a stray click quietly put it back to showing on hover.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Far fewer keychain prompts"),
                        detail: L10n.t("Once a token expired, every check went back to the keychain — a prompt a minute. It now reads the secret only when the owning app has changed it, and never retries a refusal on a timer.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A paused limit is shown as paused"),
                        detail: L10n.t("Some limits are reached while the headline still shows room. The ring reads as spent and says when it lifts.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Long messages are no longer cut off"),
                        detail: L10n.t("A tooltip with something to explain reserved one line for it however much it said.")
                    )
                ]
            ),
            ReleaseNote(
                version: "1.2.0",
                headline: L10n.t("Every session, and a tooltip that fits on the screen."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Tooltips are no longer cut off"),
                        detail: L10n.t("A card is centred on the ring it belongs to, so the first and last providers threw half of it past the end of the panel — and what fell off was the title. The panel now keeps room for it.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("As many sessions as your screen can hold"),
                        detail: L10n.t("The list was capped at four whatever you were running on. It is now solved for the display: ten on a large one, and \"and N more\" only when there is genuinely no room for the rest.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("The ones that need you come first"),
                        detail: L10n.t("Waiting, then busy, then idle — so if anything is summarised away, it is what matters least.")
                    )
                ]
            ),
            ReleaseNote(
                version: "1.1.0",
                headline: L10n.t("Antigravity's real numbers, and a switch that stays off."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Antigravity shows its actual quota"),
                        detail: L10n.t("Google will not answer Codenotch directly, so it asks Antigravity's own language server instead — the same place Antigravity's usage panel gets its figure.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Usage reads both ways"),
                        detail: L10n.t("\"12% used · 88% left\", so a reading lines up with whichever end your vendor happens to show.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("A way back from a declined keychain prompt"),
                        detail: L10n.t("Declining no longer looks like being signed out, and Allow access… asks macOS again.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Switching a provider off now sticks"),
                        detail: L10n.t("It stopped being read but its last reading was kept, so the ring came back at the next launch.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Distant resets show a date"),
                        detail: L10n.t("A limit renewing in four weeks said \"Mon\", which read as this Monday. It says \"28 Sep\".")
                    )
                ]
            ),
            ReleaseNote(
                version: "1.0.0",
                headline: L10n.t("The first release."),
                changes: [
                    ReleaseNote.Change(
                        title: L10n.t("Put the notch anywhere"),
                        detail: L10n.t("Right, left, top or bottom. It keeps clear of the Dock and the menu bar, and follows when the Dock moves.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("It joins your Mac's own notch"),
                        detail: L10n.t("On the top edge it takes the hardware's shape, so the two read as one rather than as a bar parked underneath.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Claude, Cursor, Codex and Gemini"),
                        detail: L10n.t("Each read from the tool already signed in on this Mac. Codenotch never asks for a password.")
                    ),
                    ReleaseNote.Change(
                        title: L10n.t("Choose where Codenotch appears"),
                        detail: L10n.t("In the Dock, in the menu bar, or nowhere at all.")
                    )
                ]
            )
        ]
    }

    static var all: [ReleaseNote] {
        local + upstream.filter { entry in !local.contains { $0.version == entry.version } }
    }

    static func note(for version: String) -> ReleaseNote? {
        all.first { $0.version == version }
    }

    /// The note worth showing on this launch, if there is one.
    ///
    /// `notes` is a parameter so the rule can be tested against a fixed history
    /// rather than against whatever the app happens to ship this week.
    static func unseen(in version: String,
                       lastSeen: String?,
                       notes: [ReleaseNote] = ReleaseNotes.all) -> ReleaseNote? {
        guard lastSeen != version else { return nil }
        return notes.first { $0.version == version }
    }
}
