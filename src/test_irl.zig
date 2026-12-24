const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const ArrayList = std.ArrayList;
const expect = std.testing.expect;
const expectEqualStrings = std.testing.expectEqualStrings;
// const alloc = std.testing.allocator;

const mio = @import("io.zig");
const BitData = @import("bit_data.zig").BitData;
const mtl = @import("mtl.zig");
const Num = @import("Num.zig");
const Normalize = @import("Normalize");
const CaseFold = @import("CaseFold");
const ScriptsData = @import("ScriptsData");

const Ctring = @import("Ctring.zig").Ctring;
const View = Ctring.View;
const DesktopFile = @import("DesktopFile.zig").DesktopFile;

test "Desktop File" {
    if (true)
        return error.SkipZigTest;

    // var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    // defer if (gpa.deinit() == .leak) std.process.exit(1);
    // const alloc = gpa.allocator();
    const alloc = std.testing.allocator;
    Ctring.Init(alloc);

    var chromium = try DesktopFile.NewCstr(alloc, std.testing.io,
        "/usr/share/applications/chromium-browser.desktop");
    defer chromium.deinit();

    if (chromium.getName(null)) |value| {
        value.print(@src(), "Name(default): ");
    }

    if (chromium.getName("ru")) |value| {
        value.print(@src(), "Name(ru): ");
    }

    if (chromium.getName("zh_CN")) |value| {
        value.print(@src(), "Name(zh_CN): ");
    }

    if (chromium.getGenericName("zh_CN")) |value| {
        value.print(@src(), "Generic Name(zh_CN): ");
    }

    if (chromium.getComment("zh_CN")) |value| {
        value.print(@src(), "Comment(zh_CN): ");
    }

    if (chromium.getIcon()) |value| {
        value.print(@src(), "Icon: ");
    }

    if (chromium.getActions()) |value| {
        value.print(@src(), "Actions: ");
    }

    if (chromium.getExec()) |value| {
        value.print(@src(), "Exec: ");
    }

    if (chromium.getField("Exec", null, "Desktop Action new-private-window")) |value| {
        value.print(@src(), "Exec(Desktop Action new-private-window): ");
    }

    if (chromium.getMimeTypes()) |value| {
        value.print(@src(), "Mimetypes: ");
    }

    if (chromium.getCategories()) |value| {
        value.print(@src(), "Categories: ");
    }
}

const TimeExt = "mc";
inline fn getTime() i128 {
    return std.time.microTimestamp();
}

pub fn buildAHref(gpa: Allocator, numbers_view: *View, session_num: Ctring, question_number: *Ctring) !Ctring {
    // Generates: <a class="anchor" id="1_0" href="#1_0">1.0</a>
    var nums: ArrayList(Ctring) = .empty;
    defer {
        for (nums.items) |*item| {
            item.deinit();
        }
        nums.deinit(gpa);
    }
    var has_both = false;
    numbers_view.moveBy(2, .Left); // 2 is length of "__"
    if (numbers_view.findAscii(".", null, .yes)) |idx| {
        has_both = true;
        const pair = try numbers_view.splitPairAt(idx, 1);
        // mtl.debug(@src(), "0:{f}, 1:{f}", .{pair[0], pair[1]});
        try nums.append(gpa, try pair[0].toString());
        try question_number.addView(pair[1]);
        try nums.append(gpa, try question_number.toString());
    } else {
        try nums.append(gpa, try session_num.clone(.{}));
        try question_number.addView(numbers_view.*);
        try nums.append(gpa, try question_number.toString());
    }

    var a_href = try Ctring.New("<a class=\"anchor\" id=\"");
    var sub = try nums.items[0].clone(.{});
    defer sub.deinit();
    try sub.addChar('_');
    try sub.add(nums.items[1]);
    try a_href.add(sub);
    try a_href.addAscii("\" href=\"#");
    try a_href.add(sub);
    try a_href.addAscii("\">");
    if (has_both) {
        try a_href.addView(numbers_view.*);
    } else {
        try a_href.add(nums.items[0]);
        try a_href.addChar('.');
        try a_href.add(nums.items[1]);
    }
    try a_href.addAscii("</a>");

    return a_href;
}

const Speaker = enum {
    Ra,
    Don,
    Jim,
};

const tloo_path = "/dev/tloo/";
const all_sessions = "<br><div class=session><a href=\"index.html\">Список сеансов</a></div>";

