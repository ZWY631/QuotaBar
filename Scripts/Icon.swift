import AppKit

// Render directly at each icon resolution so the rings stay sharp at menu sizes.
func draw(_ size: Int, file: String) throws {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    let tile = NSBezierPath(roundedRect: NSRect(x: 80, y: 80, width: 864, height: 864), xRadius: 205, yRadius: 205)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowBlurRadius = 28
    shadow.shadowOffset = NSSize(width: 0, height: -13)
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.26)
    shadow.set()
    NSColor.systemIndigo.setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [NSColor(srgbRed: 0.27, green: 0.22, blue: 0.78, alpha: 1),
                        NSColor(srgbRed: 0.39, green: 0.32, blue: 0.99, alpha: 1),
                        NSColor(srgbRed: 0.52, green: 0.59, blue: 1, alpha: 1)])!.draw(in: tile, angle: 65)
    let center = NSPoint(x: 512, y: 512)
    for (radius, end, stroke) in [(265.0, 137.0, NSColor.white),
                                  (143.0, 213.0, NSColor(srgbRed: 0.43, green: 1, blue: 0.87, alpha: 1))] {
        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: end, clockwise: true)
        arc.lineCapStyle = .round
        arc.lineWidth = 81
        stroke.setStroke()
        arc.stroke()
    }
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
}
for dimension in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let suffix = scale == 1 ? "" : "@2x"
        try draw(dimension * scale, file: "\(CommandLine.arguments[1])/icon_\(dimension)x\(dimension)\(suffix).png")
    }
}
