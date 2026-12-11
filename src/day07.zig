const std = @import("std");
const Point = @import("util.zig").Point;

fn Instr(comptime Loc: type) type {
    return union(enum) {
        absolute: Point,
        relative: struct { di: i64, dj: i64, loc: Loc },
        between: struct { loc1: Loc, loc2: Loc },
    };
}

fn Item(comptime Loc: type) type {
    return struct {
        loc: Loc,
        instr: Instr(Loc),
    };
}

fn translate(map: *std.StringHashMap(usize), item: Item([]const u8)) !Item(usize) {
    const loc = (try map.getOrPutValue(item.loc, map.count())).value_ptr.*;
    switch (item.instr) {
        .absolute => |a| {
            return .{
                .loc = loc,
                .instr = .{ .absolute = .{ .i = a.i, .j = a.j } },
            };
        },
        .relative => |r| {
            const loc2 = (try map.getOrPutValue(r.loc, map.count())).value_ptr.*;
            return .{
                .loc = loc,
                .instr = .{ .relative = .{ .di = r.di, .dj = r.dj, .loc = loc2 } },
            };
        },
        .between => |b| {
            const loc1 = (try map.getOrPutValue(b.loc1, map.count())).value_ptr.*;
            const loc2 = (try map.getOrPutValue(b.loc2, map.count())).value_ptr.*;
            return .{
                .loc = loc,
                .instr = .{ .between = .{ .loc1 = loc1, .loc2 = loc2 } },
            };
        },
    }
}

fn parseItem(line: []const u8) !Item([]const u8) {
    var reader = std.Io.Reader.fixed(line);
    const loc = try reader.takeDelimiter(' ') orelse return error.InvalidInput;
    _ = try reader.takeDelimiter(' ');
    const token = try reader.takeDelimiter(' ') orelse return error.InvalidInput;
    switch (token[0]) {
        'a' => {
            const i_str = try reader.takeDelimiter(',') orelse return error.InvalidInput;
            const j_str = reader.buffered();
            return .{ .loc = loc, .instr = .{ .absolute = .{
                .i = try std.fmt.parseInt(i64, i_str, 10),
                .j = try std.fmt.parseInt(i64, j_str, 10),
            } } };
        },
        'b' => {
            const loc1 = try reader.takeDelimiter(' ') orelse return error.InvalidInput;
            _ = try reader.takeDelimiter(' ');
            const loc2 = reader.buffered();
            return .{ .loc = loc, .instr = .{ .between = .{ .loc1 = loc1, .loc2 = loc2 } } };
        },
        '+', '-' => {
            var token_reader = std.Io.Reader.fixed(token);
            const di_str = try token_reader.takeDelimiter(',') orelse return error.InvalidInput;
            const dj_str = token_reader.buffered();
            _ = try reader.takeDelimiter(' ');
            const relative_loc = reader.buffered();
            return .{ .loc = loc, .instr = .{ .relative = .{
                .di = try std.fmt.parseInt(i64, di_str, 10),
                .dj = try std.fmt.parseInt(i64, dj_str, 10),
                .loc = relative_loc,
            } } };
        },
        else => return error.InvalidInput,
    }
}

const Term = struct {
    loc: usize,
    coeff: i64,

    fn asc(_: void, a: Term, b: Term) bool {
        return a.loc < b.loc;
    }
};

const Row = struct {
    lhs: std.ArrayList(Term),
    rhs: i64,

    fn find(self: Row, loc: usize) ?*Term {
        for (self.lhs.items) |*term| {
            if (term.loc == loc) return term;
        }
        return null;
    }

    fn linearComb(gpa: std.mem.Allocator, a1: i64, row1: Row, a2: i64, row2: Row) !Row {
        const r1 = row1.lhs.items;
        const r2 = row2.lhs.items;

        var out: std.ArrayList(Term) = try .initCapacity(gpa, r1.len + r2.len);
        errdefer out.deinit(gpa);

        var i: usize = 0;
        var j: usize = 0;
        while (i < r1.len or j < r2.len) {
            var term: Term = undefined;
            if (j == r2.len or (i < r1.len and r1[i].loc < r2[j].loc)) {
                term = .{ .loc = r1[i].loc, .coeff = a1 * r1[i].coeff };
                i += 1;
            } else if (i == r1.len or r2[j].loc < r1[i].loc) {
                term = .{ .loc = r2[j].loc, .coeff = a2 * r2[j].coeff };
                j += 1;
            } else {
                term = .{ .loc = r1[i].loc, .coeff = a1 * r1[i].coeff + a2 * r2[j].coeff };
                i += 1;
                j += 1;
            }
            if (term.coeff != 0) out.appendAssumeCapacity(term);
        }

        var rhs = a1 * row1.rhs + a2 * row2.rhs;

        var g: u64 = @abs(rhs);
        for (out.items) |t| g = std.math.gcd(g, @abs(t.coeff));
        if (g > 1) {
            const d: i64 = @intCast(g);
            for (out.items) |*t| t.coeff = @divExact(t.coeff, d);
            rhs = @divExact(rhs, d);
        }

        return .{ .lhs = out, .rhs = rhs };
    }
};

