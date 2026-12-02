// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "RadialAppSwitcher",
    platforms: [.macOS("15.0")],
    targets: [
        .executableTarget(name: "RadialAppSwitcher", exclude: ["Shaders"],
                          resources: [.process("Artwork")], plugins: ["GlassShaderCompiler"]),
        .plugin(name: "GlassShaderCompiler", capability: .buildTool()),
        .testTarget(name: "RadialAppSwitcherTests", dependencies: ["RadialAppSwitcher"])
    ]
)
