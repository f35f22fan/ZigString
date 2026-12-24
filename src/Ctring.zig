pub const Ctring = @This();
const std = @import("std");
const unicode = std.unicode;
const ArrayList = std.ArrayList;
const HashMap = std.AutoHashMap;
const Allocator = std.mem.Allocator;
const expect = std.testing.expect;
const maxInt = std.math.maxInt;

pub const mio = @import("io.zig");
pub const mtl = @import("mtl.zig");

const zg_codepoint = @import("code_point");
const Graphemes = @import("Graphemes");
const LetterCasing = @import("LetterCasing");
const Normalize = @import("Normalize");
const CaseFolding = @import("CaseFolding");
const GeneralCategories = @import("GeneralCategories");

pub const Cp = i22;
pub const CpSlice = []Cp;
pub const ConstCpSlice = []const Cp;
pub const Direction = enum(u8) { Forward, Back };
pub const Error = error{ Other };

pub const CaseSensitive = enum(u8) {
    yes,
    no,
};

pub const Args = struct {
    from: usize = 0,
    cs: CaseSensitive = CaseSensitive.yes,
    look_ahead: bool = true,

    pub fn From(self: Args, at_arg: usize) Args {
        return Args{ .cs = self.cs, .from = at_arg, .look_ahead = self.look_ahead };
    }
};

pub const GraphemeRange = struct {
    a: Cp,
    b: Cp,

    pub fn New(a: Cp, b: Cp) GraphemeRange {
        return .{ .a = a, .b = b };
    }

    pub fn format(self: GraphemeRange, writer: *std.Io.Writer) !void {
        try writer.print("Range{{{}-{}}}", .{ self.a, self.b });
    }
};

pub const RetainCapacity = enum(u8) {
    yes,
    no,
};

const Dict = struct {
    hash: HashMap(Cp, SliceRC),
    last_id: Cp,
};

const SliceRC = struct {
    count: u32,
    slice: CpSlice,
};

pub const Charset = enum(u8) {
    Ascii,
    Unicode,
};

pub const From = enum(u8) {
    Left,
    Right,
};

const Range = struct {
    start: usize = 0,
    end: usize = 0,
};

pub fn Iterator(comptime T: type) type {
    return struct {
        const Self = @This();
        items: []T,
        at: usize = 0,
        first_time: bool = true,

        pub fn New(a: []T) Self {
            return Iterator(T){
                .items = a,
            };
        }

        pub fn add(self: *Self, n: usize) void {
            self.at += n;
        }

        pub fn continueFrom(self: *Self, idx: usize) void {
            self.at = idx;
            self.first_time = true;
        }

        pub fn current(self: Self) ?T {
            if (self.at >= self.size())
                return null;
            return self.items[self.at];
        }

        pub fn go(self: *Self, dir: Direction) ?*T {
            return if (dir == .Back) self.prevPtr() else self.nextPtr();
        }

        pub fn hasMore(self: *const Self, dir: Direction) bool {
            return if (dir == .Forward) self.at + 1 < self.items.len else self.at > 0;
        }

        inline fn nextIdx(self: *Self) ?usize {
            if (self.first_time) {
                self.first_time = false;
                return if (self.at >= self.size()) null else self.at;
            } else {
                if (self.at + 1 >= self.size()) {
                    return null;
                }
                self.at += 1;
                return self.at;
            }
        }

        pub fn nextPtr(self: *Self) ?*T {
            if (self.nextIdx()) |idx| {
                return &self.items[idx];
            }

            return null;
        }

        pub fn next(self: *Self) ?T {
            if (self.nextIdx()) |idx| {
                return self.items[idx];
            }

            return null;
        }

        pub fn peekFirst(self: *Self) ?*T {
            return if (self.items.len == 0) null else &self.items[0];
        }

        pub fn peekLast(self: *Self) ?*T {
            return if (self.items.len == 0) null else &self.items[self.items.len - 1];
        }

        pub fn peekNext(self: Self) ?*T {
            const a = self.at + 1;
            return if (a >= self.items.len) null else &self.items[a];
        }

        pub fn peekPrev(self: Self) ?*T {
            if (self.at == 0 or (self.at - 1) >= self.size()) {
                return null;
            }

            return &self.items[self.at - 1];
        }

        inline fn prevIdx(self: *Self) ?usize {
            if (self.first_time) {
                self.first_time = false;
                return self.at;
            } else {
                if (self.at == 0)
                    return null;
                self.at -= 1;
                return self.at;
            }
        }

        pub fn prevPtr(self: *Self) ?*T {
            // const was_at = self.at;
            // const was_ft = self.first_time;
            const idx = self.prevIdx();
            // mtl.debug(@src(), "was_at:{}, is_at:{?}, was_first_time:{}, is_first_time:{}", .{was_at, idx, was_ft, self.first_time});

            if (idx) |pos| {
                return &self.items[pos];
            }

            return null;
        }

        pub fn prev(self: *Self) ?T {
            if (self.prevIdx()) |idx| {
                return self.items[idx];
            }

            return null;
        }

        inline fn size(self: Self) usize {
            return self.items.len;
        }

        pub fn toStart(self: *Self) void {
            self.at = 0;
            self.first_time = true;
        }

        pub fn toEnd(self: *Self) void {
            self.at = if (self.size() == 0) 0 else self.size() - 1;
            self.first_time = true;
        }
    };
}

pub const CtringIterator = struct {
    str: *const Ctring,
    pos: usize,
    first_time: bool = true,
    range: Range = .{},

    pub fn New(str: *const Ctring, from: ?usize) CtringIterator {
        const pos = if (from) |i| i else 0;
        return CtringIterator{ .str = str, .pos = pos, .range = .{.start=0, .end=str.size()} };
    }

    pub fn FromView(v: *const View, from: ?usize) CtringIterator {
        const pos = if (from) |i| v.start + i else v.start;
        return CtringIterator{ .str = v.s, .pos = pos, .range = .{.start=v.start, .end=v.end} };
    }

    pub fn continueFrom(self: *CtringIterator, pos: usize) void {
        self.pos = pos;
        self.first_time = true;
    }

    pub fn go(self: *CtringIterator, dir: Direction) ?Grapheme {
        return if (dir == .Forward) self.next() else self.prev();
    }

    pub fn hasMore(self: CtringIterator, dir: Direction) bool {
        return if (dir == .Forward) self.pos + 1 < self.range.end else self.pos > self.start;
    }

    pub fn next(self: *CtringIterator) ?Grapheme {
        if (self.pos < self.range.end - 1) {
            if (self.first_time) {
                self.first_time = false;
            } else {
                self.pos += 1;
            }
            
            return self.str.at(self.pos);
        }

        return null;
    }

    pub fn nextFrom(self: *CtringIterator, pos: usize) ?Grapheme {
        self.first_time = false;
        self.pos = pos;
        return self.next();
    }

    pub fn prev(self: *CtringIterator) ?Grapheme {
        if (self.first_time) {
            self.first_time = false;
        } else {
            if (self.pos == self.range.start) {
                return null;
            }
            self.pos -= 1;
        }
        
        return self.str.at(self.pos);
    }

    pub fn prevFrom(self: *CtringIterator, pos: usize) ?Grapheme {
        self.first_time = false;
        self.pos = pos;
        return self.prev();
    }

};

