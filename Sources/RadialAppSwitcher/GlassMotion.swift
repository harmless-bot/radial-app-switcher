import AppKit
import QuartzCore
import SwiftUI

struct GlassFrame {
    var x = 0.0, y = 0.0, presence = 0.0, pulse = 0.0
    var reflow = 1.0
    var rim = Array(repeating: 0.0, count: ElasticRim.count)
    var focus: [Int: Double] = [:]
    var rigid = false
    var pull: Double { hypot(x, y) }

    func displacement(_ angle: Double) -> CGFloat {
        rigid ? 0 : ElasticRim.displacement(angle, radii: rim)
    }
}

@MainActor
final class GlassMotion: NSObject, ObservableObject {
    private struct Spring {
        var value = 0.0, velocity = 0.0
        mutating func step(to target: Double, force: Double, damping: Double, time: Double) {
            velocity += ((target - value) * force - velocity * damping) * time
            value += velocity * time
            if abs(target - value) < 0.0005 && abs(velocity) < 0.005 { value = target; velocity = 0 }
        }
        var moving: Bool { velocity != 0 }
    }

    @Published private(set) var frame = GlassFrame()
    private var x = Spring(), y = Spring(), presence = Spring(), pulse = Spring(), reflow = Spring(value: 1)
    private var target = CGPoint.zero
    private var focusedIndex: Int?
    private var focusSprings: [Int: Spring] = [:]
    private var rim = ElasticRim()
    private var rigid = false
    private var open = true
    private var quiet = false
    private var displayLink: CADisplayLink?
    private var completion: (() -> Void)?
    private var deadline: Task<Void, Never>?
    private var lastTime = 0.0
    weak var screen: NSScreen?

    func appear(quiet: Bool, rigid: Bool = false) {
        self.quiet = quiet
        self.rigid = rigid
        open = true
        if quiet { snap() } else { presence.velocity = 2.6; wake() }
    }

    func replay() {
        guard !quiet else { return }
        presence = Spring(velocity: 2.6)
        reflow = Spring(value: 1)
        frame.presence = 0
        wake()
    }

    func aim(_ point: CGPoint) {
        let reach = hypot(point.x, point.y)
        let scale = min(1, 1.44 / max(0.001, reach))
        let next = CGPoint(x: point.x * scale, y: point.y * scale)
        guard hypot(next.x - target.x, next.y - target.y) > 0.001 else { return }
        target = next
        if !rigid { rim.aim(at: point) }
        if quiet { snap() } else { wake() }
    }

    func animateLayout() {
        guard open, !quiet else { return }
        reflow = Spring(value: 0.23, velocity: 0.8)
        wake()
    }

    func focus(on index: Int?) {
        guard focusedIndex != index else { return }
        focusedIndex = index
        if let index, focusSprings[index] == nil { focusSprings[index] = Spring() }
        if quiet { snap() } else { wake() }
    }

    func close(_ callback: @escaping () -> Void) {
        open = false
        completion = callback
        if quiet { snap(); finish(); return }
        pulse.velocity = 1.9
        if !rigid { rim.impulse(at: target, amount: 1.9) }
        wake()
        if completion != nil {
            deadline = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(360))
                if !Task.isCancelled { self?.finish() }
            }
        }
    }

    func stop() {
        deadline?.cancel()
        displayLink?.invalidate()
        displayLink = nil
        completion = nil
    }

    private func snap() {
        let focus = focusedIndex.map { [$0: 1.0] } ?? [:]
        frame = GlassFrame(x: target.x, y: target.y, presence: open ? 1 : 0, focus: focus, rigid: true)
    }

    private func finish() {
        let callback = completion
        stop()
        callback?()
    }

    private func wake() {
        guard displayLink == nil else { return }
        guard let display = screen ?? NSScreen.main else {
            snap()
            if !open { finish() }
            return
        }
        let link = display.displayLink(target: self, selector: #selector(tick(_:)))
        let limit = Float(max(1, display.maximumFramesPerSecond))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(limit, 60), maximum: limit, preferred: limit)
        lastTime = 0
        displayLink = link
        link.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let next = link.targetTimestamp
        let interval = min(1.0 / 15, max(0.001, next - (lastTime == 0 ? link.timestamp : lastTime)))
        lastTime = next
        let count = max(1, Int(ceil(interval * 240)))
        let step = interval / Double(count)
        let focusIndices = Array(focusSprings.keys)
        var rimEnergy = 0.0
        for _ in 0..<count {
            x.step(to: target.x, force: 880, damping: 46, time: step)
            y.step(to: target.y, force: 880, damping: 46, time: step)
            presence.step(to: open ? 1 : 0, force: open ? 340 : 560, damping: open ? 26 : 35, time: step)
            pulse.step(to: 0, force: 560, damping: 29, time: step)
            reflow.step(to: 1, force: 430, damping: 27, time: step)
            for index in focusIndices {
                focusSprings[index]?.step(to: index == focusedIndex ? 1 : 0, force: 620, damping: 38, time: step)
            }
            if !rigid { rimEnergy = rim.advance(step) }
        }
        for index in focusIndices where index != focusedIndex && focusSprings[index]?.value == 0 {
            focusSprings.removeValue(forKey: index)
        }
        let focus = focusSprings.mapValues { min(1, max(0, $0.value)) }
        frame = GlassFrame(x: x.value, y: y.value, presence: presence.value, pulse: pulse.value,
                           reflow: reflow.value, rim: rim.radii, focus: focus, rigid: rigid)
        if !open && presence.value < 0.035 { finish() }
        else if !x.moving && !y.moving && !presence.moving && !pulse.moving && !reflow.moving
                    && !focusSprings.values.contains(where: \.moving) && rimEnergy < 0.0009 {
            displayLink?.invalidate()
            displayLink = nil
        }
    }
}
