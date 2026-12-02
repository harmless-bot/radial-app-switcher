import Carbon.HIToolbox
import CoreGraphics

enum TriggerKey: String, CaseIterable {
    case fn = "Fn / Globe", rightOption = "Right Option", rightCommand = "Right Command"

    var code: Int64 {
        switch self {
        case .fn: Int64(kVK_Function)
        case .rightOption: Int64(kVK_RightOption)
        case .rightCommand: Int64(kVK_RightCommand)
        }
    }

    var mask: CGEventFlags {
        switch self {
        case .fn: .maskSecondaryFn
        case .rightOption: CGEventFlags(rawValue: 0x40)
        case .rightCommand: CGEventFlags(rawValue: 0x10)
        }
    }

    var incompatible: CGEventFlags {
        switch self {
        case .fn: [.maskCommand, .maskAlternate, .maskControl, .maskShift]
        case .rightOption: [.maskCommand, .maskControl, .maskShift]
        case .rightCommand: [.maskAlternate, .maskControl, .maskShift]
        }
    }

    func edge(_ type: CGEventType, code: Int64, flags: CGEventFlags, down: Bool) -> Bool? {
        if type == .flagsChanged {
            let pressed = flags.contains(mask)
            if self == .fn, pressed != down { return pressed }
            guard code == self.code else { return nil }
            if self == .fn { return pressed }
            // Device-side masks distinguish the two keys when both sides are down.
            let generic: CGEventFlags = self == .rightOption ? .maskAlternate : .maskCommand
            return pressed || (!down && flags.contains(generic))
        }
        guard code == self.code else { return nil }
        if type == .keyDown { return true }
        if type == .keyUp { return false }
        return nil
    }
}

struct TriggerGesture {
    enum Action: Equatable { case none, open, latch, release }
    private enum State { case idle, tapped(Double), pressed(Double, Bool), holding, cancelled }
    private var state = State.idle
    private(set) var down = false

    mutating func edge(_ isDown: Bool, at time: Double, hold: Double, interval: Double, doubleTap: Bool) -> Action {
        guard down != isDown else { return .none }
        down = isDown
        if isDown {
            let second: Bool
            if case .tapped(let last) = state { second = doubleTap && (0...interval).contains(time - last) }
            else { second = false }
            state = .pressed(time, second)
            return .none
        }
        defer {
            if case .pressed(let started, false) = state, (0..<hold).contains(time - started) {
                state = .tapped(time)
            } else { state = .idle }
        }
        switch state {
        case .holding: return .release
        case .pressed(let started, true) where (0..<hold).contains(time - started): return .latch
        default: return .none
        }
    }

    mutating func deadline() -> Action {
        guard down, case .pressed = state else { return .none }
        state = .holding
        return .open
    }

    mutating func cancel() { state = down ? .cancelled : .idle }
}
