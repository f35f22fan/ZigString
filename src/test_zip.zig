const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const ArrayList = std.ArrayList;
const expect = std.testing.expect;
const expectEqualStrings = std.testing.expectEqualStrings;

const mio = @import("io.zig");
const BitData = @import("bit_data.zig").BitData;
const mtl = @import("mtl.zig");
const Num = @import("Num.zig");

const Ctring = @import("Ctring.zig").Ctring;
const View = Ctring.View;

const Error = error {NotLocalFileHeader, Other};
const Compression = enum(u16) {
    None = 0,
    Shrunk = 1,
    Reduced1 = 2,
    Reduced2 = 3,
    Reduced3 = 4,
    Reduced4 = 5,
    Imploded = 6,
    Deflated = 8,
    EnhancedDeflated = 9,
    PkwareDCLImploded = 10,
    BZIP2 = 12,
    LZMA = 14,
    IBM_TERSE = 18,
    IBM_L7ZZ = 19,
    PPMd_1_1 = 98,

    fn fromU16(cmpr: u16) Compression {
        return switch (cmpr)  {
            @intFromEnum(Compression.None) => .None,
            @intFromEnum(Compression.Shrunk) => .Shrunk,
            @intFromEnum(Compression.Reduced1) => .Reduced1,
            @intFromEnum(Compression.Reduced2) => .Reduced2,
            @intFromEnum(Compression.Reduced3) => .Reduced3,
            @intFromEnum(Compression.Reduced4) => .Reduced4,
            @intFromEnum(Compression.Imploded) => .Imploded,
            @intFromEnum(Compression.Deflated) => .Deflated,
            @intFromEnum(Compression.EnhancedDeflated) => .EnhancedDeflated,
            @intFromEnum(Compression.PkwareDCLImploded) => .PkwareDCLImploded,
            @intFromEnum(Compression.BZIP2) => .BZIP2,
            @intFromEnum(Compression.LZMA) => .LZMA,
            @intFromEnum(Compression.IBM_TERSE) => .IBM_TERSE,
            @intFromEnum(Compression.IBM_L7ZZ) => .IBM_L7ZZ,
            @intFromEnum(Compression.PPMd_1_1) => .PPMd_1_1,
            else => .None,
        };
    }
};

const DateTime = struct {
    year: u16 = 0,
    month: u8 = 0,
    day_of_month: u8 = 0,
    hours: u8 = 0,
    minutes: u8 = 0,
    seconds: u8 = 0,

    fn fromMsDos(mod_date: u16, mod_time: u16) ?DateTime {
        // 2025.02.18 8:27
        // mtl.debug(@src(), "mod_date:{}, mod_time:{}", .{mod_date, mod_time});
        var dt: DateTime = .{};
        dt.day_of_month = @truncate(mod_date & 0x1F); // bits 0-4
        dt.month = @truncate((mod_date & 0x1E0) >> 5); // bits 5-8
        dt.year = 1980 + ((mod_date & 0xFE00) >> 9); // bits 9-15
        // mtl.debug(@src(), "year:{}, month:{}, day:{}", .{dt.year, dt.month, dt.day_of_month});

        dt.seconds = @truncate((mod_time & 0x1F) * 2); // bits 0-4
        dt.minutes = @truncate((mod_time & 0x7E0) >> 5); // bits 5-10
        dt.hours = @truncate((mod_time & 0xF800) >> 11);
        // mtl.debug(@src(), "h:{}, m:{}, s:{}", .{dt.hours, dt.minutes, dt.seconds});
        return dt;
    }

    fn toMsDos(self: DateTime) [2]u16 {
        var mod_date: u16 = (self.year - 1980) << 9;
        mod_date |= @as(u16, self.month) << 5;
        mod_date |= @as(u16, self.day_of_month);

        var mod_time: u16 = @as(u16, self.hours) << 11;
        mod_time |= @as(u16, self.minutes) << 5;
        mod_time |= @as(u16, self.seconds) / 2;

        // mtl.debug(@src(), "mod_date:{}, mod_time:{}", .{mod_date, mod_time});
        return .{mod_date, mod_time};
    }
};

