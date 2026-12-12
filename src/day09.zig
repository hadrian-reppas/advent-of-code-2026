const std = @import("std");
const Dir = @import("util.zig").Dir;

const Connection = enum {
    linked,
    unlinked,
    unknown,

    fn matches(self: Connection, other: Connection) bool {
        return self == .unknown or other == .unknown or self == other;
    }
};

const Connections = std.enums.EnumArray(Dir, Connection);

const Cell = enum(u8) {
    @"." = '.',
    @"#" = '#',
    J = 'J',
    @"|" = '|',
    L = 'L',
    @"7" = '7',
    @"-" = '-',
    F = 'F',

    fn isDamaged(self: Cell) bool {
        return self == .@".";
    }

    fn isTrace(self: Cell) bool {
        return self != .@"." and self != .@"#";
    }

    fn connections(self: Cell) Connections {
        return switch (self) {
            .@"." => .initFill(.unknown),
            .@"#" => .initFill(.unlinked),
            .J => .init(.{ .up = .linked, .down = .unlinked, .left = .linked, .right = .unlinked }),
            .@"|" => .init(.{ .up = .linked, .down = .linked, .left = .unlinked, .right = .unlinked }),
            .L => .init(.{ .up = .linked, .down = .unlinked, .left = .unlinked, .right = .linked }),
            .@"7" => .init(.{ .up = .unlinked, .down = .linked, .left = .linked, .right = .unlinked }),
            .@"-" => .init(.{ .up = .unlinked, .down = .unlinked, .left = .linked, .right = .linked }),
            .F => .init(.{ .up = .unlinked, .down = .linked, .left = .unlinked, .right = .linked }),
        };
    }

    fn microseconds(self: Cell) u64 {
        return switch (self) {
            .@"#", .@"." => 0,
            .@"|" => 2,
            .@"-" => 3,
            .F => 5,
            .@"7" => 7,
            .L => 11,
            .J => 13,
        };
    }

    const traces = [_]Cell{ .J, .@"|", .L, .@"7", .@"-", .F };
};

const no_trace = std.math.maxInt(usize);

const IndexSet = std.array_hash_map.Auto(usize, void);

