const std = @import("std");
const glfw = @import("zglfw");
const zopengl = @import("zopengl");
const opengl = zopengl.wrapper;
const main = @import("main.zig");
const zemscripten = @import("zemscripten");
pub var window: *glfw.Window = undefined;
pub var pixelBuf: [*]u8 = undefined;
pub var tex: zopengl.wrapper.Texture = undefined;
pub const panic = zemscripten.panic;
pub const std_options = std.Options{
    .logFn = zemscripten.log,
};
const vert_src =
    \\#version 300 es
    \\precision mediump float;
    \\layout(location = 0) in vec2 aPos;
    \\layout(location = 1) in vec2 aUV;
    \\out vec2 vUV;
    \\void main() {
    \\    gl_Position = vec4(aPos, 0.0, 1.0);
    \\    vUV = aUV;
    \\}
;

const frag_src =
    \\#version 300 es
    \\precision mediump float;
    \\in vec2 vUV;
    \\out vec4 fragColor; 
    \\uniform highp usampler2D uTex;
    \\void main() {
    \\    uvec4 raw = texture(uTex, vUV);
    \\    fragColor = vec4(raw) / 255.0;
    \\}
;
const vertices = [_]f32{
    -1, 1,  0, 1,
    -1, -1, 0, 0,
    1,  -1, 1, 0,
    1,  1,  1, 1,
};
const indices = [_]u32{ 0, 1, 2, 0, 2, 3 };
var vao: opengl.VertexArrayObject = .invalid;
var vbo: opengl.Buffer = .invalid;
var ebo: opengl.Buffer = .invalid;
var gvs: opengl.Shader = .invalid;
var gfs: opengl.Shader = .invalid;
var gprog: opengl.Program = .invalid;
pub fn compileShader(kind: opengl.ShaderType, src: []const u8) !opengl.Shader {
    const shader = try opengl.createShader(kind);
    opengl.shaderSource(shader, @ptrCast(&[_][*]const u8{src.ptr}), &.{src.len});
    opengl.compileShader(shader);
    const ok: opengl.Int = opengl.getShaderiv(shader, .compile_status);
    if (ok == 0) {
        const buf: []u8 = try main.emmalloc.alloc(u8, 512);
        defer main.emmalloc.free(buf);
        _ = opengl.getShaderInfoLog(shader, buf);
        std.log.debug("Shader error: {s}\n", .{buf});
        return error.ShaderCompile;
    }
    return shader;
}
pub fn linkProgram(vs: opengl.Shader, fs: opengl.Shader) !opengl.Program {
    const prog = try opengl.createProgram();
    opengl.attachShader(prog, vs);
    opengl.attachShader(prog, fs);
    opengl.linkProgram(prog);
    const ok: opengl.Int = opengl.getProgramiv(prog, .link_status);
    if (ok == 0) {
        const buf: []u8 = try main.emmalloc.alloc(u8, 512);
        defer main.emmalloc.free(buf);
        _ = opengl.getProgramInfoLog(prog, buf);
        std.log.debug("Program error: {s}\n", .{buf});
        return error.ProgramLink;
    }
    return prog;
}
pub fn init() !void {
    window = try glfw.Window.create(800, 600, "Graph", null, null);
    glfw.makeContextCurrent(window);

    std.log.debug("created window", .{});
    pixelBuf = @ptrCast(try main.emmalloc.alloc(u8, main.width * main.height * 4));
    for (0..main.height) |y| {
        for (0..main.width) |x| {
            const pix = ((y * main.width) + x) * 4;
            pixelBuf[pix] = 255;
            pixelBuf[pix + 1] = 255;
            pixelBuf[pix + 2] = 255;
            pixelBuf[pix + 3] = 255;
        }
    }
    std.log.debug("alloc", .{});
    zopengl.wrapper.genTexture(&tex);
    zopengl.wrapper.bindTexture(.texture_2d, tex);
    opengl.texParameteri(.texture_2d, .min_filter, zopengl.bindings.NEAREST);
    opengl.texParameteri(.texture_2d, .mag_filter, zopengl.bindings.NEAREST);
    opengl.texParameteri(.texture_2d, .wrap_s, zopengl.bindings.CLAMP_TO_EDGE);
    opengl.texParameteri(.texture_2d, .wrap_t, zopengl.bindings.CLAMP_TO_EDGE);
    opengl.genVertexArray(&vao);
    opengl.genBuffer(&vbo);
    opengl.genBuffer(&ebo);
    opengl.bindVertexArray(vao);
    opengl.bindBuffer(.array_buffer, vbo);
    opengl.bufferData(.array_buffer, @sizeOf(@TypeOf(vertices)), @ptrCast(&vertices), .static_draw);
    opengl.bindBuffer(.element_array_buffer, ebo);
    opengl.bufferData(.element_array_buffer, @sizeOf(@TypeOf(indices)), @ptrCast(&indices), .static_draw);
    const stride = 4 * @sizeOf(f32);
    opengl.vertexAttribPointer(@enumFromInt(0), 2, .float, false, stride, 0);
    opengl.enableVertexAttribArray(@enumFromInt(0));
    opengl.vertexAttribPointer(@enumFromInt(1), 2, .float, false, stride, 2 * @sizeOf(f32));
    opengl.enableVertexAttribArray(@enumFromInt(1));
    gvs = try compileShader(.vertex, vert_src);
    gfs = try compileShader(.fragment, frag_src);
    std.log.debug("compiled shaders", .{});
    gprog = try linkProgram(gvs, gfs);
    opengl.deleteShader(gvs);
    opengl.deleteShader(gfs);
    opengl.useProgram(gprog);
    opengl.uniform1i(opengl.getUniformLocation(gprog, "uTex").?, 0);
    render_grid(5, 10);
    zopengl.wrapper.texImage2D(.{
        .data = pixelBuf,
        .format = .rgba_integer,
        .width = main.width,
        .height = main.height,
        .internal_format = .rgba8ui,
        .level = 0,
        .pixel_type = .unsigned_byte,
        .target = .texture_2d,
    });
    glfw.swapInterval(1);
}
pub fn deinit() void {
    window.destroy();
}
const X_WIDTH = 1;
const Y_WIDTH = 1;
fn render_grid(
    x_lines: usize,
    y_lines: usize,
) void {
    const x_gap = (main.width - X_WIDTH * x_lines) / (x_lines + 1);
    const y_gap = (main.height - Y_WIDTH * y_lines) / (y_lines + 1);
    for (0..x_lines) |i| {
        for (0..X_WIDTH) |p| {
            for (0..main.height) |y| {
                const x = i * x_gap + p;
                const pix = ((y * main.width) + x) * 4;
                pixelBuf[pix] = 0;
                pixelBuf[pix + 1] = 0;
                pixelBuf[pix + 2] = 0;
                pixelBuf[pix + 3] = 102;
            }
        }
    }
    for (0..y_lines) |i| {
        for (0..Y_WIDTH) |p| {
            for (0..main.width) |x| {
                const y = i * y_gap + p;
                const pix = ((y * main.width) + x) * 4;
                pixelBuf[pix] = 0;
                pixelBuf[pix + 1] = 0;
                pixelBuf[pix + 2] = 0;
                pixelBuf[pix + 3] = 102;
            }
        }
    }
}
pub fn updateAndRender() void {
    glfw.pollEvents();
    //   opengl.clearBufferfv(.color, 0, &[_]f32{ 0.1, 0.1, 0.1, 1.0 });
    opengl.activeTexture(.texture_0);
    opengl.bindTexture(.texture_2d, tex);
    zopengl.wrapper.texSubImage2D(.texture_2d, 0, 0, 0, main.width, main.height, .rgba_integer, .unsigned_byte, pixelBuf);
    opengl.useProgram(gprog);
    opengl.drawElements(.triangles, 6, .unsigned_int, 0);
    window.swapBuffers();
}
