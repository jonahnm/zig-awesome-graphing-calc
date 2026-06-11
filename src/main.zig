const std = @import("std");
const zemscripten = @import("zemscripten");
const zglfw = @import("zglfw");
const zopengl = @import("zopengl");
const graph_window = @import("graph_window.zig");
extern fn emscripten_run_script(script: [*c]const u8) void;
const c = @cImport({
    @cInclude("c.h");
});
pub const panic = zemscripten.panic;
pub const std_options = std.Options{
    .logFn = zemscripten.log,
};
pub var emmalloc: std.mem.Allocator = undefined;
var webgl_ctx: usize = 0;
export fn mainLoopCallback() void {
    graph_window.updateAndRender();
}
export fn main(_: *void, _: *void) c_int {
    var emmalloc_allocator = zemscripten.EmmallocAllocator{};
    emmalloc = emmalloc_allocator.allocator();
    std.log.info("hello world!", .{});
    emscripten_run_script(@ptrCast(
        \\ const canv = document.createElement("canvas");
        \\ canv.width = 800;
        \\ canv.height = 600;
        \\ canv.id = "canv";
        \\ document.body.appendChild(canv);
    ));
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
