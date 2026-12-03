const std = @import("std");

const Entry = struct {
    value: u64 = undefined,
    count: u64 = 0,
};

fn decreasingByCount(_: void, a: Entry, b: Entry) bool {
    return a.count > b.count;
}

fn increasingByCount(_: void, a: Entry, b: Entry) bool {
    if (a.count > 0 and b.count == 0) {
        return true;
    } else if (a.count == 0 and b.count > 0) {
        return false;
    } else {
        return a.count < b.count;
    }
}

pub fn productOfFirstThreeCounts(
    input: []const u8,
    comptime lessThanFn: fn (void, lhs: Entry, rhs: Entry) bool,
) !u64 {
    var reader = std.Io.Reader.fixed(input);
    var entries: [1000]Entry = .{Entry{}} ** 1000;

    while (try reader.takeDelimiter('\n')) |line| {
        const id = try std.fmt.parseInt(u64, line, 10);
        entries[id].value = id;
        entries[id].count += 1;
    }

    std.mem.sort(Entry, &entries, {}, lessThanFn);
    return entries[0].value * entries[1].value * entries[2].value;
}

pub fn part1(_: std.mem.Allocator, input: []const u8) !u64 {
    return productOfFirstThreeCounts(input, decreasingByCount);
}

pub fn part2(_: std.mem.Allocator, input: []const u8) !u64 {
    return productOfFirstThreeCounts(input, increasingByCount);
}
