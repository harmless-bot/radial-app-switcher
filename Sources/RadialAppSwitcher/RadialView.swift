import AppKit
import SwiftUI

struct AppRadialView: View {
    @ObservedObject var model: AppList
    @ObservedObject var settings: Settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let activate: (AppItem) -> Void
    var embedded = false
    var stage: CGSize? = nil

    var body: some View {
        RadialGlass(model: model, settings: settings, motion: model.motion, apps: model.items, layout: model.layout,
                    embedded: embedded, stage: stage, activate: activate)
            .frame(width: model.side, height: model.side)
            .onAppear { model.motion.appear(quiet: settings.reduceMotion || reduceMotion, rigid: settings.appearance == .graphite) }
            .onDisappear { model.motion.stop() }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Radial App Switcher")
            .environment(\.colorScheme, .dark)
    }
}

private struct RadialGlass: View {
    @ObservedObject var model: AppList
    @ObservedObject var settings: Settings
    @ObservedObject var motion: GlassMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let apps: [AppItem]
    let layout: RadialLayout
    let embedded: Bool
    let stage: CGSize?
    let activate: (AppItem) -> Void

    var body: some View {
        let frame = motion.frame
        let outline = RadialSurface(layout: layout, frame: frame)
        ZStack(alignment: .topLeading) {
            outline.fill(.black.opacity(0.25)).blur(radius: layout.radius * 0.057)
                .offset(y: layout.radius * 0.025).accessibilityHidden(true)
            glass(outline, layout: layout, frame: frame)
                .frame(width: layout.side, height: layout.side)
                .position(layout.center)
            Canvas { context, _ in paint(context, layout: layout, outline: outline, frame: frame) }
                .allowsHitTesting(false).accessibilityHidden(true)
            ForEach(layout.bands, id: \.indices.lowerBound) { band in
                ForEach(band.indices, id: \.self) { index in
                    let angle = band.bearing(index)
                    let reveal = band.reveal(index, progress: min(frame.presence, frame.reflow))
                    let active = model.selection == index
                    let focus = frame.focus[index, default: 0]
                    appIcon(apps[index], active: active, focus: focus, width: iconSize(layout))
                        .scaleEffect(frame.rigid ? 1 : 0.75 + 0.25 * reveal)
                        .opacity(frame.rigid ? 1 : reveal)
                        .position(outline.icon(angle, at: band.iconRadius, focus: focus, reveal: reveal))
                }
            }
            hub(outline)
            if model.selection != nil, frame.pull > 0.42, !model.closing {
                let bearing = atan2(frame.x, -frame.y)
                Circle().fill(.cyan)
                    .overlay(Circle().strokeBorder(.white.opacity(0.65), lineWidth: 0.55))
                    .frame(width: layout.radius * 0.04, height: layout.radius * 0.04)
                    .shadow(color: .cyan.opacity(0.7), radius: layout.radius * 0.025)
                    .position(outline.point(bearing, min(frame.pull, 0.965)))
                    .opacity(min(1, (frame.pull - 0.40) * 6))
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .frame(width: layout.side, height: layout.side)
        .scaleEffect(x: 1 - 0.53 * (1 - frame.presence) + frame.pulse * 0.044,
                     y: 1 - 0.60 * (1 - frame.presence) - frame.pulse * 0.032)
        .opacity(max(0, min(1, frame.presence * 1.45)))
        .onChange(of: layout.range.map { apps[$0].id }) { _, _ in motion.animateLayout() }
        .onChange(of: model.selection, initial: true) { _, index in motion.focus(on: index) }
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            guard embedded else { return }
            switch phase {
            case .active(let point): model.pointer(point)
            case .ended: model.leave()
            }
        }
    }

    @ViewBuilder private func glass(_ outline: RadialSurface, layout: RadialLayout, frame: GlassFrame) -> some View {
        let tint = settings.appearance.tint
        if reduceTransparency || settings.appearance == .graphite {
            outline.fill(tint)
        } else if let stage, let image = GlassResources.frost, let library = GlassResources.refraction {
            let liquid = settings.appearance == .liquid
            let tilt = CGPoint(x: frame.x, y: frame.y)
            let shader = library.ringGlass(.float2(outline.center), .float(layout.radius), .float2(tilt),
                                           .floatArray(frame.rim.map(Float.init)), .floatArray([]),
                                           .float(1.0), .float(1.0))
            Image(nsImage: image).resizable().scaledToFill()
                .frame(width: stage.width, height: stage.height).clipped()
                .frame(width: layout.side, height: layout.side).clipped()
                .colorMultiply(Color(red: 0.57, green: 0.70, blue: 0.98))
                .layerEffect(shader, maxSampleOffset: CGSize(width: layout.radius * 0.34, height: layout.radius * 0.34), isEnabled: liquid)
                .overlay(tint.opacity(liquid ? 0.57 : 0.76))
                .overlay(LinearGradient(colors: [.white.opacity(0.035), .clear, .black.opacity(0.23)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: layout.side, height: layout.side)
                .clipped()
                .clipShape(outline)
        } else if #available(macOS 26.0, *), settings.appearance == .liquid {
            outline.fill(tint.opacity(0.18)).glassEffect(.regular.tint(tint.opacity(0.31)), in: outline)
        } else {
            BehindWindowGlass().overlay(tint.opacity(0.39)).mask(outline)
        }
    }

    private func paint(_ context: GraphicsContext, layout: RadialLayout, outline: RadialSurface, frame: GlassFrame) {
        let path = outline.path(in: .zero)
        var clipped = context
        clipped.clip(to: path)
        let sheen = CGPoint(x: outline.center.x + (frame.x * 0.38 - 0.4) * layout.radius,
                            y: outline.center.y + (frame.y * 0.34 - 0.6) * layout.radius)
        clipped.fill(path, with: .radialGradient(
            Gradient(colors: [.white.opacity(0.085), .white.opacity(0.013), .clear]),
            center: sheen, startRadius: 0, endRadius: layout.radius * 1.1))
        for band in layout.bands {
            for index in band.indices {
                let focus = frame.focus[index, default: 0]
                if focus > 0.002 {
                    let angle = band.bearing(index)
                    let point = outline.point(angle, band.iconRadius + 0.07 + frame.displacement(angle) * 0.44)
                    clipped.fill(path, with: .radialGradient(
                        Gradient(colors: [.white.opacity(focus * 0.16), .white.opacity(focus * 0.036), .clear]),
                        center: point, startRadius: 0, endRadius: layout.radius * 0.48))
                }
                if band.indices.count > 1 {
                    paintDivider(index, band: band, outline: outline, in: &clipped)
                }
            }
        }
        if layout.bands.count == 2 {
            let separator = layout.bands[0].outer
            clipped.stroke(Path(ellipseIn: outline.disc(outline.center, outline.radius * separator)), with: .color(.white.opacity(0.22)), lineWidth: 0.7)
        }
        var rim = context
        outline.drawEdge(in: &rim)
        if !frame.rigid, frame.pull > 0.43 { wetEdge(context, outline: outline) }
        outline.drawHub(in: &rim)
        for (index, focus) in frame.focus where focus > 0.005 {
            if let band = layout.bands.first(where: { $0.indices.contains(index) }) {
                outline.drawHubFocus(at: band.bearing(index), amount: focus, in: rim)
            }
        }
    }

    private func wetEdge(_ context: GraphicsContext, outline: RadialSurface) {
        let frame = outline.frame
        let bearing = atan2(frame.x, -frame.y)
        let amount = min(1, (frame.pull - 0.43) * 3)
        let positions = (0...40).map { index in
            let angle = bearing + (Double(index) / 20 - 1) * 0.40
            return outline.rim(angle)
        }
        let path = Path { path in
            path.move(to: positions[0]); path.addLines(positions.dropFirst().map { $0 })
        }
        let light = Gradient(stops: [
            .init(color: .white.opacity(amount * 0.13), location: 0),
            .init(color: .white.opacity(amount * 0.78), location: 0.22),
            .init(color: .white.opacity(amount * 0.48), location: 0.58),
            .init(color: .white.opacity(amount * 0.72), location: 0.86),
            .init(color: .white.opacity(amount * 0.12), location: 1)
        ])
        context.stroke(path, with: .linearGradient(light, startPoint: positions[0], endPoint: positions[40]),
                       style: StrokeStyle(lineWidth: max(0.55, outline.radius * 0.010), lineCap: .round))
    }

    private func paintDivider(_ index: Int, band: RadialLayout.Band, outline: RadialSurface, in context: inout GraphicsContext) {
        let frame = outline.frame
        let phase = band.reveal(index, progress: min(frame.presence, frame.reflow))
        let angle = band.bearing(index) - band.sweep * 0.5 * (0.58 + 0.42 * phase)
        let outer = band.outer == 1 ? 1 + frame.displacement(angle) : band.outer
        var divider = Path()
        divider.move(to: outline.point(angle, band.inner))
        divider.addLine(to: outline.point(angle, band.inner + (outer - band.inner) * (0.69 + 0.31 * phase)))
        context.stroke(divider, with: .color(.white.opacity(0.19 * phase)), lineWidth: outline.radius * 0.0036)
    }

    private func iconSize(_ layout: RadialLayout) -> CGFloat {
        max(10, min(33, layout.radius * (layout.bands.count == 2 ? 0.205 : 0.235)))
    }

    private func appIcon(_ item: AppItem, active: Bool, focus: Double, width: CGFloat) -> some View {
        Button { activate(item) } label: {
            VStack(spacing: 2) {
                Group {
                    if let icon = model.icon(item) { Image(nsImage: icon).resizable().scaledToFit() }
                    else {
                        Image(systemName: item.sample ?? "app")
                            .font(.system(size: width * 0.76, weight: .medium))
                    }
                }
                .frame(width: width, height: width)
                .shadow(color: .black.opacity(0.20), radius: width * 0.072)
                .shadow(color: .cyan.opacity(0.63 * focus), radius: width * 0.23)
                if settings.labels {
                    Text(item.name).font(.system(size: 9, weight: active ? .semibold : .medium))
                        .lineLimit(1).frame(maxWidth: 47)
                }
            }
            .foregroundStyle(.white)
            .scaleEffect(motion.frame.rigid ? 1 : 1 + focus * 0.09)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.name)
        .accessibilityValue(item.sample == nil ? item.status : "Example app")
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func hub(_ outline: RadialSurface) -> some View {
        let layout = outline.layout
        let selected = model.selection.flatMap { apps.indices.contains($0) ? apps[$0] : nil }
        let title = selected?.name ?? (model.loading ? "Finding apps…" : apps.isEmpty ? "No apps found" : "App Switcher")
        let state = model.scope == .running ? "RUNNING APPS" : "ALL APPS"
        let help = selected == nil ? (model.query.isEmpty ? state : model.query)
            : (embedded ? "CLICK TO PREVIEW" : model.latched ? "CLICK TO SWITCH" : "RELEASE TO SWITCH")
        let width = layout.radius * layout.hub * 1.68
        return VStack(spacing: layout.radius * 0.023) {
            Text(title).font(.system(size: max(9, layout.radius * 0.089), weight: .semibold))
                .lineLimit(2).minimumScaleFactor(0.68)
            Text(help).font(.system(size: max(6, layout.radius * 0.053), weight: .medium, design: .monospaced))
                .lineLimit(1).minimumScaleFactor(0.62)
            if layout.pageCount > 1 {
                Text("\(layout.page + 1) / \(layout.pageCount)").font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
            }
        }.multilineTextAlignment(.center).foregroundStyle(.white)
            .frame(width: width).position(outline.hub).accessibilityElement(children: .combine)
    }
}

private struct BehindWindowGlass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