pub const View = struct {
/// The `start` and `end` fields contain absolute values. The
/// position arguments to methods are relative to these values.
/// Returned position values are also relative to `start` and `end`.
    start: usize,
    end: usize,
    s: *const Ctring,

    pub fn afterLast(self: View) usize {
        return self.end;
    }

    // `index` is relative to this `View`
    pub fn at(self: View, index: usize) ?Grapheme {
        if (index >= self.end) {
            return null;
        }

        return self.s.at(self.start + index);
    }

    pub fn beforeLast(self: View) ?usize {
        return if (self.end == 0) null else self.end - self.start - 1;
    }

    pub fn endsWith(self: View, rhs: Ctring, cs: CaseSensitive) bool {
        const rsz = rhs.size();
        if (rsz > self.size()) {
            return false;
        }

        return self.s.find(rhs, .{.start=self.end - rsz, .end=self.end}, cs) != null;
    }

    pub fn endsWithAscii(self: View, rhs: []const u8, cs: CaseSensitive) bool {
        const rsz = rhs.len;
        if (rsz > self.size()) {
            return false;
        }

        return self.s.findAscii(rhs, .{.start=self.end - rsz, .end=self.end}, cs) != null;
    }

    pub fn endsWithUtf8(self: View, rhs: []const u8, cs: CaseSensitive) bool {
        var s = Ctring.New(rhs) catch return false;
        defer s.deinit();
        return self.endsWith(s, cs);
    }

    pub fn endsWithView(self: View, rhs: View, cs: CaseSensitive) bool {
        const rhs_sz = rhs.size();
        const sz = self.size();
        if (rhs_sz > sz) {
            return false;
        }
        var r = self.range();
        r.start += sz - rhs_sz;
        return self.s.findView(rhs, r, cs) != null;
    }

    pub fn eq(self: View, rhs: Ctring, cs: CaseSensitive) bool {
        if (self.size() != rhs.size()) {
            return false;
        }

        return rhs.find(self.s, self.range(), cs) != null;
    }

    pub fn eqAscii(self: View, ascii: []const u8, cs: CaseSensitive) bool {
        const self_len = self.size();
        if (ascii.len != self_len) {
            return false;
        }
        if (ascii.len == 0 and (self_len == 0)) {
            return true;
        }
        return self.s.eqAscii(ascii, self.range(), cs);
    }

    pub fn eqUtf8(self: View, rhs: []const u8, cs: CaseSensitive) bool {
        var s = Ctring.New(rhs) catch return false;
        defer s.deinit();
        return s.eqView(self, .{}, cs);
    }

    pub fn find(self: View, needles: Ctring, from: ?usize, cs: CaseSensitive) ?usize {
        const r: Range = if (from) |f| .{.start=f, .end=self.end} else self.range();
        const ret = self.s.find(needles, r, cs) orelse return null;
        return ret - self.start; // return position relative to this view
    }

    pub fn findAscii(self: View, needles: []const u8, from: ?usize, cs: CaseSensitive) ?usize {
        const r: Range = if (from) |f| .{.start=f, .end=self.end} else self.range();
        const ret = self.s.findAscii(needles, r, cs) orelse return null;
        return ret - self.start;
    }

    pub fn findUtf8(self: View, needles: []const u8, from: ?usize, cs: CaseSensitive) ?usize {
        const r: Range = if (from) |f| .{.start=f, .end=self.end} else self.range();
        const ret = self.s.findUtf8(needles, r, cs) orelse return null;
        return ret - self.start;
    }

    pub fn format(self: *const View, writer: *std.Io.Writer) !void {
        return self._(0).format(writer);
    }

    pub fn _(self: *const View, context: i32) View_ {
        return .{ .v = self, .context = context };
    }

    pub fn isBetween(self: View, lhs: []const u8, rhs: []const u8) ?View {
        if (self.startsWithAscii(lhs) and self.endsWithAscii(rhs)) {
            return self.s.view(self.start + lhs.len, self.end - rhs.len);
        }

        return null;
    }

    pub fn isEmpty(self: View) bool {
        return self.size() == 0;
    }

    pub fn iterator(self: *const View, from: ?usize) CtringIterator {
        return CtringIterator.FromView(self, from);
    }

    pub fn iteratorFromEnd(self: *const View) CtringIterator {
        return CtringIterator.FromView(self, self.end - self.start - 1);
    }

    pub fn lastGrapheme(self: View) ?Grapheme {
        if (self.end - self.start < 1) {
            return null;
        }
        return self.s.at(self.start + self.end - 1);
    }
    
    pub fn lastIndexOf(self: View, needles: Ctring, cs: CaseSensitive) ?usize {
        const ret = self.s.lastIndexOf(needles, self.range(), cs) orelse return null;
        return ret - self.start;
    }

    pub fn lastIndexOfAscii(self: View, needles: []const u8, cs: CaseSensitive) ?usize {
        const ret = self.s.lastIndexOfAscii(needles, self.range(), cs) orelse return null;
        return ret - self.start;
    }

    pub fn lastIndexOfUtf8(self: View, needles: []const u8, cs: CaseSensitive) ?usize {
        const ret = self.s.lastIndexOfUtf8(needles, self.range(), cs) orelse return null;
        return ret - self.start;
    }

    pub fn leftView(self: View, from: usize) View {
        return .{.s = self.s, .start = 0, .end = self.start + from};
    }

    pub fn view(self: View, start: usize, end: usize) View {
        return .{.s = self.s, .start = self.start + start, .end = self.start + end};
    }

    pub fn matchesView(self: View, rhs: View, args: Args) ?usize {
        return self.s.matchesView(rhs, args);
    }

    pub fn mid(self: View, from: usize) View {
        return .{ .s = self.s, .start = from, .end = self.end };
    }

    inline fn range(self: View) Range {
        return .{.start = self.start, .end = self.end};
    }

    pub fn moveBy(self: *View, amount: isize, from: From) void {
        if (from == .Left) {
            var n: isize = @intCast(self.start);
            n += amount;
            self.start = @intCast(n);
        } else {
            var n: isize = @intCast(self.start);
            n += amount;
            self.end = @intCast(n);
        }
    }

    /// parseInt tries to parse this string as an integer of type `T` in base `radix`.
    pub fn parseInt(self: View, comptime T: type, radix: u8) !T {
        var buf = try self.toBytes(str_alloc);
        defer buf.deinit(str_alloc);
        return std.fmt.parseInt(T, buf.items, radix);
    }

    /// parseFloat tries to parse this string as an floating point number of type `T`.
    pub fn parseFloat(self: View, comptime T: type) !T {
        var buf = try self.toBytes(str_alloc);
        defer buf.deinit(str_alloc);
        return std.fmt.parseFloat(T, buf.items);
    }

    pub fn setView(self: *View, start: usize, end: usize) void {
        self.start = start;
        self.end = end;
    }

    pub fn size(self: View) usize {
        return self.end - self.start;
    }

    pub fn split(self: View, sep: Ctring, keep_empty_parts: bool) !ArrayList(View) {
        var arr: ArrayList(View) = .empty;
        errdefer arr.deinit(str_alloc);
        var from_idx: usize = self.start;
        const sep_size = sep.size();
        while (from_idx < self.end) {
            const r: Range = .{.start=from_idx, .end=self.end};
            _ = &r;
            
            if (self.find(sep, from_idx, .yes)) |found_at| {
                // mtl.debug(@src(), "{} from={}, found_at={}", .{r, from_idx, found_at});
                const new_view = self.s.view(from_idx, found_at);
                if (keep_empty_parts or !new_view.isEmpty()) {
                    try arr.append(str_alloc, new_view);
                }
                from_idx = found_at + sep_size;
            } else {
                const new_view = self.s.view(from_idx, self.end);
                try arr.append(str_alloc, new_view);
                break;
            }
        }

        return arr;
    }

    pub fn splitAscii(self: View, sep: []const u8, keep_empty_parts: bool) !ArrayList(View) {
        var arr: ArrayList(View) = .empty;
        errdefer arr.deinit(str_alloc);
        var at_idx: usize = self.start;
        const sep_size = sep.len;
        while (at_idx < self.end) {
            const r: Range = .{.start=at_idx, .end=self.end};
            if (self.s.findAscii(sep, r, .yes)) |idx| {
                const new_view = self.s.view(at_idx, idx);
                const is_empty = (new_view.end - new_view.start == 0);
                if (keep_empty_parts or !is_empty) {
                    try arr.append(str_alloc, new_view);
                }
                at_idx = idx + sep_size;
            } else {
                const new_view = self.s.view(at_idx, self.end);
                try arr.append(str_alloc, new_view);
                break;
            }
        }

        return arr;
    }

    pub fn splitUtf8(self: View, sep: []const u8, keep_empty_parts: bool) !ArrayList(View) {
        var s = try Ctring.New(sep);
        defer s.deinit();
        return self.split(s, keep_empty_parts);
    }

    pub fn splitPairAt(self: View, idx: usize, sep_len: usize) ![2]View {
        const view1 = self.s.view(self.start, self.start + idx);
        const view2 = self.s.view(self.start + idx + sep_len, self.end);
        return .{view1, view2};
    }

    pub fn startsWith(self: View, needles: Ctring, cs: CaseSensitive) bool {
        const r: Range = .{.start = self.start, .end = self.start + needles.size()};
        return self.s.find(needles, r, cs) != null;
    }

    pub fn startsWithAscii(self: View, rhs: []const u8, cs: CaseSensitive) bool {
        const r: Range = .{.start = self.start, .end = self.start + rhs.len};
        return self.s.findAscii(rhs, r, cs) != null;
    }

    pub fn startsWithUtf8(self: View, rhs: []const u8, cs: CaseSensitive) bool {
        var s = Ctring.New(rhs) catch return false;
        defer s.deinit();
        const r: Range = .{.start=self.start, .end=self.start+s.size()};
        return self.s.findUtf8(rhs, r, cs) != null;
    }

    pub fn toBytes(self: View, a: Allocator) !ArrayList(u8) {
        return self.s.toBytes(a, self.range());
    }

    pub fn toOwnedSlice(self: View, a: Allocator) ![]u8 {
        var buf = try self.toBytes(a);
        return buf.toOwnedSlice(a);
    }

    pub fn toString(self: View) !Ctring {
        return try self.s.clone(self.range());
    }

    pub fn trimLeft(self: *View) void {
        var found: usize = 0;
        var iter = self.iterator(null);
        while (iter.next()) |gr| {
            const one_cp = gr.oneCp() orelse break;
            if (std.mem.containsAtLeastScalar(Cp, &CpsToTrim, one_cp, 1)) {
                found += 1;
            } else {
                break;
            }
        }

        if (found > 0) {
            self.start += found;
        }
    }

    pub fn trimRight(self: *View) void {
        if (self.end == self.start) {
            return;
        }
        var found: usize = 0;
        var iter = self.iteratorFromEnd();
        while (iter.prev()) |gr| {
            const c = gr.oneCp() orelse break;
            if (std.mem.containsAtLeastScalar(Cp, &CpsToTrim, c, 1)) {
                found += 1;
            } else {
                break;
            }
        }

        if (found > 0) {
            self.end -= found;
        }
    }

    const View_ = struct {
        context: i32,
        v: *const View,
        pub fn format(self: View_, writer: *std.Io.Writer) !void {
            if (self.v.s.data) |data_| {
                switch (data_.*) {
                    .ascii => |buf| {
                        try printBytes(buf.items[self.v.start..self.v.end], writer, self.context);
                    },
                    .utf8 => |*utf8| {
                        var buf = utf8_to_bytes(str_alloc, utf8, self.v.start, self.v.end) catch return std.Io.Writer.Error.WriteFailed;
                        defer buf.deinit(str_alloc);
                        try printBytes(buf.items, writer, self.context);
                    },
                }
            }
        }
    };
};

const Grapheme_ = struct {
    context: i32,
    gr: *const Grapheme,
    pub fn format(self: Grapheme_, writer: *std.Io.Writer) !void {
        switch (self.gr.data) {
            .ascii => |byte| {
                try printBytes(&.{byte}, writer, self.context);
            },
            .cps => |cps| {
                var buf: ArrayList(u8) = .empty;
                defer buf.deinit(str_alloc);
                var tmp: [4]u8 = undefined;
                for (cps) |cp| {
                    const c: u21 = @intCast(cp);
                    const len = unicode.utf8Encode(c, &tmp) catch return std.Io.Writer.Error.WriteFailed;
                    buf.appendSlice(str_alloc, tmp[0..len]) catch return std.Io.Writer.Error.WriteFailed;
                }
                
                try printBytes(buf.items, writer, self.context);
            },
        }
    }
};

const GrData = union(enum) {
    cps: ConstCpSlice,
    ascii: u8,
};

