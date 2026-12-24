const std = @import("std");
const Allocator = std.mem.Allocator;
const ArrayList = std.ArrayList;
const expect = std.testing.expect;
const expectEqualStrings = std.testing.expectEqualStrings;

const mio = @import("io.zig");
const mtl = @import("mtl.zig");
const Ctring = @import("Ctring.zig").Ctring;

const JoseStr = "Jos\u{65}\u{301} se fu\u{65}\u{301} a Sevilla sin pararse";

const TimeExt = "mc";
inline fn getTime(io: std.Io) i64 {
    // return std.time.microTimestamp();
    const stamp = std.Io.Clock.now(.real, io);
    return stamp.toMicroseconds();
}

fn getFgColor(result: usize, correct: ?usize) []const u8 {
    if (correct) |c| {
        return if (result == c) mtl.COLOR_DEFAULT else mtl.COLOR_RED;
    }
    return mtl.COLOR_BLUE;
}

fn FindCtring(io: std.Io, haystack: Ctring, needles_raw: []const u8, from: ?usize, correct: ?usize) !void {
    const start_time = getTime(io);
    const v = haystack.view(0, haystack.size());
    const result = v.findUtf8(needles_raw, from);
    const done_in = getTime(io) - start_time;
    mtl.debug(@src(), "FoundAt={?}/{?}, From={?}, Time={}{s}", .{result, correct, from, done_in, TimeExt });
}

pub fn test_find_index(io: std.Io, raw_str: []const u8, needles: []const u8, froms: []const usize, answers: ?[]const usize) !void {
    const eq: [70]u8 = @splat('=');
    std.debug.print(eq ++ "\n", .{});
    const start_time2 = getTime(io);
    var ctr_haystack = try Ctring.New(raw_str);
    defer ctr_haystack.deinit();
    const done_in2 = getTime(io) - start_time2;
    mtl.debug(@src(), "Ctring created in {}{s}", .{done_in2, TimeExt});
    ctr_haystack.printStats(@src());

    for (0..froms.len) |i| {
        const correct = if (answers) |ans| ans[i] else null;
        const from = froms[i];
        try FindCtring(io, ctr_haystack, needles, from, correct);
        
    }
}

test "From File" {
    const gpa = std.testing.allocator;
    Ctring.Init(gpa);
    
    const subpath = try Ctring.Ascii("/Documents/content.xml");
    defer subpath.deinit();
    const path = try mio.getHome2(gpa, std.testing.environ, subpath);
    defer path.deinit();
    var file_contents = try mio.readFile2(gpa, std.testing.io, path);
    defer file_contents.deinit(gpa);
    const needles_raw = "CONCAT(&quot;EC.TYPE=&quot;;[SLAVE1_CAN.G181]))\"";
    
    const from = [_]usize{0};
    const correct = [_]usize{7753055};
    try test_find_index(std.testing.io, file_contents.items[0..], needles_raw, from[0..], correct[0..]);
}
