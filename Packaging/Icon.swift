import AppKit
import Foundation

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
}
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = base * scale
        let size = CGFloat(pixels)
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                            bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { fatalError("Cannot create icon bitmap") }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let bounds = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: size * 0.11, dy: size * 0.11)
        let shape = NSBezierPath(roundedRect: bounds, xRadius: size * 0.19, yRadius: size * 0.19)
        NSGradient(starting: color(0.20, 0.46, 0.67), ending: color(0.05, 0.12, 0.26))!.draw(in: shape, angle: 130)
        let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: size * 0.13, dy: size * 0.13))
        color(0.79, 0.96, 1, 0.87).setStroke()
        ring.lineWidth = size * 0.025
        ring.stroke()
        let hub = NSBezierPath(ovalIn: bounds.insetBy(dx: size * 0.29, dy: size * 0.29))
        color(0.06, 0.15, 0.27).setFill()
        hub.fill()
        for index in 0..<4 {
            let angle = Double(index) * .pi / 2
            let centerX = size * (0.5 + sin(angle) * 0.176)
            let centerY = size * (0.5 + cos(angle) * 0.176)
            let glyph = NSBezierPath(roundedRect: CGRect(x: centerX - size * 0.035, y: centerY - size * 0.035,
                                                        width: size * 0.07, height: size * 0.07),
                                     xRadius: size * 0.019, yRadius: size * 0.019)
            color(0.84, 0.99, 1).setFill()
            glyph.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        let file = output.appendingPathComponent("icon_\(base)x\(base)\(suffix).png")
        try bitmap.representation(using: .png, properties: [:])!.write(to: file)
    }
}