fn addSection(all: *Ctring, session_num: View, question_num: Ctring, q: Ctring, a: Ctring, notes: Ctring) !void {
    try all.addAscii("\n==========\n");
    const sep = "----\n";
    try all.addView(session_num);
    try all.addAscii(sep);
    try all.add(question_num);
    try all.addAscii(sep);
    try all.add(q);
    try all.addAscii(sep);
    try all.add(a);
    try all.addAscii(sep);
    try all.add(notes);
}

fn replace(line: *const View, offset: usize, bytes: []const u8) !Ctring {
    var ret = try Ctring.New(bytes);
    const slice_start = line.start + offset;
    try ret.addView(line.mid(slice_start));
    return ret;
}

fn addEng(to: *Ctring, line: *View, speaker: ?Speaker) !?Speaker {
    line.trimLeft(); // in case between "-en-" and "RA" there's a space
    var ret_speaking: ?Speaker = speaker;
    var added = false;
    if (speaker == null) {
        const ra = "RA";
        const q = "QUESTIONER";
        const jim = "JIM";
        // mtl.debug(@src(), "line: \"{f}\": {}-{}", .{line._(2), line.start, line.end});
        if (line.startsWithAscii(ra, .yes)) {
            added = true;
            ret_speaking = .Ra;
            var sr = try replace(line, ra.len, "<span class=ra_en>RA:</span>");
            defer sr.deinit();
            try to.add(sr);
        } else if (line.startsWithAscii(q, .yes)) {
            added = true;
            ret_speaking = .Don;
            var sr = try replace(line, q.len, "<span class=qa_en>QUESTIONER:</span>");
            defer sr.deinit();
            try to.add(sr);
        } else if (line.startsWithAscii(jim, .yes)) {
            added = true;
            ret_speaking = .Jim;
            var sr = try replace(line, jim.len, "<span class=qa_en>JIM:</span>");
            defer sr.deinit();
            try to.add(sr);
        }
    }
    
    if (!added) {
        try to.addView(line.*);
    }

    return ret_speaking;
}

fn addRus(to: *Ctring, line: *View, speaker: ?Speaker) !void {
    line.trimLeft();
    var text = Ctring.Empty();
    defer text.deinit();
    if (speaker) |s| switch(s) {
        .Ra => {
            try text.addUtf8("<span class=ra_ru>Ра:</span>");
        },
        .Don => {
            try text.addUtf8("<span class=qa_ru>Собеседник:</span>");
        },
        .Jim => {
            try text.addUtf8("<span class=qa_ru>Джим:</span>");
        },
    };

    try text.addView(line.*);
    try to.add(text);
}

test "Translate En to Ru" {
    if (false)
        return error.SkipZigTest;

    const gpa = std.testing.allocator; 
    const io = std.testing.io;
    const env = std.testing.environ;
    try RunApp(gpa, io, env);
}

