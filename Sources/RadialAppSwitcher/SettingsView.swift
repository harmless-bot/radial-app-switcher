import AppKit
import ApplicationServices
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var overlay: Overlay
    @State private var count = 8
    @State private var trusted = false

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 11) {
                Text("Radial App Switcher").font(.system(size: 23, weight: .semibold))
                Form {
                    Section("Shortcuts") {
                        Picker("Trigger", selection: $settings.trigger) {
                            ForEach(TriggerKey.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Toggle("Double-tap to keep the ring open", isOn: $settings.doubleTap)
                        Slider(value: $settings.holdMilliseconds, in: Settings.holdRange, step: 10) {
                            Text("Hold delay · \(Int(settings.holdMilliseconds)) ms")
                        }
                        if settings.doubleTap {
                            Slider(value: $settings.tapMilliseconds, in: Settings.tapRange, step: 10) {
                                Text("Double-tap window · \(Int(settings.tapMilliseconds)) ms")
                            }
                        }
                        LabeledContent("Toggle shortcut", value: "⌃⌥Space")
                    }
                    Section("App ring") {
                        Picker("Starting list", selection: $settings.scope) {
                            ForEach(Settings.Scope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Picker("Sort apps", selection: $settings.order) {
                            ForEach(Settings.Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Picker("Material", selection: $settings.appearance) {
                            ForEach(Settings.Appearance.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Slider(value: $settings.size, in: Settings.sizeRange, step: 5) {
                            Text("Ring panel · \(Int(settings.size)) pt")
                        }
                        Toggle("Show app names", isOn: $settings.labels)
                        Toggle("Reduce motion", isOn: $settings.reduceMotion)
                    }
                    Section("Global shortcuts") {
                        Text(trusted ? "Accessibility is enabled." : "Shortcuts work in this window. Enable Accessibility to use them across apps.")
                            .font(.callout).foregroundStyle(.secondary)
                        HStack {
                            Button("Accessibility Settings…", action: openAccessibility)
                            Button("Check Again", action: check)
                        }
                    }
                }.formStyle(.grouped)
            }
            .padding(.top, 22).padding(.leading, 20)
            .frame(width: 379)
            Divider()
            VStack(spacing: 14) {
                HStack {
                    Text("Layout Preview").font(.headline)
                    Spacer()
                    Picker("Example apps", selection: $count) {
                        ForEach([4, 8, 12, 20, 32], id: \.self) { Text("\($0)").tag($0) }
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 198)
                }
                GeometryReader { area in
                    let stage = CGSize(width: area.size.width, height: max(0, area.size.height - 36))
                    let side = min(540, stage.height, stage.width, settings.size)
                    Preview(settings: settings, count: count, side: side, stage: stage)
                        .id(PreviewIdentity(count: count, side: side, quiet: settings.reduceMotion, labels: settings.labels, material: settings.appearance))
                }
                HStack {
                    Text("Hold, aim, and release. Scroll to page.")
                        .font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button(overlay.isOpen ? "Close App Switcher" : "Open at Pointer") { overlay.toggle() }
                }
            }.padding(23)
        }
        .onAppear(perform: check)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in check() }
    }

    private func check() { overlay.refresh(); trusted = overlay.globalInput }
    private func openAccessibility() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
    }
}

private struct PreviewIdentity: Hashable {
    let count: Int
    let side: CGFloat
    let quiet: Bool
    let labels: Bool
    let material: Settings.Appearance
}

private struct Preview: View {
    @StateObject private var model: AppList
    @ObservedObject var settings: Settings
    let stage: CGSize
    @State private var replay: Task<Void, Never>?

    init(settings: Settings, count: Int, side: CGFloat, stage: CGSize) {
        _model = StateObject(wrappedValue: AppList(AppInventory.examples(count), settings: settings, side: side, simulated: true))
        self.settings = settings
        self.stage = stage
    }

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                MountainStage()
                AppRadialView(model: model, settings: settings, activate: { model.result = "Would switch to \($0.name)" },
                              embedded: true, stage: stage)
            }
            .frame(width: stage.width, height: stage.height)
            .clipShape(.rect(cornerRadius: 12))
            HStack(spacing: 12) {
                Button { model.turn(-1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Previous preview page").disabled(model.page == 0)
                Text(model.result ?? "\(model.layout.range.count) apps · \(model.layout.bands.count == 1 ? "1 ring" : "\(model.layout.bands.count) rings")")
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("preview-summary")
                Button { model.turn(1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("Next preview page").disabled(model.page >= model.layout.pageCount - 1)
                Button("Play Motion", action: playMotion).disabled(settings.reduceMotion)
            }
            .buttonStyle(.borderless)
            .frame(height: 26)
        }
        .onDisappear { replay?.cancel() }
    }

    private func playMotion() {
        replay?.cancel()
        model.leave()
        model.motion.replay()
        let layout = model.layout
        replay = Task { @MainActor in
            for step in 0...28 {
                if Task.isCancelled { return }
                let t = Double(step) / 28
                let reach = 0.24 + 0.98 * sin(t * .pi * 0.65)
                model.pointer(layout.point(-0.96 + t * 2.6, radius: reach))
                try? await Task.sleep(for: .milliseconds(24))
            }
            model.leave()
        }
    }
}
