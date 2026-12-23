// Draws the app icon (a lens whose face is a clock) and writes an .iconset folder.
// Usage: swift scripts/make-icon.swift <output.iconset>
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func circle(_ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(ovalIn: NSRect(x: 512 - radius, y: 512 - radius, width: radius * 2, height: radius * 2))
}
func line(angle: CGFloat, from start: CGFloat, to end: CGFloat, width: CGFloat) {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: 512 + sin(angle) * start, y: 512 + cos(angle) * start))
    path.line(to: NSPoint(x: 512 + sin(angle) * end, y: 512 + cos(angle) * end))
    path.lineWidth = width
    path.lineCapStyle = .round
    path.stroke()
}

/// Drawn on a 1024-point canvas, with the standard macOS margin around an 824-point tile.
func draw() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: color(0x3A8DFF), ending: color(0x0A4FD0))!.draw(in: tile, angle: -90)
    NSColor.white.setFill()
    circle(310).fill()
    NSGradient(starting: color(0x2B3445), ending: color(0x0E131C))!.draw(in: circle(262), angle: -90)
    NSColor.white.withAlphaComponent(0.85).setStroke()
    for step in 0..<12 {
        line(angle: CGFloat(step) * .pi / 6, from: 226, to: step % 3 == 0 ? 182 : 204, width: 16)
    }
    NSColor.white.setStroke()
    line(angle: -.pi / 3, from: 0, to: 105, width: 30)
    line(angle: .pi / 3, from: 0, to: 155, width: 22)
    color(0xFF9F0A).setFill()
    circle(26).fill()
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let transform = NSAffineTransform()
        transform.scale(by: CGFloat(pixels) / 1024)
        transform.concat()
        draw()
        NSGraphicsContext.restoreGraphicsState()
        let name = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
    }
}
