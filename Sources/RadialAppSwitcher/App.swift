import AppKit
import ApplicationServices
import SwiftUI

@main
enum AppMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = Delegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class Delegate: NSObject, NSApplicationDelegate {
    private let settings = Settings()
    private lazy var overlay = Overlay(settings: settings)
    private var status: NSStatusItem?
    private var window: NSWindow?
    private var activation: NSObjectProtocol?
    private var wake: NSObjectProtocol?
    private var sleep: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "circle.hexagongrid", accessibilityDescription: "Radial App Switcher")
        let menu = NSMenu()
        for (label, action, key) in [
            ("Open App Switcher", #selector(showOverlay), ""),
            ("Settings…", #selector(showSettings), ","),
            ("Quit Radial App Switcher", #selector(quit), "q")
        ] {
            let entry = NSMenuItem(title: label, action: action, keyEquivalent: key)
            entry.target = self
            menu.addItem(entry)
        }
        item.menu = menu
        status = item
        overlay.onError = { message in
            let alert = NSAlert()
            alert.messageText = "Couldn’t open app"
            alert.informativeText = message
            alert.runModal()
        }
        let center = NSWorkspace.shared.notificationCenter
        activation = center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                    self?.overlay.activated(app)
                }
            }
        }
        wake = center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.overlay.refresh() }
        }
        sleep = center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.overlay.stop() }
        }
        overlay.refresh()
        if !UserDefaults.standard.bool(forKey: "hasOpenedSettings") || CommandLine.arguments.contains("--settings") { showSettings() }
    }

    func applicationDidBecomeActive(_ notification: Notification) { overlay.refresh() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showSettings(); return true }

    func applicationWillTerminate(_ notification: Notification) {
        overlay.stop()
        for token in [activation, wake, sleep].compactMap({ $0 }) { NSWorkspace.shared.notificationCenter.removeObserver(token) }
    }

    @objc private func showOverlay() { overlay.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func showSettings() {
        if window == nil {
            let panel = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 910, height: 606),
                                 styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            panel.title = "Radial App Switcher"
            panel.minSize = CGSize(width: 790, height: 500)
            panel.isReleasedWhenClosed = false
            panel.contentView = NSHostingView(rootView: SettingsView(settings: settings, overlay: overlay))
            panel.center()
            window = panel
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        UserDefaults.standard.set(true, forKey: "hasOpenedSettings")
    }
}