const Descriptor = struct {
    crc_32: u32 = 0,
    compressed_size: u32 = 0,
    uncompressed_size: u32 = 0,

    fn read(self: *Descriptor, buf: []const u8, idx: *usize) !void {
        self.crc_32 = try toU32(buf[idx.*..]);
        // mtl.debug(@src(), "crc_32: 0x{X}", .{lfh.descriptor.crc_32});
        idx.* += 4;
        self.compressed_size = try toU32(buf[idx.*..]);
        idx.* += 4;
        self.uncompressed_size = try toU32(buf[idx.*..]);
        idx.* += 4;
    }

    fn write(self: Descriptor, out: *std.Io.Writer) !void {
        try out.writeInt(u32, self.crc_32, .little);
        try out.writeInt(u32, self.compressed_size, .little);
        try out.writeInt(u32, self.uncompressed_size, .little);
    }
};

pub const EndRecord = struct {
    disk_number: u16 = 0,
    disk_where_starts: u16 = 0,
    disk_entries: u16 = 0,
    total_entries: u16 = 0,
    cd_size: u32 = 0,
    offset: u32 = 0,
    comment_len: u16 = 0,
    comment: ?[]const u8 = null,
    const signature = "\x50\x4b\x05\x06";

    pub fn deinit(self: EndRecord, a: Allocator) void {
        if (self.comment) |c| {
            a.free(c);
        }
    }

    fn read(alloc: Allocator, buf: []const u8, from: *usize) !EndRecord {
        var idx = from.*;

        if (!std.mem.startsWith(u8, buf[idx..], signature)) {
            return error.NotLocalFileHeader;
        }

        idx += signature.len;
        // mtl.debug(@src(), "Inside EndRecord", .{});
        
        var h: EndRecord = .{};
        h.disk_number = try toU16(buf[idx..]);
        idx += 2;

        h.disk_where_starts = try toU16(buf[idx..]);
        idx += 2;

        h.disk_entries = try toU16(buf[idx..]);
        idx += 2;

        h.total_entries = try toU16(buf[idx..]);
        idx += 2;

        h.cd_size = try toU32(buf[idx..]);
        idx += 4;

        h.offset = try toU32(buf[idx..]);
        idx += 4;

        h.comment_len = try toU16(buf[idx..]);
        idx += 2;

        if (h.comment_len != 0) {
            const new_buf = try alloc.alloc(u8, h.comment_len);
            @memcpy(new_buf[0..h.comment_len], buf[idx..idx + h.comment_len]);
            h.comment = new_buf;
            mtl.debug(@src(), "zip comment:\"{s}\"", .{new_buf});
            idx += h.comment_len;
        }

        from.* = idx;

        return h;
    }

    fn write(self: EndRecord, out: *std.Io.Writer) !void {
        try out.writeAll(signature);
        try out.writeInt(u16, self.disk_number, .little);
        try out.writeInt(u16, self.disk_where_starts, .little);
        try out.writeInt(u16, self.disk_entries, .little);
        try out.writeInt(u16, self.total_entries, .little);
        try out.writeInt(u32, self.cd_size, .little);
        try out.writeInt(u32, self.offset, .little);
        try out.writeInt(u16, self.comment_len, .little);
        if (self.comment_len > 0) {
            if (self.comment) |comment| {
                try out.writeAll(comment);
            }
        }
    }
};

