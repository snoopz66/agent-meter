import AppKit

/// "Concept B · Dial" at 18 pt: an android head whose eye is a ring of ten dots.
/// One dot per 10 % used, rounded. Lit dots are solid, the others 30 % opaque.
enum MenuBarIcon {
  static let dotCount = 10
  static let unlitOpacity = 0.3

  static func litDots(for used: Double) -> Int {
    min(dotCount, max(0, Int((used * Double(dotCount)).rounded())))
  }

  /// One template image per number of lit dots. Each draws itself sharp at any scale.
  @MainActor
  static let images: [NSImage] = (0...dotCount).map(makeImage)

  private static func makeImage(lit: Int) -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
      NSColor.black.set()
      box(7, 1.5, 4, 2.5, radius: 0.8).fill()  // antenna
      box(0.4, 8, 1.35, 3.4, radius: 0.6).fill()  // ears
      box(16.25, 8, 1.35, 3.4, radius: 0.6).fill()

      let head = box(2.5, 3.75, 13, 12, radius: 5)
      head.lineWidth = 1.5
      head.stroke()

      // From lower left, clockwise over the top, to lower right.
      for index in 0..<dotCount {
        let angle = (135 + 30 * Double(index)) * .pi / 180
        NSColor.black.withAlphaComponent(index < lit ? 1 : unlitOpacity).setFill()
        dot(9 + 3.75 * cos(angle), 9.6 + 3.75 * sin(angle), radius: 0.62).fill()
      }

      NSColor.black.setFill()
      dot(9, 9.6, radius: 1.05).fill()  // pupil
      return true
    }
    image.isTemplate = true
    return image
  }

  private static func box(
    _ x: Double, _ y: Double, _ width: Double, _ height: Double, radius: Double
  ) -> NSBezierPath {
    NSBezierPath(
      roundedRect: NSRect(x: x, y: y, width: width, height: height), xRadius: radius,
      yRadius: radius)
  }

  private static func dot(_ x: Double, _ y: Double, radius: Double) -> NSBezierPath {
    NSBezierPath(
      ovalIn: NSRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
  }
}
