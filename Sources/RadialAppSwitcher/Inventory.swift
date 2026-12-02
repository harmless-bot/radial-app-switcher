import AppKit
import SwiftUI

struct AppItem: Identifiable {
    let id: String
    let name: String
    let url: URL?
    let process: NSRunningApplication?
    let current: Bool
    var sample: String? = nil

    var status: String {
        if current { return "Current app" }
        if process?.isHidden == true { return "Hidden" }
        return process == nil ? "Installed" : "Running"
    }
}

enum AppInventory {
    static let bundleID = "studio.radialappswitcher.mac"

    @MainActor static func running(recent: [String]) -> [AppItem] {
        let workspace = NSWorkspace.shared
        let current = workspace.frontmostApplication?.processIdentifier
        let priorities = Dictionary(uniqueKeysWithValues: recent.enumerated().map { ($0.element, $0.offset) })
        var seen = Set<String>()
        return workspace.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0.bundleIdentifier != bundleID
                && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
        }.map { app in
            let id = app.bundleIdentifier ?? app.bundleURL?.path ?? String(app.processIdentifier)
            return AppItem(id: id, name: app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? "Application",
                           url: app.bundleURL, process: app, current: app.processIdentifier == current)
        }.sorted { first, second in
            if first.current != second.current { return first.current }
            let lhs = priorities[first.id] ?? Int.max, rhs = priorities[second.id] ?? Int.max
            if lhs != rhs { return lhs < rhs }
            return first.name.localizedStandardCompare(second.name) == .orderedAscending
        }.filter { seen.insert($0.id).inserted }
    }

    struct Record: Sendable {
        let id: String
        let name: String
        let url: URL
    }

    static func installed() -> [Record] {
        let files = FileManager.default
        var result: [Record] = []
        var seen = Set<String>()
        let roots = files.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask, .systemDomainMask])
        for root in roots {
            guard let entries = files.enumerator(at: root, includingPropertiesForKeys: nil,
                                                 options: [.skipsPackageDescendants, .skipsHiddenFiles]) else { continue }
            for case let url as URL in entries {
                if Task.isCancelled { return [] }
                guard url.pathExtension.lowercased() == "app" else { continue }
                entries.skipDescendants()
                guard let bundle = Bundle(url: url) else { continue }
                let id = bundle.bundleIdentifier ?? url.path
                guard id != bundleID, seen.insert(id).inserted else { continue }
                let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                    ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
                    ?? url.deletingPathExtension().lastPathComponent
                result.append(Record(id: id, name: name, url: url))
            }
        }
        return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func examples(_ count: Int) -> [AppItem] {
        let examples = [
            ("Browse", "safari"), ("Notes", "note.text"), ("Files", "folder"), ("Music", "music.note"),
            ("Messages", "bubble.left.and.bubble.right"), ("Photos", "photo"), ("Terminal", "terminal"),
            ("Read", "book"), ("Calendar", "calendar"), ("Maps", "map"), ("Mail", "envelope"),
            ("Camera", "camera"), ("Sketch", "paintbrush"), ("Video", "play.rectangle"), ("Plan", "list.bullet.rectangle"),
            ("Time", "clock"), ("Weather", "cloud.sun"), ("Charts", "chart.bar"), ("Contacts", "person.crop.rectangle"),
            ("Settings", "gearshape"), ("Calc", "plus.forwardslash.minus"), ("Audio", "waveform"), ("Focus", "moon"),
            ("Present", "rectangle.on.rectangle"), ("Books", "books.vertical"), ("Grid", "square.grid.2x2"),
            ("Clips", "paperclip"), ("Tasks", "checklist")
        ]
        return (0..<count).map { index in
            let item = examples[index % examples.count]
            return AppItem(id: "preview-\(index)", name: item.0, url: nil, process: nil, current: false, sample: item.1)
        }
    }
}

@MainActor
final class AppList: ObservableObject {
    let settings: Settings
    let motion = GlassMotion()
    let side: CGFloat
    let simulated: Bool
    @Published private(set) var page = 0
    @Published private(set) var selection: Int?
    @Published private(set) var query = ""
    @Published private(set) var scope: Settings.Scope
    @Published private(set) var loading = false
    @Published var result: String?
    @Published var latched = false
    private(set) var closing = false

    private let running: [AppItem]
    @Published private var installed: [AppItem] = []
    private var scan: Task<Void, Never>?
    private let icons = NSCache<NSString, NSImage>()
    private var origin: CGPoint?
    private var pointerArmed = false
    private var keyboardSelection = false
    private var scrollDistance: CGFloat = 0