pub const CentralDirFileHeader = struct {
    version: u16 = 0,
    version_needed: u16 = 0,
    flags: u16 = 0,
    compression: u16 = 0,
    mod_time: u16 = 0,
    mod_date: u16 = 0,
    crc_32: u32 = 0,
    descriptor: Descriptor = .{},
    filename_len: u16 = 0,
    extra_field_len: u16 = 0,
    comment_len: u16 = 0,
    disk_number: u16 = 0,
    internal_attr: u16 = 0,
    external_attr: u32 = 0,
    local_header_offset: u32 = 0,
    filename: ?[]const u8 = null,
    extra_field: ?[]const u8 = null,
    comment: ?[]const u8 = null,
    const signature = "\x50\x4b\x01\x02";

    pub fn deinit(self: CentralDirFileHeader, a: Allocator) void {
        if (self.filename) |s| {
            a.free(s);
        }

        if (self.extra_field) |s| {
            a.free(s);
        }

        if (self.comment) |s| {
            a.free(s);
        }
    }

    pub fn read(alloc: Allocator, buf: []const u8, from: *usize) !CentralDirFileHeader {
        _ = &alloc;
        var idx = from.*;

        if (!std.mem.startsWith(u8, buf[idx..], signature)) {
            return error.NotLocalFileHeader;
        }

        idx += signature.len;

        var h: CentralDirFileHeader = .{};
        h.version = try toU16(buf[idx..]);
        // mtl.debug(@src(), "version={}, upper={}, lower:{}",
        //     .{h.version, (h.version & 0xFF00) >> 8, h.version & 0x00FF});
        idx += 2;

        h.version_needed = try toU16(buf[idx..]);
        idx += 2;

        h.flags = try toU16(buf[idx..]);
        idx += 2;

        h.compression = try toU16(buf[idx..]);
        idx += 2;
        // mtl.debug(@src(), "CentralDirFileHeader compression:{}", .{h.compression});

        h.mod_time = try toU16(buf[idx..]);
        idx += 2;
        h.mod_date = try toU16(buf[idx..]);
        idx += 2;

        try h.descriptor.read(buf, &idx);

        h.filename_len = try toU16(buf[idx..]);
        idx += 2;

        h.extra_field_len = try toU16(buf[idx..]);
        idx += 2;

        h.comment_len = try toU16(buf[idx..]);
        idx += 2;

        h.disk_number = try toU16(buf[idx..]);
        idx += 2;

        h.internal_attr = try toU16(buf[idx..]);
        idx += 2;

        h.external_attr = try toU32(buf[idx..]);
        idx += 4;

        h.local_header_offset = try toU32(buf[idx..]);
        idx += 4;

        if (h.filename_len != 0) {
            const new_buf = try alloc.alloc(u8, h.filename_len);
            @memcpy(new_buf[0..h.filename_len], buf[idx..idx + h.filename_len]);
            h.filename = new_buf;
            // mtl.debug(@src(), "filename:\"{s}\"", .{new_buf});
            idx += h.filename_len;
        }

        if (h.extra_field_len != 0) {
            if (true) {
                const new_buf = try alloc.alloc(u8, h.extra_field_len);
                @memcpy(new_buf[0..], buf[idx..idx + h.extra_field_len]);
                h.extra_field = new_buf;
            }
            idx += h.extra_field_len;
        }

        if (h.comment_len != 0) {
            if (true) {
                const new_buf = try alloc.alloc(u8, h.comment_len);
                @memcpy(new_buf[0..h.comment_len], buf[idx..idx + h.comment_len]);
                h.comment = new_buf;
                mtl.debug(@src(), "comment:\"{s}\"", .{new_buf});
            }
            idx += h.comment_len;
        }

        from.* = idx;

        return h;
    }

    pub fn write(self: CentralDirFileHeader, out: *std.Io.Writer) !void {
        try out.writeAll(signature);
        try out.writeInt(u16, self.version, .little);
        try out.writeInt(u16, self.version_needed, .little);
        try out.writeInt(u16, self.flags, .little);
        try out.writeInt(u16, self.compression, .little);
        try out.writeInt(u16, self.mod_time, .little);
        try out.writeInt(u16, self.mod_date, .little);
        try self.descriptor.write(out);
        try out.writeInt(u16, self.filename_len, .little);
        try out.writeInt(u16, self.extra_field_len, .little);
        try out.writeInt(u16, self.comment_len, .little);
        try out.writeInt(u16, self.disk_number, .little);
        try out.writeInt(u16, self.internal_attr, .little);
        try out.writeInt(u32, self.external_attr, .little);
        try out.writeInt(u32, self.local_header_offset, .little);

        if (self.filename_len > 0) {
            if (self.filename) |fname| {
                try out.writeAll(fname);
            }
        }

        if (self.extra_field_len > 0) {
            if (self.extra_field) |ef| {
                try out.writeAll(ef);
            }
        }

        if (self.comment_len > 0) {
            if (self.comment) |comment| {
                try out.writeAll(comment);
            }
        }
    }
};

