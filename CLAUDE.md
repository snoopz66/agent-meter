# Agent Meter

macOS menu bar app (SwiftUI `MenuBarExtra`, window style) that shows AI agent usage limits.

- Plan and provider research: vault notes `Agent Meter v1` and `Agent Meter v1 - research` (`index agent-meter`).
- Build: `swift build`. Test: `scripts/test.sh` (Swift Testing). Bundle: `scripts/bundle.sh [debug|release]`. Release DMG: `scripts/release.sh` (ad hoc unless `SIGN_IDENTITY` and `NOTARY_PROFILE` are set).
- Formatting: `swift format`, 2-space indent.
- `AgentMeterCore` has no UI. The app target only draws `UsageRecord`s.
- Run the app from its bundle. `swift run` has no bundle: `UNUserNotificationCenter` and `SMAppService` fail.
- Check the look without a click: build the views with a small preview app and capture its windows with `screencapture -l`. Windows below the desktop level can be captured; off-screen windows cannot.
- README screenshots (`docs/panel-*.png`): compile Core, `PanelView.swift` and `ProviderMark.swift` with a small main into one module, give the store sample records, and draw the view at 2x with `cacheDisplay(in:to:)`. Meters draw gray: an app with no visible window cannot become active.
- The icons follow the design "Concept B · Dial": `scripts/make-icon.swift` (app icon) and `MenuBarIcon.swift` (menu bar). Both draw with paths: SF Symbols must not go in an app icon (license).
- Capture a fixture: `python3 -I scripts/capture.py <provider>`, review `captures/<provider>.json`, then copy its `body`.

## Command Line Tools only (no Xcode)

- SwiftUI macros do not work: no `@State`, `@Entry`, `#Preview`. Keep state in `@Observable` classes held by `let`.
- Plain `swift test` often fails with "plugin for module 'TestingMacros' not found". Use `scripts/test.sh`.

## Rules

- Read other agents' credentials only. Never write them, never refresh their tokens.
- Keep tokens in memory. Never log them or put them in errors, caches, fixtures or command arguments.
- Start processes by absolute path with an argument array. No shell.
- Fixtures are sanitised: no tokens, emails, names or ids. Raw captures go in `captures/` (git-ignored).
- A live call with Ian's sign-in needs his approval.
