const std = @import("std");
const util = @import("util.zig");

fn phaseOf(color: u8) !u64 {
    return std.mem.findScalar(u8, "roygbv", color) orelse error.InvalidInput;
}

fn nextPosition(position: u64, phase: u64) u64 {
    const next = position + 1;
    const rem = next % 6;
    const step = if (phase >= rem) phase - rem else 6 - rem + phase;
    return next + step;
}

pub fn part1(_: std.mem.Allocator, input: []const u8) !u64 {
    const waypoints = util.trimWhitespace(input);
    var position: usize = 0;
    for (waypoints) |color| {
        const phase = try phaseOf(color);
        position = nextPosition(position, phase);
    }
    return position;
}

pub fn part2(_: std.mem.Allocator, input: []const u8) !u64 {
    const waypoints = util.trimWhitespace(input);
    var counts: [6]u64 = .{0} ** 6;
    for (waypoints) |color| {
        counts[try phaseOf(color)] += 1;
    }

    var position: u64 = 0;
    for (waypoints) |_| {
        for ([_]u64{ 0, 5, 4, 3, 2, 1 }) |i| {
            const phase = (position + i) % 6;
            if (counts[phase] == 0) continue;
            counts[phase] -= 1;
            position = nextPosition(position, phase);
            break;
        }
    }
    return position;
}
