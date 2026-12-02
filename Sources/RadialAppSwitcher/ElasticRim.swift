import Foundation

struct ElasticRim {
    static let count = 72
    static let angles = (0..<count).map { Double($0) * 2 * .pi / Double(count) }
    private static let normals = angles.map { CGPoint(x: sin($0), y: -cos($0)) }
    private(set) var radii = Array(repeating: 0.0, count: count)
    private var velocity = Array(repeating: 0.0, count: count)
    private var targets = Array(repeating: 0.0, count: count)

    mutating func aim(at point: CGPoint) {
        let length = hypot(point.x, point.y)
        let direction = length > 0.0001 ? CGPoint(x: point.x / length, y: point.y / length) : .zero
        let reach = min(1.44, length)
        let strength = Self.ease((reach - 0.31) / 0.40) * (0.046 + 0.237 * Self.ease((reach - 0.60) / 0.84))
        for i in targets.indices {
            let normal = Self.normals[i]
            let separation = max(0, 1 - direction.x * normal.x - direction.y * normal.y)
            let tip = exp(-separation / 0.040), shoulders = exp(-separation / 0.185)
            targets[i] = strength * (1.19 * tip - 0.19 * shoulders)
        }
    }

    mutating func impulse(at point: CGPoint, amount: Double) {
        let angle = atan2(point.x, -point.y)
        for i in radii.indices {
            let delta = Self.angles[i] - angle
            let distance = atan2(sin(delta), cos(delta))
            let ripple = exp(-distance * distance / 0.085)
                - 0.38 * exp(-pow(abs(distance) - 0.34, 2) / 0.023)
            velocity[i] += amount * 0.63 * ripple
        }
    }

    mutating func advance(_ dt: Double) -> Double {
        var energy = 0.0
        for i in radii.indices {
            let left = radii[(i + Self.count - 1) % Self.count], right = radii[(i + 1) % Self.count]
            let force = 700 * (targets[i] - radii[i]) + 595 * (left + right - 2 * radii[i])
            velocity[i] += (force - 31 * velocity[i]) * dt
            energy = max(energy, abs(force / 700) + abs(velocity[i]) * 0.04)
        }
        for i in radii.indices { radii[i] += velocity[i] * dt }
        return energy
    }

    static func displacement(_ angle: Double, radii: [Double]) -> CGFloat {
        guard radii.count == count else { return 0 }
        var phase = (angle / (2 * .pi)).truncatingRemainder(dividingBy: 1)
        if phase < 0 { phase += 1 }
        let f = phase * Double(count), index = Int(f) % count, fraction = f - floor(f)
        return radii[index] * (1 - fraction) + radii[(index + 1) % count] * fraction
    }

    private static func ease(_ input: Double) -> Double {
        let t = min(1, max(0, input))
        return t * t * (3 - 2 * t)
    }
}
