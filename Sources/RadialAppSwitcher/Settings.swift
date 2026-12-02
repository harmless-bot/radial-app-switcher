import SwiftUI

@MainActor
final class Settings: ObservableObject {
    @Published var trigger: TriggerKey { didSet { save("trigger", trigger.rawValue) } }
    @Published var scope: Scope { didSet { save("scope", scope.rawValue) } }
    @Published var order: Order { didSet { save("order", order.rawValue) } }
    @Published var appearance: Appearance { didSet { save("appearance", appearance.rawValue) } }
    @Published var size: Double { didSet { save("size", size) } }
    @Published var labels: Bool { didSet { save("labels", labels) } }
    @Published var reduceMotion: Bool { didSet { save("reduceMotion", reduceMotion) } }
    @Published var doubleTap: Bool { didSet { save("doubleTap", doubleTap) } }
    @Published var holdMilliseconds: Double { didSet { save("holdMilliseconds", holdMilliseconds) } }
    @Published var tapMilliseconds: Double { didSet { save("tapMilliseconds", tapMilliseconds) } }

    enum Scope: String, CaseIterable { case running = "Running Apps", all = "All Apps" }
    enum Order: String, CaseIterable { case recent = "Recently Used", alphabetical = "Alphabetical" }
    enum Appearance: String, CaseIterable {
        case liquid = "Liquid Glass", frost = "Frosted Glass", graphite = "Graphite"
        var tint: Color {
            switch self {
            case .liquid: Color(red: 0.075, green: 0.13, blue: 0.235)
            case .frost: Color(red: 0.18, green: 0.30, blue: 0.40)
            case .graphite: Color(white: 0.12)
            }
        }
    }

    static let sizeRange = 260.0...540.0
    static let holdRange = 150.0...600.0
    static let tapRange = 250.0...750.0
    private let defaults: UserDefaults

    init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
        trigger = defaults.string(forKey: "trigger").flatMap(TriggerKey.init(rawValue:)) ?? .fn
        scope = defaults.string(forKey: "scope").flatMap(Scope.init(rawValue:)) ?? .running
        order = defaults.string(forKey: "order").flatMap(Order.init(rawValue:)) ?? .recent
        appearance = defaults.string(forKey: "appearance").flatMap(Appearance.init(rawValue:)) ?? .liquid
        size = Self.number(defaults, "size", preferred: 455, range: Self.sizeRange)
        labels = defaults.object(forKey: "labels") as? Bool ?? false
        reduceMotion = defaults.bool(forKey: "reduceMotion")
        doubleTap = defaults.object(forKey: "doubleTap") as? Bool ?? true
        holdMilliseconds = Self.number(defaults, "holdMilliseconds", preferred: 260, range: Self.holdRange)
        tapMilliseconds = Self.number(defaults, "tapMilliseconds", preferred: 470, range: Self.tapRange)
    }

    private func save(_ key: String, _ value: Any) { defaults.set(value, forKey: key) }
    private static func number(_ defaults: UserDefaults, _ key: String, preferred: Double, range: ClosedRange<Double>) -> Double {
        let value = defaults.object(forKey: key) as? Double ?? preferred
        return value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : preferred
    }
}
