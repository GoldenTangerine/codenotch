<!--
@name: 项目说明
@Descripttion: 介绍应用功能与开发使用方式。
@version: 1.0.0
@Author: sm
@Date: 2026-09-08 14:12:37
@LastEditTime: 2026-09-08 14:12:37
@FilePath: README.md
-->
<div align="center">

![Codenotch](docs/design/codenotch-banner.png)

[![Release](https://github.com/GoldenTangerine/codenotch/actions/workflows/release.yml/badge.svg)](https://github.com/GoldenTangerine/codenotch/actions/workflows/release.yml)
![Platform](https://img.shields.io/badge/platform-macOS%2026%2B-black)
![Swift](https://img.shields.io/badge/swift-5-orange)
![License](https://img.shields.io/badge/license-MIT-green)

**A macOS app that pins a small black notch to a screen edge, showing how much
of each coding assistant's usage limit you have burned — and whether it is
still working, done, or waiting on you.**

![Collapsed notch with hover tooltip](docs/design/frame-124-hover-tooltip.png)

</div>

Hover a ring for its limit windows and when they reset. By default, Claude's ring shows the
same **current session** window Claude Code's own `/usage` leads with, so the
two never disagree.

In **Settings → Appearance → Tooltip height**, choose **Show all** to expand
provider details to their content, including every session and available statistic.
The bubble scrolls only when its content exceeds the current screen's usable
height. **Default** preserves the existing compact layout.

When joined to a MacBook's hardware notch, the collapsed bar shows active
providers on the left and their count on the right, including providers waiting
for your input. Multiple providers rotate every three seconds. Each uses its
configured robot, or its provider icon when robots are disabled. Adjust the
space on each side in **Settings → Appearance → Notch side width**. When all
providers finish, the first provider stays visible with its idle or sleep
animation (or its icon when robots are disabled), and the count becomes zero.
**Idle notch display** defaults to **Follow first provider**. Choose
**Custom idle robot** to set its personality, shape and colour independently;
active calls still show the calling providers' own robots or icons.
**Show notch when idle** is on by default. Turn it off to retract the sides,
robot and count when no providers are working or waiting for input. Hovering
over the hardware notch still opens it; calls restore the sides automatically.
This setting only affects the collapsed hardware notch and preserves your
idle robot appearance.
Width and height adjustments temporarily reveal the sides for live preview,
then restore the idle visibility setting when the preview ends.
Colour changes preview immediately and are saved after a short pause, or when
settings close. Windows showing only sleeping robots request 30 FPS; awake
animations retain 60 FPS, and hidden animations remain paused.
With no providers, the bar returns to the hardware notch's original size.
**Notch height offset** adjusts only the collapsed bar, from −20 to +40 pt
relative to the hardware notch, with a minimum height of 16 pt. Both size
controls preview live on the collapsed bar; its robot and count sit closer
to the central notch. Negative height offsets shorten the software sides,
not the physical camera cutout.

The six-dot move handle follows screen edges and corners. Move and Settings
handles keep separate visibility controls; position editing still supports
centering and cancellation. **Hardware notch wings** is optional and off by
default. It applies only while expanded and centered at the top of a notched
display; collapsed robots and size previews keep the local layout.

**Settings → Costs** enables project estimates per Claude or Codex account.
Only confirm accounts whose local logs contain exclusively native direct usage.
Unconfirmed accounts are excluded. **Activity** groups their sessions by project
and day, week or month; amounts are estimates from token prices or subscription
allocation, not invoices. Code Switch R keeps its existing separate cost data.
Turning an account off stops its cost indexing.

Automatic hover and task-completion refreshes respect each account's automatic
refresh switch and rate-limit backoff. Saved intervals are preserved. Asking the
provider directly on every look is an optional setting and is off by default.

## Download

Download this fork from [Releases](https://github.com/GoldenTangerine/codenotch/releases/latest).

## Windows

[![Download for Windows](docs/design/download-windows.svg)](../../releases/latest/download/Codenotch-Setup.exe)

A Windows port — Rust/Tauri 2, same design and providers — lives in [`windows/`](windows/README.md).
Build instructions, including the optional NSIS installer, are in that document.
Settings include configurable tray layouts with previews and Ukrainian usage cards.
Windows also supports Grok, all four screen edges, monitor selection and a tray
menu with per-provider usage readings and refresh actions.

## Connect your phone

The Codenotch phone app (iOS and Android) can show the same usage
percentages, reset times and session states as the notch on your Mac.
It reads only what the notch already displays — never tokens, credentials
or raw API responses.

To pair, open **Settings › Phone › Connect a Phone…** (or the menu item)
on your Mac. A QR code appears with a five-minute countdown; scan it with
the Codenotch phone app, or copy the link and paste it into the app. The
Mac and phone must be on the same Wi-Fi network — the server answers only
local-network addresses and rejects anything routed over the internet.

Each code is single-use and expires after five minutes. Reopening the
window always mints a fresh one.

To remove a paired phone, open **Settings › Phone**, find the device in
the list and click **Remove**. Its credentials are deleted immediately and
any subsequent request from that phone is rejected.

See [docs/phone-link-protocol.md](docs/phone-link-protocol.md) for the
wire-level details.

## What it reads

### Code Switch R integration

Linked quotas show inactive periods explicitly. Brand icons are bundled offline
from `@lobehub/icons-static-svg` 1.73.0 (MIT; license in
`Sources/CodeSwitchIcons.bundle/LICENSE.txt`), using the same color aliases as
Code Switch R. The PNG resources total about 1.7 MB and require no network access.
The provider editor's searchable Brand icon menu previews all 723 bundled SVG variants
under `Sources/CodeSwitchIcons.bundle/SVG`, using their matching PNGs for
reliable SwiftUI rendering. Selections are saved locally;
monochrome icons follow the foreground color and colored variants retain their
brand colors, including fixed palettes without a `-color` filename suffix.
Kimi uses background-aware colors for visibility.

With a compatible Code Switch R running on the same Mac, Codenotch automatically
appends its current tray suppliers after your existing providers. Active requests
select the active suppliers; idle platforms show their default supplier. Hover a
ring for quota, balance, reset time, calling status and daily statistics. Disable
this on the dedicated **Settings → Code Switch R** page.

While integration is enabled, Codenotch subscribes to all providers whose switch
is on or which were automatically disabled by quota, including hidden platforms
and platforms without proxy hosting. Manually disabled providers are excluded.
Settings retains the complete received list. The notch scope can follow the tray
(the default), show all eligible providers, show only providers not exhausted,
show only exhausted providers, or show only providers with active requests.
Unknown quotas remain visible under "Not exhausted". Any valid finite quota
reaching zero marks a provider exhausted; automatic quota disable also does so.
Active or waiting sessions can temporarily restore a filtered provider, but
manual hiding always wins. Existing scope, hidden-provider and order preferences
are preserved. Older publishers show an upgrade message and use the available
full list, or fall back to the tray when full-list support is absent.

The same page shows compact supplier rows with today's requests and cost plus
the most-used allowance or a quota error. Expand a row for success rate, tokens,
latency, speed, all quotas and reset times. Drag a row by its handle to reorder
linked suppliers in both Settings and the notch; the order is saved only in
Codenotch and does not change Code Switch R priorities. Clear search before
reordering. An insertion line shows whether the drop goes before or after a row;
cancelling clears the drag state. Both views use the same name-based default order.
The Settings window can be resized from its edges and remembers its
size and position. Missing data stays distinct from zero.
Warning colors follow the notch's usage thresholds. Providers
retained only for session association keep their visibility control but show no
cached statistics or quotas as current readings.
Search by name, platform or supplier ID, and hide individual linked suppliers. Choices are
saved by platform and provider ID, apply in every scope, and also hide associated
session activity. Hidden entries remain available to restore, including while
offline. Local accounts and Code Switch R provider switches are unaffected.

Full mode additionally reads `codenotch-providers-v1.json` in the same cache folder
and renews `codenotch-subscription-v1.json` every five seconds. Only an active
subscription enables extra collection and quota jobs. Turning it off or quitting
revokes that subscription; a crashed consumer expires after 15 seconds. Full data
is written only on changes and decoded off the main thread only on new revisions.
It does not read Code Switch R credentials or query suppliers itself. Supplier
changes normally appear within two seconds; quota and statistics become eligible
for refresh every 60 seconds in Code Switch R, including while its tray is closed.
Tray and full mode share four query workers, so slow suppliers may take longer.
Normal exit
removes the linked providers; a heartbeat older than three seconds also hides
them. They return automatically when Code Switch R reconnects. Both applications
must include this integration; older installed versions do not publish snapshots.

With the activity integration on both sides, Claude Code and Codex CLI hooks
can also attach a live session to the supplier that actually handled its latest
request. The optional `sessionBindings` field in each platform snapshot uses
SHA-256 of `<tool>\n<trimmed session id>` (lowercase hex), plus supplier identity,
icon, a monotonically increasing route sequence and a millisecond timestamp.
Code Switch R records this independently of session affinity, including fallback
attempts, and retains at most 4,096 recent associations for 24 hours. It exports
no prompts, tool arguments or credentials. Claude native subagent routes are
excluded when their agent-id header identifies them, so they cannot move their
parent's indicator.

Waiting sessions keep their supplier visible after requests settle, with the
last available quota reading. When an association cannot be established, or the
bridge disconnects, the session appears under its CLI tool instead. The same
fallback applies until an association is newer than the current submitted turn;
when the turn's start event was missed, the latest explicit association for the
same session is used instead. A late association moves the session to its supplier
and removes the CLI entry if no unresolved sessions remain. Unlinked CLI entries
say **Provider not linked yet**, since they do not query usage themselves.
For Codex, an unlinked CLI entrance is shown only while an answer or approval is
needed, or briefly after completion. Answering removes that empty entrance even
if the hook still reports ongoing work. Native Codex activity also carries the
thread ID from its existing database index, so it can resolve the same supplier
and merge with hooks without reading rollout contents. An empty local Codex
placeholder is suppressed beside linked suppliers; accounts with readings,
authentication problems or query errors remain visible.
**Settings → Notifications → Codex activity** optionally enables completion
detection from recent local Codex log events. It is off by default, so hooks
remain the default completion source. Enabling it reads at most the final
256 KiB of a rollout and uses turn lifecycle events; both modes retain database
thread IDs and Code Switch R session associations. The choice is saved and
takes effect on the next activity poll.
The same event is announced once even if its supplier changes. Older snapshots keep the
existing request spinner without guessing which supplier a question belongs to.

### Local providers

| Provider | Source | How |
|---|---|---|
| **Claude Code** | official | Claude Desktop's own cached usage response, where Desktop is running and signed into the same account. Then Claude Code's own `/usage`, asked of the installed `claude`. Then the OAuth token in the login keychain, against the endpoint that command uses. |
| **Cursor** | official | The editor's signed-in session in its local SQLite state, or the `cursor-agent` login, from the keychain or from `~/.grok/auth.json` — no separate sign-in. |
| **Codex** | official | Using the local Codex sign-in. Shows the 5-hour and weekly limits when available, plus extra limit windows when the account has them. |
| **DeepSeek Platform** | derived from official Platform responses | Explicit sign-in in Codenotch's own WKWebView, then the Platform account summary and API-key/model usage endpoints. Shows funded/spent balance, 30-day tokens/cost, requests and API-key count. |
| **DeepSeek Harness** | official API balance + local session transcripts | Queries `GET https://api.deepseek.com/user/balance` with `DEEPSEEK_API_KEY` from `~/.dsh/.credentials.yaml` and sums cumulative transcripts in `~/.dsh/sessions`. Shows prepaid credit usage (`Credits`), scaling funded balance dynamically above `$2.00` USD and reporting 100% used when credits are depleted. Configurable note format (`remaining`, `spent`, `compact`) in Settings. See [DeepSeek Harness details](docs/providers/deepseek-harness.md). |
| **Antigravity** | official where licensed, otherwise a request count | Antigravity's local language server first, then Google's quota endpoint; a plain count when neither will answer for the account. |
| **GLM** | official | Z.ai's Coding Plan monitor endpoint, with a key borrowed from whichever coding tool already holds one — Claude Code's `settings.json`, ZCode, or OpenCode. |
| **MiniMax** | official where a Coding Plan key is used, derived from official Platform responses for the in-app sign-in | A Coding Plan key pasted in Settings, or explicit sign-in in Codenotch's own WKWebView. |
| **QianwenAI** | derived from official console responses | Explicit sign-in in Codenotch's own WKWebView, then the console's own Token Plan gateway. Shows the plan's credits window for whichever period the console reports — weekly or monthly. |
| **Qwen.ai** | derived from official web-console responses | Explicit sign-in in Codenotch's own WKWebView to chat.qwen.ai, then the console's own entitlement endpoints with its web session. Shows weekly subscription credits remaining. The `qwen code` CLI login alone cannot report a balance — it only sees quota exhaustion. |
| **Ollama (Local)** | local runtime | Automatically detected local models, RAM/VRAM, unload time and context. Optional response capture adds thinking and generation speed. |
| **LM Studio** | local runtime | Loaded models from LM Studio's own listing, what each one is doing (prompt, generating, queue) from its SDK socket, and speed, context use and tokens per day from its server log. No relay needed. |
| **Grok** | official | The Grok CLI session in `~/.grok/auth.json`, against the same credits billing endpoint `/usage` uses. |
| **oMLX** | local runtime | Loaded models from oMLX's own status listing, what each one is doing (prompt, generating, queue) from its admin activity endpoint, and speed and tokens from `~/.omlx/logs/server.log`. |
| **Droid** | official | The `droid` CLI's own login in `~/.factory`, decrypted with the key it keeps in the login keychain, against the `/api/billing/limits` endpoint Droid checks before warning about a limit. Shows Standard usage for the 5-hour, weekly and monthly windows, plus Droid Core and any Extra Usage balance when they are in play. The token is never renewed here: Droid renews it whenever it runs. |
| **OpenCode** | official | The Go plan's official usage endpoint, called with the `oc_sk_` console key OpenCode stores at `auth.json` `"opencode"` when that key is present. A leftover `opencode-go` `sk-` key is not used in that case. |
| **Command Code** | official | The GOAT plan's `/alpha` billing endpoints, with the key the Command Code app writes to `~/.commandcode/auth.json`. Further accounts are read from `~/.commandcode-<slug>` homes. |
| **GitHub Copilot** | official | GitHub's Copilot quota endpoint, authenticated with the GitHub CLI session already on the Mac (`gh auth login`). |
| **Gemini API** | local token usage | Token usage from Gemini CLI, OpenCode and Hermes, with an optional monthly token budget in Settings. |
| **Kimi** | official | The Kimi Code CLI session in `~/.kimi-code/credentials/kimi-code.json`, against the same `/usages` endpoint the CLI's `/usage` asks. Shows the 5-hour rate window, weekly or monthly quotas, and Kimi K model quotas. |
| **Kiro** | official | The kiro-cli session already on this Mac, against the same `/usage` that command prints. Shows monthly credits. Further accounts are read from `~/.kiro-<slug>` homes. |
| **Amp** | official subscription percentages; derived free-allowance percentage | The Amp CLI login in `~/.local/share/amp/secrets.json`, against Amp's `userDisplayBalanceInfo` endpoint. Shows Agent and Orb usage, or the Free allowance and replenishment rate. See [Amp details](docs/providers/amp.md). |
| **Apify** | official | The `apify login` session already on this Mac (`~/.apify/auth.json`, or the token the CLI keeps in the keychain), or a token pasted in Settings or exported as `APIFY_TOKEN`, against the `/v2/users/me/limits` endpoint the Console's Billing page draws from. Shows this cycle's platform spend against the account's monthly usage limit. See [Apify details](docs/providers/apify.md). |
| **Venice** | official | A Venice API key, pasted in Settings or exported as `VENICE_API_KEY`, against the `/api/v1/api_keys/rate_limits` endpoint. Shows the prepaid balance (USD, with DIEM and bundled credits in the detail line); there is no cap to measure against, so the ring fills only when every balance is gone. |
| **Kilo** | official | The Kilo CLI's own sign-in (`~/.local/share/kilo/auth.json`), against the same coding-plan quota and balance endpoints the CLI asks. Shows the plan's quota windows and the credit balance. |

Codenotch supports automatic credentials from local tools and independent manual
credentials. Settings → Accounts lets you add multiple accounts for the same
provider, choose a brand/system/image icon, edit, reorder, disable or delete a query.
Existing providers and their enabled states migrate on first launch. Deleted
entries stay deleted; new local profiles can be added from the editor.
Existing configurations can add GitHub Copilot or Gemini API through
**Add provider → Automatic → Local provider**. Drag a provider's handle to
reorder it.
Kimi and Kiro are added once with their switches off. Existing account choices
are preserved, and deleting either new entry keeps it deleted after relaunch.

Manual queries accept the credential required by the selected endpoint: for
example, Claude's OAuth access token, Cursor's Cookie, or a GLM API key. Manual
mode never falls back to another account on this Mac. Credentials are stored in
Codenotch's own macOS Keychain entries. Disabling a provider stops queries and
forgets readings; deleting it also removes its saved credentials and icon.

### Query templates

Choose a built-in query, an official balance template (DeepSeek, StepFun,
SiliconFlow, OpenRouter, Novita), NewAPI, Sub2API, GLM/Kimi/MiniMax Token Plan,
or custom JavaScript. Templates are editable. **Test query** previews results
before saving, and **Primary metric** selects the value shown beside the icon.
Other metrics and reset times appear on hover. Balances without a total are
shown as amounts, without inventing a percentage; unlimited quotas are distinct
from zero balances. Long provider lists and quota details can be scrolled.

Each entry has active and idle refresh intervals in **seconds**, defaulting to
60 and 300. Each interval starts when the previous refresh finishes, so slow
queries do not trigger continuous retries. Activity uses the app's existing local session signal; manual
accounts do not inherit local account sessions. Automatic refresh can be turned
off independently. Rate-limit responses defer retries, and failures mark the
last successful reading stale. Changing credentials or the query clears it.
Clicking a ring retries a failed query; the card shows when a refresh is running
or when a rate-limit cooldown ends. A timed-out query releases the refresh slot
even if its underlying I/O is slow to cancel. The timeout includes reading manual
credentials; a late credential read cannot start another query. Late results are discarded, and a
successful retry restores the normal reading and ring color.
Cancellation before or during script startup also cancels the worker and stops
its helper process; cleanup does not depend on the deadline operation starting.

Scripts return `{ request, extractor }`, matching Code Switch R's query shape:

```js
({
  request: {
    url: baseUrl + '/user/balance',
    method: 'GET',
    headers: { Authorization: 'Bearer ' + apiKey }
  },
  extractor: response => ({
    key: 'balance', label: 'Balance', remaining: response.balance, unit: 'USD'
  })
})
```

Available variables are `baseUrl`, `apiKey`, `accessToken`, `cookie`, `accountId`
and `userId`, also accessible through `variables`. Legacy quoted placeholders
such as `'Bearer {{apiKey}}'` are supported. Store secrets in credential fields
rather than embedding them in scripts. The extractor may return one item or an
array of up to 64, with unique `key`, `label`, `used`, `total`, `remaining`,
`unit`, `unlimited`, `nextReset` (ISO 8601), and `isValid` fields. A progress ring
requires a positive total and enough data to calculate used quota.

Scripts run in a separate JavaScriptCore helper process with no exposed file or
command APIs. Codenotch performs the HTTP request using an isolated session;
redirects are rejected and responses are limited to 2 MB. The configured timeout
limits the whole query, including the HTTP request and script execution; reaching
it cancels the request and terminates the script. Automatic and manual built-in
queries also use this deadline, although a provider may fail earlier under its
own network timeout. Query templates depend on provider endpoints and may need
updating when a provider changes its response. Saved scripts are preserved when
templates change; selecting another query method and then the desired template
loads its latest code.

Most providers borrow a credential or session from a tool already on your Mac.
DeepSeek is the explicit browser-login exception: it never reads a browser's
cookies or credentials, and only makes requests after you choose **Sign in to
DeepSeek** from Codenotch. MiniMax is the same kind of exception — a key you
paste in Settings, or an explicit WKWebView sign-in. It never opens a browser's
cookie store.

Ollama Cloud accepts an API key in Settings. Switching a provider off stops its
usage polling and forgets its readings; borrowed accounts stay signed in to
the tools that own them.

**Local Ollama is detected automatically.** Configure its address or stop monitoring in **Settings → Ollama**.
Each loaded model gets a notch cell; reorder or hide it in **Settings → Accounts**.
Hover for RAM/VRAM, unload time, context limit and quantization.

For generation speed (**tok/s**) and live **Thinking**, enable **Measure speed and thinking**
in Settings → Ollama, keep Codenotch open and connect through its local relay:

```sh
OLLAMA_HOST=http://127.0.0.1:11435 ollama run gemma4:e4b --think
```

Speed updates after completed native Ollama responses; thinking requires streamed
reasoning. Direct requests to Ollama's default port (`11434`) only provide model
detection. Monitoring never initiates inference or saves prompts, reasoning or replies.
See [Ollama details](docs/plans/2026-09-07-local-llm-provider-plan.md).

**Local LM Studio is detected automatically** on the port LM Studio's own settings name
(1234 unless you moved it). Configure the address or stop monitoring in **Settings → LM Studio**.
Each loaded language model gets a notch cell; embedding models are left out. The cell shows the
last response's **tok/s** and its ring fills with how much of the loaded **context** the last
request used. A white arc turns while the model reads a prompt or generates, and becomes a ring
of dots when requests are queued behind it. Hover for context used, tokens and requests today,
reasoning share, speculative-decoding acceptance, model size, quantization and context limit.

Nothing has to be pointed at Codenotch: what a model is doing comes from LM Studio's SDK socket
on the same port (the one `lms ps` uses), and speed and tokens come from `~/.lmstudio/server-logs`,
which LM Studio writes for every request from any client. Only counts and timings are read from
those files, never a prompt or a reply. Responses through the OpenAI-compatible endpoint carry no
clock, so their speed is timed from the generating phase and marked `~`. If LM Studio's server is
set to require an API token, paste one in Settings → LM Studio (or export `LM_API_TOKEN`); without
one, requests are sent with no Authorization header at all.
See [LM Studio details](docs/plans/2026-09-10-lm-studio-provider-plan.md).

**Local oMLX is off by default**; once it is switched on in the provider list, it is found on the
port `~/.omlx/settings.json` names (8000 by default). The API key is borrowed from the same file, or from `OMLX_API_KEY`, and is never
stored or logged by Codenotch. Configure the address or stop monitoring in **Settings → oMLX**.
See [oMLX details](docs/plans/2026-10-08-omlx-provider-plan.md).

Settings lists the connected providers in the order the notch draws them, and
you can drag one by its handle to move it. The order is remembered across
launches. A provider you switch back on joins the end of that list rather than
reclaiming an older position, so nothing you cannot currently see jumps ahead
of something you placed deliberately.

It also answers **"is it still working?"** — a thin arc spins inside a
provider's ring while a session is busy, and becomes a pulsing amber ring when
one is blocked waiting on you. Hover for every live session by name, where it
is running, and what it wants.

Two Claude Code logins can have separate rings. A work profile created with
`CLAUDE_CONFIG_DIR=~/.claude-work claude` can be selected under **Add provider →
Automatic → Local provider**, with its own limits and sessions.
Available `~/.claude-<slug>` directories are discovered at launch, and you can add
or rescan profiles in **Settings → Accounts → Additional Accounts** without
restarting. Accounts that Escouade keeps under `~/.escouade/claude/<name>` are
found the same way. The initial
list places the default first and the other profiles alphabetically; subsequent
ordering follows your saved provider list.

An account you only use in the Claude desktop app has no directory of its own,
so it has no ring yet. While one is in use, the ring that is shown is named for
its own account (**Claude Gmail**, not just **Claude**), so you can tell which
one it is. To give the desktop account a ring, sign in to it once from Terminal
and restart Codenotch:

```sh
CLAUDE_CONFIG_DIR=~/.claude-desktop claude
```

Codex accounts work the same way: `~/.codex` stays the **Codex** ring, and each
used `~/.codex-<slug>` directory adds a **Codex (slug)** ring with its own limits,
activity and Settings row. Profiles are discovered automatically, default first,
then alphabetically, or can be added in **Settings → Accounts**. To connect a second
account from the terminal, sign in through Codex CLI using a separate home directory:

```sh
mkdir -p "$HOME/.codex-work"
CODEX_HOME="$HOME/.codex-work" codex -c 'cli_auth_credentials_store="file"' login
```

Choose the second account during sign-in (or choose **Open account source** from the new
row's menu in **Settings → Accounts**). Run that account's CLI sessions with
`CODEX_HOME="$HOME/.codex-work" codex` as well. Repeat with another name, such as
`.codex-personal`, for more accounts. Settings shows each account's email and
profile directory; each ring can be reordered, switched with **Use Only This**, or
switched off independently. Switching one off forgets only its Codenotch readings
and leaves the Codex login intact.

Codenotch reads each profile's `auth.json`; keychain-only or API-key-only
logins cannot provide these ChatGPT account limits. It never copies, refreshes
or writes Codex credentials. If a login expires, use that profile's Codex CLI
to renew it. Directories outside the `~/.codex-<slug>` convention are not
discovered automatically.

Kiro has no setting for a second account: kiro-cli keeps its login under `$HOME`.
Each `~/.kiro-<slug>` directory kiro-cli is signed into therefore adds a
**Kiro (slug)** ring with its own credits and Settings row:

```sh
mkdir -p "$HOME/.kiro-work"
HOME="$HOME/.kiro-work" kiro-cli login
```

Sign in with the second account and restart Codenotch, then switch the new
row on in Settings (extra accounts start off). A directory is only picked up once
kiro-cli has a token in it. Codenotch asks `/usage` of the same `kiro-cli` with
that `HOME` and never copies, refreshes or writes these logins.

## Session notifications

For **Claude Code and Codex CLI**, open **Settings → Notifications → Hooks**
and install the integration separately for each configuration directory. Existing
third-party hooks and other JSON settings are preserved. Repair updates only
Codenotch entries; uninstall removes only those entries. Additional profile
directories can be selected there. No CLI configuration is changed at launch.
Uninstall also clears that directory's activity immediately and ignores hooks
still emitted by an already running CLI until the integration is installed again.

After installation, start a new CLI session. **Codex additionally requires you
to open `/hooks` and review/trust the Codenotch definitions**; changed definitions
need review again. See the [official Codex hooks documentation](https://developers.openai.com/codex/hooks).
The installed indicator and last received event are separate: installation alone
does not prove that a CLI has loaded or trusted the hooks. Use a current CLI
version that supports the configured lifecycle events; older versions without
hooks retain only their existing monitoring capabilities.

Hooks report a submitted turn, question-tool calls, approval requests and an
explicit turn stop. Questions are recognized as tool events, not inferred from
punctuation in an ordinary reply. The helper sends bounded metadata over a
private local Unix datagram socket and exits without approving, denying or
answering anything. Codenotch does not need to be running for the CLI to proceed.
The helper briefly retries a full socket queue. Codex approvals without call IDs
are reconciled against in-flight calls of the same tool; ambiguous parallel calls
retain the waiting mark until all candidate calls finish.
For question and approval completion events with an ID missing on one side,
only a unique matching invocation of the same tool can clear the wait. Different
explicit IDs and ambiguous parallel calls are not merged. A permission event
that supplies the ID for a unique anonymous question replaces that question's
anonymous record. Multiple anonymous questions stay distinct; when completion
ownership cannot be determined, the wait remains until an explicit turn stop,
interruption, session end, or new turn. Routing and completion
matching failures log only reason codes and counts when their state changes.
Return to the original application to answer or approve; the panel does not
offer remote approval controls.

While running, the existing spinner is unchanged. A waiting session adds an
amber breathing ring and question-mark badge while retaining the supplier logo,
on the top notch and either screen edge. Reduced Motion keeps the waiting mark
static. Waiting takes priority if another session on the same supplier is still
working. Hover for sessions and click a row to activate its application; overflow
rows remain available from the “and N more” menu. A temporary activity-only entry
is removed shortly after completion, while a waiting entry stays visible.

Claude's local session records remain a fallback, merged with hook events by
process. A newer explicit Claude status can replace a missed hook transition.
Codex's older log-write heuristic remains a running-only fallback:
silence in the log is never treated as a completed turn. Desktop applications,
IDE extensions and other CLI tools retain their previous monitoring paths.

With Claude Code or Codex CLI hooks installed, submitting a message opens the
notch for five seconds. In **Settings → Notifications → When a turn starts**,
switch this off or choose 3, 5 or 10 seconds independently of completion alerts.
Start sounds default to off, with `8bit_start` selected when enabled. Opening a
CLI session, running tools or resuming after approval does not trigger this alert;
desktop apps and activity monitoring without hooks do not infer turn starts.

The notch also opens itself for five seconds when an agent stops working, or stops
to ask you something, and sounds the system alert. Clicking it while it is open
brings that session's application to the front.

The app, not the tab. A session publishes its pid and nothing else — no window,
no tab, no tty — so the app is found by walking up the process tree from the
agent to whatever launched it. Choosing the *tab* inside that app needs the
terminal's own scripting interface, and there is no general one: Terminal.app
and iTerm2 can match a tab by tty, Warp and Ghostty publish no scripting
dictionary at all. So the app is raised for everybody and the tooltip names the
session, which leaves the last hop one keystroke rather than working for two
terminals and silently doing nothing in a third.

Both halves switch off separately in Settings, because they fail differently:
the peek is no use behind a full-screen window, and the sound is no use in a
meeting. Started, finished and waiting events each have their own sound choice
and preview button. All three share a volume control with a continuous slider
and percentage display; previews remain available with notification sounds off.
The six bundled CodeIsland `8bit_*.wav` sounds are available in every sound picker,
alongside macOS and user-installed sounds, without requiring CodeIsland at runtime.

The sound is played as a file on the ordinary output rather than handed to
`NSSound` as a system alert. A system alert goes through the interface
sound-effects channel, which System Settings → Sound can switch off — and on a
Mac where it is off, `NSSound.play()` reports success and nothing is heard.

Only *leaving* busy counts. A question being answered is not a piece of work
ending, and a session whose file disappears mid-turn — which is what quitting
Claude Code looks like — is not announced at all, since there is no window left
to jump to. Nothing is announced from the first reading either: every session
already running at launch arrives with no history, and treating that as a
transition would ring once per open window on every start.

That transition rule applies to the fallback monitors. A fresh, explicit hook
turn submission or request for input is announced even if it is the first event seen for that
session. Hook cancellations and process exits are silent; replayed notifications
are deduplicated. Several events arriving together produce one sound and peek,
with waiting taking priority over finished, then started. Disabled and outdated
events are skipped before choosing an announcement.
After a waiting alert is displayed or sounded, new start alerts are suppressed
for its configured duration, or until that wait is resolved. Suppressed starts
are not replayed later; completion and new waiting alerts remain available.
When a submission omits its turn ID, later tool events can supply it without
discarding the start alert or resetting the turn's activity.

## Alerts

A provider's headline limit crossing **80%** — and reaching **100%** —
becomes a system notification: once per crossing, never repeated while it
stays crossed, and again only after the window has genuinely rolled over.
Each provider can be muted from its own row in Settings, and macOS permission
is asked on the first real alert rather than at launch.

## Placement

Right-click the notch to open **Settings…** or **Edit position**. The bar has
no separate settings or move handles by default.

Appearance → **Secondary quota ring** shows another quota period beside the main
ring. Code Switch R uses the next available period in its supplied order, so a
weekly main ring can have a monthly second ring. Balance-only, unlimited and
invalid quotas do not become a second ring. The inside ring temporarily yields
to the working indicator; the outside ring remains visible.

**Dashed weekly ring** draws this secondary quota ring with dashes, including
Code Switch R periods. **Usage Limits** sets the colour thresholds for watch
and critical usage (50% and 70% by default), across rings, quota cards and
Code Switch R details. Actual limit and reset notifications keep their existing
rules. **Dark glass** keeps the notch and its cards dark while retaining glass
transparency; reduced transparency still uses the opaque surface.

**Show usage pace** also applies to Code Switch R details for 5-hour, daily and
weekly quotas with a reset time. Monthly and custom periods need an exact cycle
length before their pace can be calculated; their quota rings still work.

Right-click the notch and choose **Edit position** to drag it along any of the
four edges or onto another display. Release to save; press Escape to cancel.
The position survives relaunches. A disconnected display temporarily falls back
to the main display and restores when reconnected, unless you save a new position.
Changing the edge in Settings centres the notch on that edge of the selected display.
On a Mac with a hardware notch, dragging near the top centre snaps into it;
other top positions stay below the menu bar.

Settings → Appearance can show the notch on one display or every display.
Each display expands independently; the chosen edge and relative drag position
are shared. In single-display mode, choose a named display or follow the active
window. Option-drag also nudges the notch along its current edge.

The notch lives on any of the four screen edges. Right and left keep a
vertical column; top and bottom lay the readings out side by side. It pins
itself to the physical screen edge, so showing or hiding the Dock does not
move it. Hold Option and drag to move along the selected edge; each edge
remembers its position. On a Mac with a hardware notch, the top
placement takes its exact shape, so the two read as one rather than as a bar
parked underneath it.

Along that edge it sits wherever you put it: hold ⌥ and drag the notch to
slide it, and each edge remembers where you left it, so moving the notch to the
top and back does not lose the place you chose on the right. **Recentre** in
Settings → Appearance puts the current edge back in the middle.

**Size** in the same place draws the whole notch — rings, text, tooltip and all
— smaller or larger. Medium is the size it was designed at.

At rest it is a small pill on the screen edge that unfolds when the pointer
reaches it — configurable in Settings to always show, or to hide entirely.
Settings live in an orb below the notch: an arc at rest, a gear on hover.

Clicking the notch while it is open keeps it open, so it stays put while you
read it; clicking it again lets it fold away as usual. That click has to land
on the body itself, since a ring takes its own click to refetch that provider
and the orb takes one to open Settings. Right-clicking offers the same thing as
a menu item, **Keep open**, ticked while the notch is being held open, which is
the surer way to release one that was kept open by accident. The item follows the same persistent visibility setting as Settings → Appearance.

In Settings → Appearance, enable **Show move handle** to add a drag handle
on every display. It is off by default and the choice survives relaunches;
**Edge** still changes the notch's screen edge while the handle is hidden.

Click the move handle or choose **Edit position** from the right-click menu to
enter position editing. You can also drag the handle directly. Move the capsule
anywhere along any screen edge, including on another display; release after
dragging to save, or press Esc to cancel. Four dashed outlines mark the centered
positions on the current display. The capsule snaps near a center and highlights
its outline; drag farther away to release it. Centers follow the usable screen
area, except the top center joins the physical notch on MacBooks that have one.

Below it, **Show settings button** independently adds a settings arc at the
opposite end. Hover to reveal the gear and click to open Settings. Both controls
are hidden by default, remember their choices and apply to every display.
The transparent space between the two handles passes clicks through to the desktop.

In Settings → Appearance → Reset time, choose **Time remaining** for countdowns
like "Resets in 3 Days 3h". **Reset date** keeps the reset date and time, with
minutes shown when less than an hour remains.

Appearance has separate **Interface accent color** and **Notch accent color**
choices. The interface colour applies to Settings and What's New; the notch
colour applies to rings and detail cards on every display. Each choice is saved
independently and takes effect immediately. Both default to the device accent;
fixed presets are available for pink, red, orange, yellow, green, teal, blue,
indigo, purple and off-white. Upgrading preserves the previous colour for both
choices, which can then be changed independently. Warning and error colours
keep their existing meaning.

The app itself can show a Dock icon, a menu bar item, or neither. The menu bar
item is the Codenotch icon until you switch on **Show limit information in
menu bar** under Settings → Appearance → App; then it shows the five-hour
limits of the providers you choose there — the provider's mark, the share used
and the time until it resets, like `72% · 2h 18m | 41% · 4h 05m`. Choosing
what the bar shows never changes what Codenotch reads, and with nothing chosen
the icon comes back. Its menu has the full readings either way.

## Updates

Codenotch updates itself. [Sparkle](https://sparkle-project.org) checks daily
and installs in the background without prompting; Settings says so and can
switch it off. Every update is EdDSA-signed, so nothing installs that wasn't
built and signed by the maintainer.

## Building

```sh
brew install xcodegen create-dmg   # once
make run                # generate, build, launch a Debug build
make test               # unit tests
```

No signing identity is required for either. `make release` — which archives,
notarizes, and produces a signed auto-update feed — needs a Developer ID
certificate and an App Store Connect notary profile, and is only ever run by
the maintainer to cut an official release. See
[CONTRIBUTING.md](CONTRIBUTING.md). GitHub Actions runs tests, packages the DMG,
and publishes a release only when a version tag such as `v1.6.2` is pushed.
Branch pushes and pull requests do not trigger a separate CI workflow.

A Debug build is ad-hoc signed, which means it has no stable code identity, so
macOS cannot match it to a saved keychain "Always Allow" — the prompt to read a
tool's token returns on every launch. To make the grant stick during local
development, sign the built app with a stable self-signed identity:

```sh
Scripts/sign-local.sh   # signs /Applications/Codenotch.app (pass a path to override)
```

It creates a reusable `Codenotch Local Signing` certificate in your login
keychain (no Apple Developer account needed) and re-signs the app. Grant the
keychain prompt once more after signing; it will not ask again.

Each successful stable tag release includes `Codenotch.dmg` and a real
Sparkle-signed update in `appcast.xml`. GitHub Actions requires only the
`SPARKLE_EDDSA_KEY` secret for the default ad-hoc build; no Apple Developer ID
or notarization is required. First launch may require approval in macOS
Privacy & Security. Apple signing remains optional via `RELEASE_SIGNING=true`.
See [Sparkle key setup](CONTRIBUTING.md#sparkle-key-setup) for configuration.
Before publication, CI verifies the DMG signature against the app's embedded
public key. Feed metadata is checked again from the published attachment before
promoting the highest stable version to Latest. Older tags cannot move it
backwards. Settings → Check now can install a newer compatible release through
Sparkle; existing installations must trust the same update key.

Run with `CODENOTCH_DEMO=1` to see fixed sample data instead of live readings.

## Architecture

Every provider implements `UsageProvider` (`Sources/Providers/`) and declares
its own `Fidelity` — `.official`, `.derived`, or `.manual` — so the UI never
presents a guess as if a vendor had published it. `UsageStore`
(`Sources/Model/`) polls them on a timer, keeps the last good reading across
launches, and degrades every failure to a visible status rather than a
made-up percentage.

The notch itself works in one-dimensional **stack space** (`along`/`across`)
regardless of which screen edge it's on; `NotchPlacement` is the only place
that maps that back onto real screen coordinates. `NotchLayout` holds every
measurement, quoted from `docs/design/frame-124-hover-tooltip.png` so the
layout can be checked against the design frame directly.

- Design spec: [`docs/specs/2026-08-28-usage-notch-design.md`](docs/specs/2026-08-28-usage-notch-design.md)
- Implementation history: [`TASKS.md`](TASKS.md)

## The honest caveat

No vendor publishes a clean "your session limit is N% used" API for any of
these tools. Each adapter reads whatever the owning app itself reads from —
an internal endpoint, a local database, a language server's own RPC — and
those can change without notice. Every adapter's response shape is pinned by
tests, and every failure degrades to a visible status (`stale`, `needsAuth`,
`error`) rather than an invented number.

**Claude Desktop's cache:** Claude Desktop is a Chromium app, so the usage
response its own panel draws is written to an HTTP cache file under
`~/Library/Application Support/Claude`. Reading it is how the ring stays right
for people who work in Desktop rather than in the terminal — the two Claude
Code paths below both go dark when `claude "/usage"` stops printing the windows
and the keychain token has not been re-minted since Claude Code last ran, which
is an ordinary state for a Desktop user. It is strictly read-only, and narrow:
only entries whose cached URL is *this account's* `/api/organizations/<id>/usage`
are opened at all, matched on the organization Claude Code records for the
profile, so one account's numbers can never land on another's ring. No token, no
cookie, no credential and no request to Anthropic are involved. A snapshot older
than 30 minutes is not shown as live — it drops through to the paths below, and
the last good reading ages and dims as any other would. Chromium's cache format
is private and may change; if it does, the source goes quiet and the existing
ones take over. Bodies are `content-encoding: zstd` and macOS ships no decoder,
so a decode-only build of Zstandard is vendored under
[`Sources/Vendor/zstd`](Sources/Vendor/zstd) (BSD-3-Clause).

**Claude's unused resets (macOS):** the hover card shows the remaining resets
and their expiry, using the same section as Codex. Open **Settings → Usage**
in Claude Desktop for the same account to populate its reset data. That data
is read from Desktop's usage cache and is labeled as cached with the time it
was last observed. Ordinary usage refreshes do not re-date it; old usage
windows still fall back to the CLI/OAuth sources after 30 minutes. Used, paused, future,
and expired grants are hidden. There is no built-in promotion date or assumed
entitlement. As checked on September 23, 2026, the OAuth usage endpoint does
not expose the grants (`ineligible_reason: surface`), so a CLI/OAuth-only
setup cannot show them yet. Codenotch displays availability only; redeem a
reset in Claude. See [the provider notes](docs/providers/claude-resets.md).

**Keychain:** Claude's readings do not use it where Claude Code is installed.
Claude Code files a *new* keychain item on every token rotation, and the new
item's access list does not carry this app, so an "Always Allow" granted
against the old one stops working about an hour later — asking `claude` itself
avoids the question entirely. Where the keychain is still the source (no
Claude Code on the machine, or Antigravity), the app is signed with a stable
Developer ID identity so a grant survives rebuilds, and the secret is read
only when the owning app has actually changed it — checked via the item's
modification date, which isn't behind the same access prompt as the
credential — so a valid grant does not mean a prompt on every poll.

Choosing **Deny** for Claude's requested keychain access stops its usage reads,
including CLI and Desktop-cache fallbacks, until **Allow access…** is requested
again. This choice survives relaunches. Claude's automatic renewal runs from a
dedicated temporary directory with session persistence disabled and strict MCP
configuration.

**Rate limits:** Claude's endpoint returns 429 if polled too hard, with an
unhelpful `Retry-After: 0`. The back-off treats that as a floor-raiser only —
60s, doubling per consecutive 429, capped at 15 minutes — and the deadline is
persisted, so relaunching during a penalty waits instead of spending an
attempt on it. Polling drops to every 5 minutes when nothing is running, and
right-clicking the notch offers **Refresh now**.

**Logs:** the app has no window, so anything worth diagnosing goes to the
unified log.

```sh
/usr/bin/log stream --predicate 'subsystem == "com.vinz.codenotch"' --level debug
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE) © 2026 Vinz
