import PackagePlugin

@main struct GlassShaderCompiler: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let source = target.directory.appending(["Shaders", "RingGlass.metal"])
        let library = context.pluginWorkDirectory.appending("RingGlass.metallib")
        return [.buildCommand(displayName: "Compile ring refraction",
                              executable: Path("/usr/bin/xcrun"),
                              arguments: ["-sdk", "macosx", "metal", "-mmacosx-version-min=15.0",
                                          "-ffile-prefix-map=\(target.directory.string)=.",
                                          source.string, "-o", library.string],
                              inputFiles: [source], outputFiles: [library])]
    }
}
