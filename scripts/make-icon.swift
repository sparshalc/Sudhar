// Draws the app icon and writes Resources/AppIcon.icns.
// Run from the project folder: swift scripts/make-icon.swift
import AppKit

func drawIcon(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)

    // All measurements are on a 1024-point canvas, following Apple's icon grid.
    let scale = NSAffineTransform()
    scale.scale(by: CGFloat(pixels) / 1024)
    scale.concat()

    let plate = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(
        starting: NSColor(srgbRed: 0.10, green: 0.42, blue: 0.62, alpha: 1),
        ending: NSColor(srgbRed: 0.16, green: 0.62, blue: 0.70, alpha: 1)
    )!.draw(in: plate, angle: 90)

    func line(x: CGFloat, y: CGFloat, width: CGFloat, alpha: CGFloat) {
        NSColor.white.withAlphaComponent(alpha).setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: width, height: 64), xRadius: 32, yRadius: 32).fill()
    }
    // Two faint lines of original text, then the clear, rewritten line with a text cursor.
    line(x: 252, y: 664, width: 520, alpha: 0.45)
    line(x: 252, y: 536, width: 400, alpha: 0.45)
    line(x: 252, y: 344, width: 340, alpha: 1)
    NSColor.white.setFill()
    NSBezierPath(roundedRect: NSRect(x: 648, y: 276, width: 36, height: 200), xRadius: 18, yRadius: 18).fill()

    return bitmap.representation(using: .png, properties: [:])!
}

let iconset = FileManager.default.temporaryDirectory.appending(path: "AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }
for size in [16, 32, 128, 256, 512] {
    try drawIcon(pixels: size).write(to: iconset.appending(path: "icon_\(size)x\(size).png"))
    try drawIcon(pixels: size * 2).write(to: iconset.appending(path: "icon_\(size)x\(size)@2x.png"))
}
let iconutil = try Process.run(
    URL(filePath: "/usr/bin/iconutil"),
    arguments: ["--convert", "icns", "--output", "Resources/AppIcon.icns", iconset.path]
)
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
