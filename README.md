# Agent Meter

A macOS menu bar app that shows the usage limits of your AI coding agents: Claude Code, Codex, Antigravity (`agy`), Copilot and Cursor.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/panel-dark.png">
  <img src="docs/panel-light.png" width="340" alt="The Agent Meter panel with limits for Claude, Codex, Antigravity, Copilot and Cursor">
</picture>

The panel, with sample data.

Status: early work. Claude, agy and Copilot are tested live. Codex and Cursor are tested with sample data only.

## Install

1. Download `AgentMeter-<version>.dmg` from [Releases](../../releases).
2. Open the DMG and drag Agent Meter to Applications.
3. Start Agent Meter. The builds are not notarized yet, so macOS stops the first start. Open System Settings → Privacy & Security, find the message about AgentMeter, and click Open Anyway.

To check the download, put the `.sha256` file beside the DMG and run `shasum -a 256 -c AgentMeter-<version>.dmg.sha256`.

Requirements: macOS 26 or later, Apple silicon or Intel, and at least one signed-in agent.

## Use

- The menu bar icon is a head with a ring of ten dots. Each lit dot is 10 % of the fullest limit.
- Click the icon to see each agent's limits and the time to reset. Hover a row for the exact reset time.
- Settings (⌘, in the panel): open at login, check interval, percent in the menu bar, a notification at 90 %, and which agents to show.
- Agent Meter pauses while the Mac sleeps. In Low Power Mode it checks every 15 minutes or less often.

## Agents

An agent shows in the panel when its tool is on the Mac and signed in.

| Agent | Needs | Agent Meter reads |
| --- | --- | --- |
| Claude Code | A Claude subscription sign-in | The Keychain item `Claude Code-credentials`, then `api.anthropic.com` |
| Codex | The `codex` CLI, signed in with ChatGPT | `codex app-server`, a read-only session |
| Antigravity | The `agy` CLI, signed in | `agy -p /usage` |
| Copilot | The GitHub CLI `gh`, signed in | `gh auth token`, then `api.github.com` |
| Cursor | The Cursor app or CLI, signed in | Cursor's local sign-in, then `api2.cursor.sh` |

## Privacy

- Agent Meter reads the sign-in that each agent already keeps. It never writes to it and never refreshes a token.
- Tokens stay in memory. Each token goes only to its own provider. There are no analytics and no other servers.
- The cache in `~/Library/Application Support/AgentMeter` keeps only labels, percents and dates.
- The app is not sandboxed. It must read other apps' files and Keychain items, and start their tools.

## Build from source

Swift 6.2 or later. The Command Line Tools are enough. Xcode is optional.

```sh
swift build
scripts/test.sh                                        # swift test, with a fix for the Command Line Tools
scripts/bundle.sh debug && open build/AgentMeter.app   # local bundle
scripts/install.sh                                     # release build to ~/Applications
swift scripts/make-icon.swift                          # redraw Resources/AppIcon.icns
```

Run the app from its bundle. `swift run` has no bundle, so notifications and the login item fail.

## Release

1. Set `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`.
2. Run `scripts/release.sh`. It makes `build/AgentMeter-<version>.dmg` and its `.sha256` file. The app inside runs on Apple silicon and Intel.
3. Run `gh release create v<version> build/AgentMeter-<version>.dmg build/AgentMeter-<version>.dmg.sha256`.

The DMG is signed ad hoc. With a Developer ID, set `SIGN_IDENTITY` and `NOTARY_PROFILE` before step 2. Then macOS opens the app with no warning. See the top of `scripts/release.sh`.

## License

MIT. See `LICENSE`.

The provider marks come from Simple Icons and belong to their owners. See `Resources/Marks/README.md`. The app icon and menu bar icon follow the design "Concept B · Dial".
