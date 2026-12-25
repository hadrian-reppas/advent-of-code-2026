const std = @import("std");
const Dir = @import("util.zig").Dir;

const DoorDistances = std.EnumArray(Dir, ?u64);
const Distances = std.EnumArray(Dir, DoorDistances);
const DistanceMap = std.AutoHashMap(u8, Distances);
const Node = struct { index: usize, dir: Dir };

const Entry = struct {
    node: Node,
    distance: u64,

    fn compare(_: void, a: Entry, b: Entry) std.math.Order {
        return std.math.order(a.distance, b.distance);
    }
};
const Queue = std.PriorityQueue(Entry, void, Entry.compare);

const recursion_depth = 8;

const Room = struct {
    recursive: []u8,
    mundane: []bool,
    width: usize,
    height: usize,

    fn deinit(self: Room, gpa: std.mem.Allocator) void {
        gpa.free(self.recursive);
        gpa.free(self.mundane);
    }

    fn getDoors(self: Room) std.EnumArray(Dir, usize) {
        const row = self.height / 2;
        const col = self.width / 2;
        return .init(.{
            .up = col,
            .down = self.width * (self.height - 1) + col,
            .left = self.width * row,
            .right = self.width * row + self.width - 1,
        });
    }

    fn getDistances(self: Room, gpa: std.mem.Allocator, map: ?DistanceMap) !Distances {
        var distances: Distances = undefined;
        for (std.enums.values(Dir)) |start| {
            const d = if (map) |m|
                try self.distancesRecursive(gpa, m, start)
            else
                try self.distancesMundane(gpa, start);
            distances.set(start, d);
        }
        return distances;
    }

    fn distancesMundane(self: Room, gpa: std.mem.Allocator, start: Dir) !DoorDistances {
        const doors = self.getDoors();
        const distance = try gpa.alloc(?u64, self.mundane.len);
        defer gpa.free(distance);
        @memset(distance, null);
        var queue: std.Deque(usize) = .empty;
        defer queue.deinit(gpa);

        distance[doors.get(start)] = 0;
        try queue.pushBack(gpa, doors.get(start));
        while (queue.popFront()) |index| {
            for (std.enums.values(Dir)) |dir| {
                const next = dir.step(index, self.width, self.height) orelse continue;
                if (self.mundane[next] and distance[next] == null) {
                    distance[next] = distance[index].? + 1;
                    try queue.pushBack(gpa, next);
                }
            }
        }

        var out: DoorDistances = undefined;
        for (std.enums.values(Dir)) |end| out.set(end, distance[doors.get(end)]);
        return out;
    }

    fn distancesRecursive(
        self: Room,
        gpa: std.mem.Allocator,
        map: DistanceMap,
        start: Dir,
    ) !DoorDistances {
        const doors = self.getDoors();
        const dist = try gpa.alloc(DoorDistances, self.recursive.len);
        defer gpa.free(dist);
        @memset(dist, .initFill(null));
        var queue: Queue = .empty;
        defer queue.deinit(gpa);

        try insert(gpa, &queue, dist, .{ .index = doors.get(start), .dir = start }, 0);
        while (queue.pop()) |e| {
            const node = e.node;
            if (e.distance > dist[node.index].get(node.dir).?) continue;

            const inner = map.get(self.recursive[node.index]) orelse return error.InvalidInput;
            for (std.enums.values(Dir)) |dir| {
                const d = inner.get(node.dir).get(dir) orelse continue;
                try insert(gpa, &queue, dist, .{ .index = node.index, .dir = dir }, e.distance + d);
            }
            if (node.dir.step(node.index, self.width, self.height)) |index| {
                try insert(
                    gpa,
                    &queue,
                    dist,
                    .{ .index = index, .dir = node.dir.opposite() },
                    e.distance + 1,
                );
            }
        }

        var out: DoorDistances = undefined;
        for (std.enums.values(Dir)) |end| out.set(end, dist[doors.get(end)].get(end));
        return out;
    }

    fn insert(gpa: std.mem.Allocator, queue: *Queue, dist: []DoorDistances, node: Node, distance: u64) !void {
        const slot = dist[node.index].getPtr(node.dir);
        if (slot.*) |old| if (old <= distance) return;
        slot.* = distance;
        try queue.push(gpa, .{ .node = node, .distance = distance });
    }
};

const Rooms = std.AutoHashMap(u8, Room);

fn deinitRooms(rooms: *Rooms) void {
    var it = rooms.valueIterator();
    while (it.next()) |room| room.deinit(rooms.allocator);
    rooms.deinit();
}

fn parseRoom(gpa: std.mem.Allocator, reader: *std.Io.Reader) !struct { u8, Room } {
    const label = try reader.takeDelimiter('\n') orelse return error.InvalidInput;
    if (label.len < 7) return error.InvalidInput;
    _ = try reader.takeDelimiter('\n');

    var recursive: std.ArrayList(u8) = .empty;
    errdefer recursive.deinit(gpa);
    var width: usize = 0;
    var height: usize = 0;
    while (true) {
        const line = try reader.takeDelimiter('\n') orelse return error.InvalidInput;
        if (line.len == 0) break;
        if (width != 0 and width != line.len) return error.InvalidInput;
        width = line.len;
        height += 1;
        try recursive.appendSlice(gpa, line);
    }

    var mundane: std.ArrayList(bool) = .empty;
    errdefer mundane.deinit(gpa);
    for (0..height) |_| {
        const line = try reader.takeDelimiter('\n') orelse return error.InvalidInput;
        if (width != line.len) return error.InvalidInput;
        for (line) |c| try mundane.append(gpa, c == '.');
    }

    if (reader.buffered().len > 0) {
        const line1 = try reader.takeDelimiter('\n') orelse return error.InvalidInput;
        const line2 = try reader.takeDelimiter('\n') orelse return error.InvalidInput;
        if (line1.len != 0 or line2.len != 0) return error.InvalidInput;
    }

    return .{ label[6], .{
        .recursive = try recursive.toOwnedSlice(gpa),
        .mundane = try mundane.toOwnedSlice(gpa),
        .width = width,
        .height = height,
    } };
}

fn parse(gpa: std.mem.Allocator, input: []const u8) !Rooms {
    var reader = std.Io.Reader.fixed(input);
    var rooms: Rooms = .init(gpa);
    errdefer deinitRooms(&rooms);
    while (reader.buffered().len != 0) {
        const c, const room = try parseRoom(gpa, &reader);
        errdefer room.deinit(gpa);
        try rooms.put(c, room);
    }
    return rooms;
}

pub fn part1(gpa: std.mem.Allocator, input: []const u8) !u64 {
    var rooms = try parse(gpa, input);
    defer deinitRooms(&rooms);
    var map: DistanceMap = .init(gpa);
    defer map.deinit();

    for (0..recursion_depth + 2) |level| {
        var new_map: DistanceMap = .init(gpa);
        errdefer new_map.deinit();
        var it = rooms.iterator();
        while (it.next()) |e| {
            const distances = try e.value_ptr.getDistances(gpa, if (level == 0) null else map);
            try new_map.put(e.key_ptr.*, distances);
        }
        map.deinit();
        map = new_map;
    }
    const distances = map.get('T') orelse return error.InvalidInput;
    return distances.get(.left).get(.right) orelse error.InvalidInput;
}

pub fn part2(gpa: std.mem.Allocator, input: []const u8) !u64 {
    _ = gpa;
    _ = input;
    return 0;
}