pub const Grapheme = struct {
    data: GrData = undefined,
    idx: usize = 0,

    pub fn NewCps(idx: usize, cps: ConstCpSlice) Grapheme {
        return .{.idx = idx, .data = GrData{.cps = cps}};
    }

    pub fn NewAscii(idx: usize, ascii: u8) Grapheme {
        return .{.idx = idx, .data = GrData{.ascii = ascii}};
    }

    pub fn eq(self: Grapheme, cp: Cp) bool {
        const my_cp = self.oneCp() orelse return false;
        return my_cp == cp;
    }

    pub fn eqGr(self: Grapheme, input: Grapheme, cs: CaseSensitive) bool {
        switch (self.data) {
            .cps => |cp_arr| {
                switch (input.data) {
                    .cps => |in_cp_arr| {
                        if (cs == .yes) {
                            return std.mem.eql(Cp, cp_arr, in_cp_arr);
                        } else {
                            if (cp_arr.len != in_cp_arr.len) {
                                return false;
                            }
                            for (cp_arr, in_cp_arr) |a, b| {
                                if ((a | 32) != (b | 32)) {
                                    return false;
                                }
                            }
                            return true;
                            // return std.ascii.eqlIgnoreCase(cp_arr, in_cp_arr);
                        }
                    },
                    .ascii => |byte| {
                        if (cp_arr.len != 1) {
                            return false;
                        }

                        const bit: u8 = if (cs == .yes) 0 else 32;
                        return (byte | bit) == (cp_arr[0] | bit);

                        // if (cs == .yes) {
                        //     return cp_arr[0] == byte;
                        // } else {
                        //     return (cp_arr[0] | 32) == (byte | 32);
                        // }
                    }
                }
            },
            .ascii => |byte| {
                switch (input.data) {
                    .cps => |cp_arr| {
                        if (cp_arr.len != 1) {
                            return false;
                        }

                        return cp_arr[0] == byte;
                    },
                    .ascii => |in_byte| {
                        const bit: u8 = if (cs == .yes) 0 else 32;
                        return (byte | bit) == (in_byte | bit);
                    }
                }
            }
        }
    }

    pub fn eqUtf8(self: Grapheme, str: []const u8) bool {
        var gc_iter = Graphemes.iterator(str);
        var graphemes: ArrayList(Cp) = .empty;
        defer graphemes.deinit(str_alloc);
        while (gc_iter.next()) |grapheme_bytes| {
            const bytes = grapheme_bytes.bytes(str);
            var cp_iter = zg_codepoint.Iterator{ .bytes = bytes };
            while (cp_iter.next()) |obj| {
                graphemes.append(str_alloc, obj.code) catch return false;
            }
        }

        switch (self.data) {
            .ascii => |ascii| {
                if (graphemes.items.len > 1) {
                    return false;
                }
                return graphemes.items[0] == ascii;
            },
            .cps => |cps| {
                return std.mem.eql(Cp, cps, graphemes.items);
            },
        }
    }

    pub fn format(self: *const Grapheme, writer: *std.Io.Writer) !void {
        return self._(0).format(writer);
    }

    pub fn _(self: *const Grapheme, context: i32) Grapheme_ {
        return .{ .gr = self, .context = context };
    }

    pub fn getCodepoint(self: Grapheme) ?Cp {
        return self.oneCp();
    }

    pub fn isAscii(self: Grapheme) bool {
        switch (self.data) {
            .ascii => return true,
            else => return false,
        }
    }

    fn isAsciiAWordChar(cp: Cp) bool {
        return (cp >= 'A' and cp <= 'Z') or (cp >= 'a' and cp <= 'z') or
            (cp >= '0' and cp <= '9') or (cp == '_');
    }

    pub fn isWordChar(self: Grapheme, charset: Charset) bool {
        const cp = self.oneCp() orelse return false;
        const ascii_match = isAsciiAWordChar(cp);

        if (charset == .Ascii) {
            return ascii_match;
        }

        return ascii_match or GeneralCategories.isLetter(cp);
    }

    pub fn isDigit(self: Grapheme) bool {
        const cp = self.oneCp() orelse return false;
        return cp >= '0' and cp <= '9';
    }

    pub fn isWhitespace(self: Grapheme) bool {
        const cp = self.oneCp() orelse return false;
        return cp == ' ' or cp == '\t' or cp == '\n' or cp == '\r';
    }

    inline fn oneCp(self: Grapheme) ?Cp {
        switch(self.data) {
            .cps => |cps| {
                if (cps.len == 1) {
                    return cps[0];
                }
            },
            .ascii => |ascii| {
                return ascii;
            },
        }
        return null;
    }

    pub fn toBytes(self: Grapheme, a: Allocator, result: *ArrayList(u8)) !void {
        switch (self.gr.data) {
            .ascii => |byte| {
                try result.append(a, byte);
            },
            .cps => |cps| {
                var tmp: [4]u8 = undefined;
                for (cps) |cp| {
                    const c: u21 = @intCast(cp);
                    const len = try unicode.utf8Encode(c, &tmp);
                    try result.appendSlice(a, tmp[0..len]);
                }
            },
        }
    }
};

inline fn getTime() i128 {
    return std.time.microTimestamp();
}

pub fn addGraphemeCluster(dict: *Dict, gr: []const Cp, count: ?u32) !Cp {
    var iter = dict.hash.iterator();
    const increase_by: u32 = if (count) |n| n else 1;
    while (iter.next()) |entry| {
        const rc = entry.value_ptr.*;
        if (std.mem.eql(Cp, rc.slice, gr)) {
            entry.value_ptr.count += increase_by;
            // mtl.debug(@src(), "slice: {any} count:{}", .{entry.value_ptr.slice, entry.value_ptr.count});
            return entry.key_ptr.*;
        }
    }

    const rc: SliceRC = .{.count = increase_by, .slice = try str_alloc.dupe(Cp, gr)};
    // mtl.debug(@src(), "last_id: {}", .{dict.last_id});
    const id: Cp = @intCast(dict.last_id - 1);
    dict.last_id = id;
    try dict.hash.put(id, rc);
       
    return id;
}

const Utf8 = struct {
    arr: ArrayList(Cp) = .empty,
    dict: ?*Dict = null,

    fn New(input: []const u8) !Utf8 {
        var gc_iter = Graphemes.iterator(input);
        var grapheme: ArrayList(Cp) = .empty;
        defer grapheme.deinit(str_alloc);
        var utf8: Utf8 = .{};
        try utf8.arr.ensureTotalCapacity(str_alloc, input.len * 2);

        while (gc_iter.next()) |grapheme_bytes| {
            const bytes = grapheme_bytes.bytes(input);
            var cp_iter = zg_codepoint.Iterator{ .bytes = bytes };
            grapheme.clearRetainingCapacity();
            while (cp_iter.next()) |obj| {
                try grapheme.append(str_alloc, obj.code);
            }

            if (grapheme.items.len == 1) {
                try utf8.arr.append(str_alloc, grapheme.items[0]);
            } else if (grapheme.items.len > 1) {
                const dict: *Dict = try utf8.dictMut();
                const id = try addGraphemeCluster(dict, grapheme.items, null);
                try utf8.arr.append(str_alloc, id);
            } else {
                mtl.trace(@src());
            }
        }

        return utf8;
    }

    inline fn dictMut(self: *Utf8) !*Dict {
        if (self.dict) |d| {
            return d;
        }
        const d = try str_alloc.create(Dict);
        d.hash = .init(str_alloc);
        d.last_id = -1;
        self.dict = d;
        return d;
    }

    pub fn addAscii(self: *Utf8, arr: []const u8) !void {
        const slice = try self.arr.addManyAsSlice(str_alloc, arr.len);
        for (slice, arr) |*a, b| {
            a.* = b;
        }
    }

    pub fn addGrapheme(self: *Utf8, g: Grapheme) !void {
        switch (g.data) {
            .ascii => |byte| {
                try self.arr.append(str_alloc, byte);
            },
            .cps => |cps| {
                if (cps.len == 1) {
                    try self.arr.append(str_alloc, cps[0]);
                } else {
                    const dict: *Dict = try self.dictMut();
                    const id = try addGraphemeCluster(dict, cps, null);
                    try self.arr.append(str_alloc, id);
                }
            }
        }
    }

    pub fn addUtf(self: *Utf8, rhs: *const Utf8) !void {
        const offset: usize = self.arr.items.len;
        try self.arr.appendSlice(str_alloc, rhs.arr.items);

        const rdict = rhs.dict orelse return;
        for (self.arr.items[offset..]) |*cp| {
            if (cp.* < 0) {
                const gr = rdict.hash.get(cp.*) orelse unreachable;
                const dict: *Dict = try self.dictMut();
                const new_id = try addGraphemeCluster(dict, gr.slice, null);
                cp.* = new_id;
            }
        }
    }

    pub fn clear(self: *Utf8, retain: RetainCapacity) void {
        if (retain == .yes) {
            self.arr.clearRetainingCapacity();
        } else {
            self.arr.clearAndFree(str_alloc);
        }

        if (self.dict) |d| {
            var iter = d.hash.iterator();
            while (iter.next()) |entry| {
                const rc: *const SliceRC = entry.value_ptr;
                str_alloc.free(rc.slice);
            }

            if (retain == .yes) {
                d.hash.clearRetainingCapacity();
            } else {
                d.hash.clearAndFree();
            }
            
            d.last_id = -1;
        }
    }

    pub fn clone(self: Utf8, range: Range) !Utf8 {
        const end = if (range.end == 0) self.arr.items.len else range.end;
        var utf: Utf8 = .{};
        const slice_to_copy = self.arr.items[range.start..end];
        try utf.arr.ensureUnusedCapacity(str_alloc, slice_to_copy.len * 3);
        for (slice_to_copy) |cp| {
            if (cp >= 0) {
                try utf.arr.append(str_alloc, cp);
            } else {
                const source_dict: *Dict = self.dict orelse return error.Other;
                const rc = source_dict.hash.get(cp) orelse return error.Other;
                const id = try addGraphemeCluster(try utf.dictMut(), rc.slice, rc.count);
                try utf.arr.append(str_alloc, id);
            }
        }

        return utf;
    }

    pub fn deinit(self: *Utf8) void {
        self.arr.deinit(str_alloc);
        if (self.dict) |dict_| {
            var iter = dict_.hash.iterator();
            while (iter.next()) |entry| {
                const rc: *const SliceRC = entry.value_ptr;
                str_alloc.free(rc.slice);
            }

            dict_.hash.deinit();
            str_alloc.destroy(dict_);
        }
    }

    pub fn findAscii(self: Utf8, needles: []const u8, range: Range, cs: CaseSensitive) ?usize {
        if (cs == .no) {
            unreachable;
        }
        const haystack = self.arr.items[range.start..range.end];
        for (0..haystack.len) |i| {
            if (needles.len > haystack[i..].len) {
                return null;
            }
            
            var equals = true;
            for (haystack[i..i + needles.len], needles) |cp, b| {
                if (cp != b) {
                    equals = false;
                    break;
                }
            }

            if (equals) {
                return i + range.start;
            }
        }

        return null;
    }

    pub fn find(self: Utf8, needles_utf: Utf8, source_range: Range, needle_range: ?Range, cs: CaseSensitive) ?usize {
        const haystack = self.arr.items[source_range.start..source_range.end];
        var n_start: usize = 0;
        var n_end: usize = needles_utf.arr.items.len;
        if (needle_range) |r| {
            n_start = r.start;
            n_end = r.end;
        }
        const needles = needles_utf.arr.items[n_start..n_end];
        
        for (0..haystack.len) |i| {
            if (needles.len > haystack[i..].len) {
                return null;
            }
            
            var equals = true;
            for (haystack[i..i+needles.len], needles) |cp, rcp| {
                if (cp < 0 or rcp < 0) {
                    if (cp >= 0 or rcp >= 0) {
                        equals = false;
                        break;
                    }
                    const dict = self.dict orelse return null;
                    const rdict = needles_utf.dict orelse return null;
                    const rc1 = dict.hash.get(cp) orelse return null;
                    const rc2 = rdict.hash.get(rcp) orelse return null;
                    if (!std.mem.eql(Cp, rc1.slice, rc2.slice)) {
                        equals = false;
                        break;
                    }
                } else {
                    if (cs == .yes) {
                        if (cp != rcp) {
                            equals = false;
                            break;
                        }
                    } else {
                        const a: u21 = @truncate(@as(u22, @bitCast(cp)));
                        const b: u21 = @truncate(@as(u22, @bitCast(rcp)));
                        equals = (toLowerCp(a) == toLowerCp(b));
                        if (!equals) {
                            break;
                        }
                    }
                }
            }

            if (equals) {
                return i + source_range.start;
            }
        }

        return null;
    }

    pub fn getGrapheme(self: *Utf8, idx: usize) ?Grapheme {
        if (idx >= self.arr.items.len) {
            return null;
        }
        const id = self.arr.items[idx];
        if (id >= 0) {
            return .NewCps(idx, self.arr.items[idx..idx+1]);
        }
        var dict = self.dict orelse return null;
        const rc = dict.hash.get(id) orelse return null;
        return .NewCps(idx, rc.slice);
    }

    fn removeFromDict(self: *Utf8, start: usize, end: usize) !void {
        const dict: *Dict = try self.dictMut();

        for (self.arr.items[start..end]) |cp| {
            if (cp >= 0) {
                continue;
            }
            const rc: *SliceRC = dict.hash.getPtr(cp) orelse return error.NotFound;
            if (rc.count == 1) {
                str_alloc.free(rc.slice);
                _ = dict.hash.remove(cp);
            } else {
                rc.count -= 1;
            }
        }
    }

    fn replaceAscii(self: *Utf8, input: []const u8, start: usize, end: usize) !void {
        var slice: CpSlice = &.{};
        if (input.len > 0) {
            slice = try str_alloc.alloc(Cp, input.len);
            for (slice, input) |*c, d| {
                c.* = d;
            }
        }

        try self.removeFromDict(start, end);
        try self.arr.replaceRange(str_alloc, start, end-start, slice);
        if (input.len > 0) {
            str_alloc.free(slice);
        }
    }

    fn replaceWith(self: *Utf8, utf: Utf8, start: usize, end: usize) !void {
        try self.removeFromDict(start, end);
        try self.arr.replaceRange(str_alloc, start, end - start, utf.arr.items);
        const rdict: *const Dict = utf.dict orelse return;
        const dest_dict: *Dict = try self.dictMut();
        
        const OldNew = struct {
            old: Cp,
            new: Cp,
        };
        var pairs: ArrayList(OldNew) = .empty;
        defer pairs.deinit(str_alloc);
        var iter = rdict.hash.iterator();
        while (iter.next()) |entry| {
            const old_id = entry.key_ptr.*;
            const rc = entry.value_ptr.*;
            const new_id = try addGraphemeCluster(dest_dict, rc.slice, rc.count);
            try pairs.append(str_alloc, .{.old=old_id, .new=new_id});
        }

        for (self.arr.items[start..start+utf.arr.items.len]) |*cp| {
            if (cp.* >= 0) {
                continue;
            }

            for (pairs.items) |pair| {
                if (pair.old == cp.*) {
                    cp.* = pair.new;
                    break;
                }
            }
        }
    }

    fn replaceUtf8(self: *Utf8, input: []const u8, start: usize, end: usize) !void {
        var utf = try Utf8.New(input);
        defer utf.deinit();
        try self.replaceWith(utf, start, end);
    }
};

