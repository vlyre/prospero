const std = @import("std");
const sdl = @cImport({
    @cInclude("SDL2/SDL.h");
});

pub const Interval = struct {
    low: f32,
    high: f32,

    pub fn valid(self: @This()) bool {
        return self.high >= self.low;
    }
    pub fn add(left: Interval, right: Interval) Interval {
        return .{ .low = left.low + right.low, .high = left.high + right.high };
    }
    pub fn sub(left: Interval, right: Interval) Interval {
        return .{ .low = left.low - right.high, .high = left.high - right.low };
    }
    pub fn mul(left: Interval, right: Interval) Interval {
        return .{
            .low = do_min(
                do_min(
                    left.low * right.low,
                    left.low * right.high,
                ),
                do_min(
                    left.high * right.low,
                    left.high * right.high,
                ),
            ),
            .high = do_max(
                do_max(
                    left.low * right.low,
                    left.low * right.high,
                ),
                do_max(
                    left.high * right.low,
                    left.high * right.high,
                ),
            ),
        };
    }

    pub fn square(other: Interval) Interval {
        // return .{
        //     .low = other.low * other.low,
        //     .high = other.high * other.high,
        // };
        return other.mul(other);
    }

    pub fn sqrt(other: Interval) Interval {
        return .{
            .low = std.math.sqrt(do_max(other.low, 0)),
            .high = std.math.sqrt(do_max(other.high, 0)),
        };
    }

    pub fn neg(in: Interval) Interval {
        return .{
            .low = -in.high,
            .high = -in.low,
        };
    }

    pub fn max(a: Interval, b: Interval) Interval {
        return .{
            .low = do_max(a.low, b.low),
            .high = do_max(a.high, b.high),
        };
    }

    pub fn min(a: Interval, b: Interval) Interval {
        return .{
            .low = do_min(a.low, b.low),
            .high = do_min(a.high, b.high),
        };
    }
};

fn do_max(a: f32, b: f32) f32 {
    return if (a > b) a else b;
}
fn do_min(a: f32, b: f32) f32 {
    return if (a < b) a else b;
}

