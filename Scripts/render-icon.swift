import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    fputs("Usage: swift Scripts/render-icon.swift <iconset-directory>\n", stderr)
    exit(64)
}

let destination = URL(fileURLWithPath: arguments[1], isDirectory: true)
let sizes = [16, 32, 128, 256, 512]
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

func orbitIcon(size: Int) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    let scale = CGFloat(size) / 1024
    let canvas = NSRect(x: 0, y: 0, width: size, height: size)
    NSColor(red: 16 / 255, green: 21 / 255, blue: 30 / 255, alpha: 1).setFill()
    NSBezierPath(roundedRect: canvas, xRadius: 228 * scale, yRadius: 228 * scale).fill()

    NSColor(red: 48 / 255, green: 199 / 255, blue: 160 / 255, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 368 * scale, y: 368 * scale, width: 288 * scale, height: 288 * scale)).fill()
    NSColor(red: 16 / 255, green: 21 / 255, blue: 30 / 255, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 436 * scale, y: 436 * scale, width: 152 * scale, height: 152 * scale)).fill()

    let orbit = NSBezierPath(ovalIn: NSRect(x: 164 * scale, y: 336 * scale, width: 696 * scale, height: 352 * scale))
    var transform = AffineTransform(translationByX: CGFloat(size) / 2, byY: CGFloat(size) / 2)
    transform.rotate(byDegrees: -28)
    transform.translate(x: -CGFloat(size) / 2, y: -CGFloat(size) / 2)
    orbit.transform(using: transform)
    NSColor(red: 101 / 255, green: 171 / 255, blue: 1, alpha: 1).setStroke()
    orbit.lineWidth = 52 * scale
    orbit.stroke()

    NSColor(red: 244 / 255, green: 178 / 255, blue: 81 / 255, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 752 * scale, y: 318 * scale, width: 84 * scale, height: 84 * scale)).fill()
    image.unlockFocus()
    return image
}

for size in sizes {
    for multiplier in [1, 2] {
        let pixels = size * multiplier
        let filename = multiplier == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
        guard let data = orbitIcon(size: pixels).tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: data),
              let png = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try png.write(to: destination.appendingPathComponent(filename))
    }
}
