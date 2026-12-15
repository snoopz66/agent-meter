import AgentMeterCore
import AppKit
import SwiftUI

struct PanelView: View {
  let store: UsageStore
  let openSettings: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      header
      Divider()
      if store.records.isEmpty {
        Text(store.lastRefresh == nil ? "Looking for agents…" : "No agents found on this Mac.")
          .foregroundStyle(.secondary)
          .padding(14)
        Divider()
      } else {
        providers
        Divider()
      }
      footer
    }
    .frame(width: 340)
    // Not `.task`: closing the panel would cancel the refresh, and slow providers would never finish.
    .onAppear { store.requestRefresh(ifOlderThan: 60) }
  }

  /// One grid for all providers, so their meters line up.
  private var providers: some View {
    TimelineView(.everyMinute) { context in
      Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
        ForEach(Array(store.records.enumerated()), id: \.element.provider) { index, record in
          if index > 0 {
            Divider()
              .padding(.vertical, 4)
          }
          ProviderSection(record: record, now: context.date)
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
    }
  }

  private var header: some View {
    HStack(spacing: 8) {
      Text("Agent Meter")
        .font(.headline)
      Spacer()
      if store.isRefreshing {
        ProgressView()
          .controlSize(.small)
      } else if let lastRefresh = store.lastRefresh {
        TimelineView(.everyMinute) { _ in
          Text("Updated \(lastRefresh, format: .relative(presentation: .named))")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      Button {
        store.requestRefresh()
      } label: {
        Label("Refresh", systemImage: "arrow.clockwise")
          .labelStyle(.iconOnly)
      }
      .buttonStyle(.borderless)
      .keyboardShortcut("r")
      .help("Refresh")
      .disabled(store.isRefreshing)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
  }

  private var footer: some View {
    HStack {
      Button("Settings…", action: openSettings)
        .keyboardShortcut(",")
        .buttonStyle(.borderless)
      Spacer()
      Button("Quit Agent Meter") {
        NSApplication.shared.terminate(nil)
      }
      .keyboardShortcut("q")
      .buttonStyle(.borderless)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
  }
}

/// One provider's rows in the panel's grid. Views outside a `GridRow` span all columns.
struct ProviderSection: View {
  let record: UsageRecord
  let now: Date

  var body: some View {
    HStack(spacing: 6) {
      ProviderMark(provider: record.provider)
      Text(record.provider.displayName)
        .fontWeight(.semibold)
      if let plan = record.plan {
        Text(plan)
          .foregroundStyle(.secondary)
      }
      Spacer()
      StateBadge(state: record.state, fetchedAt: record.fetchedAt)
    }
    .padding(.bottom, 2)
    .help(record.account ?? "")
    .accessibilityElement(children: .combine)

    if record.windows.isEmpty {
      Text(emptyText)
        .font(.callout)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    } else {
      ForEach(record.windows) { window in
        WindowRow(window: window, now: now)
          .opacity(record.state == .ok ? 1 : 0.6)
      }
    }
  }

  private var emptyText: String {
    switch record.state {
    case .ok: "No limits in use."
    case .stale(let reason): reason
    case .signedOut(let help): help
    case .unavailable(let reason): reason
    }
  }
}

struct WindowRow: View {
  let window: LimitWindow
  let now: Date

  var body: some View {
    GridRow {
      // Fixed label and number columns; the meter fills the rest. A longer label
      // truncates, and the tooltip shows it in full.
      Text(window.label)
        .lineLimit(1)
        .frame(width: Self.labelWidth, alignment: .leading)
      ProgressView(value: min(window.used, 1))
        .progressViewStyle(.linear)
        .tint(tint)
      Text(window.used, format: .percent.precision(.fractionLength(0)))
        .monospacedDigit()
        .fixedSize()
        .gridColumnAlignment(.trailing)
      Text(window.resetsAt.map { ResetText.short(until: $0, now: now) } ?? "")
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .fixedSize()
        .gridColumnAlignment(.trailing)
    }
    .font(.callout)
    .help("\(window.label): \(help)")
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(window.label)
    .accessibilityValue(help)
  }

  /// Fits "Premium requests", Copilot's longest label.
  static let labelWidth: CGFloat = 110

  private var tint: Color? {
    switch window.used {
    case LimitWindow.criticalLevel...: .red
    case LimitWindow.warningLevel...: .orange
    default: nil
    }
  }

  private var help: String {
    let percent = window.used.formatted(.percent.precision(.fractionLength(1)))
    guard let resetsAt = window.resetsAt else { return "\(percent) used" }
    return "\(percent) used. Resets \(resetsAt.formatted(date: .abbreviated, time: .shortened))."
  }
}

struct StateBadge: View {
  let state: UsageState
  let fetchedAt: Date

  var body: some View {
    switch state {
    case .ok:
      EmptyView()
    case .stale(let reason):
      Label("Not current", systemImage: "exclamationmark.circle")
        .labelStyle(.iconOnly)
        .foregroundStyle(.secondary)
        .help("\(reason) Numbers from \(fetchedAt.formatted(date: .omitted, time: .shortened)).")
    case .signedOut(let help):
      Text("Sign-in required")
        .font(.caption)
        .foregroundStyle(.orange)
        .help(help)
    case .unavailable(let reason):
      Label("No limits", systemImage: "info.circle")
        .labelStyle(.iconOnly)
        .foregroundStyle(.secondary)
        .help(reason)
    }
  }
}