const Ctring_ = struct {
    context: i32,
    s: *const Ctring,
    pub fn format(self: Ctring_, writer: *std.Io.Writer) !void {
        if (self.s.data) |data| {
            switch (data.*) {
                .ascii => |buf| {
                    try printBytes(buf.items, writer, self.context);
                },
                .utf8 => |*utf8| {
                    var buf = utf8_to_bytes(str_alloc, utf8, 0, utf8.arr.items.len) catch return std.Io.Writer.Error.WriteFailed;
                    defer buf.deinit(str_alloc);
                    try printBytes(buf.items, writer, self.context);
                },
            }
        }
    }
};

const Data = union(enum) {
    utf8: Utf8,
    ascii: ArrayList(u8),
};

data: ?*Data = null,
var str_alloc: Allocator = std.heap.page_allocator;

pub fn Init(a: Allocator) void {
    Ctring.str_alloc = a;
}

pub fn Ascii(ascii: []const u8) !Ctring {
    var arr: std.ArrayList(u8) = .empty;
    try arr.appendSlice(str_alloc, ascii);
    const data_ptr = try str_alloc.create(Data);
    data_ptr.* = Data {.ascii = arr};

    return Ctring {.data = data_ptr};
}

pub fn New(input: []const u8) !Ctring {
    const data = try str_alloc.create(Data);
    data.* = Data {.utf8 = try Utf8.New(input)};
    return Ctring {.data = data};
}

pub fn Number(buf: []u8, comptime fmt_str: []const u8, num: anytype) !Ctring {
    // Usage:
    // const n: isize = 27;
    // var buf: [256]u8 = undefined;
    // var s = try Ctring.Number(n, "{d}", &buf);
    // defer s.deinit();

    const ascii_buf = try std.fmt.bufPrint(buf, fmt_str, .{num});
    return Ctring.Ascii(ascii_buf);
}

pub fn Empty() Ctring {
    return Ctring{};
}

pub fn deinit(self: Ctring) void {
    if (self.data) |data| {
        switch (data.*) {
            .ascii => |*arr| arr.deinit(str_alloc),
            .utf8 => |*utf8| utf8.deinit(),
        }

        str_alloc.destroy(data);
    }
}

pub fn beforeLast(self: Ctring) ?usize {
    const sz = self.size();
    return if (sz == 0) null else sz - 1;
}

pub fn clear(self: *Ctring, retain: RetainCapacity) void {
    if (self.data) |data| {
        switch (data.*) {
            .ascii => |*arr| {
                if (retain == .yes) {
                    arr.clearRetainingCapacity();
                } else {
                    arr.clearAndFree(str_alloc);
                }
            },
            .utf8 => |*utf8| utf8.clear(retain),
        }
    }
}

pub fn add(self: *Ctring, rhs: Ctring) !void {
    const rdata = rhs.data orelse return;
    if (!rhs.isAscii() and self.isAscii()) {
        try self.switchToUtf();
    }
    const data = try self.dataMut();
    switch (data.*) {
        .utf8 => |*utf8| {
            switch (rdata.*) {
                .utf8 => |*rutf8| {
                    try utf8.addUtf(rutf8);
                },
                .ascii => |*rascii| {
                    try utf8.addAscii(rascii.items);
                }
            }
        },
        .ascii => |*ascii| {
            switch (rdata.*) {
                .ascii => |*rascii| {
                    try ascii.appendSlice(str_alloc, rascii.items);
                },
                else => unreachable,
            }
        }
    }
}

pub fn Add(self: Ctring, rhs: Ctring) !Ctring {
    var s = try self.clone(.{});
    try s.add(rhs);
    return s;
}

pub fn addAscii(self: *Ctring, rhs: []const u8) !void {
    const data = try self.dataMut();
    switch (data.*) {
        .utf8 => |*utf| {
            try utf.addAscii(rhs);
        },
        .ascii => |*ascii| {
            try ascii.appendSlice(str_alloc, rhs);
        }
    }
}

pub fn AddAscii(self: Ctring, rhs: []const u8) !Ctring {
    var s = try self.clone(.{});
    try s.addAscii(rhs);
    return s;
}

pub fn addChar(self: *Ctring, c: Cp) !void {
    const data = try self.dataMut();
    if (c > 127 and self.isAscii()) {
        try self.switchToUtf();
    }
    switch (data.*) {
        .utf8 => |*utf| {
            try utf.arr.append(str_alloc, c);
        },
        .ascii => |*ascii| {
            const b: u8 = @intCast(c);
            try ascii.append(str_alloc, b);
        }
    }
}

pub fn addGrapheme(self: *Ctring, g: Grapheme) !void {
    if (!g.isAscii() and self.isAscii()) {
        try self.switchToUtf();
    }

    const data = try self.dataMut();
    switch (data.*) {
        .utf8 => |*utf| {
            try utf.addGrapheme(g);
        },
        .ascii => |*ascii| {
            const cp: u8 = @intCast(g.oneCp() orelse return error.Other);
            try ascii.append(str_alloc, cp);
        }
    }
}

pub fn addUtf8(self: *Ctring, rhs: []const u8) !void {
    var s = try Ctring.New(rhs);
    defer s.deinit();
    return self.add(s);
}

pub fn AddUtf8(self: Ctring, rhs: []const u8) !Ctring {
    var s = try self.clone(.{});
    try s.addUtf8(rhs);
    return s;
}

pub fn addView(self: *Ctring, v: View) !void {
    var s = try v.toString();
    defer s.deinit();
    try self.add(s);
}

pub inline fn afterLast(self: Ctring) usize {
    return self.size();
}

pub fn asView(self: *const Ctring) View {
    return self.view(0, self.size());
}

pub fn at(self: Ctring, index: usize) ?Grapheme {
    const data = self.data orelse return null;
    switch (data.*) {
        .ascii => |*arr| {
            if (index < arr.items.len) {
                return .NewAscii(index, arr.items[index]);
            }
        },
        .utf8 => |*utf8| {
            return utf8.getGrapheme(index);
        }
    }

    return null;
}

pub fn betweenIndices(self: Ctring, start: usize, end: usize) !Ctring {
    return self.clone(.{.start = start, .end = end});
}

const ChangeCase = enum(u8) {
    toLower,
    toUpper
};