const Grid = struct {
    gpa: std.mem.Allocator,
    cells: []Cell,
    width: usize,
    height: usize,
    trace_ids: []usize = &.{},
    parents: std.ArrayList(usize) = .empty,

    fn deinit(self: *Grid) void {
        self.gpa.free(self.cells);
        self.gpa.free(self.trace_ids);
        self.parents.deinit(self.gpa);
    }

    fn fits(self: Grid, cell: Cell, index: usize, ids: ?*std.ArrayList(usize)) bool {
        const guess = cell.connections();
        for (std.enums.values(Dir)) |dir| {
            const other: Cell = if (dir.step(index, self.width, self.height)) |n|
                self.cells[n]
            else
                .@"#";
            if (!guess.get(dir).matches(other.connections().get(dir.opposite()))) return false;
        }

        const list = ids orelse return true;
        for (std.enums.values(Dir)) |dir| {
            if (guess.get(dir) != .linked) continue;
            const id = self.trace_ids[dir.step(index, self.width, self.height).?];
            if (id != no_trace) list.appendAssumeCapacity(id);
        }
        return list.items.len < 2 or self.find(list.items[0]) != self.find(list.items[1]);
    }

    fn microseconds(self: Grid) u64 {
        var total: u64 = 0;
        for (self.cells, 0..) |cell, index| {
            const i = index / self.width;
            const j = index % self.width;
            const coeff: u64 = @intCast(1 + i + 1000 * j);
            total += coeff * cell.microseconds();
        }
        return total;
    }

    fn greedyRepair(self: Grid, index: usize) bool {
        var cell: ?Cell = null;
        for (Cell.traces) |guess| {
            if (self.fits(guess, index, null)) {
                if (cell != null) return false;
                cell = guess;
            }
        }
        self.cells[index] = cell orelse return false;
        return true;
    }

    fn greedySolve(self: *Grid) !void {
        var queue: IndexSet = .empty;
        defer queue.deinit(self.gpa);
        for (self.cells, 0..) |cell, index| {
            if (cell.isDamaged()) try queue.put(self.gpa, index, {});
        }
        while (queue.pop()) |e| {
            if (!self.greedyRepair(e.key)) continue;
            for (std.enums.values(Dir)) |dir| {
                const n = dir.step(e.key, self.width, self.height) orelse continue;
                if (self.cells[n].isDamaged()) try queue.put(self.gpa, n, {});
            }
        }
    }

    fn initParents(self: *Grid) !void {
        self.trace_ids = try self.gpa.alloc(usize, self.cells.len);
        @memset(self.trace_ids, no_trace);
        for (self.cells, 0..) |cell, index| {
            if (!cell.isTrace()) continue;
            self.fillTrace(index, self.parents.items.len);
            try self.parents.append(self.gpa, self.parents.items.len);
        }
    }

    fn fillTrace(self: *Grid, index: usize, trace_id: usize) void {
        if (self.trace_ids[index] != no_trace) return;
        self.trace_ids[index] = trace_id;
        const conn = self.cells[index].connections();
        for (std.enums.values(Dir)) |dir| {
            if (conn.get(dir) != .linked) continue;
            const n = dir.step(index, self.width, self.height) orelse continue;
            if (self.cells[n].isTrace()) self.fillTrace(n, trace_id);
        }
    }

    const Undo = struct { index: usize, parent: usize, new_parent: usize };

    fn join(self: *Grid, u: usize, v: usize) Undo {
        const up = self.find(u);
        const vp = self.find(v);
        const undo: Undo = .{
            .index = vp,
            .parent = self.parents.items[vp],
            .new_parent = up,
        };
        self.parents.items[vp] = up;
        return undo;
    }

    fn unjoin(self: *Grid, undo: Undo) void {
        self.parents.items[undo.index] = undo.parent;
    }

    fn find(self: Grid, u: usize) usize {
        return if (self.parents.items[u] == u) u else self.find(self.parents.items[u]);
    }

    fn solve(self: *Grid) !void {
        try self.greedySolve();
        try self.initParents();

        var queue: IndexSet = .empty;
        defer queue.deinit(self.gpa);
        for (self.cells, 0..) |cell, index| {
            if (cell.isDamaged()) try self.dfs(&queue, index);
        }

        if (!try self.recurse(queue.keys()))
            return error.InvalidInput;
    }

    fn recurse(self: *Grid, queue: []const usize) !bool {
        if (queue.len == 0) return true;
        const index = queue[0];
        for (Cell.traces) |guess| {
            var buffer: [2]usize = undefined;
            var ids: std.ArrayList(usize) = .initBuffer(&buffer);
            if (!self.fits(guess, index, if (queue.len > 1) &ids else null)) continue;
            self.cells[index] = guess;
            var undo: ?Undo = null;
            if (ids.items.len == 2) {
                undo = self.join(ids.items[0], ids.items[1]);
                self.trace_ids[index] = undo.?.new_parent;
            } else if (ids.items.len == 1) {
                self.trace_ids[index] = ids.items[0];
            } else {
                const trace_id = self.parents.items.len;
                try self.parents.append(self.gpa, trace_id);
                self.trace_ids[index] = trace_id;
            }
            if (try self.recurse(queue[1..])) return true;
            if (undo) |u| self.unjoin(u);
            self.trace_ids[index] = no_trace;
        }
        self.cells[index] = .@".";
        return false;
    }

    fn dfs(self: Grid, queue: *IndexSet, index: usize) !void {
        if ((try queue.getOrPut(self.gpa, index)).found_existing) return;
        for (std.enums.values(Dir)) |dir| {
            const n = dir.step(index, self.width, self.height) orelse continue;
            if (self.cells[n].isDamaged()) try self.dfs(queue, n);
        }
    }
};

fn parse(gpa: std.mem.Allocator, input: []const u8) !Grid {
    var cells: std.ArrayList(Cell) = .empty;
    errdefer cells.deinit(gpa);
    var reader = std.Io.Reader.fixed(input);
    var width: ?usize = null;
    var height: usize = 0;
    while (try reader.takeDelimiter('\n')) |row| : (height += 1) {
        if ((width orelse row.len) != row.len) return error.InvalidInput;
        width = row.len;
        for (row) |c| {
            try cells.append(gpa, std.enums.fromInt(Cell, c) orelse return error.InvalidInput);
        }
    }
    return .{
        .gpa = gpa,
        .cells = try cells.toOwnedSlice(gpa),
        .width = width orelse 0,
        .height = height,
    };
}

pub fn part1(gpa: std.mem.Allocator, input: []const u8) !u64 {
    var grid = try parse(gpa, input);
    defer grid.deinit();
    try grid.greedySolve();
    return grid.microseconds();
}

pub fn part2(gpa: std.mem.Allocator, input: []const u8) !u64 {
    var grid = try parse(gpa, input);
    defer grid.deinit();
    try grid.solve();
    return grid.microseconds();
}
