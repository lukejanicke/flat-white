import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
// Export a transparent 1024px foreground for the editable Icon Composer document.
let foregroundOnly = CommandLine.arguments.dropFirst(2).contains("--foreground")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in foregroundOnly ? [512] : [16, 32, 128, 256, 512] {
    for scale in foregroundOnly ? [2] : [1, 2] {
        let pixels = size * scale
        let image = NSImage(size: NSSize(width: pixels, height: pixels))
        image.lockFocus()
        let side = CGFloat(pixels)
        if !foregroundOnly {
            NSColor(calibratedRed: 0.96, green: 0.93, blue: 0.86, alpha: 1).setFill()
            NSBezierPath(roundedRect: NSRect(x: side * 0.07, y: side * 0.07, width: side * 0.86, height: side * 0.86),
                         xRadius: side * 0.2, yRadius: side * 0.2).fill()
        }
        let symbol = NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: nil)!
            .withSymbolConfiguration(.init(paletteColors: [NSColor(calibratedRed: 0.28, green: 0.20, blue: 0.15, alpha: 1)]))!
        let symbolScale: CGFloat = 1.15
        // Icon Composer masks its full canvas; the legacy background occupies 86%.
        let canvasScale: CGFloat = foregroundOnly ? 1 / 0.86 : 1
        let symbolWidth = side * 0.56 * symbolScale * canvasScale
        let symbolHeight = side * 0.46 * symbolScale * canvasScale
        symbol.draw(in: NSRect(x: (side - symbolWidth) / 2, y: (side - symbolHeight) / 2,
                              width: symbolWidth, height: symbolHeight))
        image.unlockFocus()
        let representation = NSBitmapImageRep(data: image.tiffRepresentation!)!
        // lockFocus may use a Retina backing scale; normalize to the required icon size.
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        representation.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        let filename = foregroundOnly ? "CupAndSaucer.png" : "icon_\(size)x\(size)\(suffix).png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(filename))
    }
}