pub fn changeCase(self: *Ctring, change: ChangeCase) void {
    const data = self.data orelse return;
    switch (data.*) {
        .ascii => |*ascii| {
            for (ascii.items) |*byte| {
                const case_byte = @as(u8, 32);
                if (change == .toLower) {
                    byte.* |= case_byte;
                } else {
                    byte.* &= ~case_byte;
                }
            }
        },
        .utf8 => |*utf| {
            for (utf.arr.items) |*cp| {
                if (cp.* >= 0) {
                    const n: u21 = @intCast(cp.*);
                    cp.* = LetterCasing.toLower(n);
                }
            }

            if (utf.dict) |dict_|{
                var iter = dict_.hash.iterator();
                while (iter.next()) |entry| {
                    var rc = entry.value_ptr.*;
                    for (0..rc.slice.len) |i| {
                        const n: u21 = @intCast(rc.slice[i]);
                        var new_case: u21 = undefined;
                        if (change == .toLower) {
                            new_case = LetterCasing.toLower(n);
                        } else {
                            new_case = LetterCasing.toUpper(n);
                        }
                        rc.slice[i] = new_case;
                    }
                }
            }
        }
    }
}

pub fn changeToAsciiExtension(self: *Ctring, ext: []const u8) !void {
    // Simple implementation, for now doesn't account for .tar.* types of extensions
    if (self.lastIndexOfAscii(".", .{}, .yes)) |idx| {
        self.dropRight(idx);
    }

    try self.addAscii(ext);
}

pub fn clone(self: Ctring, range: Range) !Ctring {
    const end = if (range.end == 0) self.afterLast() else range.end;
    const data = self.data orelse return error.Other;
    const r: Range = .{.start=range.start, .end=end};
    switch (data.*) {
        .ascii => |*ascii| {
            return Ctring.Ascii(ascii.items[r.start..r.end]);
        },
        .utf8 => |*utf| {
            const rdata = try str_alloc.create(Data);
            rdata.* = Data {.utf8 = try utf.clone(r)};
            return Ctring {.data = rdata};
        }
    }
}

inline fn dataMut(self: *Ctring) !*Data {
    if (self.data) |d| {
        return d;
    }

    const data = try str_alloc.create(Data);
    data.* = Data {.utf8 = .{}};
    self.data = data;
    return data;
}

pub fn codepointCount(self: Ctring) usize {
    const data = self.data orelse return 0;
    var count: usize = 0;
    switch (data.*) {
        .ascii => |*ascii| return ascii.items.len,
        .utf8 => |*utf8| {
            for (utf8.arr.items) |cp| {
                if (cp >= 0) {
                    count += 1;
                } else {
                    if (utf8.dict) |d| {
                        if (d.hash.get(cp)) |rc| {
                            count += rc.slice.len;
                        }
                    }
                }
            }
        }
    }

    return count;
}

pub fn complexGraphemeCount(self: Ctring) usize {
    const data = self.data orelse return 0;
    switch (data.*) {
        .utf8 => |*utf8| {
            var count: usize = 0;
            for (utf8.arr.items) |cp| {
                if (cp < 0) {
                    count += 1;
                }
            }

            return count;
        },
        else => {},
    }

    return 0;
}

pub fn dictSize(self: Ctring) usize {
    if (self.data) |data_| {
        switch (data_.*) {
            .utf8 => |*utf8| {
                if (utf8.dict) |dict_| {
                    return dict_.hash.count();
                }
            },
            else => {},
        }
    }

    return 0;
}

pub fn dropRight(self: *Ctring, from: usize) void {
    const data = self.data orelse return;
    switch (data.*) {
        .ascii => |*ascii| {
            ascii.shrinkRetainingCapacity(from);
        },
        .utf8 => |*utf| {
            utf.arr.shrinkRetainingCapacity(from);
        }
    }
}

pub fn endsWith(self: Ctring, rhs: Ctring, cs: CaseSensitive) bool {
    const rsz = rhs.size();
    const sz = self.size();
    if (rsz > sz) {
        return false;
    }
    return self.find(rhs, .{.start=sz-rsz, .end=sz}, cs) != null;
}

pub fn endsWithAscii(self: Ctring, rhs: []const u8, cs: CaseSensitive) bool {
    const sz = self.size();
    return self.findAscii(rhs, .{.start=sz - rhs.len, .end=sz}, cs) != null;
}

pub fn endsWithUtf8(self: Ctring, rhs: []const u8, cs: CaseSensitive) bool {
    var s = Ctring.New(rhs) catch return false;
    defer s.deinit();
    return self.endsWith(s, cs);
}

pub fn eq(self: Ctring, rhs: Ctring, range: Range, cs: CaseSensitive) bool {
    const end = if (range.end == 0) self.afterLast() else range.end;
    const count = end - range.start;
    if (count != rhs.size() or count > self.size()) {
        return false;
    }

    return self.find(rhs, .{.start = range.start, .end=end}, cs) != null;
}

pub fn eqAscii(self: Ctring, rhs: []const u8, range: Range, cs: CaseSensitive) bool {
    const start = range.start;
    const end = if (range.end == 0) self.afterLast() else range.end;
    const count = end - start;
    if (count != rhs.len or count > self.size()) {
        return false;
    }

    const data = self.data orelse return false;
    switch (data.*) {
        .ascii => |ascii| {
            const slice = ascii.items[start..end];

            if (cs == .yes) {
                return std.mem.eql(u8, slice, rhs);
            } else {
                return std.ascii.eqlIgnoreCase(slice, rhs);
            }
        },
        .utf8 => |utf| {
            return utf.findAscii(rhs, .{.start=start, .end=end}, cs) != null;
        }
    }
}

pub fn eqUtf8(self: Ctring, rhs: []const u8, range: Range, cs: CaseSensitive) bool {
    const e = self.isEmpty();
    if (e or rhs.len == 0) {
        return e == (rhs.len == 0);
    }

    var s = Ctring.New(rhs) catch return false;
    defer s.deinit();
    
    return self.eq(s, range, cs);
}

pub fn eqView(self: Ctring, rhs: View, r: Range, cs: CaseSensitive) bool {
    const sz1 = self.size();
    const sz2 = rhs.size();
    if (sz1 != sz2) {
        return false;
    }
    
    if (sz1 == 0 and sz2 == 0) {
        return true;
    }

    return self.findView(rhs, r, cs) != null;
}

fn findUtfInAscii(heap_slice: []const u8, utf: Utf8, utf_range: Range, cs: CaseSensitive) ?usize {
    const end = if (utf_range.end == 0) utf.arr.items.len else utf_range.end;
    const utf_slice = utf.arr.items[utf_range.start..end];
    const needles_len = utf_slice.len;
    for (0..heap_slice.len) |i| {
        if (needles_len > heap_slice[i..].len) {
            // mtl.debug(@src(), "{s} vs {any}, utf.arr.len:{}",
            // .{heap_slice[i..], utf_slice, utf.arr.items.len});
            return null;
        }

        var equals = true;
        for (heap_slice[i..i + needles_len], utf_slice) |a, b| {
            if (b < 0) {
                equals = false;
            } else if (cs == .yes) {
                equals = (a == b);
            } else {
                const b_u21: u21 = @truncate(@as(u22, @bitCast(b)));
                equals = (toLowerCp(a) == toLowerCp(b_u21));
            }
            if (!equals) {
                break;
            }
        }

        if (equals) {
            return i;
        }
    }

    mtl.trace(@src());
    return null;
}

pub fn find(self: Ctring, needle: Ctring, range: Range, cs: CaseSensitive) ?usize {
    const data = self.data orelse return null;
    const rdata = needle.data orelse return null;
    const start = range.start;
    const end = if (range.end == 0) self.size() else range.end;
    if (end - start < needle.size()) {
        return null;
    }
    switch (data.*) {
        .ascii => |ascii| {
            switch (rdata.*) {
                .ascii => |rascii| {
                    if (cs == .yes) {
                        if (std.mem.indexOf(u8, ascii.items[start..end], rascii.items)) |pos| {
                            return start + pos;
                        }
                    } else {
                        if (std.ascii.findIgnoreCase(ascii.items[start..end], rascii.items)) |pos| {
                            return start + pos;
                        }
                    }
                },
                .utf8 => |rutf| {
                    if (findUtfInAscii(ascii.items[start..end], rutf, .{}, cs)) |pos| {
                        return start + pos;
                    }
                }
            }
        },
        .utf8 => |utf| {
            switch (rdata.*) {
                .ascii => |rascii| {
                    const r = Range {.start = start, .end = end};
                    // mtl.debug(@src(), "{}", .{r});
                    if (utf.findAscii(rascii.items, r, cs)) |pos| {
                        return pos;
                    }
                },
                .utf8 => |rutf| {
                    const r: Range = .{.start = start, .end = end};
                    return utf.find(rutf, r, null, cs);
                }
            }
        }
    }

    return null;
}

pub fn findAscii(self: Ctring, needles:[]const u8, range: Range, cs: CaseSensitive) ?usize {
    const data = self.data orelse return null;
    const start = range.start;
    const str_len = self.size();
    const end = if (range.end == 0) str_len else range.end;
    if (end - start < needles.len or end > str_len) {
        return null;
    }

    switch (data.*) {
        .ascii => |ascii| {
            if (cs == .yes) {
                if (std.mem.indexOf(u8, ascii.items[start..end], needles)) |pos| {
                    return start + pos;
                }
            } else {
                if (std.ascii.findIgnoreCase(ascii.items[start..end], needles)) |pos| {
                    return start + pos;
                }
            }
        },
        .utf8 => |utf| {
            const real_range = Range {.start = start, .end = end};
            return utf.findAscii(needles, real_range, cs);
        }
    }

    return null;
}

pub fn findUtf8(self: Ctring, needles:[]const u8, range: Range, cs: CaseSensitive) ?usize {
    var s = Ctring.New(needles) catch return null;
    defer s.deinit();
    return self.find(s, range, cs);
}

