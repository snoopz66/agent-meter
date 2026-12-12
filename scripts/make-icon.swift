// Draws the app icon and writes Resources/AppIcon.icns.
//   swift scripts/make-icon.swift
// Plain paths, no SF Symbols: their license does not allow them in app icons.
import AppKit

let canvas = 1024.0
let center = CGPoint(x: 512, y: 470)
let radius = 290.0
let used = 0.67
/// The gauge spans 240 degrees, from lower left over the top to lower right.
let start = 210.0
let sweep = 240.0

func color(_ hex: Int, alpha: Double = 1) -> NSColor {
  NSColor(
    srgbRed: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
    blue: Double(hex & 0xFF) / 255, alpha: alpha)
}

func arc(to fraction: Double) -> NSBezierPath {
  let path = NSBezierPath()
  path.appendArc(
    withCenter: center, radius: radius, startAngle: start, endAngle: start - sweep * fraction,
    clockwise: true)
  path.lineWidth = 64
  path.lineCapStyle = .round
  return path
}

func drawIcon() {
  // The Big Sur grid: an 824 pt rounded square with a soft shadow.
  let body = NSBezierPath(
    roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)

  NSGraphicsContext.saveGraphicsState()
  let shadow = NSShadow()
  shadow.shadowColor = color(0x000000, alpha: 0.3)
  shadow.shadowBlurRadius = 24
  shadow.shadowOffset = NSSize(width: 0, height: -12)
  shadow.set()
  color(0x1747B5).setFill()
  body.fill()
  NSGraphicsContext.restoreGraphicsState()

  NSGradient(starting: color(0x3D8BFF), ending: color(0x1A3FA8))!.draw(in: body, angle: -90)

  color(0xFFFFFF, alpha: 0.25).setStroke()
  arc(to: 1).stroke()
  color(0xFFFFFF).setStroke()
  arc(to: used).stroke()

  let angle = (start - sweep * used) * .pi / 180
  let needle = NSBezierPath()
  needle.move(to: center)
  needle.line(to: CGPoint(x: center.x + 210 * cos(angle), y: center.y + 210 * sin(angle)))
  needle.lineWidth = 40
  needle.lineCapStyle = .round
  needle.stroke()

  color(0xFFFFFF).setFill()
  NSBezierPath(ovalIn: NSRect(x: center.x - 52, y: center.y - 52, width: 104, height: 104)).fill()
}

func png(pixels: Int) -> Data {
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  NSGraphicsContext.current!.cgContext.scaleBy(
    x: Double(pixels) / canvas, y: Double(pixels) / canvas)
  drawIcon()
  NSGraphicsContext.restoreGraphicsState()
  return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appending(path: "AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

for points in [16, 32, 128, 256, 512] {
  try png(pixels: points).write(to: iconset.appending(path: "icon_\(points)x\(points).png"))
  try png(pixels: points * 2).write(to: iconset.appending(path: "icon_\(points)x\(points)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = [
  "-c", "icns", iconset.path, "-o", root.appending(path: "Resources/AppIcon.icns").path,
]
try iconutil.run()
iconutil.waitUntilExit()
print(iconutil.terminationStatus == 0 ? "Resources/AppIcon.icns" : "iconutil failed")