pub fn RunApp(gpa: Allocator, io: std.Io, env: std.process.Environ) !void {
    Ctring.Init(gpa);
    
    var subpath = try Ctring.Ascii("/dev/tloo/raw/");
    defer subpath.deinit();
    
    var dirpath = try mio.getHome2(gpa, env, subpath);
    defer dirpath.deinit(); 
    
    const spr_subpath = try Ctring.New("/spreadsheet.txt");
    defer spr_subpath.deinit();
    const spreadsheet_path: Ctring = try mio.getHome2(gpa, env, spr_subpath);
    defer spreadsheet_path.deinit();
    const format: ?Ctring = null;//spreadsheet_path;

    var dir = try mio.openDir2(gpa, io, dirpath);
    defer dir.close(io);

    const Work = enum { 
        OnlyLast,
        OneSpecific,
        All,
    };
    const work = if (format != null) Work.All else Work.OneSpecific;
    var last_filename: ?*Ctring = null;

    if (work == .OneSpecific) {
        var name = try Ctring.Ascii("session_32.txt");
        defer name.deinit();
        return Translate(gpa, io, format, dirpath, name, env);
    }

    var file_numbers: ArrayList(isize) = .empty;
    defer file_numbers.deinit(gpa);
    
    const Map = std.AutoArrayHashMapUnmanaged(isize, Ctring);
    const SortByValue = struct {
        map: *const Map,

        pub fn lessThan(ctx: @This(), a_index: usize, b_index: usize) bool {
            const keys = ctx.map.keys();
            return keys[a_index] < keys[b_index];
        }
    };
    var map: Map = .empty;
    defer {
        var it = map.iterator();
        while (it.next()) |entry| {
           const fname = entry.value_ptr.*;
           fname.deinit();
        }
        map.deinit(gpa);
    }


    var greatest: ?isize = null;
    var dir_iter = dir.iterate();
    while (try dir_iter.next(io)) |entry| {
        var current_fname = try Ctring.New(entry.name);
        defer current_fname.deinit();
        
        const num_view = GetSessionNumber(&current_fname) orelse continue;
        const num = num_view.parseInt(isize, 10) catch continue;
        try file_numbers.append(gpa, num);

        if (work == .OnlyLast) {
            if (greatest) |gr| {
                if (num > gr) {
                    if (last_filename) |*ln| {
                        ln.deinit();
                    }
                    last_filename = try current_fname.toString();
                    greatest = num;
                }
            } else {
                if (last_filename) |*ln| {
                    ln.deinit();
                }
                last_filename = try current_fname.toString();
                greatest = num;
            }
        } else {
            try map.put(gpa, num, try current_fname.toString());
            // try Translate(gpa, io, format, dirpath, current_fname, env);
        }
    }

    if (last_filename) |fname| {
        try Translate(gpa, io, format, dirpath, fname.*, env);
        fname.deinit();
    }

    map.sort(SortByValue{ .map = &map });
    var it = map.iterator();
    while (it.next()) |entry| {
        const fname = entry.value_ptr.*;
        try Translate(gpa, io, format, dirpath, fname, env);
    }


    std.mem.sort(isize, file_numbers.items, {}, std.sort.asc(isize));
    try CreateHtmlIndex(gpa, io, file_numbers, env);
}

fn CreateHtmlIndex(alloc: Allocator, io: std.Io, numbers: ArrayList(isize), env: std.process.Environ) !void {
    var html = Ctring.Empty();
    defer html.deinit();
    try html.addUtf8(
        \\<!DOCTYPE html>
        \\<head>
        \\  <title>Закон Одного</title>
        \\  <meta charset="UTF-8"/>
        \\  <link rel="stylesheet" href="styles.css">
        \\</head>
        \\<body>
        \\<div class=center_title>Книга "Закон Одного" (Материалы Ра)</div>
        \\<br>
        \\<a href="intro.html">Предисловие</a>
        \\<br><br>
        \\<div class=session_date>Список сеансов</div><br>
        \\
    );

    var buf: [32]u8 = undefined;
    for (numbers.items) |number| {
        const num_str = try std.fmt.bufPrint(&buf, "{d}", .{number});

        try html.addAscii("<a href=\"");
        var session_en = try Ctring.Ascii("session_");
        defer session_en.deinit();
        try session_en.addAscii(num_str);
        try session_en.addAscii(".html");

        try html.add(session_en);
        try html.addAscii("\">");

        var text = try Ctring.New("Сеанс ");
        defer text.deinit();
        try text.addAscii(num_str);
        
        try html.add(text);
        try html.addAscii("</a><br>\n");
    }

    try html.addUtf8(
        \\<br><br>
        \\<a href="epilogue.html">Эпилог</a>
        \\<br><br>
        \\<a href="glossary.html">Словарь</a>
        \\<br><br>
        \\<a href="images/tarot.html">Карты Таро</a>
        \\<br><br>
    );

    try html.addUtf8(
        \\ <br><hr/><br>
        \\
        \\ <span class=book_footnote>Сноски из книги оригинала внесены прямо в текст и имеют такой
        \\фон и окраску поскольку это HTML и не делится на страницы, а на сеансы.</span>
        \\
        \\<p/>
        \\<span class=pp>Пояснения переводчика имеют такой фон и окраску.</span>
        \\
        \\ <br><br><br><br><br>
        \\<div style="font-size:12px;">Переводчик: binkiepinkie1917 AT gmail DOT com<br>
        \\ Перевод доступен на: <a href="https://github.com/f35f22fan/tloo">
        \\https://github.com/f35f22fan/tloo</a>
        \\<br><br>
        \\Чтобы начинающие могли легче и правильнее понять содержимое книги переводчик
        \\добавил в содержимое книги свои пояснения, выделенные другим цветом
        \\в том числе чтобы те кому это не нужно
        \\могли легко это пропускать. Эти пояснения являются
        \\лишь мнением переводчика в надежде помочь начинающим.</div>
    );
    try html.addAscii("</body></html>");

    var relative_path = try Ctring.New(tloo_path);
    defer relative_path.deinit();
    try relative_path.addAscii("index.html");

    var save_to_path = try mio.getHome2(alloc, env, relative_path);
    defer save_to_path.deinit();

    var utf8 = try save_to_path.toBytes(alloc, .{});
    defer utf8.deinit(alloc);

    const out_file = try std.Io.Dir.createFileAbsolute(io, utf8.items, .{});
    defer out_file.close(io);

    var byte_buf = try html.toBytes(alloc, .{});
    defer byte_buf.deinit(alloc);
    try out_file.writeStreamingAll(io, byte_buf.items);
}

