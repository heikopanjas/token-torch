# Token Torch — Development Guide

Last updated: 2027-01-01 (Fable-only resets are labeled; Codex spend limit and reached type decode as objects; Codex reset expiry)

This file provides comprehensive guidance to Claude Code and developers when working with this repository.

## Before You Start

Run `/init-session` at the beginning of each new session, OR read this entire file before proceeding.

**DO NOT** make code changes or commits until you have done one of the above.

## Project Overview

**Token Torch** is a macOS Swift application for monitoring **Anthropic** and **OpenAI** organization usage, plus **personal subscription quotas** for Claude Code, ChatGPT/Codex, Cursor, and GitHub Copilot. Anthropic uses `--list-workspaces` / `--workspace`; OpenAI uses `--list-projects` / `--project` (or `default` for null scope). Org-wide usage is the default when no scope flag is set.

- **Anthropic**: billed costs per model from the Admin API `cost_report`.
- **OpenAI**: completions token usage + native billed costs from `/organization/costs`, with input/output token cost line items aggregated into one model cost row.
- **Personal subscriptions**: rate limits and plan usage from reverse-engineered OAuth APIs (Claude/Codex/Cursor read local Keychain / auth files / Cursor SQLite on macOS) or GitHub Copilot via fine-grained PAT (Account: **Copilot requests**). Configured and viewed in the menu bar app only.

## Mission Statement

**Token Torch** helps you see where your LLM usage goes — before the invoice or rate limit does. It unifies org billing (Anthropic and OpenAI Admin APIs) and personal plan quotas (Claude Code, Codex, Cursor, Copilot) into one native macOS menu bar app. Credentials stay on your Mac; Token Torch reads them read-only and never writes back to vendor tools.

## Technology Stack

- **Language:** Swift 6.2 (Xcode `SWIFT_VERSION = 6.0` language mode)
- **Platforms:** macOS 15+ (Apple Silicon / arm64)
- **App:** AppKit menu bar app (Xcode, `Token Torch.app`, bundle `com.panjas.tokentorch`) — `NSStatusItem` + `NSMenu` with custom-view usage items; domain logic lives under `token-torch/Core/`
- **Build system:** Xcode (`token-torch.xcodeproj`)
- **Version Control:** Git

## Session Protocol

When starting a new session, read this entire file and confirm you have understood the project instructions before proceeding. Summarize the project purpose and key conventions briefly. Do not make changes until you have confirmed your understanding.

## Build and Development Commands

Binary output: `./build.sh` → `.build/Products/Debug/Token Torch.app` (Xcode Debug), and `./build.sh --release` → `.build/export/Token Torch.app`.

`build.sh` passes `SYMROOT` explicitly on the Debug build and fails if no app exists at the advertised path afterwards. Both are load-bearing: Xcode's global build-location preference (`IDEBuildLocationStyle=Custom`, e.g. `Build/Products` relative to the workspace) overrides `-derivedDataPath` for the products directory, so without the override the script silently reports a path it never wrote to and a stale app can be launched from it. A command-line build setting outranks that preference. Bare `xcodebuild test` still honors the user's preference, which is fine because it ships nothing.

```bash
# Menu bar app
open token-torch.xcodeproj
xcodebuild -scheme token-torch -configuration Debug build

# Unit tests
xcodebuild test -scheme token-torch -configuration Debug -destination 'platform=macOS,arch=arm64'

# Release archive + Developer ID export (from repo root)
./build.sh --release
./build.sh --release --notarize   # requires exportOptions.plist + notarytool profile Panjas-Notarize (--release always cleans)
```

Local notarization uses the keychain profile `Panjas-Notarize`. It holds an App Store Connect API key shared by all Developer ID apps of the team, so it is not specific to Token Torch. Create it once with `xcrun notarytool store-credentials Panjas-Notarize --key AuthKey_<key-id>.p8 --key-id <key-id> --issuer <issuer-uuid>`. Use `NOTARIZE_PROFILE=<name>` to override it. Since the key is team-wide, `notarytool history` also lists other apps' submissions. CI does not use a keychain profile: `release.yml` decodes the same kind of API key from secrets and passes it to `notarytool` directly.

### CI release workflows