pub const Zip = struct {
    files: std.ArrayList(*LocalFileHeader) = .empty,
    central_headers: std.ArrayList(CentralDirFileHeader) = .empty,
    end_record: ?EndRecord = null,

    fn findCentralDirectory(gpa: Allocator, io: std.Io, data: []const u8, unpack_to: Ctring) !*Zip {
        if (data.len < 22) {
            return error.Other;
        }
        var zip = try gpa.create(Zip);
        zip.* = .{};

        var idx: usize = 22;
        var compression_buf: [std.compress.flate.max_window_len]u8 = undefined;
        var io_buf: [4096]u8 = undefined;

        while (idx < data.len) : (idx += 1) {
            if (!std.mem.startsWith(u8, data[(data.len - idx)..], "\x50\x4b\x05\x06")) {
                continue;
            }

            mtl.debug(@src(), "Found EndRecord at={}", .{idx});
            var real_idx = data.len - idx;
            zip.end_record = try EndRecord.read(gpa, data, &real_idx);
            const er = zip.end_record orelse return error.Other;
            mtl.debug(@src(), "Central Directory offset={}, num files={}",
                .{er.offset, er.total_entries});
            
            var cd_idx: usize = er.offset;
            while (true) {
                const central_h = CentralDirFileHeader.read(gpa, data, &cd_idx) catch break;
                try zip.central_headers.append(gpa, central_h);
                var lf_idx: usize = central_h.local_header_offset;
                const local_file = try LocalFileHeader.read(gpa, data, &lf_idx);
                try zip.files.append(gpa, local_file);

                const name = local_file.filename orelse break;
                const path = try unpack_to.AddUtf8(name);
                defer path.deinit();
                mtl.debug(@src(), "path: {f}", .{path._(2)});

                if (path.endsWithAscii("/")) {
                    var bytes = try path.toBytes(gpa, .{});
                    defer bytes.deinit(gpa);
                    std.Io.Dir.accessAbsolute(io, bytes.items, .{}) catch {
                        try std.Io.Dir.createDirAbsolute(io, bytes.items, .default_dir);
                    };
                } else if (local_file.compressed_data) |cdata| {
                    // mtl.debug(@src(), "Compression={}, data.len={}", .{local_file.compression, cdata.len});
                    if (local_file.compression == .Deflated) {
                        var from = std.Io.Reader.fixed(cdata);
                        var to = std.Io.Writer.Allocating.init(gpa);
                        defer to.deinit();
                        try Decompress(&from, &to.writer, &compression_buf, &io_buf);
                        var arr = to.toArrayList();
                        defer arr.deinit(gpa);
                        local_file.decompressed = try arr.toOwnedSlice(gpa);
                    } else if (local_file.compression == .None) {
                        local_file.decompressed = try gpa.dupe(u8, cdata[2..cdata.len-4]);
                    } else {
                        unreachable;
                    }
                    if (local_file.decompressed) |dd| {
                        try mio.toNewFile2(gpa, io, path, dd, .No);
                    }
                }
            }
        }

        return zip;
    }

    pub fn deinit(self: *Zip, a: Allocator) void {
        for (self.files.items) |item| {
            item.deinit(a);
        }
        self.files.deinit(a);

        for (self.central_headers.items) |item| {
            item.deinit(a);
        }

        self.central_headers.deinit(a);

        if (self.end_record) |er| {
            er.deinit(a);
        }

        a.destroy(self);
    }

    pub fn FromFile(gpa: Allocator, io: std.Io, fullpath: Ctring, unpack_to: Ctring) !*Zip {
        var file_data = try mio.readFile2(gpa, io, fullpath);
        defer file_data.deinit(gpa);

        return findCentralDirectory(gpa, io, file_data.items, unpack_to);
    }

    pub fn write(self: *Zip, a: Allocator, io: std.Io, disk_file: Ctring) !void {
        var to = std.Io.Writer.Allocating.init(a);
        for (self.files.items) |local_file| {
            try local_file.write(&to.writer);
        }

        for (self.central_headers.items) |ch| {
            try ch.write(&to.writer);
        }

        if (self.end_record) |er| {
            try er.write(&to.writer);
        }
        
        var bytes = to.toArrayList();
        defer bytes.deinit(a);

        try mio.toNewFile2(a, io, disk_file, bytes.items, .Yes);
    }
};

