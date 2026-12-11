# Agent Meter

A macOS menu bar app that shows the usage limits of your AI coding agents: Claude Code, Codex, Antigravity (`agy`), Copilot and Cursor.

Status: early work. The menu bar item exists. The providers do not exist yet.

## Requirements

- macOS 26 or later.
- Swift 6.2 or later. The Command Line Tools are enough. Xcode is optional.

## Build and run

```sh
swift build
swift test
scripts/bundle.sh debug && open build/AgentMeter.app   # local bundle
scripts/install.sh                                     # release build to ~/Applications
```

## Privacy

Agent Meter reads the sign-in that each agent already keeps. It never writes to it and never refreshes a token. Tokens stay in memory. The cache keeps only labels, percents and dates.
