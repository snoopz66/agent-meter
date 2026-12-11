# Agent Meter

macOS menu bar app (SwiftUI `MenuBarExtra`, window style) that shows AI agent usage limits.

- Plan and provider research: vault notes `Agent Meter v1` and `Agent Meter v1 - research` (`index agent-meter`).
- Build: `swift build`. Test: `swift test` (Swift Testing). Bundle: `scripts/bundle.sh [debug|release]`.
- Formatting: `swift format`, 2-space indent.
- `AgentMeterCore` has no UI. The app target only draws `UsageRecord`s.

## Rules

- Read other agents' credentials only. Never write them, never refresh their tokens.
- Keep tokens in memory. Never log them or put them in errors, caches, fixtures or command arguments.
- Start processes by absolute path with an argument array. No shell.
- Fixtures are sanitised: no tokens, emails, names or ids. Raw captures go in `captures/` (git-ignored).
- A live call with Ian's sign-in needs his approval.
