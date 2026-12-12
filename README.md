# Agent Meter

A macOS menu bar app that shows the usage limits of your AI coding agents: Claude Code, Codex, Antigravity (`agy`), Copilot and Cursor.

Status: early work. Claude, agy and Copilot are tested live. Codex and Cursor are tested with sample data only.

## Use

- The menu bar icon's needle shows the fullest limit. From 90 % the icon shows a warning.
- Click the icon to see each agent's limits and the time to reset. Hover a row for the exact reset time.
- Settings (⌘, in the panel): open at login, check interval, percent in the menu bar, a notification at 90 %, and which agents to show.
- Agent Meter pauses while the Mac sleeps. In Low Power Mode it checks every 15 minutes or less often.

## Requirements

- macOS 26 or later.
- Swift 6.2 or later. The Command Line Tools are enough. Xcode is optional.

## Build and run

```sh
swift build
scripts/test.sh                                        # swift test, with a fix for the Command Line Tools
scripts/bundle.sh debug && open build/AgentMeter.app   # local bundle
scripts/install.sh                                     # release build to ~/Applications
swift scripts/make-icon.swift                          # redraw Resources/AppIcon.icns
```

Run the app from its bundle. `swift run` has no bundle, so notifications and the login item fail.

## Privacy

Agent Meter reads the sign-in that each agent already keeps. It never writes to it and never refreshes a token. Tokens stay in memory. The cache keeps only labels, percents and dates.

The provider marks come from Simple Icons and belong to their owners. See `Resources/Marks/README.md`.
