const std = @import("std");
const zemscripten = @import("zemscripten");
const zglfw = @import("zglfw");
const zopengl = @import("zopengl");
const graph_window = @import("graph_window.zig");
extern fn emscripten_run_script(script: [*c]const u8) void;
extern fn emscripten_run_script_int(script: [*c]const u8) c_int;
const c = @cImport({
    @cInclude("c.h");
});
pub const panic = zemscripten.panic;
pub const std_options = std.Options{
    .logFn = zemscripten.log,
};
pub var emmalloc: std.mem.Allocator = undefined;
pub var width: u32 = 0;
pub var height: u32 = 0;
pub var webgl_ctx: usize = 0;
export fn mainLoopCallback() void {
    graph_window.updateAndRender();
}
export fn main(_: *void, _: *void) c_int {
    var emmalloc_allocator = zemscripten.EmmallocAllocator{};
    emmalloc = emmalloc_allocator.allocator();
    std.log.info("hello world!", .{});
    width = @intCast(emscripten_run_script_int(@ptrCast(
        \\ window.innerWidth;
    )));
    height = @intCast(emscripten_run_script_int(@ptrCast(
        \\ window.innerHeight;
    )));
    const script =
        \\ document.body.innerHTML = "";
        \\ const body = document.body;
        \\ body.style.display = "flex";
        \\ body.style.justifyContent = "center";
        \\ body.style.alignItems = "center";
        \\ body.style.height = "100vh";
        \\ body.style.margin = "0";
        \\ const canv = document.createElement("canvas");
        \\ canv.width = {};
        \\ canv.height = {};
        \\ canv.id = "canv";
        \\ document.body.appendChild(canv);
    ;
    const fmt_script = std.fmt.allocPrintSentinel(emmalloc, script, .{ width, height }, '\u{0}') catch unreachable;
    emscripten_run_script(@ptrCast(fmt_script));
    webgl_ctx = c.emscripten_webgl_create_context(@ptrCast("#canv"), &c.EmscriptenWebGLContextAttributes{
        .alpha = true,
        .majorVersion = 2,
        .minorVersion = 0,
    });
    _ = c.emscripten_webgl_make_context_current(webgl_ctx);
    std.log.debug("running script!", .{});
    std.log.debug("ran script!", .{});
    zglfw.init() catch unreachable;
    std.log.debug("inited zglfw!", .{});
    zglfw.windowHint(.context_version_major, 3);
    zglfw.windowHint(.context_version_minor, 0);
    zglfw.windowHint(.doublebuffer, true);
    zopengl.loadWebProfile(zglfw.getProcAddress, true) catch |err| {
        std.log.err("failed to load es profile: {s}", .{@errorName(err)});
        @panic("failed");
    };
    std.log.debug("loaded es profile!", .{});
    graph_window.init() catch |err| {
        std.log.err("failed to init graph_window: {s}", .{@errorName(err)});
        @panic("failed");
    };
    std.log.debug("inited graph_window!", .{});
    zemscripten.setMainLoop(mainLoopCallback, null, false);
    return 0;
}