pub fn findView(self: Ctring, needle: View, range: Range, cs: CaseSensitive) ?usize {
    const data = self.data orelse return null;
    const rdata = needle.s.data orelse return null;
    const start = range.start;
    const end = if (range.end == 0) self.afterLast() else range.end;
    switch (data.*) {
        .ascii => |ascii| {
            switch (rdata.*) {
                .ascii => |rascii| {
                    const slice = rascii.items[needle.start..needle.end];
                    if (cs == .yes) {
                        return std.mem.indexOf(u8, ascii.items[start..end], slice);
                    } else {
                        return std.ascii.findIgnoreCase(ascii.items[start..end], slice);
                    }
                },
                .utf8 => |rutf| {
                    const r: Range = .{.start=needle.start, .end=needle.end};
                    return findUtfInAscii(ascii.items[start..end], rutf, r, cs);
                }
            }
        },
        .utf8 => |utf| {
            switch (rdata.*) {
                .ascii => |rascii| {
                    const slice = rascii.items[needle.start..needle.end];
                    const heap_range = Range {.start = start, .end = end};
                    return utf.findAscii(slice, heap_range, cs);
                },
                .utf8 => |rutf| {
                    const source_range: Range = .{.start = start, .end = end};
                    return utf.find(rutf, source_range, needle.range(), cs);
                }
            }
        }
    }

    return null;
}

pub fn indexOfAscii(self: Ctring, input: []const u8, args: Args) ?usize {
    return self.findAscii(input, .{.start = args.from, .end = self.size()}, args.cs);
}

inline fn isAscii(self: Ctring) bool {
    if (self.data) |data_| {
        switch (data_.*) {
            .ascii => return true,
            else => {},
        }
    }

    return false;
}

pub fn isEmpty(self: Ctring) bool {
    return self.size() == 0;
}

pub fn iterator(self: *Ctring, from: ?usize) CtringIterator {
    return CtringIterator.New(self, from);
}

pub fn iteratorFrom(self: *const Ctring, from: usize) CtringIterator {
    return CtringIterator.New(self, from);
}

pub fn iteratorFromEnd(self: *const Ctring) CtringIterator {
    return self.iteratorFrom(self.beforeLast());
}

pub fn last(self: Ctring) usize {
    const sz = self.size();
    return if (sz == 0) 0 else sz - 1;
}

pub fn lastIndexOf(self: Ctring, needles: Ctring, range: Range, cs: CaseSensitive) ?usize {
    const sz = self.size();
    const end = if (range.end == 0) sz else range.end;
    const rsz = needles.size();
    if (end == 0 or rsz == 0 or rsz > end) {
        return null;
    }

    const data = self.data orelse unreachable;
    const rdata = needles.data orelse unreachable;
    var pos: usize = end - rsz + 1;
    switch (data.*) {
        .ascii => |ascii| {
            switch (rdata.*) {
                .ascii => |rascii| {
                    const slice2 = rascii.items[0..];
                    while (pos > 0) {
                        pos -= 1;
                        const slice1 = ascii.items[pos..pos+rsz];
                        if (cs == .yes) {
                            if (std.mem.eql(u8, slice1, slice2)) {
                                return pos;
                            }
                        } else {
                            if (std.ascii.eqlIgnoreCase(slice1, slice2)) {
                                return pos;
                            }
                        }
                    }
                    return null;
                },
                .utf8 => |rutf| {
                    const rutf_range: Range = .{.start = 0, .end=rsz};
                    while (pos > 0) {
                        pos -= 1;
                        const slice1 = ascii.items[pos..pos+rsz];
                        if (rutf.findAscii(slice1, rutf_range, cs)) |_| {
                            return pos;
                        }
                    }
                }
            }
        },
        .utf8 => |utf| {
            switch (rdata.*) {
                .ascii => |rascii| {
                    const rslice = rascii.items[0..];
                    while (pos > 0) {
                        pos -= 1;
                        const r: Range = .{.start=pos, .end=pos+rsz};
                        if (utf.findAscii(rslice, r, cs)) |_| {
                            return pos;
                        }
                    }
                },
                .utf8 => |rutf| {
                    while (pos > 0) {
                        pos -= 1;
                        const r: Range = .{.start=pos, .end=pos+rsz};
                        if (utf.find(rutf, r, null, cs)) |_| {
                            return pos;
                        }
                    }
                }
            }
        }
    }

    return null;
}

pub fn lastIndexOfAscii(self: Ctring, needles: []const u8, range: Range, cs: CaseSensitive) ?usize {
    const sz = self.size();
    const end = if (range.end == 0) sz else range.end;
    const rsz = needles.len;
    if (end == 0 or rsz == 0 or rsz > end) {
        return null;
    }

    const data = self.data orelse unreachable;
    var pos: usize = end - needles.len + 1;
    switch (data.*) {
        .ascii => |ascii| {
            while (pos > 0) {
                pos -= 1;
                const slice = ascii.items[pos..pos+rsz];
                if (cs == .yes) {
                    if (std.mem.eql(u8, slice, needles)) {
                        return pos;
                    }
                } else {
                    if (std.ascii.eqlIgnoreCase(slice, needles)) {
                        return pos;
                    }
                }
            }
        },
        .utf8 => |utf| {
            while (pos > 0) {
                pos -= 1;
                const r: Range = .{.start=pos, .end=pos+rsz};
                if (utf.findAscii(needles, r, cs)) |_| {
                    return pos;
                }
            }
        }
    }

    return null;
}

pub fn lastIndexOfUtf8(self: Ctring, needles: []const u8, range: Range, cs: CaseSensitive) ?usize {
    var s = Ctring.New(needles) catch return null;
    defer s.deinit();
    return self.lastIndexOf(s, range, cs);
}

pub fn matchesAscii(self: Ctring, input: []const u8, args: Args) ?usize {
    const r = Range {.start = args.from, .end = self.size()};
    if (self.eqAscii(input, r, args.cs)) {
        return args.from + input.len;
    } else {
        return null;
    }
}

pub fn matchesView(self: Ctring, input: View, args: Args) ?usize {
    const r = Range {.start = args.from, .end = args.from + input.size()};
    if (self.eqView(input, r, args.cs)) {
        return args.from + input.size();
    } else {
        return null;
    }
}

pub fn midIndex(self: Ctring, from_index: usize) !Ctring {
    return self.clone(.{.start = from_index});
}

pub fn next(self: *const Ctring, idx: usize) ?Grapheme {
    return self.at(idx + 1);
}

/// parseInt tries to parse this string as an integer of type `T` in base `radix`.
pub fn parseInt(self: Ctring, comptime T: type, radix: u8) !T {
    var buf = try self.toBytes(str_alloc, .{});
    defer buf.deinit(str_alloc);
    return std.fmt.parseInt(T, buf.items, radix);
}

/// parseFloat tries to parse this string as an floating point number of type `T`.
pub fn parseFloat(self: Ctring, comptime T: type) !T {
    var buf = try self.toUtf8(str_alloc);
    defer buf.deinit(str_alloc);
    return std.fmt.parseFloat(T, buf.items);
}

pub fn prev(self: *const Ctring, idx: usize) ?Grapheme {
    if (idx == 0) {
        return null;
    }

    return self.at(idx - 1);
}

pub fn printStats(self: Ctring, src: std.builtin.SourceLocation) void {
    const used_memory = self.usedMemory();
    const used_mem: f128 = @floatFromInt(used_memory);
    const gr_count: f128 = @floatFromInt(self.size());
    const bytes_per_grapheme = used_mem / gr_count;
    
    const max: usize = @min(36, self.size());
    var grapheme: ArrayList(Cp) = .empty;
    defer grapheme.deinit(str_alloc);

    if (self.size() <= max) {
        mtl.debug(src, "{f} [STATS]:", .{self._(2)});
    }

    std.debug.print("Graphemes:{}(complex:{}) cps:{} dict.count:{} memory:{} bytes_per_gr:{d:.2}\n",
        .{self.size(), self.complexGraphemeCount(), self.codepointCount(), self.dictSize(), used_memory, bytes_per_grapheme});
    
    std.debug.print("[", .{});
    for (0..max) |i| {
        const gr = self.at(i) orelse break;
        switch (gr.data) {
            .cps => |cps| {
                grapheme.appendSlice(str_alloc, cps) catch return;
            },
            .ascii => |byte| {
                grapheme.append(str_alloc, byte) catch return;
            }
        }
        std.debug.print("{}=", .{i});
        for (grapheme.items, 0..) |cp, n| {
            std.debug.print("{X}", .{cp});
            if (n < grapheme.items.len - 1) {
                std.debug.print("_", .{});
            }
        }
        
        std.debug.print("{f} ", .{gr._(2)});
        grapheme.clearRetainingCapacity();
        if (i < max - 1) {
            std.debug.print(" ", .{});
        }
    }

    std.debug.print("]\n", .{});
}

pub fn replace(self: *Ctring, input: Ctring, start: usize, end: usize) !void {
    const rdata = input.data orelse return;

    switch (rdata.*) {
        .ascii => |*ascii| {
            try self.replaceAscii(ascii.items, start, end);
        },
        .utf8 => |rutf| {
            if (self.isAscii()) {
                try self.switchToUtf();
            }
            const data = self.data orelse return;
            switch (data.*) {
                .ascii => {
                    unreachable;
                },
                .utf8 => |*utf| {
                    try utf.replaceWith(rutf, start, end);
                }
            }
        }
    }
}

pub fn replaceAscii(self: *Ctring, input: []const u8, start: usize, end: usize) !void {
    const data = self.data orelse return;

    switch (data.*) {
        .ascii => |*ascii| {
            try ascii.replaceRange(str_alloc, start, end-start, input);
        },
        .utf8 => |*utf| {
            try utf.replaceAscii(input, start, end);
        }
    }
}

pub fn replaceUtf8(self: *Ctring, input: []const u8, start: usize, end: usize) !void {
    const data = self.data orelse return;
    if (self.isAscii()) {
        try self.switchToUtf();
    }

    switch (data.*) {
        .ascii => |*ascii| {
            _ = ascii;
            unreachable;
        },
        .utf8 => |*utf| {
            try utf.replaceUtf8(input, start, end);
        }
    }
}

pub fn size(self: Ctring) usize {
    var count: usize = 0;
    if (self.data) |data_| {
        count = switch (data_.*) {
            .utf8 => |*utf8| utf8.arr.items.len,
            .ascii => |arr| arr.items.len,
        };
    }
    
    return count;
}

fn switchToUtf(self: *Ctring) !void {
    const data = try self.dataMut();
    var utf8: Utf8 = .{};
    switch (data.*) {
        .ascii => |*ascii| {
            try utf8.addAscii(ascii.items);
            ascii.deinit(str_alloc);
        },
        .utf8 => return,
    }

    data.* = Data {.utf8 = utf8};
}

