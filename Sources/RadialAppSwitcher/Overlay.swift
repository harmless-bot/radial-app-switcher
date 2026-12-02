import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class Overlay: ObservableObject {
    let settings: Settings
    var onError: (String) -> Void = { _ in }
    private(set) var recent: [String] = []
    private var panel: NSPanel?
    private var model: AppList?
    private var local: Any?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var pending: Task<Void, Never>?
    private var gesture = TriggerGesture()
    private var consumedTrigger = false
    private var activeTrigger: TriggerKey?
    private var leftMouseClaimed = false
    private var consumedKeys = Set<Int64>()
    @Published private(set) var isOpen = false

    init(settings: Settings) { self.settings = settings }
    var globalInput: Bool { tap.map(CGEvent.tapIsEnabled(tap:)) ?? false }

    func refresh() {
        if tap == nil, AXIsProcessTrusted() { installGlobal() }
        guard local == nil else { return }
        let types: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .keyUp, .scrollWheel, .mouseMoved,
                                           .leftMouseDragged, .leftMouseDown, .leftMouseUp, .rightMouseDown]
        local = NSEvent.addLocalMonitorForEvents(matching: types) { [weak self] event in
            guard let self, !self.globalInput else { return event }
            if let cg = event.cgEvent { return self.route(cg.type, event: cg) ? nil : event }
            let kind: CGEventType? = switch event.type {
            case .flagsChanged: .flagsChanged
            case .keyDown: .keyDown
            case .keyUp: .keyUp
            default: nil
            }
            guard let kind else { return event }
            return self.processTrigger(kind, code: Int64(event.keyCode),
                                       flags: CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue)),
                                       time: event.timestamp) == true ? nil : event
        }
    }

    func activated(_ app: NSRunningApplication) {
        if let id = app.bundleIdentifier, id != AppInventory.bundleID, app.activationPolicy == .regular {
            recent.removeAll { $0 == id }
            recent.insert(id, at: 0)
            if recent.count > 80 { recent.removeLast() }
        }
        if app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            clearGesture()
            removePanel()
        }
    }

    func stop() {
        clearGesture()
        removePanel()
        if let local { NSEvent.removeMonitor(local); self.local = nil }
        if let tap { CFMachPortInvalidate(tap); self.tap = nil }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes); self.source = nil }
    }

    func toggle() {
        if model == nil { show(latched: true) }
        else { finish(nil) }
    }

    private func installGlobal() {
        let events: [CGEventType] = [.flagsChanged, .keyDown, .keyUp, .scrollWheel, .mouseMoved,
                                      .leftMouseDragged, .leftMouseDown, .leftMouseUp, .rightMouseDown]
        let mask = events.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let callback: CGEventTapCallBack = { _, type, event, user in
            guard let user else { return Unmanaged.passUnretained(event) }
            let owner = Unmanaged<Overlay>.fromOpaque(user).takeUnretainedValue()
            return MainActor.assumeIsolated {
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    owner.removePanel()
                    owner.clearGesture()
                    if let tap = owner.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                    return Unmanaged.passUnretained(event)
                }
                return owner.route(type, event: event) ? nil : Unmanaged.passUnretained(event)
            }
        }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = port
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private func route(_ type: CGEventType, event: CGEvent) -> Bool {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        if type == .keyUp, consumedKeys.remove(code) != nil { return true }
        let time = event.timestamp == 0 ? ProcessInfo.processInfo.systemUptime : Double(event.timestamp) / 1_000_000_000
        if let result = processTrigger(type, code: code, flags: event.flags, time: time) { return result }
        if type == .keyDown {
            if code == Int64(kVK_Space), event.flags.intersection([.maskControl, .maskAlternate, .maskCommand, .maskShift]) == [.maskControl, .maskAlternate] {
                if !isRepeat(event) { clearGesture(); toggle() }
                consumedKeys.insert(code)
                return true
            }
            if let model, let key = NSEvent(cgEvent: event) {
                if handleKey(key, model: model) {
                    consumedKeys.insert(code)
                    return true
                }
            } else {
                pending?.cancel()
                gesture.cancel()
            }
        }
        if type == .leftMouseUp, leftMouseClaimed {
            leftMouseClaimed = false
            return true
        }
        guard let model, let panel, !model.closing else { return false }
        let pointer = localPoint(NSEvent.mouseLocation, panel)
        switch type {
        case .mouseMoved, .leftMouseDragged:
            model.pointer(pointer)
            return false
        case .scrollWheel:
            if let wheel = NSEvent(cgEvent: event), wheel.momentumPhase.isEmpty {
                let delta = abs(wheel.scrollingDeltaX) > abs(wheel.scrollingDeltaY) ? wheel.scrollingDeltaX : wheel.scrollingDeltaY
                model.scroll(wheel.hasPreciseScrollingDeltas ? delta : delta * 20)
            }
            return true
        case .leftMouseDown:
            let target = model.appAt(pointer, release: false)
            if model.latched, let target {
                leftMouseClaimed = true
                finish(target)
                return true
            }
            finish(nil)
            return false
        case .rightMouseDown:
            finish(nil)
            return false
        default: return false
        }
    }

    private func processTrigger(_ type: CGEventType, code: Int64, flags: CGEventFlags, time: Double) -> Bool? {
        let key = activeTrigger ?? settings.trigger
        guard let down = key.edge(type, code: code, flags: flags, down: gesture.down) else { return nil }
        guard down != gesture.down else { return consumedTrigger }
        let hold = settings.holdMilliseconds / 1_000
        let action = gesture.edge(down, at: time, hold: hold, interval: settings.tapMilliseconds / 1_000,
                                  doubleTap: settings.doubleTap)
        pending?.cancel()
        if down {
            activeTrigger = key
            if !flags.intersection(key.incompatible).isEmpty {
                gesture.cancel()
                consumedTrigger = false
                return false
            }
            consumedTrigger = true
            pending = Task { [weak self] in
                try? await Task.sleep(for: .seconds(hold))
                guard let self, !Task.isCancelled, self.gesture.deadline() == .open else { return }
                if self.model == nil { self.show(latched: false) }
            }
            return true
        }
        let consume = consumedTrigger
        consumedTrigger = false
        activeTrigger = nil
        if action == .latch { toggle() }
        if action == .release, let model, let panel, !model.latched {
            finish(model.appAt(localPoint(NSEvent.mouseLocation, panel), release: true))
        }
        return consume
    }

    private func isRepeat(_ event: CGEvent) -> Bool { event.getIntegerValueField(.keyboardEventAutorepeat) != 0 }

    private func handleKey(_ event: NSEvent, model: AppList) -> Bool {
        guard !model.closing else { return false }
        let heldModifier = activeTrigger == .rightOption ? NSEvent.ModifierFlags.option
            : activeTrigger == .rightCommand ? .command : []
        guard event.modifierFlags.intersection([.control, .option, .command]).subtracting(heldModifier).isEmpty else {
            finish(nil)
            return false
        }
        switch Int(event.keyCode) {
        case kVK_Escape: finish(nil)
        case kVK_Return, kVK_ANSI_KeypadEnter: finish(model.selectedApp)
        case kVK_Tab: if !event.isARepeat { model.toggleScope() }
        case kVK_LeftArrow, kVK_UpArrow, kVK_Home: model.step(-1)
        case kVK_RightArrow, kVK_DownArrow, kVK_End: model.step(1)
        case kVK_PageUp: model.turn(-1)
        case kVK_PageDown: model.turn(1)
        case kVK_Delete: model.search(String(model.query.dropLast()))
        default:
            guard let text = event.charactersIgnoringModifiers, !text.isEmpty,
                  text.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.union(.whitespaces).contains($0) }) else { return false }
            model.search(model.query + text)
        }
        return true
    }

    private func localPoint(_ point: CGPoint, _ panel: NSPanel) -> CGPoint {
        CGPoint(x: point.x - panel.frame.minX, y: panel.frame.maxY - point.y)
    }

    private func show(latched: Bool) {
        guard model == nil else { return }
        let point = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main else { return }
        let frame = RadialLayout.panelFrame(at: point, visible: screen.visibleFrame, size: settings.size)
        let list = AppList(AppInventory.running(recent: recent), settings: settings, side: frame.width)
        list.latched = latched
        list.motion.screen = screen
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "App Wheel"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.acceptsMouseMovedEvents = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: AppRadialView(model: list, settings: settings) { [weak self] app in
            self?.finish(app)
        })
        panel.setFrame(frame, display: false)
        self.panel = panel
        self.model = list
        isOpen = true
        list.pointer(localPoint(point, panel))
        panel.orderFrontRegardless()
    }

    private func finish(_ app: AppItem?) {
        guard let model, !model.closing else { return }
        model.close { [weak self, weak model] in
            guard let self, let model, self.model === model else { return }
            self.removePanel()
            guard let app, !app.current else { return }
            if let process = app.process, !process.isTerminated, process.activate() { return }
            guard let url = app.url else { self.onError("This app is no longer available."); return }
            Task {
                do { _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
                catch { self.onError(error.localizedDescription) }
            }
        }
    }

    private func removePanel() {
        model?.close {}
        model?.motion.stop()
        model = nil
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
        if isOpen { isOpen = false }
    }

    private func clearGesture() {
        pending?.cancel()
        gesture = TriggerGesture()
        consumedTrigger = false
        activeTrigger = nil
    }
}
