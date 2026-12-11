import AgentMeterCore
import AppKit
import SwiftUI

struct PanelView: View {
  let store: UsageStore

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
        ForEach(store.records, id: \.provider) { record in
          ProviderSection(record: record)
          Divider()
        }
      }
      footer
    }
    .frame(width: 340)
    // Not `.task`: closing the panel would cancel the refresh, and slow providers would never finish.
    .onAppear { store.requestRefresh(ifOlderThan: 60) }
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
        Image(systemName: "arrow.clockwise")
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

struct ProviderSection: View {
  let record: UsageRecord

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(record.provider.displayName)
          .fontWeight(.semibold)
        if let plan = record.plan {
          Text(plan)
            .foregroundStyle(.secondary)
        }
        Spacer()
        StateBadge(state: record.state, fetchedAt: record.fetchedAt)
      }
      .help(record.account ?? "")

      if record.windows.isEmpty {
        Text(emptyText)
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      } else {
        TimelineView(.everyMinute) { context in
          Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
            ForEach(record.windows) { window in
              WindowRow(window: window, now: context.date)
            }
          }
        }
        .opacity(record.state == .ok ? 1 : 0.6)
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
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
      Text(window.label)
        .lineLimit(1)
      ProgressView(value: min(window.used, 1))
        .progressViewStyle(.linear)
        .tint(tint)
        .frame(minWidth: 90)
      Text(window.used, format: .percent.precision(.fractionLength(0)))
        .monospacedDigit()
        .gridColumnAlignment(.trailing)
      Text(window.resetsAt.map { ResetText.short(until: $0, now: now) } ?? "")
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .gridColumnAlignment(.trailing)
    }
    .font(.callout)
    .help(help)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(window.label)
    .accessibilityValue(help)
  }

  /// Claude's own meter turns to warning at 75 % and to critical at 90 %.
  private var tint: Color? {
    switch window.used {
    case 0.9...: .red
    case 0.75..<0.9: .orange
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
      Image(systemName: "exclamationmark.circle")
        .foregroundStyle(.secondary)
        .help("\(reason) Numbers from \(fetchedAt.formatted(date: .omitted, time: .shortened)).")
    case .signedOut(let help):
      Text("Sign-in required")
        .font(.caption)
        .foregroundStyle(.orange)
        .help(help)
    case .unavailable(let reason):
      Image(systemName: "info.circle")
        .foregroundStyle(.secondary)
        .help(reason)
    }
  }
}
