const std = @import("std");
const Dir = @import("util.zig").Dir;

const BroadcastEntry = struct {
    robots: []const usize,
    cost: u64,
    score: u64,

    fn compare(_: void, a: BroadcastEntry, b: BroadcastEntry) std.math.Order {
        return std.math.order(a.score, b.score);
    }
};

const RobotContext = struct {
    pub fn hash(_: RobotContext, key: []const usize) u64 {
        return std.hash.Wyhash.hash(0, std.mem.sliceAsBytes(key));
    }

    pub fn eql(_: RobotContext, a: []const usize, b: []const usize) bool {
        return std.mem.eql(usize, a, b);
    }
};

const Region = struct {
    robots: []const usize,
    shelters: []const usize,
    is_path: []const bool,
    width: usize,
    height: usize,
    min_distance: []u64,

    fn init(
        gpa: std.mem.Allocator,
        robots: []const usize,
        shelters: []const usize,
        is_path: []const bool,
        width: usize,
        height: usize,
    ) !Region {
        const unknown = std.math.maxInt(u64);
        const min_distance = try gpa.alloc(u64, is_path.len);
        errdefer gpa.free(min_distance);
        @memset(min_distance, unknown);

        const self: Region = .{
            .robots = robots,
            .shelters = shelters,
            .is_path = is_path,
            .width = width,
            .height = height,
            .min_distance = min_distance,
        };

        var queue: std.Deque(usize) = .empty;
        defer queue.deinit(gpa);
        for (shelters) |shelter| {
            try queue.pushBack(gpa, shelter);
            min_distance[shelter] = 0;
        }
        while (queue.popFront()) |index| {
            for (self.neighbors(index)) |n| {
                if (is_path[n] and min_distance[n] == unknown) {
                    min_distance[n] = min_distance[index] + 1;
                    try queue.pushBack(gpa, n);
                }
            }
        }
        return self;
    }

    fn deinit(self: Region, gpa: std.mem.Allocator) void {
        gpa.free(self.robots);
        gpa.free(self.shelters);
        gpa.free(self.is_path);
        gpa.free(self.min_distance);
    }

    fn neighbors(self: Region, index: usize) [4]usize {
        var out: [4]usize = undefined;
        for (std.enums.values(Dir), 0..) |dir, i| {
            out[i] = dir.step(index, self.width, self.height).?;
        }
        return out;
    }

    fn sumOfShortestPaths(self: Region) u64 {
        var total: u64 = 0;
        for (self.robots) |robot| {
            total += self.min_distance[robot];
        }
        return total;
    }

    fn shortestBroadcast(self: Region, gpa: std.mem.Allocator) !u64 {
        var queue: std.PriorityQueue(BroadcastEntry, void, BroadcastEntry.compare) = .empty;
        defer queue.deinit(gpa);
        var instrs: std.HashMapUnmanaged(
            []const usize,
            u64,
            RobotContext,
            std.hash_map.default_max_load_percentage,
        ) = .empty;
        defer instrs.deinit(gpa);

        var allocator: std.heap.ArenaAllocator = .init(gpa);
        defer allocator.deinit();
        const arena = allocator.allocator();

        const scratch = try gpa.alloc(usize, self.robots.len);
        defer gpa.free(scratch);

        try queue.push(gpa, .{ .robots = self.robots, .cost = 0, .score = 0 });
        try instrs.put(gpa, self.robots, 0);
        while (queue.pop()) |entry| {
            if (std.mem.eql(usize, entry.robots, self.shelters)) return entry.cost;
            if (entry.cost > instrs.get(entry.robots).?) continue;

            const cost = entry.cost + 1;
            for (std.enums.values(Dir)) |dir| {
                self.stepRobots(scratch, entry.robots, dir);
                const gop = try instrs.getOrPut(gpa, scratch);
                if (gop.found_existing and gop.value_ptr.* <= cost) continue;
                if (!gop.found_existing) gop.key_ptr.* = try arena.dupe(usize, scratch);
                gop.value_ptr.* = cost;

                const robots = gop.key_ptr.*;
                var max_distance: u64 = 0;
                for (robots) |robot| {
                    max_distance = @max(max_distance, self.min_distance[robot]);
                }
                try queue.push(gpa, .{ .robots = robots, .cost = cost, .score = cost + max_distance });
            }
        }
        return error.InvalidInput;
    }

    fn stepRobots(self: Region, out: []usize, robots: []const usize, dir: Dir) void {
        for (robots, out) |robot, *o| {
            const n = dir.step(robot, self.width, self.height).?;
            o.* = if (self.is_path[n]) n else robot;
        }
    }
};

fn deinitRegions(gpa: std.mem.Allocator, regions: []Region) void {
    for (regions) |r| r.deinit(gpa);
    gpa.free(regions);
}

fn parseRegion(gpa: std.mem.Allocator, reader: *std.Io.Reader) !Region {
    var robots: std.ArrayList(usize) = .empty;
    var shelters: std.ArrayList(usize) = .empty;
    var is_path: std.ArrayList(bool) = .empty;
    var width: ?usize = null;
    var height: usize = 0;
    errdefer robots.deinit(gpa);
    errdefer shelters.deinit(gpa);
    errdefer is_path.deinit(gpa);
    while (true) {
        const line = try reader.takeDelimiter('\n') orelse break;
        if (line.len == 0) break;
        if (width) |w| {
            if (w != line.len) return error.InvalidInput;
        } else {
            width = line.len;
        }

        for (line, 0..) |c, i| {
            const index = height * width.? + i;
            if (c == '@') {
                try robots.append(gpa, index);
            } else if (c == 'S') {
                try shelters.append(gpa, index);
            } else if (c != '.' and c != '#') {
                return error.InvalidInput;
            }
            try is_path.append(gpa, c != '#');
        }

        height += 1;
    }
    const w = width orelse return error.InvalidInput;
    const robots_owned = try robots.toOwnedSlice(gpa);
    errdefer gpa.free(robots_owned);
    const shelters_owned = try shelters.toOwnedSlice(gpa);
    errdefer gpa.free(shelters_owned);
    const is_path_owned = try is_path.toOwnedSlice(gpa);
    errdefer gpa.free(is_path_owned);
    return .init(gpa, robots_owned, shelters_owned, is_path_owned, w, height);
}

fn parse(gpa: std.mem.Allocator, input: []const u8) ![]Region {
    var reader = std.Io.Reader.fixed(input);
    var regions: std.ArrayList(Region) = .empty;
    errdefer {
        for (regions.items) |r| r.deinit(gpa);
        regions.deinit(gpa);
    }
    while (reader.buffered().len != 0) {
        const region = try parseRegion(gpa, &reader);
        errdefer region.deinit(gpa);
        try regions.append(gpa, region);
    }
    return regions.toOwnedSlice(gpa);
}

pub fn part1(gpa: std.mem.Allocator, input: []const u8) !u64 {
    const regions = try parse(gpa, input);
    defer deinitRegions(gpa, regions);
    var product: u64 = 1;
    for (regions) |region| {
        product *= region.sumOfShortestPaths();
    }
    return product;
}

pub fn part2(gpa: std.mem.Allocator, input: []const u8) !u64 {
    const regions = try parse(gpa, input);
    defer deinitRegions(gpa, regions);
    var product: u64 = 1;
    for (regions) |region| {
        product *= try region.shortestBroadcast(gpa);
    }
    return product;
}
