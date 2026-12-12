import AgentMeterCore
import AppKit
import SwiftUI

/// A provider's mark from the app bundle, or a generic glyph when it has none.
struct ProviderMark: View {
  let provider: ProviderID

  var body: some View {
    Group {
      if let image = Self.images[provider] {
        Image(nsImage: image)
          .renderingMode(.template)
          .resizable()
          .scaledToFit()
      } else {
        Image(systemName: "sparkle")
      }
    }
    .frame(width: 14, height: 14)
    .foregroundStyle(.secondary)
    .accessibilityHidden(true)
  }

  /// SVG marks in Contents/Resources/Marks, named by provider id. See Resources/Marks/README.md.
  @MainActor
  static let images: [ProviderID: NSImage] = Dictionary(
    uniqueKeysWithValues: ProviderID.allCases.compactMap { id in
      guard
        let url = Bundle.main.url(
          forResource: id.rawValue, withExtension: "svg", subdirectory: "Marks"),
        let image = NSImage(contentsOf: url)
      else { return nil }
      image.isTemplate = true
      return (id, image)
    }
  )
}