const Problem = struct {
    i: std.ArrayList(Row),
    j: std.ArrayList(Row),

    fn deinit(self: *Problem, gpa: std.mem.Allocator) void {
        for (self.i.items) |*row| row.lhs.deinit(gpa);
        for (self.j.items) |*row| row.lhs.deinit(gpa);
        self.i.deinit(gpa);
        self.j.deinit(gpa);
    }
};

fn lhs(gpa: std.mem.Allocator, terms: anytype) !std.ArrayList(Term) {
    var out: std.ArrayList(Term) = .empty;
    errdefer out.deinit(gpa);
    inline for (terms) |t| {
        try out.append(gpa, .{ .loc = t.@"0", .coeff = t.@"1" });
    }
    std.mem.sort(Term, out.items, {}, Term.asc);
    return out;
}

fn parse(gpa: std.mem.Allocator, input: []const u8) !Problem {
    var reader = std.Io.Reader.fixed(input);
    var loc_map: std.StringHashMap(usize) = .init(gpa);
    defer loc_map.deinit();
    try loc_map.put("SHOVEL", 0);
    try loc_map.put("X", 1);
    var i_rows: std.ArrayList(Row) = .empty;
    errdefer i_rows.deinit(gpa);
    var j_rows: std.ArrayList(Row) = .empty;
    errdefer j_rows.deinit(gpa);
    while (try reader.takeDelimiter('\n')) |line| {
        const raw_item = try parseItem(line);
        const item = try translate(&loc_map, raw_item);
        const i_row, const j_row = switch (item.instr) {
            .absolute => |a| .{
                Row{ .lhs = try lhs(gpa, .{.{ item.loc, 1 }}), .rhs = a.i },
                Row{ .lhs = try lhs(gpa, .{.{ item.loc, 1 }}), .rhs = a.j },
            },
            .relative => |r| .{
                Row{ .lhs = try lhs(gpa, .{ .{ item.loc, 1 }, .{ r.loc, -1 } }), .rhs = r.di },
                Row{ .lhs = try lhs(gpa, .{ .{ item.loc, 1 }, .{ r.loc, -1 } }), .rhs = r.dj },
            },
            .between => |b| .{
                Row{ .lhs = try lhs(gpa, .{ .{ item.loc, 2 }, .{ b.loc1, -1 }, .{ b.loc2, -1 } }), .rhs = 0 },
                Row{ .lhs = try lhs(gpa, .{ .{ item.loc, 2 }, .{ b.loc1, -1 }, .{ b.loc2, -1 } }), .rhs = 0 },
            },
        };
        try i_rows.append(gpa, i_row);
        try j_rows.append(gpa, j_row);
    }
    return .{ .i = i_rows, .j = j_rows };
}

fn eliminatePivots(gpa: std.mem.Allocator, pivots: std.AutoHashMap(usize, Row), row: *Row) !void {
    blk: while (true) {
        for (row.lhs.items) |*row_term| {
            const pivot = row_term.loc;
            if (pivots.getPtr(pivot)) |pivot_row| {
                const pivot_term = pivot_row.find(pivot) orelse continue;
                const new_row = try Row.linearComb(gpa, pivot_term.coeff, row.*, -row_term.coeff, pivot_row.*);
                row.lhs.deinit(gpa);
                row.* = new_row;
                continue :blk;
            }
        }
        return;
    }
}

fn solve(gpa: std.mem.Allocator, rows: *std.ArrayList(Row), target: usize) !i64 {
    var pivots: std.AutoHashMap(usize, Row) = .init(gpa);
    defer {
        var values = pivots.valueIterator();
        while (values.next()) |row| row.lhs.deinit(gpa);
        pivots.deinit();
    }
    while (rows.pop()) |r| {
        var row = r;
        errdefer row.lhs.deinit(gpa);
        try eliminatePivots(gpa, pivots, &row);
        if (row.lhs.items.len == 0) {
            if (row.rhs != 0) return error.InvalidInput;
            row.lhs.deinit(gpa);
            continue;
        }
        const pivot_term = row.lhs.items[0];
        var it = pivots.iterator();
        while (it.next()) |e| {
            const term = e.value_ptr.find(pivot_term.loc) orelse continue;
            const new_row = try Row.linearComb(gpa, pivot_term.coeff, e.value_ptr.*, -term.coeff, row);
            e.value_ptr.lhs.deinit(gpa);
            e.value_ptr.* = new_row;
        }
        try pivots.put(pivot_term.loc, row);
    }
    const pivot = pivots.get(target) orelse return error.InvalidInput;
    if (pivot.lhs.items.len != 1) return error.InvalidInput;
    return @divExact(pivot.rhs, pivot.lhs.items[0].coeff);
}

fn find(gpa: std.mem.Allocator, input: []const u8, target: usize) !Point {
    var problem = try parse(gpa, input);
    defer problem.deinit(gpa);
    return .{
        .i = try solve(gpa, &problem.i, target),
        .j = try solve(gpa, &problem.j, target),
    };
}

pub fn part1(gpa: std.mem.Allocator, input: []const u8) !Point {
    return find(gpa, input, 0);
}

pub fn part2(gpa: std.mem.Allocator, input: []const u8) !Point {
    return find(gpa, input, 1);
}
