<h1 align="center">AiLimitTool</h1>

<p align="center">Check your Codex plan, remaining usage, and reset times from the macOS menu bar.</p>
<p align="center"><a href="README.md">简体中文</a> · <strong>English</strong> · <a href="LICENSE">MIT</a></p>
<p align="center"><a href="https://github.com/AndroidLMY/AiLimitTool/releases/download/v1.0.0/AiLimitTool-1.0.0-universal.dmg"><strong>Download the universal macOS DMG · 1.0.0</strong></a> · <a href="https://github.com/AndroidLMY/AiLimitTool/releases/tag/v1.0.0">Release notes</a></p>

<p align="center">
  <img src="docs/images/preview.png" width="536" alt="AiLimitTool shows Pro with 34% left in a five-hour window and 72% left in the weekly window, each with its own reset time">
  <br>
  <sub>Native views rendered with sample usage, fictional reset times, and a simulated glass backdrop.</sub>
</p>

See how much Codex usage you have left without leaving your editor. Click the menu bar item to see each available window, its next reset in local time, and a countdown. AiLimitTool runs without a Dock icon.

## Download and install

1. [Download AiLimitTool 1.0.0](https://github.com/AndroidLMY/AiLimitTool/releases/download/v1.0.0/AiLimitTool-1.0.0-universal.dmg). One DMG supports Apple Silicon and Intel Macs running macOS 13 or later.
2. Open the DMG, drag **AiLimitTool** to **Applications**, then eject the disk image.
3. Launch AiLimitTool from Applications and look for the usage indicator in the menu bar. Installing from the DMG does not require Xcode.

This build is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. See [Apple’s safety guidance](https://support.apple.com/en-us/102445) or build from source.

To verify your download, save the [SHA-256 checksum](https://github.com/AndroidLMY/AiLimitTool/releases/download/v1.0.0/AiLimitTool-1.0.0-universal.dmg.sha256) next to the DMG and run `shasum -a 256 -c AiLimitTool-1.0.0-universal.dmg.sha256` in that directory.

## Requirements

- **Interface** — The panel uses native Liquid Glass on macOS 26 and later and a frosted background on earlier systems. The app interface is currently in Simplified Chinese.
- **To read usage** — [Codex CLI](https://developers.openai.com/codex/cli/) signed in with ChatGPT. The app also looks for a CLI bundled with the desktop app. API-key-only sign-in cannot provide ChatGPT plan limits.

If you installed the CLI in your terminal, run `codex login status` to check your session. If necessary, run `codex login` and choose ChatGPT sign-in.

## Build from source

Building from source requires Xcode 26 or later with the macOS SDK. The project uses Swift, SwiftUI, and AppKit with no third-party Swift package dependencies.

Use **Code → Download ZIP** on GitHub and extract the archive, or clone the repository. Run the following commands from the directory containing `Package.swift`.

```sh
./Scripts/build-app.sh
open dist/AiLimitTool.app
```

The script creates an ad hoc signed app for local use and verifies its signature. For launch at login, move the app to Applications and open it there before enabling the switch. To work on the code, open `Package.swift` in Xcode.

Run `./Scripts/build-dmg.sh` to create the universal DMG and its SHA-256 checksum in `dist/`.

## Choose a usage window

Click the menu bar item, open the gear menu, and find **菜单栏显示周期** (menu bar window). Your choice takes effect immediately and survives restarts.

| Setting | Menu bar behavior |
| --- | --- |
| 自动 (Auto, default) | Shows the window with the lowest remaining percentage. Ties favor the shorter window. |
| 5 小时 (Five hours) | Prefers the five-hour window, labeled `5h`. |
| 每周 (Weekly) | Prefers the weekly window, labeled `周`. |

**Every percentage means remaining usage.** For example, `Pro | 5h 34%` means 34% is left in the five-hour window. If Codex only returns a weekly limit, the menu bar temporarily shows that window. Your preferred window returns automatically when available. The panel lists all windows reported for Codex.

- **Refresh** — Pick 1, 5 (default), or 15 minutes. Click the refresh icon for an immediate check. The app queries Codex again at reset time.
- **Alerts** — Remaining usage turns orange at 20% and red at 10%. Low-usage notifications and launch at login are independently configurable and off by default.
- **Dismiss** — Click the menu bar item again, click outside the panel, or press Esc.

## Data and privacy

AiLimitTool makes read-only `account/read` and `account/rateLimits/read` requests through the local [Codex App Server](https://developers.openai.com/codex/app-server/). Codex CLI handles network access. AiLimitTool has no separate backend or analytics service. It does not ask for a key, parse credential files, or read conversations.

The CLI can return a user ID, email address, and workspace name. The app derives an in-memory identifier to keep cached usage separate across accounts. Usage snapshots and alert history stay in memory. Preferences are stored locally. If you enable alerts, macOS may show remaining usage in Notification Center.

## Troubleshooting

| Symptom | What to do |
| --- | --- |
| `—` instead of a percentage | Usage is unavailable. Check your connection and CLI sign-in, then refresh. Only `0%` means the limit is exhausted. |
| `!` after a percentage | Refresh failed. The previous result is shown only for a verified matching account. Open the panel to check its timestamp. |
| Different numbers in the desktop app | Verify that the CLI and desktop app use the same account and workspace. AiLimitTool follows the CLI. |
| Missing CLI or incompatible interface | Install or update Codex CLI, sign in, and try again. |

For a one-time diagnostic, run `./dist/AiLimitTool.app/Contents/MacOS/AiLimitTool --check` from the project root. Redact your plan, usage, and reset times before sharing its output publicly.

## Development and license

Run `swift test` for offline tests using a simulated CLI and fictitious accounts. See the [behavior and acceptance scenarios in Chinese](REQUIREMENTS.md).

Released under the [MIT License](LICENSE). This is an independent community project with no affiliation with OpenAI.