pub const Op = union(Type) {
    pub const Type = enum {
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
    pub const Id = u32;

    @"var-x": void,
    @"var-y": void,
    @"const": f32,
    add: struct { left: *const Op, right: *const Op },
    sub: struct { left: *const Op, right: *const Op },
    mul: struct { left: *const Op, right: *const Op },
    max: struct { left: *const Op, right: *const Op },
    min: struct { left: *const Op, right: *const Op },
    neg: struct { right: *const Op },
    square: struct { right: *const Op },
    sqrt: struct { right: *const Op },

    pub fn eval(self: @This(), ctx: struct { x: f32, y: f32 }) f32 {
        return switch (self) {
            .@"var-x" => ctx.x,
            .@"var-y" => ctx.y,
            .@"const" => |val| val,
            .add => |args| (args.left).eval(ctx) + (args.right).eval(ctx),
            .sub => |args| (args.left).eval(ctx) - (args.right).eval(ctx),
            .mul => |args| (args.left).eval(ctx) * (args.right).eval(ctx),
            .max => |args| do_max((args.left).eval(ctx), (args.right).eval(ctx)),
            .min => |args| do_min((args.left).eval(ctx), (args.right).eval(ctx)),
            .neg => |args| -(args.right).eval(ctx),
            .square => |args| blk: {
                const val = (args.right).eval(ctx);
                break :blk val * val;
            },
            .sqrt => |args| std.math.sqrt((args.right).eval(ctx)),
        };
    }
    pub fn eval_invl(self: @This(), ctx: struct { x: Interval, y: Interval }) Interval {
        const va: Interval = switch (self) {
            .@"var-x" => ctx.x,
            .@"var-y" => ctx.y,
            .@"const" => |val| .{ .low = val, .high = val },
            .add => |args| (args.left).eval_invl(ctx).add((args.right).eval_invl(ctx)),
            .sub => |args| (args.left).eval_invl(ctx).sub((args.right).eval_invl(ctx)),
            .mul => |args| (args.left).eval_invl(ctx).mul((args.right).eval_invl(ctx)),
            .max => |args| (args.left).eval_invl(ctx).max((args.right).eval_invl(ctx)),
            .min => |args| (args.left).eval_invl(ctx).min((args.right).eval_invl(ctx)),
            .neg => |args| (args.right).eval_invl(ctx).neg(),
            .square => |args| (args.right).eval_invl(ctx).square(),
            .sqrt => |args| (args.right).eval_invl(ctx).sqrt(),
        };
        std.debug.assert(va.valid());
        return va;
    }
};

var tex: ?*sdl.SDL_Texture = null;
var ren: ?*sdl.SDL_Renderer = null;

fn update(image: []u8, w: u32) void {
    _ = sdl.SDL_UpdateTexture(tex, null, @ptrCast(image), @intCast(w * 4));
    _ = sdl.SDL_RenderCopy(ren, tex, null, null);
    sdl.SDL_RenderPresent(ren);

    var c: sdl.SDL_Event = undefined;
    while (sdl.SDL_PollEvent(&c) != 0) {
        if (c.type == sdl.SDL_QUIT) std.process.exit(0);
    }
}

pub fn quad_tree(image: []u8, w: u32, h: u32, op: *const Op, x_min: u32, x_max: u32, y_min: usize, y_max: usize, depth: u32) void {
    if ((x_min >= x_max) or (y_min >= y_max)) return;

    if (x_max - x_min == 1 and y_max - y_min == 1) {
        for (y_min..y_max) |y| for (x_min..x_max) |x| {
            const val = op.eval(.{
                .x = @as(f32, @floatFromInt(x)) / @as(f32, @floatFromInt(w)) * 2 - 1,
                .y = -(@as(f32, @floatFromInt(y)) / @as(f32, @floatFromInt(h)) * 2 - 1),
            });
            const grey: u8 = if (val > 0) 0 else 255;
            image[(x + y * w) * 4 + 0] = grey;
            image[(x + y * w) * 4 + 1] = grey;
            image[(x + y * w) * 4 + 2] = grey;
        };
        update(image, w);

        return;
    }

    const val = op.eval_invl(.{ .x = .{
        .low = @as(f32, @floatFromInt(x_min)) / @as(f32, @floatFromInt(w)) * 2 - 1,
        .high = @as(f32, @floatFromInt(x_max)) / @as(f32, @floatFromInt(w)) * 2 - 1,
    }, .y = .{
        .high = -(@as(f32, @floatFromInt(y_min)) / @as(f32, @floatFromInt(h)) * 2 - 1),
        .low = -(@as(f32, @floatFromInt(y_max)) / @as(f32, @floatFromInt(h)) * 2 - 1),
    } });

    if (val.low > 0 or val.high < 0) {
        if (val.high < 0) {
            for (y_min..y_max) |y| for (x_min..x_max) |x| {
                image[(x + y * w) * 4 + 0] = 255;
                image[(x + y * w) * 4 + 1] = 255;
                image[(x + y * w) * 4 + 2] = 255;
            };
        } else {
            const grey: u8 = @as(u8, if (val.low > 0) 255 else 200) / @as(u8, @intCast(depth));
            for (y_min..y_max) |y| for (x_min..x_max) |x| {
                image[(x + y * w) * 4 + 0] = grey / @as(u8, if (val.low > 0) 1 else 4);
                image[(x + y * w) * 4 + 1] = grey / 2;
                image[(x + y * w) * 4 + 2] = grey / @as(u8, if (val.low > 0) 4 else 1);
            };
        }
        update(image, w);
    } else { // ambiguous
        const x_half = (x_max + x_min) / 2;
        const y_half = (y_max + y_min) / 2;
        quad_tree(image, w, h, op, x_min, x_half, y_min, y_half, depth + 1);
        quad_tree(image, w, h, op, x_half, x_max, y_min, y_half, depth + 1);
        quad_tree(image, w, h, op, x_min, x_half, y_half, y_max, depth + 1);
        quad_tree(image, w, h, op, x_half, x_max, y_half, y_max, depth + 1);
    }
}

pub fn main() !void {
    const data = try std.fs.cwd().readFileAlloc(std.heap.page_allocator, "prospero.vm", std.math.maxInt(usize));

    const gpa = std.heap.c_allocator;
    var ops = std.AutoHashMap(Op.Id, *Op).init(gpa);
    defer ops.deinit();

    var line_it = std.mem.splitScalar(u8, data, '\n');

    var final_id: ?Op.Id = null;
    while (line_it.next()) |line| {
        var it = std.mem.splitScalar(u8, line, ' ');

        const str = it.next().?;
        if (str.len == 0 or str[0] == '#') continue;

        const inst_raw = it.next().?;
        const inst = std.meta.stringToEnum(Op.Type, inst_raw) orelse @panic(inst_raw);

        const id = try std.fmt.parseInt(Op.Id, str[1..], 16);
        const op = switch (inst) {
            .@"var-x" => Op.@"var-x",
            .@"var-y" => Op.@"var-y",
            .@"const" => Op{ .@"const" = try std.fmt.parseFloat(f32, it.next().?) },
            .add => Op{ .add = .{
                .left = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
                .right = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
            } },
            .sub => Op{ .sub = .{
                .left = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
                .right = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
            } },
            .mul => Op{ .mul = .{
                .left = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
                .right = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
            } },
            .max => Op{ .max = .{
                .left = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
                .right = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
            } },
            .min => Op{ .min = .{
                .left = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
                .right = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
            } },
            .neg => Op{ .neg = .{
                .right = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
            } },
            .square => Op{ .square = .{
                .right = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
            } },
            .sqrt => Op{ .sqrt = .{
                .right = ops.get(try std.fmt.parseInt(Op.Id, it.next().?[1..], 16)).?,
            } },
        };

        const mop = try gpa.create(Op);
        mop.* = op;

        try ops.put(id, mop);
        std.debug.print("{} {}\n", .{ id, op });

        final_id = id;
    }

    const final_node = ops.get(final_id.?);

    // std.debug.print("{}\n", .{final_node.?.eval(.{ .map = &ops, .x = 0, .y = 0 })});

    const w = 1024;
    const h = 1024;
    const win = sdl.SDL_CreateWindow("hi", 0, 0, w, h, 0);
    ren = sdl.SDL_CreateRenderer(win, -1, 0);
    tex = sdl.SDL_CreateTexture(ren, sdl.SDL_PIXELFORMAT_ABGR8888, sdl.SDL_TEXTUREACCESS_STREAMING, w, h);
    // // var colors: [256]SDL_Color = undefined;
    // // for (0..256) |i|
    // // {
    // //     colors[i].r = i;
    // //     colors[i].g = i;
    // //     colors[i].b = i;
    // // }

    const image = try gpa.alloc(u8, w * h * 4);
    defer gpa.free(image);

    // const size = 4;

    quad_tree(image, w, h, final_node.?, 0, w, 0, h, 0);

    // for (0..h / size) |j| {
    //     for (0..w / size) |i| {
    //         const xi: Interval = .{
    //             .low = @as(f32, @floatFromInt(i * size)) / w * 2 - 1,
    //             .high = @as(f32, @floatFromInt((i + 1) * size)) / h * 2 - 1,
    //         };
    //         const yi: Interval = .{
    //             .high = -(@as(f32, @floatFromInt(j * size)) / h * 2 - 1),
    //             .low = -(@as(f32, @floatFromInt((j + 1) * size)) / h * 2 - 1),
    //         };

    //         const invl = final_node.?.eval_invl(.{ .x = xi, .y = yi });
    //         if (!(invl.high >= 0 and invl.low <= 0)) {
    //             const v: u8 = if (invl.high < 0) 200 else 100;
    //             for (j * size..j * size + size) |y| {
    //                 for (i * size..i * size + size) |x| {
    //                     image[(x + y * w) * 3] = v;
    //                     image[(x + y * w) * 3 + 1] = v;
    //                     image[(x + y * w) * 3 + 2] = v;
    //                 }
    //             }
    //         } else {
    //             for (j * size..j * size + size) |y| {
    //                 for (i * size..i * size + size) |x| {
    //                     const x_ = @as(f32, @floatFromInt(x)) / w * 2 - 1;
    //                     const y_ = -(@as(f32, @floatFromInt(y)) / h * 2 - 1);

    //                     const v: u8 = if (final_node.?.eval(.{ .x = x_, .y = y_ }) < 0) 255 else 0;

    //                     image[(x + y * w) * 3] = v;
    //                     image[(x + y * w) * 3 + 1] = v;
    //                     image[(x + y * w) * 3 + 2] = v;
    //                 }
    //                 // if (y % 25 == 0) std.debug.print("{}\n", .{y});
    //             }
    //         }

    // _ = sdl.SDL_UpdateTexture(tex, null, @ptrCast(image), w * 3);
    // _ = sdl.SDL_RenderCopy(ren, tex, null, null);
    // sdl.SDL_RenderPresent(ren);

    // var c: sdl.SDL_Event = undefined;
    // while (sdl.SDL_PollEvent(&c) != 0) {}
    //     }
    // }

    const fout = try std.fs.cwd().createFile("out.ppm", .{});
    var foutw = fout.writer(&[0]u8{});
    var writer = &foutw.interface;

    try writer.print("P6\n{} {}\n255\n", .{ w, h });
    _ = try writer.write(image);
    try writer.flush();

    fout.close();
}