pub const LocalFileHeader = struct {
    version: u16 = 0,
    flags: u16 = 0,
    compression: Compression = .None,
    last_modified: ?DateTime = null,
    mod_time: u16 = 0,
    mod_date: u16 = 0,
    descriptor: Descriptor = .{},
    filename_len: u16 = 0,
    extra_field_len: u16 = 0,
    filename: ?[]const u8 = null,
    extra_field: ?[]const u8 = null,
    compressed_data: ?[]u8 = null,
    decompressed: ?[]u8 = null,
    data_descriptor: ?Descriptor = null,
    const signature = "\x50\x4b\x03\x04";

    pub fn deinit(self: *LocalFileHeader, a: Allocator) void {
        if (self.filename) |name| {
            a.free(name);
        }

        if (self.compressed_data) |d| {
            a.free(d);
        }
        
        if (self.decompressed) |dd| {
            a.free(dd);
        }

        a.destroy(self);
    }

    fn printFlags(self: LocalFileHeader) void {
        for (0..15) |i| {
            const y = @shlExact(@as(u16, 1), @as(u4, @truncate(i)));
            const val: u16 = if (self.flags & y == 0) 0 else 1;
            mtl.debug(@src(), "bit:{} = {}", .{i, val});
        }
    }

    pub fn read(alloc: Allocator, buf: []const u8, from: *usize) !*LocalFileHeader {
        var idx = from.*;

        if (!std.mem.startsWith(u8, buf[idx..], signature)) {
            return error.NotLocalFileHeader;
        }

        idx += signature.len;
        
        var h: *LocalFileHeader = try alloc.create(LocalFileHeader);
        h.* = .{};
        h.version = try toU16(buf[idx..]);
        // mtl.debug(@src(), "Version={}", .{h.version});
        idx += 2;

        h.flags = try toU16(buf[idx..]);
        idx += 2;

        const cmpr = try toU16(buf[idx..]);
        idx += 2;
        h.compression = Compression.fromU16(cmpr);
        // mtl.debug(@src(), "Compression: {any}", .{h.compression});
        
        const mod_time: u16 = try toU16(buf[idx..]);
        idx += 2;
        const mod_date: u16 = try toU16(buf[idx..]);
        h.last_modified = DateTime.fromMsDos(mod_date, mod_time);
        idx += 2;

        try h.descriptor.read(buf, &idx);

        h.filename_len = try toU16(buf[idx..]);
        idx += 2;
        h.extra_field_len = try toU16(buf[idx..]);
        idx += 2;

        // mtl.debug(@src(), "Compressed size: {}, uncompressed:{} fn_len:{}, ef_len:{}",
        // .{h.descriptor.compressed_size, h.descriptor.uncompressed_size, h.filename_len, h.extra_field_len});

        if (h.filename_len != 0) {
            const new_buf = try alloc.alloc(u8, h.filename_len);
            @memcpy(new_buf[0..h.filename_len], buf[idx..idx + h.filename_len]);
            h.filename = new_buf;
            // mtl.debug(@src(), "filename:\"{s}\"", .{new_buf});
            idx += h.filename_len;
        }

        if (h.extra_field_len != 0) {
            const new_buf = try alloc.alloc(u8, h.filename_len);
            @memcpy(new_buf[0..h.filename_len], buf[idx..idx + h.filename_len]);
            h.extra_field = new_buf;
            idx += h.extra_field_len;
        }

        const data_size = h.descriptor.compressed_size;
        if (data_size != 0) {
            var new_buf = try alloc.alloc(u8, data_size + 6);
            @memcpy(new_buf[2..new_buf.len-4], buf[idx..idx + data_size]);
            // h.data = buf[idx..idx + data_size];
            new_buf[0] = 0x78;
            new_buf[1] = 0b10_0_11100;
            h.compressed_data = new_buf;
            
            idx += data_size;
        }

        if (h.flags & (1 << 3) != 0) { // bit 3
            var descr: Descriptor = .{};
            try descr.read(buf, &idx);
            h.data_descriptor = descr;
        }

        from.* = idx;

        return h;
    }

    pub fn write(self: LocalFileHeader, out: *std.Io.Writer) !void {
        try out.writeAll(signature);
        try out.writeInt(u16, self.version, .little);
        try out.writeInt(u16, self.flags, .little);
        try out.writeInt(u16, @intFromEnum(self.compression), .little);
        if (self.last_modified) |lm| {
            const two = lm.toMsDos();
            try out.writeInt(u16, two[0], .little);
            try out.writeInt(u16, two[1], .little);
        }
        try self.descriptor.write(out);
        try out.writeInt(u16, self.filename_len, .little);
        try out.writeInt(u16, self.extra_field_len, .little);
        if (self.filename_len > 0) {
            if (self.filename) |fname| {
                try out.writeAll(fname);
            }
        }

        if (self.extra_field_len > 0) {
            if (self.extra_field) |ef| {
                try out.writeAll(ef);
            }
        }

        if (self.descriptor.compressed_size > 0) {
            if (self.compressed_data) |data| {
                try out.writeAll(data[2..data.len-4]);
            }
        }

        if (self.flags & (1 << 3) != 0) { // bit 3
            if (self.data_descriptor) |dd| {
                try dd.write(out);
            }
        }
    }
};