pub fn startsWith(self: Ctring, needles: Ctring, cs: CaseSensitive) bool {
    if (needles.size() > self.size()) {
        return false;
    }

    return self.find(needles, .{.start=0, .end=needles.size()}, cs) != null;
}

pub fn startsWithAscii(self: Ctring, needles: []const u8, cs: CaseSensitive) bool {
    if (needles.len > self.size()) {
        return false;
    }

    return self.findAscii(needles, .{.start=0, .end=needles.len}, cs) != null;
}

pub fn startsWithUtf8(self: Ctring, needles: []const u8, cs: CaseSensitive) bool {
    var s = Ctring.New(needles) catch return false;
    defer s.deinit();

    return self.find(s, .{.start=0, .end=s.size()}, cs) != null;
}

pub fn toBytes(self: Ctring, a: Allocator, range: Range) !ArrayList(u8) {
    const data = self.data orelse return error.Other;
    switch (data.*) {
        .ascii => |*ascii| {
            const end = if (range.end == 0) ascii.items.len else range.end;
            var ret: ArrayList(u8) = .empty;
            try ret.appendSlice(str_alloc, ascii.items[range.start..end]);
            // mtl.debug(@src(), "here (ascii)", .{});
            return ret;
        },
        .utf8 => |*utf8| {
            const end = if (range.end == 0) utf8.arr.items.len else range.end;
            // mtl.debug(@src(), "here (utf8)", .{});
            return utf8_to_bytes(a, utf8, range.start, end);
        }
    }
    
    return .empty;
}

inline fn toLowerCp(cp: u21) Cp {
    return LetterCasing.toLower(cp);
}

inline fn toUpperCp(cp: u21) Cp {
    return LetterCasing.toUpper(cp);
}

pub fn toLower(self: *Ctring) void {
    self.changeCase(.toLower);
}

pub fn toUpper(self: *Ctring) void {
    self.changeCase(.toUpper);
}

pub fn toString(self: Ctring) !Ctring {
    return self.clone(.{});
}

pub fn trim(self: *Ctring) void {
    self.trimLeft();
    self.trimRight();
}

const CpsToTrim = [_]Cp{ ' ', '\t', '\n', '\r' };
fn trimArrayLeft(T: type, arr: *ArrayList(T)) void {
    var drop: usize = 0;
    for (arr.items) |byte| {
        if (std.mem.indexOfScalar(Cp, &CpsToTrim, byte)) |index| {
            _ = index;
            drop += 1;
        } else {
            break;
        }
    }

    if (drop > 0) {
        const new_items: []const T = &[_]T{};
        arr.replaceRange(str_alloc, 0, drop, new_items) catch {};
    }
}

fn trimArrayRight(T: type, arr: *ArrayList(T)) void {
    var at_idx = arr.items.len;
    var drop_from: usize = at_idx;
    while (at_idx > 0) {
        at_idx -= 1;
        const cp = arr.items[at_idx];
        if (std.mem.indexOfScalar(Cp, &CpsToTrim, cp)) |index| {
            _ = index;
            drop_from = at_idx;
        } else {
            break;
        }
    }

    if (drop_from < arr.items.len) {
        arr.shrinkAndFree(str_alloc, drop_from);
    }
}

pub fn trimLeft(self: *Ctring) void {
    const data = self.data orelse return;
    switch (data.*) {
        .ascii => |*ascii| {
            trimArrayLeft(u8, ascii);
        },
        .utf8 => |*utf| {
            trimArrayLeft(Cp, &utf.arr);
        }
    }
}

pub fn trimRight(self: *Ctring) void {
    const data = self.data orelse return;
    switch (data.*) {
        .ascii => |*ascii| {
            trimArrayRight(u8, ascii);
        },
        .utf8 => |*utf| {
            trimArrayRight(Cp, &utf.arr);
        }
    }
}

pub fn usedMemory(self: Ctring) usize {
    const data = self.data orelse return 0;
    switch (data.*) {
        .ascii => |*ascii| return ascii.items.len,
        .utf8 => |*utf8| {
            var count = utf8.arr.items.len * 3; // Cp = 3 bytes
            if (utf8.dict) |dict| {
                var iter = dict.hash.iterator();
                while (iter.next()) |entry| {
                    count += 3; // sizeof(Cp)
                    const rc = entry.value_ptr.*;
                    count += rc.slice.len * 3;
                }
            }

            return count;
        },
    }
}

fn utf8_to_bytes(a: Allocator, utf8: *Utf8, start: usize, end: usize) !ArrayList(u8) {
    var arr: ArrayList(u8) = .empty;
    errdefer arr.deinit(a);
    var tmp: [4]u8 = undefined;
    for (utf8.arr.items[start..end]) |cp| {
        if (cp > 0) { // don't include ZERO, it yields error.BadPath elsewhere.
            const c: u21 = @intCast(cp);
            const len = try unicode.utf8Encode(c, &tmp);
            try arr.appendSlice(a, tmp[0..len]);
        } else if (cp < 0) {
            var dict = try utf8.dictMut();
            const rc = dict.hash.get(cp) orelse return error.Other;
            for (rc.slice) |next_cp| {
                const c: u21 = @intCast(next_cp);
                const len = try unicode.utf8Encode(c, &tmp);
                try arr.appendSlice(a, tmp[0..len]);
            }
        }
    }

    return arr;
}

fn cps_to_bytes(cps: ConstCpSlice) !ArrayList(u8) {
    var buf: ArrayList(u8) = .empty;
    errdefer buf.deinit(str_alloc);
    var tmp: [4]u8 = undefined;
    for (cps) |cp| {
        if (cp > 0) {
            const c: u21 = @intCast(cp);
            const len = try unicode.utf8Encode(c, &tmp);
            try buf.appendSlice(str_alloc, tmp[0..len]);
        }
    }

    return buf;
}

pub fn leftView(self: *const Ctring, from: usize) View {
    return self.view(0, from);
}

pub fn midView(self: *const Ctring, from_index: usize) View {
    return self.view(from_index, self.size());
}

pub fn view(self: *const Ctring, start: usize, end: usize) View {
    return View {.s = self, .start = start, .end = end};
}

pub fn format(self: *const Ctring, writer: *std.Io.Writer) !void {
    return self._(0).format(writer);
}

pub fn _(self: *const Ctring, context: i32) Ctring_ {
    return .{ .s = self, .context = context };
}

pub fn print(self: Ctring, src: std.builtin.SourceLocation, msg: []const u8) void {
    mtl.debug(src, "{s}{f}", .{ msg, self._(2) });
}

pub fn printBytes(buf: []const u8, writer: *std.Io.Writer, context: i32) !void {
    const fmtstr = "{s}{s}{s}{s}{s}";

    if (context == 1) { // colored
        try writer.print(fmtstr, .{ mtl.COLOR_YELLOW, mtl.BGCOLOR_BLACK, buf, mtl.BGCOLOR_DEFAULT, mtl.COLOR_DEFAULT });
    } else if (context == 2) { // highlighted
        try writer.print(fmtstr, .{ mtl.COLOR_BLACK, mtl.BGCOLOR_YELLOW, buf, mtl.BGCOLOR_DEFAULT, mtl.COLOR_DEFAULT });
    } else { // no color, default
        try writer.print("{s}", .{buf});
    }
}

fn analyze(fullpath: []const u8) !void {
    var arr = try mio.readFileUtf8(str_alloc, fullpath);
    defer arr.deinit(str_alloc);
    var s = try Ctring.New(arr.items);
    defer s.deinit();
    s.printStats(@src());
}

// Don't change this string, many tests depend on it:
const JoseBytes = "Jos\u{65}\u{301} se fu\u{65}\u{301} a Sevilla sin pararse";
const skip_all = false;

test "Equals, Iteration" {
    if (skip_all or false) {
        return error.SkipZigTest;
    }
    // const io = std.testing.io;
    // _ = &io;
    const alloc = std.testing.allocator;
    Ctring.Init(alloc);
    {
        var top = try Ctring.New("🧑‍🌾 橋 5b");
        defer top.deinit();
        // mtl.debug(@src(), "{f}", .{top._(2)});

        {
            var v = top.view(0, 3);
            try expect(v.eqUtf8("🧑‍🌾 橋", .yes));
            v.setView(4, 6);
            try expect(v.eqAscii("5b", .yes));

            v.setView(0, 6);
            try expect(v.startsWith(top, .yes));
            try expect(v.startsWithUtf8("🧑‍🌾 橋", .yes));
            
            v.setView(3, 6);
            try expect(v.startsWithAscii(" 5", .yes));

            v.setView(0, 6);
            var end = try Ctring.Ascii("5b");
            defer end.deinit();
            try expect(v.endsWith(end, .yes));

            var end2 = try Ctring.New("橋 5b");
            defer end2.deinit();
            try expect(v.endsWith(end2, .yes));

            try expect(v.endsWithAscii("5b", .yes));
            try expect(v.endsWithUtf8("橋 5b", .yes));
        }

        {
            try expect(top.startsWithUtf8("🧑‍🌾 ", .yes));
            var s = try Ctring.New("🧑‍🌾 ");
            defer s.deinit();
            try expect(top.startsWith(s, .yes));
            try expect(top.endsWithUtf8("橋 5b", .yes));
            var end = try Ctring.New("橋 5b");
            defer end.deinit();
            try expect(top.endsWith(end, .yes));
        }
        
        if (true) {
            {
                const correct = [_][]const u8 {"🧑‍🌾", " ", "橋", " ", "5", "b"};
                var iter = top.iterator(0);
                var idx: usize = 0;
                while (iter.next()) |gr| {
                    try expect(gr.eqUtf8(correct[idx]));
                    idx += 1;
                }
            }
            {
                const correct = [_][]const u8 {"橋", " ", "5", "b"};
                var iter = top.view(1, top.size()).iterator(1);
                var idx: usize = 0;
                while (iter.next()) |gr| {
                    try expect(gr.eqUtf8(correct[idx]));
                    idx += 1;
                }
            }
        }

        if (true) {
            const correct = [_][]const u8 {"b", "5", " ", "橋", " ", "🧑‍🌾"};
            var iter = top.iterator(top.last());
            var idx: usize = 0;
            while (iter.prev()) |gr| {
                try expect(gr.eqUtf8(correct[idx]));
                idx += 1;
            }
        }

        if (true) {
            var abc = try Ctring.New("abc");
            defer abc.deinit();
            try expect(abc.eqAscii("abc", .{}, .yes));

            var def = try Ctring.Ascii("def");
            defer def.deinit();
            try expect(def.eqAscii("def", .{}, .yes));
            try expect(def.startsWithAscii("de", .yes));
            try expect(def.startsWithUtf8("de", .yes));
            var de = try Ctring.New("de");
            defer de.deinit();
            try expect(def.startsWith(de, .yes));
            try expect(def.endsWithAscii("ef", .yes));

        }

        var thai = try Ctring.New("“मनीष”");
        defer thai.deinit();
        {
            var cloned = try thai.clone(.{.start = 2, .end = 3});
            defer cloned.deinit();
            const my_view = thai.view(2, 3);
            try expect(cloned.eqView(my_view, .{}, .yes));
            try expect(thai.eqUtf8("“मनीष”", .{}, .yes));
            var converted = try my_view.toString();
            defer converted.deinit();
            try expect(converted.eqUtf8("नी", .{}, .yes));
            var arr = try my_view.toBytes(alloc);
            defer arr.deinit(alloc);
            try expect(std.mem.eql(u8, arr.items, "नी"));
        }
    }

    //﷽
    // mtl.debug(@src(), "Data:{} Ctring:{} Grapheme:{}", .{@sizeOf(Data), @sizeOf(Ctring), @sizeOf(Grapheme)} );

    // try analyze("/home/fox/Text/Chinese.txt");
    // try analyze("/home/fox/Text/Chinese2.txt");
    // try analyze("/home/fox/Text/English.txt");
    // try analyze("/home/fox/Text/Thai.txt");
}