fn GetSessionNumber(filename: *const Ctring) ?Ctring.View {
    const start = filename.findAscii("_", .{}, .yes) orelse return null;
    const end = filename.findAscii(".", .{.start = start + 1}, .yes) orelse return null;
    return filename.view(start + 1, end);
}

fn Translate(gpa: Allocator, io: std.Io, spreadsheet_path: ?Ctring, dirpath: Ctring, filename: Ctring, env: std.process.Environ) !void {
    const session_num = GetSessionNumber(&filename);
    if (session_num == null and spreadsheet_path != null) {
        return;
    }
    var txt_fullpath = try dirpath.Add(filename);
    defer txt_fullpath.deinit();
    mtl.debug(@src(), "{f}, name:{f}", .{txt_fullpath._(1), filename._(2)});
    var contents_u8 = try mio.readFile2(gpa, io, txt_fullpath);
    defer contents_u8.deinit(gpa);
    var contents = try Ctring.New(contents_u8.items[0..]);
    defer contents.deinit();

    const cview = contents.asView();
    var lines = try cview.splitAscii("\n", true);
    defer lines.deinit(gpa);
    if (lines.items.len <= 2) {
        return;
    }

    var spreadsheet_data = Ctring.Empty();
    defer spreadsheet_data.deinit();

    var html = try Ctring.Ascii(
        \\<!DOCTYPE html>
        \\<head>
        \\  <meta charset="UTF-8"/>
        \\  <link rel="stylesheet" href="styles.css">
    );
    defer html.deinit();
    
    if (session_num) |session_n| {
        try html.addUtf8("\t<title>Сеанс ");
        try html.addView(session_n);
        try html.addUtf8(" - Закон Одного</title>\n</head>\n<body><div class=center_title>Сеанс ");
        try html.addView(session_n);
        try html.addAscii("</div>\n<div class=session_date>");
        const date = lines.orderedRemove(0);
        try html.addView(date);
        try html.addAscii("</div>\n");
        try html.addUtf8(all_sessions);
    } else {
        const title = lines.orderedRemove(0);
        try html.addUtf8("\n<title>");
        try html.addView(title);
        try html.addAscii("</title>\n</head>\n<body><div class=center_title>");
        try html.addView(title);
        try html.addAscii("</div><p>");
        try html.addUtf8(all_sessions);
        try html.addAscii("<br><br>");
    }

    const new_question_prefix = "__";
    const en_prefix = "-en-";
    const ru_prefix = "-ru-";

    const LastLanguage = enum { en, ru };
    var last_lang: ?LastLanguage = null;
    var who_speaks: ?Speaker = null;
    var question_number: Ctring = Ctring.Empty();
    defer question_number.deinit();

    var ru_question = Ctring.Empty();
    defer ru_question.deinit();

    var ru_answer = Ctring.Empty();
    defer ru_answer.deinit();
    var section: i8 = 0; // 1 question (en, ru) + answer (en, ru) = 4 sections

    for (lines.items) |*line| {
        line.trimLeft();
        if (line.isEmpty()) {
            try html.addAscii("\n<p>\n");
            continue;
        }

        if (line.startsWithAscii(new_question_prefix, .yes)) {
            section = 0;
            if (last_lang != null) {
                try html.addAscii("</td>\n\t</tr>\n</table>");
            }
            last_lang = null;
            try html.addAscii("\n<table>\n\t<tr>\n\t\t<td>");
            
            if (session_num) |session_number_view| {
                const session_string = try session_number_view.toString();
                defer session_string.deinit();

                if (!question_number.isEmpty()) {
                    const notes = Ctring.Empty();
                    try addSection(&spreadsheet_data, session_number_view, question_number, ru_question,
                    ru_answer, notes);
                    ru_question.clear(.yes);
                    ru_answer.clear(.yes);
                }

                question_number.clear(.yes);
                var ahref = try buildAHref(gpa, line, session_string, &question_number);
                defer ahref.deinit();
                // mtl.debug(@src(), "ahref={f}, question_number:{f}, session_num:{f}",
                //     .{ahref._(2), question_number._(2), session_number_view._(2)});
                try html.add(ahref);
            }
            
            try html.addAscii("</td>");
        } else if (line.startsWithAscii(en_prefix, .yes)) {
            section += 1;
            if (last_lang) |lastwas| {
                if (lastwas == .ru) {
                    try html.addAscii("</td>\n\t</tr>");
                }
            } else {
                try html.addAscii("\n\t\t<td class=\"eng\">");
            }
            
            if (last_lang != null) {
                try html.addAscii("\n\t<tr>\n\t\t<td></td>\n\t\t<td class=\"eng\">");
            }

            last_lang = .en;
            const from: usize = line.start + en_prefix.len;
            var en_text = line.mid(from);
            who_speaks = try addEng(&html, &en_text, null);
        } else if (line.startsWithAscii(ru_prefix, .yes)) {
            section += 1;
            last_lang = .ru;
            try html.addAscii("</td>\n\t</tr>\n\t<tr>\n\t\t<td></td>\n\t\t<td class=\"rus\">");
            const from: usize = line.start + ru_prefix.len;
            var ru_text = line.mid(from);
            try addRus(&html, &ru_text, who_speaks);
            
            if (who_speaks == .Ra) {
                try ru_answer.addView(ru_text);
            } else {
                try ru_question.addView(ru_text);
            }
        } else if (last_lang) |lw| {
            if (lw == .en) {
                try html.addChar('\n');
                who_speaks = try addEng(&html, line, who_speaks);
            } else if (lw == .ru) {
                try html.addChar('\n');
                try addRus(&html, line, null);
                if (who_speaks == .Ra) {
                    try ru_answer.addChar(' ');
                    try ru_answer.addView(line.*);
                } else {
                    try ru_question.addChar(' ');
                    try ru_question.addView(line.*);
                }
            }
        } else {
            mtl.debug(@src(), "last lang is null", .{});
        }
    }

    if (!ru_answer.isEmpty()) {
        const notes = Ctring.Empty();
        if (session_num) |view| {
            try addSection(&spreadsheet_data, view, question_number, ru_question,
                ru_answer, notes);
        }
    }
    // mtl.debug(@src(), "{f}", .{spreadsheet_data});

    try html.addAscii("</td>\n\t</tr>\n</table>\n\n");
    try html.addAscii("<br><br><br>");
    try html.addUtf8(all_sessions);
    try html.addAscii("</body></html>");

    if (spreadsheet_path) |path| {
        mtl.debug(@src(), "Save To={f}", .{path});
        var path_utf8 = try path.toBytes(gpa, .{});
        defer path_utf8.deinit(gpa);
        const out_file = try std.Io.Dir.createFileAbsolute(io, path_utf8.items, .{.truncate = false});
        defer out_file.close(io);
        var byte_buf = try spreadsheet_data.toBytes(gpa, .{});
        defer byte_buf.deinit(gpa);

        // try out_file.writeStreamingAll(io, byte_buf.items);
        try mio.writeAll(io, out_file, byte_buf.items, .No);
    } else {
        var html_filename = try filename.clone(.{});
        defer html_filename.deinit();
        try html_filename.changeToAsciiExtension(".html");
        var relative_path = try Ctring.New(tloo_path);
        defer relative_path.deinit();
        try relative_path.add(html_filename);

        var save_to_path = try mio.getHome2(gpa, env, relative_path);
        defer save_to_path.deinit();

        var utf8 = try save_to_path.toBytes(gpa, .{});
        defer utf8.deinit(gpa);

        const out_file = try std.Io.Dir.createFileAbsolute(io, utf8.items, .{});
        defer out_file.close(io);

        var byte_buf = try html.toBytes(gpa, .{});
        defer byte_buf.deinit(gpa);

        try out_file.writeStreamingAll(io, byte_buf.items);
    }
}
