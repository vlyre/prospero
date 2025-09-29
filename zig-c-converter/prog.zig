const std = @import("std");

pub fn main() !void {
    const data = try std.fs.cwd().readFileAlloc(std.heap.page_allocator, "prospero.vm", std.math.maxInt(usize));

    const InstType = enum {
        @"var-x",
        @"var-y",
        @"const",
        add,
        sub,
        mul,
        max,
        min,
        neg,
        square,
        sqrt,
    };

    const fout = try std.fs.cwd().createFile("out.c", .{});
    defer fout.close();
    var tf = fout.writer(&[0]u8{});
    var writer = &tf.interface;

    _ = try writer.write("float pixel(float x, float y) {\n");
    var line_it = std.mem.splitScalar(u8, data, '\n');
    var last_out: ?[]const u8 = null;
    while (line_it.next()) |line| {
        var it = std.mem.splitScalar(u8, line, ' ');

        const str = it.next().?;
        if (str.len == 0 or str[0] == '#') continue;

        const out = str;

        const inst_raw = it.next().?;
        const inst = std.meta.stringToEnum(InstType, inst_raw) orelse @panic(inst_raw);

        _ = try writer.write("\tfloat ");
        _ = try writer.write(out);
        _ = try writer.write(" = ");
        switch (inst) {
            .@"var-x" => _ = try writer.write("x"),
            .@"var-y" => _ = try writer.write("y"),
            .@"const" => _ = try writer.write(it.next().?),
            .add => {
                _ = try writer.write(it.next().?);
                _ = try writer.write(" + ");
                _ = try writer.write(it.next().?);
            },
            .sub,
            => {
                _ = try writer.write(it.next().?);
                _ = try writer.write(" - ");
                _ = try writer.write(it.next().?);
            },
            .mul,
            => {
                _ = try writer.write(it.next().?);
                _ = try writer.write(" * ");
                _ = try writer.write(it.next().?);
            },
            .max,
            => {
                _ = try writer.write("fmax(");
                _ = try writer.write(it.next().?);
                _ = try writer.write(", ");
                _ = try writer.write(it.next().?);
                _ = try writer.write(")");
            },
            .min,
            => {
                _ = try writer.write("fmin(");
                _ = try writer.write(it.next().?);
                _ = try writer.write(", ");
                _ = try writer.write(it.next().?);
                _ = try writer.write(")");
            },
            .neg,
            => {
                _ = try writer.write("-");
                _ = try writer.write(it.next().?);
            },
            .square => {
                const item = it.next().?;
                _ = try writer.write(item);
                _ = try writer.write(" * ");
                _ = try writer.write(item);
            },
            .sqrt => {
                _ = try writer.write("sqrtf(");
                _ = try writer.write(it.next().?);
                _ = try writer.write(")");
            },
        }
        _ = try writer.write(";\n");

        last_out = out;

        std.debug.print("{s} <- {}\n", .{ out, inst });
    }
    _ = try writer.write("\treturn ");
    _ = try writer.write(last_out.?);
    _ = try writer.write(";\n");

    _ = try writer.write("}");
    try writer.flush();
}
