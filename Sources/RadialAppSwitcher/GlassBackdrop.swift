import AppKit
import SwiftUI

enum GlassResources {
    private static func url(_ name: String, _ ext: String) -> URL? {
        if let url = Bundle.main.url(forResource: name, withExtension: ext) { return url }
        let resourceName = "RadialAppSwitcher_RadialAppSwitcher.bundle"
        let nearby = Bundle.main.bundleURL.appendingPathComponent(resourceName)
        let sibling = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(resourceName)
        return (Bundle(url: nearby) ?? Bundle(url: sibling))?.url(forResource: name, withExtension: ext)
    }
    static let stage = url("Alpine", "jpg").flatMap(NSImage.init(contentsOf:))
    static let frost = url("Alpine-frost", "jpg").flatMap(NSImage.init(contentsOf:))
    static let refraction = url("RingGlass", "metallib").map { ShaderLibrary(url: $0) }
}

struct MountainStage: View {
    var body: some View {
        GeometryReader { box in
            ZStack {
                Color(red: 0.38, green: 0.53, blue: 0.66)
                if let image = GlassResources.stage {
                    Image(nsImage: image).resizable().scaledToFill().saturation(0.78)
                        .colorMultiply(Color(red: 0.54, green: 0.67, blue: 0.90))
                        .frame(width: box.size.width, height: box.size.height).clipped()
                }
                LinearGradient(colors: [
                    Color(red: 0.015, green: 0.06, blue: 0.18).opacity(0.79),
                    Color(red: 0.017, green: 0.075, blue: 0.16).opacity(0.38),
                    Color(red: 0.012, green: 0.045, blue: 0.08).opacity(0.69)
                ], startPoint: .top, endPoint: .bottom)
            }
        }.accessibilityHidden(true)
    }
}
