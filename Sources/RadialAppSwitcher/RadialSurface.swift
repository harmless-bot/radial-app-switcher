import SwiftUI

struct RadialSurface: Shape {
    let layout: RadialLayout
    let frame: GlassFrame
    var radius: CGFloat { layout.radius }
    private var lean: CGFloat { frame.rigid ? 0 : radius * 0.048 / max(1, frame.pull) }
    var center: CGPoint {
        CGPoint(x: layout.center.x + frame.x * lean, y: layout.center.y + frame.y * lean)
    }
    var hub: CGPoint {
        CGPoint(x: center.x - frame.x * lean * 0.54, y: center.y - frame.y * lean * 0.54)
    }

    func point(_ angle: Double, _ size: CGFloat) -> CGPoint {
        CGPoint(x: center.x + sin(angle) * radius * size, y: center.y - cos(angle) * radius * size)
    }

    func rim(_ angle: Double) -> CGPoint { point(angle, 1 + frame.displacement(angle)) }

    func icon(_ angle: Double, at distance: CGFloat, focus: Double, reveal: Double) -> CGPoint {
        let missing = 1 - frame.presence
        let home = point(angle, distance - missing * 0.20 - (1 - reveal) * 0.10)
        guard !frame.rigid else { return home }
        let dx = frame.x - sin(angle) * distance
        let dy = frame.y + cos(angle) * distance
        let magnet = min(0.15, 0.058 / max(0.001, hypot(dx, dy))) * focus * radius
        return CGPoint(x: home.x + dx * magnet, y: home.y + dy * magnet)
    }

    func drawEdge(in context: inout GraphicsContext) {
        let outline = path(in: .zero)
        context.stroke(outline, with: .linearGradient(
            Gradient(colors: [.white.opacity(0.37), .white.opacity(0.065), .white.opacity(0.20)]),
            startPoint: point(-0.9, 1), endPoint: point(2.6, 1)), lineWidth: max(0.42, radius * 0.0031))
    }

    func drawHub(in context: inout GraphicsContext) {
        let collar = radius * layout.hub
        let core = collar * (0.401 / 0.455)
        let surround = Path(ellipseIn: disc(hub, collar))
        let face = Path(ellipseIn: disc(hub, core))
        context.fill(surround, with: .linearGradient(Gradient(colors: [
            .init(red: 0.056, green: 0.086, blue: 0.11), .init(red: 0.037, green: 0.075, blue: 0.091)
        ]), startPoint: point(-0.75, 0.55), endPoint: point(2.4, 0.55)))
        context.fill(face, with: .radialGradient(Gradient(colors: [
            .init(red: 0.043, green: 0.077, blue: 0.089), .init(red: 0.018, green: 0.045, blue: 0.055)
        ]), center: CGPoint(x: hub.x - radius * 0.1, y: hub.y - radius * 0.19), startRadius: 0, endRadius: radius * 0.62))
        context.stroke(face, with: .linearGradient(Gradient(colors: [.white.opacity(0.51), .white.opacity(0.08), .white.opacity(0.02)]),
                                                   startPoint: point(-0.7, 0.44), endPoint: point(2.5, 0.44)), lineWidth: radius * 0.0036)
    }

    func drawHubFocus(at angle: Double, amount: Double, in context: GraphicsContext) {
        let bearing = angle - .pi / 2
        var arc = Path()
        arc.addArc(center: hub, radius: radius * layout.hub * (0.420 / 0.455),
                   startAngle: .radians(bearing - 0.37), endAngle: .radians(bearing + 0.37), clockwise: false)
        context.stroke(arc, with: .color(.white.opacity(amount * 0.29)),
                       style: StrokeStyle(lineWidth: radius * 0.014, lineCap: .round))
    }

    func disc(_ point: CGPoint, _ radius: CGFloat) -> CGRect {
        CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
    }

    func path(in rect: CGRect) -> Path {
        let points = ElasticRim.angles.map(rim)
        var path = Path()
        path.move(to: points[0])
        let count = points.count
        for i in 0..<count {
            let a = points[(i + count - 1) % count], b = points[i]
            let c = points[(i + 1) % count], d = points[(i + 2) % count]
            path.addCurve(to: c,
                          control1: CGPoint(x: b.x + (c.x - a.x) / 6, y: b.y + (c.y - a.y) / 6),
                          control2: CGPoint(x: c.x - (d.x - b.x) / 6, y: c.y - (d.y - b.y) / 6))
        }
        path.closeSubpath()
        return path
    }
}
