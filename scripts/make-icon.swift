// Draws the app icon and writes Resources/AppIcon.icns.
//   swift scripts/make-icon.swift
// The design is "Concept B · Dial": a one-eyed android head. Its eye is a ring of ten
// dots that light clockwise as use grows. The icon shows seven lit dots.
// Plain paths, no SF Symbols: their license does not allow them in app icons.
import AppKit

let canvas = 1024.0
let litDots = 7

func color(_ hex: Int) -> NSColor {
  NSColor(
    srgbRed: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
    blue: Double(hex & 0xFF) / 255, alpha: 1)
}

let accent = color(0x5CC8DC)
let ink = color(0x06232A)
let unlit = color(0x2B3A4B)
let pupil = color(0xE4EAF1)

func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, radius: Double)
  -> NSBezierPath
{
  NSBezierPath(
    roundedRect: NSRect(x: x, y: y, width: width, height: height), xRadius: radius,
    yRadius: radius)
}

func dot(_ x: Double, _ y: Double, radius: Double) -> NSBezierPath {
  NSBezierPath(ovalIn: NSRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
}

func drawIcon() {
  // The design's coordinates: y grows down.
  let context = NSGraphicsContext.current!.cgContext
  context.translateBy(x: 0, y: canvas)
  context.scaleBy(x: 1, y: -1)

  // The Big Sur grid: an 824 pt rounded square.
  accent.setFill()
  box(100, 100, 824, 824, radius: 185).fill()

  ink.setFill()
  box(456, 232, 112, 70, radius: 20).fill()  // antenna
  box(186, 452, 70, 140, radius: 24).fill()  // ears
  box(768, 452, 70, 140, radius: 24).fill()
  box(242, 272, 540, 500, radius: 200).fill()  // head

  // Ten dots on a 270 degree arc around the eye, from lower left, clockwise.
  for index in 0..<10 {
    let angle = (135 + 30 * Double(index)) * .pi / 180
    (index < litDots ? accent : unlit).setFill()
    dot(512 + 132 * cos(angle), 488 + 132 * sin(angle), radius: 24).fill()
  }

  pupil.setFill()
  dot(512, 488, radius: 46).fill()

  unlit.setFill()
  for x in [468.0, 512, 556] {
    dot(x, 702, radius: 13).fill()  // mouth
  }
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
