const std = @import("std");

// Although this function looks imperative, it does not perform the build
// directly and instead it mutates the build graph (`b`) that will be then
// executed by an external runner. The functions in `std.Build` implement a DSL
// for defining build steps and express dependencies between them, allowing the
// build runner to parallelize the build automatically (and the cache system to
// know when a step doesn't need to be re-run).
pub fn build(b: *std.Build) void {
    const activate_emsdk_step = @import("zemscripten").activateEmsdkStep(b);
    // Standard target options allow the person running `zig build` to choose
    // what target to build for. Here we do not override the defaults, which
    // means any target is allowed, and the default is native. Other options
    // for restricting supported target set are available.
    const target = b.resolveTargetQuery(.{
        .cpu_arch = .wasm32,
        .os_tag = .emscripten,
    });
    // Standard optimization options allow the person running `zig build` to select
    // between Debug, ReleaseSafe, ReleaseFast, and ReleaseSmall. Here we do not
    // set a preferred release mode, allowing the user to decide how to optimize.
    const optimize = b.standardOptimizeOption(.{});
    // module they want to access.
    const mod = b.addModule("zig_awesome_graphing_calc", .{
        .root_source_file = b.path("src/main.zig"),
        // Later on we'll use this module as the root module of a test executable
        // which requires us to specify a target.
        .target = target,
    });
    const wasm = b.addLibrary(.{
        .name = "zig_awesome_graphing_calc_wasm",
        .root_module = mod,
        .use_llvm = true,
        .linkage = .static,
    });
    const zemscripten = b.dependency("zemscripten", .{});
    const zopengl = b.dependency("zopengl", .{});
    const zglfw = b.dependency("zglfw", .{
        .target = target,
        .optimize = optimize,
    });
    mod.addCMacro("IOV_MAX", "1024");
    mod.addCMacro("_GNU_SOURCE", "1");
    mod.addIncludePath(b.path("src"));
    mod.addImport("zemscripten", zemscripten.module("root"));
    mod.addImport("zopengl", zopengl.module("root"));
    mod.addImport("zglfw", zglfw.module("root"));
    const emcc_flags = @import("zemscripten").emccDefaultFlags(b.allocator, .{
        .optimize = optimize,
        .fsanitize = false,
    });

    var emcc_settings = @import("zemscripten").emccDefaultSettings(b.allocator, .{
        .optimize = optimize,
        .emsdk_allocator = .emmalloc,
    });
    emcc_settings.put("ALLOW_MEMORY_GROWTH", "1") catch unreachable;
    emcc_settings.put("USE_GLFW", "3") catch unreachable;
    emcc_settings.put("MIN_WEBGL_VERSION", "2") catch unreachable;
    emcc_settings.put("MAX_WEBGL_VERSION", "2") catch unreachable;
    emcc_settings.put("FULL_ES3", "1") catch unreachable;
    emcc_settings.put("GL_PREINITIALIZED_CONTEXT", "1") catch unreachable;
    b.installArtifact(wasm);
    const emcc_step = @import("zemscripten").emccStep(
        b,
        &.{}, // src file paths
        &.{wasm}, // src compile steps
        .{
            .optimize = optimize,
            .flags = emcc_flags,
            .settings = emcc_settings,
            .use_preload_plugins = true,
            .embed_paths = &.{},
            .preload_paths = &.{},
            .shell_file_path = null, // set this to override the default html shell
            .js_library_path = null,
            .out_file_name = "GraphCalc.html", // or "MyGame.js"
            .install_dir = .{ .custom = "web" },
        },
    );
    emcc_step.dependOn(activate_emsdk_step);

    b.getInstallStep().dependOn(emcc_step);
    const html_filename = std.fmt.allocPrint(b.allocator, "{s}.html", .{"GraphCalc"}) catch |err| std.debug.panic("Failed to allocate HTML filename: {}\n", .{err});

    const emrun_args = .{};
    const emrun_step = @import("zemscripten").emrunStep(
        b,
        b.getInstallPath(.{ .custom = "web" }, html_filename),
        &emrun_args,
    );

    emrun_step.dependOn(emcc_step);

    b.step("emrun", "Build and open the web app locally using emrun").dependOn(emrun_step);
}
