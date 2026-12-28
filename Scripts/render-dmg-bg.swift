import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift Scripts/render-dmg-bg.swift <output-png>\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let width: CGFloat = 680
let height: CGFloat = 440
let scale: CGFloat = 2

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(width * scale),
    pixelsHigh: Int(height * scale),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
rep.size = NSSize(width: width, height: height)

NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx

// Exact Orbit Bento palette from OrbitDmgInstaller.html
let canvas = NSColor(srgbRed: 0xEE/255.0, green: 0xF0/255.0, blue: 0xF4/255.0, alpha: 1)
let surface = NSColor.white
let subtle = NSColor(srgbRed: 0xF5/255.0, green: 0xF6/255.0, blue: 0xFA/255.0, alpha: 1)
let hairline = NSColor(srgbRed: 0xE6/255.0, green: 0xE8/255.0, blue: 0xEF/255.0, alpha: 1)
let ink = NSColor(srgbRed: 0x11/255.0, green: 0x13/255.0, blue: 0x1A/255.0, alpha: 1)
let secondary = NSColor(srgbRed: 0x5E/255.0, green: 0x64/255.0, blue: 0x72/255.0, alpha: 1)
let primary = NSColor(srgbRed: 0x58/255.0, green: 0x42/255.0, blue: 0xF4/255.0, alpha: 1)
let primaryTint = NSColor(srgbRed: 0xEE/255.0, green: 0xEB/255.0, blue: 0xFF/255.0, alpha: 1)
let lime = NSColor(srgbRed: 0xD2/255.0, green: 0xF8/255.0, blue: 0x65/255.0, alpha: 1)

// Background canvas
canvas.setFill()
NSRect(x: 0, y: 0, width: width, height: height).fill()

// Outer white bento card (margin 24pt)
let outerRect = NSRect(x: 24, y: 24, width: width - 48, height: height - 48)
let outerPath = NSBezierPath(roundedRect: outerRect, xRadius: 24, yRadius: 24)
surface.setFill()
outerPath.fill()
hairline.setStroke()
outerPath.lineWidth = 1.0
outerPath.stroke()

// Lime badge: macOS 14+ · Apple Silicon
let badgeFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
let badgeText = "macOS 14+ · Apple Silicon"
let badgeAttr = NSAttributedString(string: badgeText, attributes: [.font: badgeFont, .foregroundColor: ink])
let badgeSize = badgeAttr.size()
let badgeW = badgeSize.width + 22
let badgeH: CGFloat = 24
let badgeRect = NSRect(x: (width - badgeW) / 2, y: height - 86, width: badgeW, height: badgeH)
let badgePath = NSBezierPath(roundedRect: badgeRect, xRadius: 12, yRadius: 12)
lime.setFill()
badgePath.fill()
badgeAttr.draw(at: NSPoint(x: badgeRect.minX + 11, y: badgeRect.minY + (badgeH - badgeSize.height) / 2))

// Headline: Drag Orbit into your Applications folder
let headlineFont = NSFont.systemFont(ofSize: 22, weight: .bold)
let headlineAttr = NSAttributedString(
    string: "Drag Orbit into your Applications folder",
    attributes: [.font: headlineFont, .foregroundColor: ink]
)
let headlineSize = headlineAttr.size()
headlineAttr.draw(at: NSPoint(x: (width - headlineSize.width) / 2, y: height - 126))

// Inner drag & drop zone card
let zoneRect = NSRect(x: 56, y: 92, width: width - 112, height: 198)
let zonePath = NSBezierPath(roundedRect: zoneRect, xRadius: 20, yRadius: 20)
subtle.setFill()
zonePath.fill()
hairline.setStroke()
zonePath.lineWidth = 1.0
zonePath.stroke()

// Subtle dashed icon drop sockets matching Finder icon positions (left x=176, right x=504)
let socketSize: CGFloat = 108
let socketY: CGFloat = 148
for cx in [CGFloat(176), CGFloat(504)] {
    let sRect = NSRect(x: cx - socketSize / 2, y: socketY, width: socketSize, height: socketSize)
    let sPath = NSBezierPath(roundedRect: sRect, xRadius: 22, yRadius: 22)
    surface.setFill()
    sPath.fill()
    hairline.setStroke()
    sPath.lineWidth = 1.2
    sPath.stroke()
}

// Center arrow circle (#EEEBFF fill, #5842F4 arrow)
let arrowCircle = NSRect(x: width / 2 - 24, y: socketY + 30, width: 48, height: 48)
let arrowCirclePath = NSBezierPath(ovalIn: arrowCircle)
primaryTint.setFill()
arrowCirclePath.fill()

let arrow = NSBezierPath()
let cy = arrowCircle.midY
let cx = arrowCircle.midX
arrow.move(to: NSPoint(x: cx - 9, y: cy))
arrow.line(to: NSPoint(x: cx + 9, y: cy))
arrow.move(to: NSPoint(x: cx + 2, y: cy + 7))
arrow.line(to: NSPoint(x: cx + 9, y: cy))
arrow.line(to: NSPoint(x: cx + 2, y: cy - 7))
primary.setStroke()
arrow.lineWidth = 2.6
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
arrow.stroke()

let dragFont = NSFont.monospacedSystemFont(ofSize: 10.5, weight: .medium)
let dragAttr = NSAttributedString(string: "Drag to install", attributes: [.font: dragFont, .foregroundColor: secondary])
let dragSize = dragAttr.size()
dragAttr.draw(at: NSPoint(x: (width - dragSize.width) / 2, y: socketY + 6))

// Bottom repo pill
let repoFont = NSFont.monospacedSystemFont(ofSize: 10.5, weight: .medium)
let repoText = "github.com/yuvrajkap22/project.orbit"
let repoAttr = NSAttributedString(string: repoText, attributes: [.font: repoFont, .foregroundColor: primary])
let repoSize = repoAttr.size()
let repoW = repoSize.width + 24
let repoH: CGFloat = 24
let repoRect = NSRect(x: (width - repoW) / 2, y: 46, width: repoW, height: repoH)
let repoPath = NSBezierPath(roundedRect: repoRect, xRadius: 12, yRadius: 12)
primaryTint.setFill()
repoPath.fill()
repoAttr.draw(at: NSPoint(x: repoRect.minX + 12, y: repoRect.minY + (repoH - repoSize.height) / 2))

NSGraphicsContext.restoreGraphicsState()

guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}
try pngData.write(to: URL(fileURLWithPath: outputPath))
print("Rendered DMG background: \(outputPath)")
