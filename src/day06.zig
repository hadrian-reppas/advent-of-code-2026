const std = @import("std");
const Point = @import("util.zig").Point;

const Graph = std.AutoHashMap(u16, [4]u16);

fn parseGraph(gpa: std.mem.Allocator, input: []const u8) !Graph {
    var reader = std.Io.Reader.fixed(input);
    var graph = Graph.init(gpa);
    errdefer graph.deinit();
    while (try reader.takeDelimiter('\n')) |line| {
        var line_reader = std.Io.Reader.fixed(line);
        const u_str = try line_reader.takeDelimiter('-') orelse
            return error.InvalidInput;
        const u = try std.fmt.parseInt(u16, u_str, 10);
        while (try line_reader.takeDelimiter(',')) |v_str| {
            const v = try std.fmt.parseInt(u16, v_str, 10);
            try insert(&graph, u, v);
            try insert(&graph, v, u);
        }
    }
    return graph;
}

fn insert(graph: *Graph, u: u16, v: u16) !void {
    const entry = try graph.getOrPutValue(u, .{ 0, 0, 0, 0 });
    const index = std.mem.findScalar(u16, entry.value_ptr, 0) orelse
        return error.InvalidInput;
    entry.value_ptr[index] = v;
}

fn firstCorner(graph: *const Graph) !u16 {
    var it = graph.iterator();
    while (it.next()) |entry| {
        if (std.mem.countScalar(u16, entry.value_ptr, 0) == 2)
            return entry.key_ptr.*;
    }
    return error.InvalidInput;
}

fn nextPerimeterNode(graph: *const Graph, current: u16, prev: u16) ?u16 {
    const a, const b, const c, _ = graph.get(current).?;
    if (c == 0) return null;
    const u, const v = if (a == prev) .{ b, c } else if (b == prev) .{ a, c } else .{ a, b };
    return if (std.mem.countScalar(u16, &graph.get(u).?, 0) == 0) v else u;
}

fn nextInteriorNode(graph: *const Graph, u: u16, v: u16, exclude: u16) !u16 {
    const u_neighbors = graph.get(u).?;
    const v_neighbors = graph.get(v).?;
    for (u_neighbors) |node| {
        if (node == 0) break;
        if (node != exclude and std.mem.findScalar(u16, &v_neighbors, node) != null) {
            return node;
        }
    }
    return error.InvalidInput;
}

fn arrangeGrid(gpa: std.mem.Allocator, input: []const u8) !std.ArrayList(std.ArrayList(u16)) {
    var graph = try parseGraph(gpa, input);
    defer graph.deinit();

    const top_left = try firstCorner(&graph);
    const south, const east, _, _ = graph.get(top_left).?;
    var grid: std.ArrayList(std.ArrayList(u16)) = .empty;
    errdefer deinitGrid(gpa, &grid);
    try grid.appendNTimes(gpa, .empty, 2);
    try grid.items[0].append(gpa, top_left);
    try grid.items[0].append(gpa, east);
    try grid.items[1].append(gpa, south);

    var prev, var current = .{ top_left, south };
    while (nextPerimeterNode(&graph, current, prev)) |next| {
        try grid.append(gpa, .empty);
        try grid.items[grid.items.len - 1].append(gpa, next);
        prev, current = .{ current, next };
    }

    prev, current = .{ top_left, east };
    while (nextPerimeterNode(&graph, current, prev)) |next| {
        try grid.items[0].append(gpa, next);
        prev, current = .{ current, next };
    }

    for (1..grid.items.len) |i| {
        for (1..grid.items[0].items.len) |j| {
            try grid.items[i].append(gpa, try nextInteriorNode(
                &graph,
                grid.items[i - 1].items[j],
                grid.items[i].items[j - 1],
                grid.items[i - 1].items[j - 1],
            ));
        }
    }
    return grid;
}

fn deinitGrid(gpa: std.mem.Allocator, grid: *std.ArrayList(std.ArrayList(u16))) void {
    for (grid.items) |*row| row.deinit(gpa);
    grid.deinit(gpa);
}

pub fn part1(gpa: std.mem.Allocator, input: []const u8) !u64 {
    var grid = try arrangeGrid(gpa, input);
    defer deinitGrid(gpa, &grid);
    return grid
        .items[grid.items.len / 2]
        .items[grid.items[0].items.len / 2];
}

const Transform = packed struct {
    flip_i: bool,
    flip_j: bool,
    rotate: bool,

    const values = blk: {
        var result: [8]Transform = undefined;
        for (0..8) |i| {
            result[i] = @bitCast(@as(u3, @intCast(i)));
        }
        break :blk result;
    };

    fn apply(self: Transform, point: Point) Point {
        const i = if (self.flip_i) -point.i else point.i;
        const j = if (self.flip_j) -point.j else point.j;
        return if (self.rotate) .{ .i = j, .j = i } else .{ .i = i, .j = j };
    }

    fn applyNTimes(self: Transform, comptime n: usize, points: [n]Point) [n]Point {
        var out: [n]Point = undefined;
        for (0..n) |i| {
            out[i] = self.apply(points[i]);
        }
        return out;
    }
};

const references = [3]Point{
    .{ .i = 47, .j = 30 },
    .{ .i = 29, .j = 59 },
    .{ .i = 56, .j = 35 },
};

pub fn part2(gpa: std.mem.Allocator, input: []const u8) !Point {
    var grid = try arrangeGrid(gpa, input);
    defer deinitGrid(gpa, &grid);

    var found: [4]?Point = @splat(null);
    for (grid.items, 0..) |row, i| {
        for (row.items, 0..) |node, j| {
            const k: usize = switch (node) {
                1 => 0,
                2 => 1,
                3 => 2,
                2026 => 3,
                else => continue,
            };
            found[k] = .{ .i = @intCast(i), .j = @intCast(j) };
        }
    }

    var waypoints: [4]Point = undefined;
    for (&waypoints, found) |*w, p| w.* = p orelse return error.InvalidInput;

    for (Transform.values) |transform| {
        const transformed = transform.applyNTimes(3, waypoints[0..3].*);
        const di = references[0].i - transformed[0].i;
        const dj = references[0].j - transformed[0].j;
        const shifted = Point.shiftNTimes(3, transformed, di, dj);
        if (std.meta.eql(references, shifted)) {
            return transform.apply(waypoints[3]).shift(di, dj);
        }
    }
    return error.InvalidInput;
}
