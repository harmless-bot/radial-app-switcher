import CoreGraphics
import Foundation

struct RadialLayout {
    struct Band {
        let indices: Range<Int>
        let inner: CGFloat
        let outer: CGFloat
        let iconRadius: CGFloat
        let offset: Double
        var sweep: Double { 2 * .pi / Double(indices.count) }

        func bearing(_ index: Int) -> Double { offset + Double(index - indices.lowerBound) * sweep }

        func reveal(_ index: Int, progress: Double) -> Double {
            let delay = Double(index - indices.lowerBound) / Double(max(1, indices.count - 1)) * 0.23
            let t = max(0, min(1, (progress - delay) / (1 - delay)))
            return t * t * (3 - 2 * t)
        }

        func index(at angle: Double) -> Int {
            let count = indices.count
            let position = Int(((angle - offset) / sweep).rounded())
            return indices.lowerBound + (position % count + count) % count
        }
    }

    let side: CGFloat
    let total: Int
    let page: Int
    let capacity: Int
    let bands: [Band]
    let hub: CGFloat
    let showsLabels: Bool

    var center: CGPoint { CGPoint(x: side / 2, y: side / 2) }
    let radius: CGFloat
    var pageCount: Int { max(1, (total + capacity - 1) / capacity) }
    var range: Range<Int> { min(total, page * capacity)..<min(total, (page + 1) * capacity) }

    init(side: CGFloat, total: Int, page: Int = 0, showsLabels: Bool = true) {
        self.side = max(1, side)
        self.total = max(0, total)
        self.showsLabels = showsLabels
        let pitch: CGFloat = showsLabels ? 53 : 42
        let needed = pitch / (1.4 * sin(.pi / Double(max(2, self.total))))
        let radius = min(self.side * 0.392, max(self.side * 0.297, needed))
        self.radius = radius
        func fit(_ fraction: CGFloat) -> Int {
            let halfChord = min(1, pitch / max(1, 2 * radius * fraction))
            return max(1, Int(floor(.pi / asin(halfChord))))
        }
        let single = fit(0.70)
        let inner = fit(0.47), outer = fit(0.82)
        capacity = self.total <= single ? single : max(single, inner + outer)
        self.page = min(max(0, page), max(0, (self.total - 1) / capacity))
        let start = self.page * capacity
        let stop = min(self.total, start + capacity)
        let count = stop - start
        if count == 0 {
            hub = 0.455
            bands = []
        } else if count <= single {
            hub = 0.455
            bands = [Band(indices: start..<stop, inner: hub, outer: 1, iconRadius: 0.70, offset: 0)]
        } else {
            hub = 0.30
            let preferred = Int((Double(count * inner) / Double(inner + outer)).rounded())
            let innerCount = min(min(inner, count - 1), max(max(1, count - outer), preferred))
            let split = start + innerCount
            bands = [
                Band(indices: start..<split, inner: hub, outer: 0.64, iconRadius: 0.47, offset: 0),
                Band(indices: split..<stop, inner: 0.64, outer: 1, iconRadius: 0.82, offset: .pi / Double(stop - split))
            ]
        }
    }

    func point(_ angle: Double, radius fraction: CGFloat) -> CGPoint {
        CGPoint(x: center.x + sin(angle) * radius * fraction, y: center.y - cos(angle) * radius * fraction)
    }

    func iconPoint(_ index: Int) -> CGPoint? {
        guard let band = bands.first(where: { $0.indices.contains(index) }) else { return nil }
        return point(band.bearing(index), radius: band.iconRadius)
    }

    func hit(at point: CGPoint, outerRadius: (Double) -> CGFloat = { _ in 1 }) -> Int? {
        let x = point.x - center.x, y = point.y - center.y
        let reach = hypot(x, y) / radius
        let angle = atan2(x, -y)
        guard reach >= hub, reach <= outerRadius(angle), !bands.isEmpty else { return nil }
        let band = bands.first { reach < $0.outer } ?? bands.last
        return band?.index(at: angle)
    }

    static func panelFrame(at point: CGPoint, visible: CGRect, size: CGFloat) -> CGRect {
        let side = max(1, min(size, visible.width, visible.height))
        return CGRect(x: min(max(visible.minX, point.x - side / 2), visible.maxX - side),
                      y: min(max(visible.minY, point.y - side / 2), visible.maxY - side), width: side, height: side)
    }
}