    init(_ items: [AppItem], settings: Settings, side: CGFloat, simulated: Bool = false) {
        self.running = items
        self.settings = settings
        self.side = side
        self.simulated = simulated
        self.scope = settings.scope
        if scope == .all, !simulated { scanInstalled() }
    }

    var items: [AppItem] {
        var candidates = scope == .all ? running + installed : running
        if !query.isEmpty {
            candidates = candidates.filter { $0.name.localizedStandardContains(query) }
        }
        if settings.order == .alphabetical {
            candidates.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        return candidates
    }
    var layout: RadialLayout { RadialLayout(side: side, total: items.count, page: page, showsLabels: settings.labels) }
    var selectedApp: AppItem? {
        let items = items
        guard let selection, items.indices.contains(selection) else { return nil }
        return items[selection]
    }

    func icon(_ item: AppItem) -> NSImage? {
        if let cached = icons.object(forKey: item.id as NSString) { return cached }
        guard let icon = item.process?.icon ?? item.url.map({ NSWorkspace.shared.icon(forFile: $0.path) }) else { return nil }
        icons.setObject(icon, forKey: item.id as NSString)
        return icon
    }

    func toggleScope() {
        scope = scope == .running ? .all : .running
        reset()
        if scope == .all, !simulated { scanInstalled() }
    }

    private func scanInstalled() {
        guard scan == nil else { return }
        loading = true
        scan = Task.detached(priority: .userInitiated) { [weak self] in
            let records = AppInventory.installed()
            guard !Task.isCancelled else { return }
            await self?.updateInstalled(records)
        }
    }

    private func updateInstalled(_ records: [AppInventory.Record]) {
        let active = Set(running.map(\.id))
        installed = records.filter { !active.contains($0.id) }.map {
            AppItem(id: $0.id, name: $0.name, url: $0.url, process: nil, current: false)
        }
        if scope == .all { reset() }
        loading = false
    }

    func pointer(_ point: CGPoint) {
        guard !closing else { return }
        let layout = layout
        let dx = (point.x - layout.center.x) / layout.radius, dy = (point.y - layout.center.y) / layout.radius
        motion.aim(CGPoint(x: dx, y: dy))
        if let origin {
            if hypot(point.x - origin.x, point.y - origin.y) >= 5 { pointerArmed = true }
        } else { origin = point }
        guard pointerArmed else { return }
        keyboardSelection = false
        let next = layout.hit(at: point) { 1 + self.motion.frame.displacement($0) }
        if next != selection { selection = next }
    }

    func leave() {
        if !keyboardSelection { selection = nil }
        motion.aim(.zero)
        origin = nil
        pointerArmed = false
    }

    func appAt(_ point: CGPoint, release: Bool) -> AppItem? {
        guard !closing else { return nil }
        if release, keyboardSelection { return selectedApp }
        if release {
            pointer(point)
            return pointerArmed ? selectedApp : nil
        }
        let layout = layout
        let items = items
        return layout.hit(at: point) { 1 + self.motion.frame.displacement($0) }.map { items[$0] }
    }

    func search(_ text: String) {
        query = String(text.prefix(96))
        reset()
    }

    func turn(_ delta: Int) {
        let next = max(0, min(layout.pageCount - 1, page + delta))
        guard next != page else { return }
        page = next
        leave()
        selection = nil
        keyboardSelection = false
    }

    func scroll(_ amount: CGFloat) {
        scrollDistance += amount
        guard abs(scrollDistance) >= 20 else { return }
        turn(scrollDistance < 0 ? 1 : -1)
        scrollDistance = 0
    }

    func step(_ delta: Int) {
        let apps = items
        guard !apps.isEmpty else { return }
        let index = selection.map { ($0 + delta + apps.count) % apps.count }
            ?? (delta > 0 ? layout.range.lowerBound : layout.range.upperBound - 1)
        page = index / layout.capacity
        selection = index
        keyboardSelection = true
        let layout = layout
        if let point = layout.iconPoint(index) {
            motion.aim(CGPoint(x: (point.x - layout.center.x) / layout.radius,
                               y: (point.y - layout.center.y) / layout.radius))
        }
    }

    func close(_ callback: @escaping () -> Void) {
        guard !closing else { return }
        closing = true
        scan?.cancel()
        motion.close(callback)
    }

    private func reset() {
        page = 0
        selection = nil
        keyboardSelection = false
        scrollDistance = 0
        leave()
    }
}