fn Compress(from: *std.Io.Reader, to: *std.Io.Writer, compression_buf: []u8, io_buf: []u8) !void {
    const flate = std.compress.flate;
    var compressor = try flate.Compress.init(to, compression_buf, .zlib, .level_2);
    while (true) {
        const n = try from.readSliceShort(io_buf);
        if (n == 0) {
            break;
        }

        try compressor.writer.writeAll(io_buf[0..n]);
    }

    try compressor.finish();
    try to.flush();
}

fn Decompress(from: *std.Io.Reader, to: *std.Io.Writer, compression_buf: []u8, io_buf: []u8) !void {
    const flate = std.compress.flate;
    var decompressor = flate.Decompress.init(from, .zlib, compression_buf);
    while (true) {
        const n = try decompressor.reader.readSliceShort(io_buf);
        if (n == 0) {
            break;
        }
        // mtl.debug(@src(), "n={}, io_buf.len={}", .{n, io_buf.len});
        try to.writeAll(io_buf[0..n]);
    }
}

test "Test compression" {
    if (true) {
        return error.SkipZigTest;
    }
    const alloc = std.testing.allocator;
    const io = std.testing.io;
    const flate = std.compress.flate;
    const filepath = "/home/fox/output.zlib";
    var compression_buf: [flate.max_window_len]u8 = undefined;
    var file_buf: [4096]u8 = undefined;
    var io_buf: [4096]u8 = undefined;
    if (true) {
        const file = try std.Io.Dir.createFileAbsolute(io, filepath, .{});
        defer file.close(io);
        var to = file.writer(io, &file_buf);
        var from = std.Io.Reader.fixed("Jos\u{65}\u{301}, Здравствуйте!");
        try Compress(&from, &to.interface, &compression_buf, &io_buf);
    }

    {
        const file = try std.Io.Dir.openFileAbsolute(io, filepath, .{});
        defer file.close(io);
        var from = file.reader(io, &file_buf);
        var to = std.Io.Writer.Allocating.init(alloc);
        try Decompress(&from.interface, &to.writer, &compression_buf, &io_buf);
        var arr = to.toArrayList();
        defer arr.deinit(alloc);
        mtl.debug(@src(), "Have read: \"{s}\"", .{arr.items});
    }
}

test "Read Zip" {
    if (false)
        return error.SkipZigTest;
    
    const io = std.testing.io;
    const alloc = std.testing.allocator;
    const env = std.testing.environ;

    const home_path = try mio.getHome2(alloc, env, null);
    defer home_path.deinit();

    var zip_file_path = try home_path.AddAscii("/Downloads/Test1.zip");
    defer zip_file_path.deinit();
    const unpack_to = try home_path.AddAscii("/test/");
    defer unpack_to.deinit();

    var zip = try Zip.FromFile(alloc, io, zip_file_path, unpack_to);
    defer zip.deinit(alloc);

    const disk_file = try home_path.AddAscii("/Test1_out.zip");
    defer disk_file.deinit();
    try zip.write(alloc, io, disk_file);
}

inline fn toU32(arr: []const u8) !u32 {
    // var ret: u32 = @as(u32, d) << 24;
    // ret |= @as(u32, c) << 16;
    // ret |= @as(u32, b) << 8;
    // ret |= a;
    
    //return ret;
    var reader: std.Io.Reader = .fixed(arr);
    const ret: u32 = @bitCast(try reader.takeInt(u32, .little));

    return ret;
}

inline fn toU16(arr: []const u8) !u16 {
    // var flags: u16 = @as(u16, a);
    // flags |= @as(u16, b) << 8;
    
    // return flags;
    var reader: std.Io.Reader = .fixed(arr);
    const ret: u16 = @bitCast(try reader.takeInt(u16, .little));

    return ret;
}