- `.github/workflows/build.yml`: signed Developer ID release build for pushes and pull requests on `develop` and `feature/**`; uploads the exported app zip and creates a GitHub prerelease on non-PR runs. Prerelease tags and zip files use `token-torch-build-<run>-<yyyymmdd-hhmmss>`, where `<run>` is the workflow's run number.
- **Build numbers:** both workflows set `CURRENT_PROJECT_VERSION` (`CFBundleVersion`) to `github.run_id`, never `GITHUB_RUN_NUMBER`. Sparkle offers an update only when the build number is higher, and `GITHUB_RUN_NUMBER` counts each workflow file separately, so a prerelease could carry a higher number than the next release and never be updated. `run_id` is unique across the repository's workflows and increases over time. Local `build.sh` builds keep the project's build number 1. Never set a build number by hand.
- **Swift packages:** every `xcodebuild` call in `build.sh` and both workflows passes `-clonedSourcePackagesDirPath .build/SourcePackages`. Sparkle's tools must sit at the fixed path `.build/SourcePackages/artifacts/sparkle/Sparkle/bin/` (`generate_appcast`, `generate_keys`); otherwise they land in an opaque Derived Data path on CI runners (senor-particle commit `114e07f`). `release.yml` resolves packages first and checks `generate_appcast` with `test -x`.
- `.github/workflows/release.yml`: signed Developer ID release build + Apple notarization for pull requests to `main`; on pushes to `main`, creates the `v$(cat VERSION)` GitHub release only after notarization succeeds and refuses to overwrite an existing tag or release. Release zip files use `token-torch-v<version>`.
- Both workflows generate `CHANGELOG.md` and `BILL_OF_MATERIALS.md` and include them inside the release zip. The BOM lists every `Package.resolved` pin under Dependencies. The release changelog starts at the previous `v*` tag (`--match 'v[0-9]*'`), so the `sparkle-updates` tag never becomes its base.
- **Sparkle publishing (`release.yml`):** after notarization, the release job:
  - packages an app-only update archive `token-torch-update-v<version>.zip` (`ditto --sequesterRsrc --keepParent`) with `CHANGELOG.md` as `token-torch-update-v<version>.md`;
  - downloads the earlier archives from the `sparkle-updates` prerelease;
  - fails if the new build number is not higher than every `sparkle:version` in the live appcast (HTTP 404 means the first Sparkle release);
  - runs `generate_appcast` with the `SPARKLE_ED_PRIVATE_KEY` secret on standard input (`--ed-key-file -`), `--embed-release-notes`, `--maximum-deltas 0` and `--maximum-versions 0`;
  - validates the signed feed (one current item, https enclosure, EdDSA signature, `minimumSystemVersion` from the app's `LSMinimumSystemVersion`, `arm64`, feed signature) and uploads it as the `sparkle-<release>` artifact.

  PR runs stop there. On pushes to `main`, "Publish Sparkle Update Assets" uploads the archive and notes to the `sparkle-updates` prerelease (created with `--prerelease --latest=false`; never mark it latest) after the `v<version>` release exists. A separate `pages` job (`needs: release`) then deploys only `appcast.xml` to GitHub Pages (`https://heikopanjas.github.io/token-torch/appcast.xml`). Update archives must be published before the feed, and the release job's tag-exists guard keeps the feed unchanged on merges without a version bump. Delta updates stay off until several Sparkle releases exist.
- Both workflows run `xcodebuild test` on the `token-torchTests` target before archiving. The tests are ad-hoc signed (`CODE_SIGN_IDENTITY=-`, empty `DEVELOPMENT_TEAM`, `ENABLE_HARDENED_RUNTIME=NO`) and get no signing secrets, as in senor-particle. Hardened runtime is off because its library validation could reject the ad-hoc test bundle loaded into the test host app. The entitlements file is empty and the keychain test uses an in-memory store, so the suite needs no real signature.
- Both workflows use the `macos-26` GitHub runner image for the current Xcode/Swift toolchain.
- Standard GitHub actions in these workflows use Node 24 compatible major versions (`actions/checkout@v6`, `actions/upload-artifact@v6`, `actions/download-artifact@v8`, `actions/configure-pages@v5`, `actions/upload-pages-artifact@v4`, `actions/deploy-pages@v4`) to avoid runner deprecation warnings.
- Required GitHub repository secrets: `APPLE_CERTIFICATE_P12_BASE64`, `APPLE_CERTIFICATE_PASSWORD`, and `APPLE_SIGNING_IDENTITY` in both workflows. `release.yml` also needs `APPSTORE_CONNECT_KEY_ID`, `APPSTORE_CONNECT_ISSUER_ID`, and `APPSTORE_CONNECT_KEY_P8_BASE64` for notarization, and `SPARKLE_ED_PRIVATE_KEY` for signing the appcast. GitHub Pages must use **GitHub Actions** as its source, and the `github-pages` environment's deployment branches must include `main`. GitHub only adds the default branch (`develop`) when Pages is enabled; without `main`, the `pages` job is rejected. `APPLE_TEAM_ID`, `APPLE_ID`, and `APPLE_ID_PASSWORD` are no longer used.
- The team ID is not a secret. Each workflow's "Read Version" step reads it from `exportOptions.plist` (`PlistBuddy -c 'Print :teamID'`) into `DEVELOPMENT_TEAM` in `GITHUB_ENV`, and the archive step passes `DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM"`. `exportOptions.plist` is the single source for the team ID, as in senor-particle.
- Release notarization authenticates `notarytool` with the App Store Connect API key. This follows the senor-particle / AranetKit pattern: the base64 `.p8` is decoded to `$RUNNER_TEMP/AuthKey.p8` (mode 600), `notarytool submit --wait --timeout 30m --output-format json` runs, and the step fails unless the exit code is 0 **and** the JSON status is `Accepted`. On failure it prints `notarytool log` for the submission. The always-run cleanup step deletes the key file along with the signing keychain.
- CI imports the Developer ID `.p12` into a temporary keychain and runs the archive, export, notarize, staple, verify, package, and upload commands as separate workflow steps for debuggable logs.

### Project-specific run examples

Org billing and subscription quota are configured in **Settings** (Admin API keys on provider tabs; Copilot PAT on Copilot tab). Usage is shown in the menu bar app only.

## Configuration

**Important**: Org billing requires an **Anthropic Admin API key** (not a regular API key). Admin API keys can be generated from the Anthropic Console at **Settings → Organization → API Keys**.

### API Keys

**Admin API Key** (required for org billing only):

- Anthropic: Settings → Claude tab Admin API key (`com.tokentorch.keys.claude.adminKey`)
- OpenAI: Settings → Codex tab Admin API key (`com.tokentorch.keys.codex.adminKey`)

The service name is `com.tokentorch.keys.<ProviderID raw value>.<AppKeyKind raw value>` (`AppKeyKind.service(for:)`), so it uses the tab names `claude` / `codex`, not the vendor names. The account is always `AppBrand.keychainAccount` (`tokentorch`).

Neither API reports the API credit that comes with Claude Max / Ultra or an organization's prepaid Console balance (checked 2026-10-31). The Admin API has no balance or credit endpoint, and `cost_report` lists only costs, with no credit line items. `/api/oauth/usage` has no credit field either: `spend.balance` is null, and the new `promo_credits` key is null too.

**Personal subscription quota** uses local OAuth credentials (macOS):

- Claude Code: `$CLAUDE_CONFIG_DIR` / `~/.config/claude` / `~/.claude` credentials files, then Keychain `Claude Code-credentials-<hash>` / `Claude Code-credentials`
- ChatGPT/Codex: `~/.codex/auth.json` (or `CODEX_HOME`, `~/.config/codex`, Keychain `Codex Auth`)
- Cursor: `~/Library/Application Support/Cursor/User/globalStorage/state.vscdb` → Keychain `cursor-access-token`
- GitHub Copilot: fine-grained PAT with Account **Copilot requests** permission, pasted in Settings → `AppKeychainStore` (`com.tokentorch.keys.copilot.personalAccessToken`). Classic `ghp_` / `read:user` tokens are rejected (HTTP 401).

These APIs are undocumented and may change; reference: [OpenUsage provider docs](https://github.com/robinebers/openusage/tree/main/docs/providers).

Reference response bodies for the subscription usage endpoints live in `docs/`: `claude-code-usage-response.json` (`GET https://api.anthropic.com/api/oauth/usage`), `codex-usage-response.json` (`GET https://chatgpt.com/backend-api/wham/usage`), and `copilot-usage-response.json` (`GET https://api.github.com/copilot_internal/user`). They are documentation only, not test fixtures. Keep identifying values as placeholders, never real account data. That covers user/account IDs, emails and logins, and in the `*.headers.json` files also `anthropic-organization-id`, `anthropic-workspace-id`, request IDs (`request-id`, `x-oai-request-id`, `x-github-request-id`), `cf-ray`, `Etag`, and the signed `report-to` URL. When a provider's decoded fields change, update the matching file. `docs/unused-usage-response-fields.md` records, per capture and with its UTC timestamp, every field the responses carry that Token Torch does not read. Check it before adopting a new field. After a new capture, add a new dated section at the top and leave older sections unchanged.

Refresh them from live data with `"Token Torch.app/Contents/MacOS/Token Torch" --capture-usage-responses docs` (`UsageResponseCapture` in `token-torch/Core/Services/`). `main.swift` checks for the argument right after the PTY bootstrap and before `NSApplication` starts. When it is present, the capture runs each provider through `UsageOrchestrator.fetchSubscription(provider:interactive:)`, which is the same import, auth-recovery and repair path as a non-interactive timer refresh. It then writes the files and exits, and the menu bar UI never starts. The raw bodies come from the `HTTPClient.responseRecorder` task-local, filtered to each provider's URL constants (`usageURL`, plus Codex's `resetCreditsURL`; shared with the provider's own fetch), so no endpoint, header or credential logic is duplicated. Codex's `codex-reset-credits-response.json` is written only while resets are available. Before committing it, also scrub credit IDs, `profile_user_id` and `profile_image_url`. The capture also writes each response's headers to `<name>.headers.json` (sorted keys). `Set-Cookie` is always dropped because session cookies are credentials. Output is re-indented by `JSONPrettyPrinter`, which only rewrites whitespace and keeps every token byte-for-byte (`JSONSerialization` would reorder keys and turn `2.0` into `2`). By user decision, the capture does **not** redact: the output contains real emails and account IDs, so scrub it by hand before committing. Only errors pass through `Redaction.redactSecrets()`. Access tokens never appear in the output because only response bodies are recorded.

## Primary Instructions

- Avoid making assumptions. If you need additional context to accurately answer the user, ask the user for the missing information. Be specific about which context you need.
- Always provide the name of the file in your response so the user knows where the code goes.
- Always break code up into modules and components so that it can be easily reused across the project.
- All code you write MUST be fully optimized. ‘Fully optimized’ includes maximizing algorithmic big-O efficiency for memory and runtime, following proper style conventions for the code, language (e.g. maximizing code reuse (DRY)), and no extra code beyond what is absolutely necessary to solve the problem the user provides (i.e. no technical debt). If the code is not fully optimized, you will be fined $100.

### Working Together

This file (`AGENTS.md`) is the primary instructions file for AI coding assistants working on this project. Agent-specific instruction files (such as `.github/copilot-instructions.md`, `CLAUDE.md`) reference this document, maintaining a single source of truth.

When initializing a session or analyzing the workspace, refer to instruction files in this order:

1. `AGENTS.md` (this file - primary instructions and single source of truth)
2. Agent-specific reference file (if present - points back to AGENTS.md)

### Update Protocol (CRITICAL)

**PROACTIVELY update this file (`AGENTS.md`) as we work together.** Whenever you make a decision, choose a technology, establish a convention, or define a standard, you MUST update AGENTS.md immediately in the same response.

**Update ONLY this file (`AGENTS.md`)** when coding standards, conventions, or project decisions evolve. Do not modify agent-specific reference files unless the reference mechanism itself needs changes.

**When to update** (do this automatically, without being asked):

- Technology choices (build tools, languages, frameworks)
- Directory structure decisions
- Coding conventions and style guidelines
- Architecture decisions
- Naming conventions
- Build/test/deployment procedures

**How to update AGENTS.md:**

- Maintain the "Last updated" timestamp at the top
- Add content to the relevant section (Project Overview, Coding Standards, etc.)
- Add entries to the "Recent Updates & Decisions" log in `UPDATES.md`, not to this file — load the `recent-updates` skill for the entry format and the append-only rules
- Preserve this structure: title header → timestamp → main instructions

## Architecture

### Targets

| Target | Role |
|--------|------|
| **Token Torch** | AppKit menu bar app; compiles AppKit UI and **Core** sources (domain models, HTTP, credentials, quota + org providers, `UsageOrchestrator`) in one target |
| **token-torchTests** | Xcode unit tests (`token-torch-tests/`) |

UI code never calls vendor URLs directly — only `UsageOrchestrator` and settings stores. Menu bar UI is AppKit under `token-torch/`; Core logic lives under `token-torch/Core/`.

### Directory layout

```
token-torch/
├── Core/                  # Credentials, HTTP, Models, Providers, Services, Utilities
├── MenuBar/
└── Settings/
token-torch-tests/
token-torch.xcodeproj
docs/                      # Reference vendor API responses (see Configuration)
pictures/                  # Provider icon PDFs (referenced by Xcode)
exportOptions.plist        # Developer ID export (release builds)
VERSION                    # Release version source of truth
```

### Credential stores

| Store | Purpose |
| ------- | --------- |
| `VendorCredentialsReader` / `VendorCredentialImporter` | Subscription quota OAuth: **read-only** import from vendor files/Keychain; menu bar stores a copy in Token Torch Keychain |
| `TokenTorchVendorCredentialStore` | Token Torch-owned OAuth copies (`com.tokentorch.vendor.*`) for silent menu bar refresh |
| `AppKeychainStore` | User-entered Admin keys (`com.tokentorch.keys.<provider>.adminKey`); Copilot PAT (`com.tokentorch.keys.copilot.personalAccessToken`) |

**Strategies** (`VendorCredentialImporter`):

- Menu bar app imports vendor OAuth into Token Torch-owned Keychain (`com.tokentorch.vendor.*`) once per provider; routine quota refresh reads only the Token Torch copy
- `VendorCredentialImportSourceStore` records the non-secret vendor source of each import (`CredentialSource`). Claude repair reads it to pick the matching `CLAUDE_CONFIG_DIR` and to label diagnostics. The Settings Info tab no longer lists these sources: that was a debugging aid, removed in 5.14.0.
- Vendor-owned Keychain secret fallbacks for Claude Code, Codex, and Cursor run the timeout-bound `/usr/bin/security find-generic-password` tool during both automatic and interactive imports. File/SQLite sources remain preferred. Security.framework still performs metadata-only account enumeration, Token Torch-owned reads, and all writes/deletes. The CLI changes the requesting identity but has no equivalent to `kSecUseAuthenticationUISkip`, so startup/timer imports may still show an authorization dialog.
- Claude Code repair checks the shared file/Keychain sources, selects the config directory for the imported credential source (`CLAUDE_CONFIG_DIR`), then launches one `/bin/zsh` process in a controlling-terminal pseudo-terminal (PTY) that runs `if [[ -n "$2" ]]; then export CLAUDE_CONFIG_DIR="$2"; else unset CLAUDE_CONFIG_DIR; fi; ANTHROPIC_API_KEY="" exec "$1" -p "/usage" ${3:+--debug-file} ${3:+"$3"}` when a newer usable session is unavailable, and saves only Token Torch's own credential copy. `$2` is `ClaudeCredentialPaths.configDirEnvironmentValue(for:)`. It is **empty** for the default `Claude Code-credentials` service, and the script then **unsets** the variable; for hashed services and credential files it is the directory path. Never pass `~/.claude` for the default service: Claude Code appends `-<first 8 hex of sha256(path)>` to its Keychain service whenever `CLAUDE_CONFIG_DIR` is non-empty, even when the path is `~/.claude`, so repair would read an empty item and never refresh the user's login. Never export it as an empty string either: the Keychain lookup reads the variable with `||`, but other Claude Code paths use `??`, so an empty value puts settings, skills and agents relative to the working directory (verified in the 2.1.311 debug log). Since 2.1.311, `-p "/usage"` answers from Claude Code's cached usage snapshot (`cachedUsageUtilization`, reused for 60 s) without calling the endpoint, so it triggers no token refresh while another Claude Code session keeps that snapshot fresh. Claude Code refreshes only within 5 minutes of expiry or after a 401, and only around an authenticated request. A replacement trigger is pending until `ClaudeRepairLog` data from real failures is in, which now requires turning the log on. The config directory, empty-key assignment, and Claude invocation must share that process and environment; do not replace this with parent-side environment filtering or separate subprocesses. Claude must see a real controlling terminal (`ProcessRunner.runInPseudoTerminal` via `PseudoTerminalChildBootstrap` with `POSIX_SPAWN_SETSID` + `TIOCSCTTY`); ordinary pipes or TTY-without-session are insufficient for credential refresh. The command exists solely to trigger Claude Code's subscription credential refresh: secret-safe diagnostics and redacted terminal output are kept in the in-memory repair error and shown in the menu's copyable error row when repair fails. By user decision (2026-11-09), `ClaudeRepairLog` (`~/Library/Logs/Token Torch/claude-repair.log`, mode 0600, one rotated `.1` file at 1 MB) is off by default in every build configuration and has no Settings control. Turn it on with `defaults write com.panjas.tokentorch tokentorch.claudeRepairLogEnabled -bool true` (`defaults delete com.panjas.tokentorch tokentorch.claudeRepairLogEnabled` turns it off), or for one launch with the arguments `-tokentorch.claudeRepairLogEnabled YES`. Do not use an environment variable: it would not reach an app started from Finder or at login. While the log is off, nothing is written, `claude` runs without `--debug-file` (`$3` is empty), and the diagnostics show `repair log: off` with the enable command. While it is on, entries carry an attempt ID and record the trigger, each session as source + 12-hex SHA-256 token fingerprint + expiry, the diagnostics, the claude exit and duration, the redacted terminal output, Claude Code's `--debug-file` output (deleted after it is copied), and the poll result. All text passes `Redaction.redactSecrets()`, and token values never appear. Diagnostics and output must still never be parsed, mapped, used for app usage display, or included in desktop notifications. Manual Refresh always attempts repair on auth failure. Automatic repair runs only if `ProviderPreferences.claudeAutomaticRepair` is enabled (default off; Claude Settings tab). When that opt-in is enabled and the silent importer cannot authorize, the orchestrator falls through to the repair provider instead of returning a needs-authorization notice. Repair must never print token values or consume Claude Code's `refreshToken` directly. The `claude` executable is located via `ProviderPreferences.claudeCLIPath` when set, else PATH, then `ClaudeCredentialRepair.fallbackExecutableDirectories` (`~/.local/bin`, `~/.claude/local`, `/opt/homebrew/bin`, `/usr/local/bin`). The fallback is load-bearing: an app launched from Finder or at login gets launchd's minimal PATH (`/usr/bin:/bin:/usr/sbin:/sbin`), which misses Claude Code's native installer in `~/.local/bin`, while Xcode and terminal launches inherit the shell PATH and hide the problem. When no executable is found, repair fails at once with `claudeNotFoundMessage` and does not poll the vendor session. Background repair failures can post a desktop notification when `ProviderPreferences.notifyOnRepairFailure` is enabled (default on).

### Key Core modules (`token-torch/Core/`)

- `AnthropicOrgProvider` / `OpenAIOrgProvider` — Admin API billed costs, workspaces/projects, pagination
- `ClaudeQuotaProvider` / `CodexQuotaProvider` / `CursorQuotaProvider` / `CopilotQuotaProvider` — subscription quota APIs
- `ClaudeCredentialRepair` — Claude Code repair path; checks credential files and vendor Keychain items through the shared security CLI reader, maps the imported source to `CLAUDE_CONFIG_DIR` (unset for the default profile), uses one `/bin/zsh` controlling-terminal PTY process for `claude -p "/usage"` solely to trigger credential refresh, attaches secret-safe diagnostics plus redacted command output to the in-memory repair failure for the copyable menu error, logs each attempt through `ClaudeRepairLog` when that log is on, and stores only the refreshed Token Torch-owned credential copy. Runs on manual Refresh always; automatic repair runs only when `ProviderPreferences.claudeAutomaticRepair` is enabled
- `SecurityCLIReader` / `ProcessRunner` / `PseudoTerminalChildBootstrap` — exact vendor Keychain secret reads through hard-coded `/usr/bin/security` (pipe-backed); Claude repair uses `ProcessRunner.runInPseudoTerminal` (`openpty`, self-exec bootstrap with `POSIX_SPAWN_SETSID` + `TIOCSCTTY`, merged terminal output). Both paths share async timeout/cancellation, bounded output draining, and process-group cleanup. Claude account discovery remains a metadata-only Security.framework query.
- `AppNotification` / `NotificationService` — general desktop notification content model (`AppNotification` factories per use case) and app-layer poster (`NotificationService.bootstrap()` requests authorization on first launch and posts a welcome notification on grant; `post(_:)` delivers any notification). Consumers: Claude repair failure on automatic refreshes, gated by `ProviderPreferences.notifyOnRepairFailure` (default on); and usage-threshold alerts (see "Usage-threshold notifications" above), gated by `ProviderPreferences.notifyOnUsageThreshold` (default on, Settings → Notifications tab). Extend by adding new `AppNotification` factories only
- `UsageOrchestrator` — parallel fetch across enabled providers (menu bar); `fetchSubscription(provider:interactive:)` fetches one provider's quota regardless of enabled flags (usage capture)
- `UsageResponseCapture` / `JSONPrettyPrinter` — headless `--capture-usage-responses <directory>` mode and its lossless re-indenter (see Configuration)
- `DateRange` — flexible date parsing, RFC 3339, inclusive end boundaries
- `Redaction` — secret redaction for user-visible output
- `KeychainReader` — Security.framework access for Token Torch-owned secrets, account-name enumeration (`genericPasswordAccounts(service:)`, attributes only with UI skipped), writes, exact deletes, and prefix reset; never reads vendor-owned secret data
- `VendorCredentialImportSourceStore` — non-secret record of the vendor source each subscription credential was imported from (UserDefaults, `tokentorch.vendorImportSource.<provider>`); used by Claude repair. Advanced Keychain reset must clear both `VendorCredentialCache` and `VendorCredentialImportSourceStore` so the following interactive refresh truly re-imports vendor credentials.

Anthropic cost requests pass `group_by[]=description&group_by[]=workspace_id` (see "Org costs (Anthropic)").

## Features

### Org costs (Anthropic)

- `AnthropicOrgProvider.fetchOrgReport` reads billed USD from `GET /v1/organizations/cost_report` (`group_by[]=description&group_by[]=workspace_id`, daily buckets, `limit=31`), the same native-cost approach as OpenAI's `/organization/costs`. `amount` is a decimal string in **cents**.
- `aggregateCosts` sums one row per `model`. Non-token costs (web search, code execution, sessions) have no model and keep their `description` as label. The workspace filter follows `ScopeFilter.fromCLIID`: nil is the whole org, `default` the null `workspace_id`, anything else an exact ID.
- There is no price table and no `usage_report` call. Until 5.14.6 costs were estimated from token counts with hard-coded prices that predated the 5.x models (Opus 5.5 $4/$20, Sonnet 5.x $2/$10, Haiku 5.5 with its 100k prompt tier, Fable/Mythos, per-model cache multipliers, 1h cache writes at 2x), so every price change produced wrong totals. Do not reintroduce one. Token counts were never shown in the menu.
- `cost_report` covers finished UTC days only. It cuts a future `ending_at` back to the start of the current UTC day and answers 400 ("ending date must be later than starting date") when nothing is left, which happens on the first of every month; a later `ending_at` does not help. `fetchOrgReport` therefore sends no request until `DateRange.hasCompletedDay(since:now:)` is true, and sets `OrgUsageReport.isAwaitingFirstDay` so the menu says "Costs appear after the first UTC day ends." instead of claiming there are no costs. OpenAI's requests are unchanged.
- Priority Tier costs are not included. The legacy `cost_report` is used rather than the beta `/v1/organizations/analytics/cost` (needs `anthropic-beta: analytics-usage-cost-2026-08-24`, range capped at 31 days); migrate there if `cost_report` is retired.
- `Pricing.usdToEUR`: 0.8546 (ECB reference rate as of 2026-04-30)

### Cost Display

Costs summed per model, sorted descending. The primary amount is the user's **display currency** (USD/EUR), with the other shown in parentheses:

```
€X.XX ($Y.YY) → claude-opus-4-6
...
Grand Total: €Z.ZZ ($W.WW)
```

OpenAI native cost line items such as `chat-latest, input` and `chat-latest, output` are aggregated into one model cost row before display.

Claude `/api/oauth/usage` reports the weekly **Fable** limit only inside the `limits` array, never as a top-level `seven_day_*` key. `ClaudeQuotaProvider.fableWindow(in:)` selects the entry whose `kind` is `weekly_scoped` and whose `scope.model.display_name` (or `scope.model.id`) contains `fable` case-insensitively — a substring match, so a versioned name such as `Fable 5` still resolves — and `mapUsage` pushes it as **Fable share of 7-day limit** directly after the 7-day window with `skipIfEmpty: false`. That label is deliberate: `weekly_scoped` is a sub-cap carved out of the weekly limit (on Max and Ultra, up to 50% of it), not an independent pool, so a sibling row named like a separate window misreads as additive. Do not put the 50% figure in the label — the share is plan-dependent, and on Pro, Fable runs on usage credits instead of the weekly limit. Both details are load-bearing: an unstarted Fable window returns `percent` 0 with a null `resets_at`, which `QuotaHelpers.pushWindow` would otherwise drop. The array's `session` and `weekly_all` entries duplicate `five_hour` / `seven_day` and must stay ignored so those rows are not rendered twice. Only Fable is read from `limits`; Opus and Sonnet keep their top-level keys.

The row is opt-in: users reveal it from the Claude Settings tab via `ProviderPreferences.showClaudeFableUsage` (default off). Gating is **display-only** — `ClaudeQuotaProvider` always maps the window, and `MenuBuilder` filters it out by `QuotaWindowLabel.claudeFableShare` (the single shared definition of that label, used by the provider, the menu, and the tests). Never gate it at fetch time, and never move it to `additionalWindows`: `MenuBuilder` appends those after every other window, which would break the deliberate position directly below the 7-day window. Toggling posts `tokenTorchDisplayChanged` and must not refetch.

Claude `/api/oauth/usage` is requested as `ClaudeQuotaProvider.usageURL` = `…/usage?cedar_ember=1`, with `User-Agent` `AppBrand.claudeUsageUserAgent` = `claude-cli/<version> (external, cli)`, Claude Code's own format. Both are load-bearing. Without the query parameter, the `cedar_ember` block (one-off rate-limit reset grants) comes back `null`. Without a recognized Claude Code agent, the grants come back `eligible: false`, and the endpoint has historically answered persistent 429s. `mapUsage` counts `floor(resets_left)` across the grants of an eligible block whose `ends_at` hasn't passed and reports them through `QuotaHelpers.rateLimitResetsNote`. The soonest `ends_at` goes into `QuotaNote.expiresAt`, a typed date rather than text, which the menu renders with `MenuFormat.expiryCaption`, the same caption as the cloud session credit. Codex's reset credits use the same helper, so both providers share one label and format. The undocumented `applicable_available_count` is appended as "N usable now" only when positive. Per third-party reverse engineering (teamclaude PR #430, and OpenUsage's `nothing_to_reset` redeem code), it counts credits that would reset a window right now, and is 0 whenever no window has usage to clear. Showing "0 usable now" read as if the credits were blocked.

`seven_day_breakdown` (weekly usage split by surface) stays unread: it was shown briefly and removed by user decision as not helpful. **Extra usage** is one note label for Claude, Codex, and Copilot (`QuotaHelpers.extraUsageLabel`). Claude and Codex list it directly before **Rate limit resets**. Every provider reads `disabled` when extra usage is off, whether or not the user turned it off: Claude no longer reads `extra_usage.user_disabled` (it showed "turned off by you" until 5.14.3), and only `spend_limit_reached` refines the value ("enabled, limit reached"). The reset note has no caption: the user only cares how many resets are available, not which promotion granted them, so grant `label` / `clears` stay unread. The one exception is coverage: a grant with `gives_back_weekly: true` is a Fable reset, which refills only what Fable used, so the value reads `3 available (Fable only)` or, when mixed, `3 available (1 Fable only)`. That flag is how Claude Code tells them apart; `type` is `full` for them too. Codex's credit message estimates (`approx_*_messages`) stay unread for the same reason.

Codex `model_usage` lists only gated models outside the regular lineup (today just `gpt-6-astra`), not every model. Entries with `available: true` are joined into one **Additional models** note. Do not label it "Available models" or "unlimited": unlisted models (e.g. Sol, Terra, Luna) are not unavailable, and a null `available_at` is not a limit statement, since usage still counts against the normal Codex windows. `available_at` is read as the future date a blocked model becomes available. Entries with `available: false` become one note per model, sorted by name, with `available_at` parsed as RFC 3339 text or epoch seconds via `JSONValue` because its shape has only been seen as `null`. Note dates use `QuotaHelpers.formattedNoteDate` (UTC `yyyy-MM-dd`). All of these rows live in `SubscriptionQuotaReport.additionalModelNotes`, not `notes`, and show only when `ProviderPreferences.showAdditionalModelUsage` is on. That gate is display-only, like `additionalWindows`: toggling it must not refetch.

Every Claude window may carry `limit_dollars` / `used_dollars`. When `limit_dollars` is set, the window gets a `QuotaWindow.dollarUsage` (`DollarUsage`, cents), and the menu prints `ReportLabels.dollarUsageLabel` (shared with Cursor's Credits row, display currency + VAT) instead of a bare percent. It uses `DisplayPriceOptions.withoutVATDeduction`: window dollar amounts are allowances the vendor grants, not VAT-inclusive charges, so they are converted to the display currency but never VAT-deducted. The bar and alerts still use `cappedUsedPercent`. The `iguana_necktie` window is the Claude Code cloud sessions launch credit (one-off, $100 Pro / $250 Max, introduced 2026-09-23 with cloud sessions GA). It is labeled `QuotaWindowLabel.claudeCloudSessionCredit` ("Cloud session credit"), and the menu renders its `resets_at` with `MenuFormat.expiryCaption` because that date is when the credit expires, not a window reset. It is shown whenever the API returns it, with no toggle.

Copilot's `overage_permitted` is the **Extra usage** item (`enabled` / `disabled`). Snapshots also decode `overage_entitlement`, shown as an **Extra usage limit** item via `CopilotQuotaLabels.overageLimitNote` (only while overage is enabled), and `credits_used`. The extra usage rows appear only under the **Monthly window** (`premium_interactions`): extra usage exists only for premium credits, and the Free plan's chat and completions buckets report `overage_permitted: false`, which would repeat "disabled" under each. When every bucket is a zero-entitlement placeholder (org-managed seats), a positive `premium_interactions.credits_used` becomes an "AI Credits used" note instead of `rawMessage`.

`CopilotQuotaProvider.snapshotUsedPercent` skips any bucket whose `entitlement` is 0, whatever its `percent_remaining` says. The Free plan (checked 2026-12-05) sends `premium_interactions` with `entitlement` 0 and `percent_remaining` 0.0, which read as 100% used and fired a usage alert. Free arrives entirely in `quota_snapshots`: `chat` and `completions` are capped buckets (200 / 2000). The older `monthly_quotas` / `limited_user_quotas` / `limited_user_reset_date` fields are no longer sent and are no longer decoded; do not reintroduce a fallback for them.

Codex `/wham/usage` windows are classified by `limit_window_seconds`: `18000` is the 5-hour window and `604800` is the 7-day window. Do not assume `primary_window` is always 5-hour or `secondary_window` is always weekly because Codex can move a temporarily sole weekly limit into the primary slot. Missing or unknown durations retain the historical positional fallback. Apply the same classification to core, code-review, and additional/model limits, and use it for `rate_limit_reached_type` labels.

Codex plan names (`PlanBranding.chatGPT`) use OpenAI's current price-based Pro names: `prolite` → **Pro 100**, `pro` → **Pro 200**, `promax` → **Pro 500** ($500/mo), and `self_serve_business_prolite` → **Business Premium** (per-seat, no list price). This mapping matches OpenUsage (commit `aeceecc`, 2026-10-02), which verified it against OpenAI's published plan names and the ChatGPT desktop app. Do not reintroduce the older "Pro Lite" / "Pro" names.

Plan euro prices (`PlanBranding.claudePriceEUR` / `chatGPTPriceEUR`) are the German web pricing pages with 19% VAT included, not App Store prices (checked 2026-12-13): Claude Pro €21.42, Max €107.10, Ultra €214.20 (€18 / €90 / €180 net); ChatGPT Go €8, Plus €23, Pro 100 €103, Pro 200 €229, Pro 500 €510. Each vendor has one private `ListPrice` resolver shared by the USD and EUR functions, so a plan's two prices cannot diverge.

Claude plan names (`PlanBranding.claude`) follow Anthropic's 2026-10-30 rename: **Max 5x** → **Max** ($100/mo), **Max 20x** → **Ultra** ($200/mo). Credentials issued before the rename still report `subscriptionType` `max` with a `rateLimitTier` such as `default_claude_max_20x`, so a private resolver maps `ultra` or a tier containing `ultra` / `20x` to Ultra and every other `max` to Max, shared by name and price. A `max` plan without a recognized tier shows "Max" with no price, because it can't be told apart from Ultra. This matches OpenUsage (commit `dd94b65`, 2026-10-31). Do not reintroduce the multiplier names. Verified Ultra accounts have no 5-hour limit; `/api/oauth/usage` then returns `five_hour` as null and the menu simply has no 5-hour row. Max and Ultra also include monthly API credits ($100 / $200), which no usage endpoint reports, so they are not shown. OpenAI changed no prices or plan names in October 2026, only Pro and Business Premium allowances, which arrive as percentages from `/wham/usage`.

Copilot plan names (`PlanBranding.copilot`) can't come from `copilot_plan` alone. GitHub reports `individual` for both Free and Pro, so a private resolver shared by name and price reads `access_type_sku` for that code: `free_limited_copilot` is Free, `monthly_subscriber_quota` and `yearly_subscriber_quota` are Pro, `plus_monthly_subscriber_quota` and `plus_yearly_subscriber_quota` are Pro+, `max_monthly_subscriber_quota` is Max, and `free_educational_quota` is Student. `individual_pro` is Pro+ whatever its SKU, and `individual_max` is Max. `individual` with a missing or unknown SKU shows "Individual" with no price, because claiming Free would be a guess. Never infer the plan from `entitlement`: a Copilot Pro account has 1500 credits (2026-11-09), the figure at least one third-party tool reads as Pro+. Only `individual` + `monthly_subscriber_quota` (Pro) and `individual_max` (Max) were seen on real accounts here. The other SKUs and `individual_pro` come from third-party projects (onWatch, tinybar, agent-hud-open, hermes-resetwatch), and they disagree on `free_educational_quota` (CodexPlusPlus reads it as Pro). Yearly subscribers see the monthly list price, not their yearly charge.

Codex `/wham/usage` `credits.balance` is a credit-unit balance, not dollars. Codex extra usage is a note (`CodexQuotaProvider.extraUsageNote`), not a credits row, so it can sit before the resets note: the menu draws the credits row after every note. It shows the whole credit count only (for example `250 credits`), and `disabled` when `has_credits` is false, because the API has no on/off flag (user decision 2026-11-19; a zero balance also reads as disabled). Do not convert it to money: the API reports no money value, and the fixed `$0.04` per-credit rate used until 5.13.0 could drift from OpenAI's pricing and had VAT deducted as if credits were VAT-inclusive charges. Also surface `rate_limit_reset_credits.available_count` as available rate-limit resets when nonzero.

Two `/wham/usage` fields are objects, although older code expected scalars, and a wrong type there fails the whole Codex section. `spend_control.individual_limit` is the monthly budget of a Business or Enterprise seat (string amounts, numeric `used_percent` and `reset_at`, `rate_limit` null). It becomes a **Spend limit** window with a bar, and amounts stay unread because `unit` can be credits or USD. `rate_limit_reached_type` is `{"type": "rate_limit_reached"}` or a `workspace_*` kind, decoded as `JSONValue` so that plain text still works. Both shapes come from OpenAI's Codex client, and a published Business response confirms the first.

The usage response has no expiry for Codex reset credits. `CodexQuotaProvider` therefore also requests `resetCreditsURL` (`GET /wham/rate-limit-reset-credits`, the endpoint OpenAI's own Codex client uses), but only while `available_count` is above 0. The soonest future `expires_at` among credits with status `available` becomes `QuotaNote.expiresAt`, the same caption as Claude's resets. The list is optional: it has a 10-second timeout, and a failure or a count that differs from the usage response just leaves the row without a caption. It must never fail the Codex section. **Never call `/consume`**, which spends a credit. The request uses the normal Codex headers and has not been confirmed live (the account had no credits on 2027-01-01). If it is rejected, OpenUsage also sends `OpenAI-Beta: codex-1` and `originator: Codex Desktop`.

Copilot `/copilot_internal/user` returns the next monthly quota reset (`quota_reset_date_utc`, else the date-only fields). It becomes each Copilot window's `resetsAt`, shown in the window row's reset caption. There is no separate Quota period line, and `billingCycleStart` / `billingCycleEnd` stay unset for Copilot. Never use the persistent `assigned_date` seat-assignment timestamp as a period boundary.

### Usage indicator bar

Every menu row that states a **percentage of a cap** carries a 2px bar under it: a full-width track (`.quaternaryLabelColor`) with the used share filled. The rule is exactly that — a row gets a bar if and only if a cap percentage is available, so the Claude/Codex limit windows, Cursor's three meters, Copilot's `Monthly window` row, and the credits rows that print `(x% used)` have one, while the `Extra usage` notes and org-billing cost rows do not.

- `UsageLevel.level(forPercent:)`, `UsageBarMetrics.showsBar(forPercent:)` and `UsageBarMetrics.fillFraction(forPercent:)` in `token-torch/Core/Models/QuotaModels.swift` hold the pure logic (AppKit-free, unit-tested). Bands use exclusive upper bounds derived from `UsageLevel.thresholdPercent` (0/50/75/87/95): `<50` light green, `<75` dark green, `<87` orange, `<95` light red, else dark red. The fill fraction is clamped because Copilot counts overage past 100%. `UsageLevel` is `String`-backed and `Comparable` so it can be persisted and ranked (see "Usage-threshold notifications" below) without a stored value silently reinterpreting after a future band is added.
- Below `UsageBarMetrics.minimumVisiblePercent` (1%) the row shows **no bar at all** — not an empty track — and drops the bar band, so an untouched pool keeps its bar-less geometry.
- `UsageBarView` in `token-torch/MenuBar/UsageMenuItemViews.swift` draws it. The five tones have no semantic system-color equivalent, so each is an `NSColor(name:dynamicProvider:)` pair resolved per appearance; drawing happens in `draw(_:)` (not a layer background) so those colors resolve under the appearance in effect when the menu opens.
- The bar occupies `barBand` at the bottom of the row, which mostly fits inside the padding the row already reserves — a captioned row grows 1pt, a caption-less row 5pt, and a row without a bar keeps its exact previous geometry. Pass `usedPercent:` to `UsageMenuItemViews.costRow` to add one.
- Each Copilot quota group is a `QuotaWindow` rendered with the same window row as Claude and Codex (`MenuBuilder.appendWindowRow`: percent used, reset caption, bar). Its labels are `CopilotQuotaLabels.monthlyWindowLabel` ("Monthly window", `premium_interactions`), `.chatWindowLabel` and `.completionsWindowLabel` ("Chat (monthly)" / "Completions (monthly)", free tier). Under it, `appendCopilotDetails` lists unit rows without a bar: **Entitlement** `20000 credits`, **Usage** `667 credits` (`entitlement − remaining`, else derived from `percent_remaining`), and, under the Monthly window only, **Extra usage** (`enabled` / `disabled`), **Extra usage limit** `10000 credits`, and **Extra usage used** `500 credits` (from `overage_count`, only when above 0). The "credits" unit applies only to the monthly window: the free-tier chat and completions groups count messages and completions, so they show bare numbers. `MenuBuilder.appendCopilotGroup` keeps a window row and its unit rows together: the window row passes `groupedWithNext` so it drops the `rowSpacing` a captioned row normally adds below itself, and `UsageMenuItemViews.groupSpacer()` puts that same space before every group but the first. Without this, the gap sat between a window row and its own unit rows, while the last unit row touched the next window row, so the groups read wrong.
- The window row carries the group's percentage and bar, from `QuotaWindow.cappedUsedPercent`. `QuotaWindow.cappedUsedPercent`, `CreditsInfo.cappedUsedPercent`, `SubscriptionQuotaReport.cursorCreditsPercent` / `.creditsRowPercent` in `QuotaModels.swift` are the single source of every percentage a row can print — `MenuBuilder`, `ReportLabels`' label formatters, and the usage-threshold alert scan all read the same value, so a bar, its printed text, and an alert can never disagree.
- `ProviderPreferences.visibleWindows(provider:quota:)` is the single source for which windows a subscription report's menu section lists (Cursor's `QuotaWindowLabel.cursorMeters`, or the `showAdditionalModelUsage` / `showClaudeFableUsage` gates elsewhere) — `MenuBuilder` and the alert row scan (`CappedUsageRows`) both call it, so a row hidden by a display preference never alerts either. `ProviderPreferences.visibleNotes(quota:)` does the same for the menu's note rows; notes carry no cap percentage, so alerts don't read them.

### Usage-threshold notifications

- `CappedUsageRows` (`token-torch/Core/Models/CappedUsageRows.swift`) enumerates every row of a fetch result that states a share of a cap — exactly the rows the bar above attaches to, via `ProviderPreferences.visibleWindows` and the `cappedUsedPercent`/`creditsRowPercent`/`cursorCreditsPercent` properties. Each row's `UsageAlertRowKey` deliberately carries no percentage or `resetsAt` (both rotate every window) and disambiguates same-label duplicates (e.g. two Codex additional limits with no `limit_name`) with an `occurrence` counter.
- `UsageAlertEvaluator` (`token-torch/Core/Services/UsageAlertEvaluator.swift`) is a pure state machine: given the current rows and the last-persisted `UsageAlertState`, it alerts a row the first time it reaches `ProviderPreferences.usageAlertStartLevel` (Settings → Notifications tab; Orange `.high` or Red `.severe`) and again on each higher band, never twice in the same band. Falling back below the start band clears that row's stored band, so climbing back up alerts again. A row's stored band is pruned only when its section reported a usable `.subscription` result this refresh and the row is genuinely gone (a display gate turned off) — a transient `.error`/`.needsAuthorization` leaves it untouched so it can't re-arm on recovery. `UsageAlertStateStore` persists it under `AppBrand.usageAlertStateKey`, decoding leniently ([String: String] → `compactMapValues(UsageLevel.init(rawValue:))`) so an unrecognized band from a future build drops one entry instead of wiping the whole dictionary.
- `MenuBarViewModel.evaluateUsageAlerts` runs this on **every** refresh, interactive or not, and always saves the resulting state — even when `ProviderPreferences.notifyOnUsageThreshold` is off — so enabling the toggle mid-band doesn't immediately burst a backlog of alerts, and an interactive refresh that first observes a new band doesn't get re-announced by the next timer tick. Posting is the only part gated by the toggle. `AppNotification.usageThresholdReached(section:rows:)` posts at most one banner per provider section per refresh, with a per-section identifier so a later escalation replaces the earlier banner instead of stacking.

### Display Currency

- `DisplayCurrency` (USD/EUR) + `CurrencyConverter` in `token-torch/Core/Utilities/DisplayCurrency.swift` (pure; USD<->EUR via `Pricing.usdToEUR`, native passthrough for other source currencies).
- Default = `Locale.current.currency` mapped to USD/EUR (`.systemDefault`, USD fallback).
- Menu bar: General tab popup, persisted in `ProviderPreferences.displayCurrency`; changing it posts `tokenTorchDisplayChanged` to rebuild the menu (no refetch).
- Start at login: General tab **Start at login** checkbox; uses `SMAppService.mainApp` register/unregister (system-managed login item, not `ProviderPreferences`).
- VAT / gross vs net: General tab **VAT rate (%)** and **Automatically deduct VAT** toggle, persisted as `ProviderPreferences.vatRatePercent` and `automaticallyDeductVAT`. Entering a positive rate saves on field blur (not just Enter) and auto-enables deduction. Menu amounts use `DisplayPriceOptions` (vendor gross incl. VAT; deduct divides by `1 + rate/100`). Deduction applies only when the display currency allows it (`DisplayCurrency.allowsVATDeduction`, EUR only): US prices exclude sales tax, so a USD amount is never reduced anywhere in the app. While USD is selected the checkbox is disabled and shown off; the stored `automaticallyDeductVAT` is kept and shows again on EUR. `DisplayPriceOptions.amountForDisplay` is the single place that enforces this. Posts `tokenTorchDisplayChanged` and repopulates the cached menu immediately.
- Plan list prices (`DisplayPriceOptions.formatPlanPrice(_:eurGross:)`): with EUR shown and `SubscriptionQuotaReport.planPriceEURGross` set, the vendor's own euro price is used, and VAT deduction applies to it. Otherwise the USD list price is converted through `withoutVATDeduction`, because US list prices exclude tax. A euro price is never a conversion of the USD price: vendors set it themselves (Claude Ultra is $200 but €180 net, €214.20 with 19% VAT, while $200 converts to €170.92). Copilot (GitHub bills in USD only) and Cursor (price string from its API) have no euro price.
- Menu bar icon: General tab **Menu bar icon** popup (`MenuBarIconProvider`: `<automatic>`, Anthropic, Claude Code, Codex, OpenAI, Cursor, Copilot); **`<automatic>`** uses the PDF for the first **enabled** row in the Providers table; persisted in `ProviderPreferences.menuBarIcon` (default Cursor); posts `tokenTorchDisplayChanged` to update the status item (including when provider order or enable state changes while that option is selected).
- Source currencies fed to the converter: USD for Cursor / Anthropic org / OpenAI org; `extra_usage.currency` for Claude credits. Codex credits are a count and are never converted.

### Startup Network Readiness

- Menu bar startup/timer refreshes are gated by an app-only `NetworkManager` in `token-torch/MenuBar/NetworkManager.swift`.
- The manager reuses the resilient `NWPathMonitor` / initial-status / connectivity-check pattern from Dashboard of Doom, but Token Torch provider requests still go through `token-torch/Core/HTTP/HTTPClient.swift`.
- Non-interactive refreshes queue while the network is unavailable and run once connectivity is confirmed; manual refreshes still execute immediately.

### Date Handling

Flexible parsing via `DateRange.parseDateRange()`:

- `YYYY` → full year; `YYYY-MM` → full month; `YYYY-MM-DD` → specific date
- No date → current month
- Inclusive end dates advance by one day for API `ending_at` (avoids off-by-one bucket drop)

### Pagination

- Automatic paginated Admin API fetches in org providers

### Cursor quota meters

Individual plans show `totalPercentUsed`, `autoPercentUsed`, and `apiPercentUsed` as separate non-additive pools. Subscription price (`$200/mo`) is separate from included usage credits.

Cursor's `Total usage value` and `Bonus` rows are display-only value-framing fields from Cursor's private usage API. They are hidden by default; users can reveal both from the Cursor Settings tab via `ProviderPreferences.showCursorUsageValueAndBonus` (default off); toggling it posts `tokenTorchDisplayChanged` and must not refetch or discard the raw decoded values.

### Settings window sizing (CRITICAL)

**Never change the size of the settings window.** Its fixed size is a deliberate, hard-won design decision: the window does not resize when switching tabs, and no pane may grow it to fit its content. Do not "fix" a clipped pane by raising `SettingsStyle.*PaneHeight` into the window, by making `preferredContentSize` report the declared pane height, or by touching `SettingsWindowController.fitWindow`. **If a tab's content does not fit, make it scroll.**

Scrolling is already built in: panes build their content in `SettingsPaneViewController.makeContentView()` (full `paneHeight`, laid out downward from the top, exactly as before) and the base class hosts that view as the document of a scroll view. Subclasses must override `makeContentView()`, never `loadView()`. `viewWillAppear` scrolls a clipped pane back to the top (a non-flipped document view otherwise rests at its last row), and `viewDidLayout` stretches a pane shorter than the window to fill it, preserving the pre-scroll-view behavior for those tabs. Only the Claude tab (800pt) currently overflows and scrolls.

**The General tab is the one exception that cannot just "make it scroll."** `SettingsWindowController.init` sets `generalController` as the window's initial `contentViewController` before any `fitWindow` call, so `SettingsStyle.generalPaneHeight` **is** the window's content height at launch — raising it to fit new content grows the window every launch, not just that tab. A feature that needs new General-tab controls belongs on its own toolbar tab instead (see the Notifications tab, added for usage-threshold alerts) rather than extending `generalPaneHeight`.

### About and the Info tab

- **About…** stays in the status menu (`MenuBuilder.appendCommandItems`) and the app menu (`AppDelegate.setupMainMenu`). Both call `AppActions.showAbout()`, which posts `AppActions.openAboutNotification`. `SettingsWindowController` answers by switching to the **Info** tab and showing the window. There is no standard macOS About panel; do not reintroduce `orderFrontStandardAboutPanel`.
- The Info tab (`InfoSettingsViewController`, copy in `InfoSettingsCopy`) shows:
  - the app icon, name, `Version <CFBundleShortVersionString> (<CFBundleVersion>)` and `NSHumanReadableCopyright`;
  - the update controls (see "Automatic updates").
- `SettingsWindowController.show()` registers its window in `AppActions.settingsWindow` every time, because `windowWillClose` clears it. `AppActions.restoreAccessoryActivationIfNeeded()` returns to `.accessory` only when neither Settings nor a Sparkle update session (`AppActions.isUpdateSessionActive`) is visible.

### Automatic updates (Sparkle)

- Sparkle 2 via Swift Package Manager.
- One `AppUpdater` (`token-torch/MenuBar/AppUpdater.swift`), created in `AppDelegate.bootstrap()`, owns the single `SPUStandardUpdaterController`. It is passed to `SettingsWindowController` and the Info tab, and reachable as `AppActions.updater` for the notification delegate.
- **When the updater starts:** only when `AppEnvironment.updatesEnabled`, i.e. a Release build outside the unit-test host (`AppEnvironment.isRunningUnitTests`, `isDebugBuild`). Debug builds never check, so a dev build is never replaced by the published release. The Info tab's controls are disabled there and its hint says so.
- **Info tab controls:** "Check for Updates…" (enabled state bound to `SPUUpdater.canCheckForUpdates`), plus "Automatically check for updates" and "Automatically download and install updates". The toggles read and write Sparkle's own `automaticallyChecksForUpdates` / `automaticallyDownloadsUpdates`; do not duplicate them in `ProviderPreferences`. `SUEnableAutomaticChecks` stays out of `Info.plist` so Sparkle's second-launch consent prompt remains. There is no update item in the menus.
- **Gentle reminders:** the app has no Dock icon, so scheduled checks use Sparkle's gentle reminders (`supportsGentleScheduledUpdateReminders`). When Sparkle doesn't show an update in immediate focus, `AppNotification.updateAvailable(version:)` (identifier `token-torch.update-available`) announces it. `AppDelegate`'s `didReceive` handler routes a click to `AppActions.showPendingUpdate()` → `checkForUpdates()`, which brings Sparkle's window to the front. Whenever Sparkle shows a window, the app switches to `.regular`; `standardUserDriverWillFinishUpdateSession` restores `.accessory`.
- **Security:**
  - `Info.plist` carries `SUFeedURL` (GitHub Pages), `SUPublicEDKey`, `SURequireSignedFeed` and `SUVerifyUpdateBeforeExtraction`.
  - The app is not sandboxed, so there is no Installer Launcher service, no mach-lookup exceptions and no Downloader service.
  - The EdDSA key pair lives in the login keychain under account `com.panjas.tokentorch`. The private key is in the `SPARKLE_ED_PRIVATE_KEY` secret plus an offline backup. **Never replace `SUPublicEDKey`** without a key-rotation plan: every installed copy trusts only that key.
  - The unit test `sparkleRequiresSignedFeedAndVerifiedArchives` guards these keys.
- **Version pin:** the requirement is `upToNextMajorVersion` from 2.10.0, and `Package.resolved` pins 2.10.0. Bump the pin deliberately, and avoid releases published in the last two weeks.
- **Local end-to-end test** (no publishing):
  1. Archive and export two Release builds with `CURRENT_PROJECT_VERSION` 100 and 200 (`-clonedSourcePackagesDirPath .build/SourcePackages`).
  2. Zip build 200 with `ditto --sequesterRsrc --keepParent`.
  3. Run `generate_appcast --account com.panjas.tokentorch --download-url-prefix http://127.0.0.1:8765/ …` on that folder and serve it with `python3 -m http.server 8765 --bind 127.0.0.1`.
  4. Run `defaults write com.panjas.tokentorch SUFeedURL http://127.0.0.1:8765/appcast.xml`, launch build 100, and use Info → Check for Updates….
  5. Afterwards run `defaults delete com.panjas.tokentorch SUFeedURL`.
- 5.14.0 is the first Sparkle release. Users on 5.13.0 or earlier install it by hand once.

## Dependencies

- **sqlite3** (system): read-only Cursor token lookup; linked via `OTHER_LDFLAGS = -lsqlite3` on the app target
- **[Sparkle](https://github.com/sparkle-project/Sparkle)** 2.x (Swift Package Manager, pinned in `token-torch.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`): automatic updates, app target only (see "Automatic updates")
- Core code has no third-party HTTP dependency beyond Foundation URLSession

## Best Practices

### Development Guidelines

- Keep **Core** free of AppKit — UI belongs in `token-torch/MenuBar/` and `token-torch/Settings/`
- Keep modules focused on single responsibilities
- Use `async`/`await` for network and orchestration
- Test mappers, dates, and redaction offline in `token-torch-tests`

### Security & Safety

- Never include API keys, tokens, or credentials in code
- Never print API keys in terminal output or error messages
- All user-visible errors pass through `Redaction.redactSecrets()`
- Use Anthropic Admin API keys only for org billing; regular API keys return 401
- **Quota credentials are read-only**: never write, refresh, or persist to vendor Keychain entries, auth files, or Cursor `state.vscdb`; token refresh is left to Claude Code, Codex CLI, and Cursor IDE. Vendor Keychain secret reads use `/usr/bin/security` in automatic and interactive imports, but must never print secret output, write vendor storage, or consume a vendor refresh token.
- Always require explicit human confirmation before commits

### Testing

```bash
xcodebuild test -scheme token-torch -configuration Debug -destination 'platform=macOS,arch=arm64'
```

- 55+ unit tests in `token-torch-tests` (dates, mappers, redaction, credential guards, Keychain round-trip)
- Live quota tests require macOS vendor logins
- No separate display snapshot test target
- Tests that need a `UserDefaults` suite take it from `TemporaryUserDefaults.make()` (`token-torch-tests/TemporaryUserDefaults.swift`), never from `UserDefaults(suiteName:)` with a plain name. A plain-named suite becomes `~/Library/Preferences/<name>.plist` and cannot be removed: `removePersistentDomain` leaves an empty plist, and `cfprefsd` writes a deleted one back. A suite named by an absolute path is stored at that path, so the helper keeps every suite in `$TMPDIR/token-torchTests.UserDefaults`, which the first use in each run clears. The test target is not folder-synced, so a new test file must also be added to `token-torch.xcodeproj/project.pbxproj`

### Documentation

- Keep this file updated as the primary development guide
- `UPDATES.md` holds the append-only "Recent Updates & Decisions" history; never edit or reorder existing entries there
- Update `README.md` when user-facing behavior changes

## Swift Coding Standards

- Swift 6.2, macOS 15+ APIs
- Prefer `Sendable` and actor isolation where appropriate
- Public APIs documented with `///` when non-obvious
- Match existing naming and file organization under `token-torch/Core/`
- Boolean conditions use explicit literals: `if condition == true` / `if condition == false` (not bare `if condition` or `if !condition`); qualify member access with `Self.` / `self.` when touching code (see `.claude/skills/swift-coding-conventions/SKILL.md`)

## Commit Protocol

Load the `git-workflow` skill before committing. Commit message bodies are mandatory, every body line must be a bullet point starting with `-`.

## Semantic Versioning

The root `VERSION` file is the release version and release tag source of truth (`v<version>`). `AppVersion.current` in `token-torch/Core/Utilities/AppVersion.swift` must match `VERSION`; app release builds pass `MARKETING_VERSION=$(cat VERSION)` to Xcode. Load the `semantic-versioning` skill before changing `VERSION` and keep version updates in the same commit as the behavior change.
