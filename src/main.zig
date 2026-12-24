const std = @import("std");
const mtl = @import("mtl.zig");
const mio = @import("io.zig");
const Ctring = @import("Ctring.zig");
const test_irl = @import("test_irl.zig");
const ArrayList = std.ArrayList;
const Allocator = std.mem.Allocator;
const E = error{ NotFound, Other };

const ShapeType = enum(u16) {
    circle,
    square,
    triangle,
};

const Shape = struct {
    ptr: *anyopaque,
    st: ShapeType,
    drawFn: *const fn (ptr: *anyopaque) void,
    destroyFn: *const fn (ptr: *anyopaque, gpa: Allocator) void,

    fn from(ptr_arg: anytype) Shape {
        const T = @TypeOf(ptr_arg);
        // mtl.debug(@src(), "T={}", .{T});
        const st: ShapeType = switch (T) {
            *Triangle => .triangle,
            *Circle => .circle,
            *Square => .square,
            else => unreachable,
        };
        // mtl.debug(@src(), "{any}, is:{}", .{T, st});
        const gen = struct {
            pub fn drawFn(ptr: *anyopaque) void {
                const shape: T = @ptrCast(@alignCast(ptr));
                shape.draw();
            }
            pub fn destroyFn(ptr: *anyopaque, gpa: Allocator) void {
                const shape: T = @ptrCast(@alignCast(ptr));
                shape.deinit(gpa);
            }
        };

        return Shape {
            .ptr = ptr_arg,
            .st = st,
            .drawFn = gen.drawFn,
            .destroyFn = gen.destroyFn,
        };
    }

    fn as(self: Shape, comptime T: anytype) T {
        const shape: T = @ptrCast(@alignCast(self.ptr));
        return shape;
    }

    fn draw(self: Shape) void {
        self.drawFn(self.ptr);
    }

    fn destroy(self: Shape, gpa: Allocator) void {
        self.destroyFn(self.ptr, gpa);
    }

    fn is(self: Shape, st: ShapeType) bool {
        return self.st == st;
    }
};

const Circle = struct {
    r: f32 = undefined,

    fn new(gpa: Allocator, r: f32) !*Circle {
        const p = try gpa.create(Circle);
        p.* = Circle {.r = r};
        return p;
    }

    fn deinit(self: *Circle, gpa: Allocator) void {
        gpa.destroy(self);
    }

    fn draw(self: *Circle) void {
        mtl.debug(@src(), "Circle::draw() r={d:.4}, area={d:.4}", .{ self.r, self.r * self.r * std.math.pi });
    }
};

const Triangle = struct {
    side1: usize = undefined,
    side2: usize = undefined,
    side3: usize = undefined,

    fn new(gpa: Allocator, a: usize, b: usize, c: usize) !*Triangle {
        const p = try gpa.create(Triangle);
        p.* = Triangle {.side1 = a, .side2 = b, .side3 = c};
        return p;
    }

    fn deinit(self: *Triangle, gpa: Allocator) void {
        gpa.destroy(self);
    }

    fn draw(self: *Triangle) void {
        mtl.debug(@src(), "Triangle::draw() {}, {}, {}", .{ self.side1, self.side2, self.side3 });
    }
};

const Square = struct {
    side: usize = undefined,

    fn new(gpa: Allocator, a: usize) !*Square {
        const p = try gpa.create(Square);
        p.* = Square {.side = a};
        return p;
    }

    fn deinit(self: *Square, gpa: Allocator) void {
        gpa.destroy(self);
    }

    fn draw(self: *Square) void {
        mtl.debug(@src(), "Square::draw() {}", .{self.side});
    }
};

fn getString() struct { i64, []const u8 } {
    return .{ 5, "Hello" };
}

pub fn main(init: std.process.Init) !u8 {
    try test_irl.RunApp(init.gpa, init.io, init.minimal.environ);

    return 0;
}

test "My Test" {
    // const gpa = std.testing.allocator;//std.heap.page_allocator;
    // try bothCases(std.testing.allocator, std.testing.io);
}

fn bothCases(gpa: Allocator, io: std.Io) !void {
    Ctring.Init(gpa);
    _ = &io;
    // const len, const str = getString();
    // mtl.debug(@src(), "len={}, str={s}", .{ len, str });

    var all: ArrayList(Shape) = .empty;
    defer {
        for (all.items) |item| {
            item.destroy(gpa);
        }
        all.deinit(gpa);
    }

    try all.append(gpa, Shape.from(try Triangle.new(gpa, 3, 4, 7)));
    try all.append(gpa, Shape.from(try Circle.new(gpa, 5)));
    try all.append(gpa, Shape.from(try Square.new(gpa, 8)));

    for (all.items) |shape| {
        // mtl.debug(@src(), "is circle:{}, is triangle:{}", .{shape.is(.circle), shape.is(.triangle)});
        // item.draw();
        if (shape.is(.circle)) {
            const obj = shape.as(*Circle);
            obj.draw();
        } else if (shape.is(.triangle)) {
            const obj = shape.as(*Triangle);
            obj.draw();
        } else {
            mtl.debug(@src(), "Drawing thru shape interface:", .{});
            shape.draw();
        }
    }
}