test "Find" {
    if (skip_all or false) {
        return error.SkipZigTest;
    }

    var top = try Ctring.New("🧑‍🌾 .橋 .5b.橋");
    defer top.deinit();
    if (true) {
        var ascii = try Ctring.Ascii("Hello");
        defer ascii.deinit();
        ascii.toUpper();
        ascii.toLower();
        
        var needles = try Ctring.New("lo");
        defer needles.deinit();
        try expect(ascii.find(needles, .{}, .yes) == 3);
        try expect(ascii.find(needles, .{.end=ascii.afterLast()}, .yes) == 3);

        const v = top.view(0, top.size());
        try expect(v.findAscii(".", null, .yes) == 2);
        const found_at = v.findAscii(".", 3, .yes);
        // mtl.debug(@src(), "found at: {?}", .{found_at});
        try expect(found_at == 5);
        try expect(v.findUtf8("橋", null, .yes) == 3);
        try expect(v.findUtf8(".橋", null, .yes) == 2);
        try expect(v.findUtf8("橋", 4, .yes) == 9);
        try expect(v.findUtf8(".橋", 3, .yes) == 8);
    }

    if (true) {
        var utf = try Ctring.New(JoseBytes);
        defer utf.deinit();

        try expect(utf.findUtf8("\u{65}\u{301}", .{}, .yes) == 3);
        try expect(utf.findUtf8("\u{65}\u{301}", .{.start=4}, .yes) == 10);
        try expect(utf.findAscii("se", .{}, .yes) == 5);
        try expect(utf.findAscii("se", .{.start=10}, .yes) == 31);
        var my_view = utf.view(31, 33);
        try expect(utf.findView(my_view, .{.start=10}, .yes) == 31);
        my_view.setView(10, 12);
        try expect(utf.findView(my_view, .{}, .yes) == 3);
    }

    if (true) { // lastIndexOf
        {
            var suf = try Ctring.New(".");
            defer suf.deinit();
            const idx = top.lastIndexOf(suf, .{}, .yes);
            try expect(idx == 8);
            try expect(top.find(suf, .{}, .yes) == 2);
            try expect(top.lastIndexOfAscii(".5b", .{}, .yes) == 5);
        }
        {
            var suf = try Ctring.Ascii(".");
            defer suf.deinit();
            const idx = top.lastIndexOf(suf, .{}, .yes);
            try expect(idx == 8);
        }
        {
            var suf = try Ctring.New("橋");
            defer suf.deinit();
            const idx = top.lastIndexOf(suf, .{}, .yes);
            try expect(idx == 9);
        }

        {
            var suf = try Ctring.New(".橋");
            defer suf.deinit();
            try expect(top.lastIndexOf(suf, .{}, .yes) == 8);
            try expect(top.find(suf, .{}, .yes) == 2);
        }

        { // too long
            var needle = try Ctring.New("lkajsdfkjlasjfsdfsdf");
            defer needle.deinit();
            try expect(top.lastIndexOf(needle, .{}, .yes) == null);
        }

        const v = top.view(0, top.size());
        {
            try expect(v.lastIndexOfUtf8("🧑‍🌾", .yes) == 0);
            try expect(v.lastIndexOfUtf8(".橋", .yes) == v.size() - 2);
            try expect(v.lastIndexOfAscii(".", .yes) == v.size() - 2);
            var s = try Ctring.New(".5b");
            defer s.deinit();
            try expect(v.lastIndexOf(s, .yes) == 5);
        }
    }

    if (true) { // trim view
        var v = top.view(0, 2);
        try expect(v.eqUtf8("🧑‍🌾 ", .yes));
        // mtl.debug(@src(), "before:{f}", .{v._(2)});
        v.trimRight();
        // mtl.debug(@src(), "after:{f}", .{v._(2)});
        try expect(v.eqUtf8("🧑‍🌾", .yes));

        
        v = top.view(1, 2);
        // mtl.debug(@src(), "before:{f}, {}:{}", .{v._(2), v.start, v.end});
        v.trimRight();
        // mtl.debug(@src(), "after:{f}, {}:{}", .{v._(2), v.start, v.end});
        try expect(v.eqUtf8("", .yes));
    }
}

test "Split" {
    if (skip_all or false) {
        return error.SkipZigTest;
    }

    var top = try Ctring.New(JoseBytes);
    defer top.deinit();
    // top.printStats(@src());
    // mtl.debug(@src(), "{f}", .{top._(2)});

    const top_view = top.asView();
    // mtl.debug(@src(), "{f}", .{top_view._(2)});
    {
        var sep = try Ctring.Ascii(" ");
        defer sep.deinit();
        var arr = try top_view.split(sep, true);
        defer arr.deinit(str_alloc);
        const correct = [_][]const u8{"Jos\u{65}\u{301}", "se", "fu\u{65}\u{301}",
        "a", "Sevilla", "sin", "pararse"};
        // for (arr.items) |a| {
        //     mtl.debug(@src(), "{f} [{}-{}]", .{a._(2), a.start, a.end});
        // }
        for (arr.items, correct) |a, b| {
            // mtl.debug(@src(), "\"{f}\" vs \"{s}\"", .{a._(2), b});
            try expect(a.eqUtf8(b, .yes));
        }
    }

    {
        var arr = try top_view.splitAscii(" ", true);
        defer arr.deinit(str_alloc);
        const correct = [_][]const u8{"Jos\u{65}\u{301}", "se", "fu\u{65}\u{301}",
        "a", "Sevilla", "sin", "pararse"};
        for (arr.items, correct) |a, b| {
            try expect(a.eqUtf8(b, .yes));
        }
    }

    {
        var root = try Ctring.New("Hello,  world! Again!");
        defer root.deinit();
        const rootv = root.view(0, root.size());
        {
            var arr = try rootv.splitAscii(" ", true);
            defer arr.deinit(str_alloc);

            const correct = [_][]const u8{"Hello,", "", "world!", "Again!"};
            for (arr.items, correct) |a, b| {
                // mtl.debug(@src(), "{f} vs \"{s}\"", .{a._(2), b});
                try expect(a.eqAscii(b, .yes));
            }
        }

        {
            var arr = try rootv.splitAscii(" ", false);
            defer arr.deinit(str_alloc);

            const correct = [_][]const u8{"Hello,", "world!", "Again!"};
            for (arr.items, correct) |a, b| {
                // mtl.debug(@src(), "{f} vs \"{s}\"", .{a._(2), b});
                try expect(a.eqAscii(b, .yes));
            }
        }
    }

}

test "Replace" {
    if (skip_all or false) {
        return error.SkipZigTest;
    }
    const initial = "🧑‍🌾 .橋 .5b.橋";
    {
        var top = try Ctring.New(initial);
        defer top.deinit();

        try top.replaceUtf8("H", 2, 4);
        try expect(top.eqUtf8("🧑‍🌾 H .5b.橋", .{}, .yes));
    }

    {
        var top = try Ctring.New(initial);
        defer top.deinit();

        try top.replaceAscii("H", 2, 4);
        try expect(top.eqUtf8("🧑‍🌾 H .5b.橋", .{}, .yes));

        try top.replaceAscii("", 2, 4);
        try expect(top.eqUtf8("🧑‍🌾 .5b.橋", .{}, .yes));
    }

    {
        var top = try Ctring.New(initial);
        defer top.deinit();

        var s = try Ctring.New("H");
        defer s.deinit();
        try top.replace(s, 2, 4);
        try expect(top.eqUtf8("🧑‍🌾 H .5b.橋", .{}, .yes));
    }

    { // test clear(..)
        {
            var s = try Ctring.Ascii("Hello");
            defer s.deinit();
            s.clear(.yes);
            try expect(s.isEmpty());
            try s.addAscii("Hello");
            try expect(s.eqAscii("Hello", .{}, .yes));
        }

        {
            var s = try Ctring.Ascii("Hello");
            defer s.deinit();
            s.clear(.no);
            try expect(s.isEmpty());
            try s.addAscii("Hello");
            try expect(s.eqAscii("Hello", .{}, .yes));
        }

        {
            var s = try Ctring.New("Jos\u{65}\u{301}");
            defer s.deinit();
            s.clear(.yes);
            try expect(s.isEmpty());
            try s.addAscii("Hello");
            try expect(s.eqAscii("Hello", .{}, .yes));
        }

        {
            var s = try Ctring.New("Jos\u{65}\u{301}");
            defer s.deinit();
            s.clear(.no);
            try expect(s.isEmpty());
            try s.addAscii("Hello");
            try expect(s.eqAscii("Hello", .{}, .yes));
        }
    }

    if (false) {
        var s = try Ctring.New("Jos\u{65}\u{301}");
        defer s.deinit();
        mtl.debug(@src(), "Count: {} {f}", .{s.size(), s._(2)});
        var s2 = try Ctring.New("abc\u{00010139}def\u{00010102}g");
        defer s2.deinit();
        mtl.debug(@src(), "Count: {} {f}", .{s2.size(), s2._(2)});
    }
}