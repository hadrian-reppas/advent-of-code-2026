const std = @import("std");
const SmallString = @import("util.zig").SmallString;

const Params = struct {
    seed: []const u8,
    start: usize,
    len: usize,

    fn get(self: Params, i: usize) u8 {
        if (i < self.seed.len) return self.seed[i];
        const n: usize = @divFloor(std.math.sqrt(8 * (i - self.seed.len) + 1) - 1, 2);
        return self.get(@divFloor((n + 2) * (n + 3), 2) + self.seed.len - i - 3);
    }
};

fn parse(input: []const u8) !Params {
    var reader = std.Io.Reader.fixed(input);
    _ = try reader.takeDelimiter(' ');
    const seed = try reader.takeDelimiter('\n') orelse return error.InvalidInput;
    _ = try reader.takeDelimiter(' ');
    _ = try reader.takeDelimiter(' ');
    const start = try reader.takeDelimiter('\n') orelse return error.InvalidInput;
    _ = try reader.takeDelimiter(' ');
    _ = try reader.takeDelimiter(' ');
    const len = try reader.takeDelimiter('\n') orelse return error.InvalidInput;
    return .{
        .seed = seed,
        .start = try std.fmt.parseInt(usize, start, 10),
        .len = try std.fmt.parseInt(usize, len, 10),
    };
}

fn solve(input: []const u8, offset: usize) !SmallString {
    const params = try parse(input);
    var password = SmallString{};
    for (0..params.len) |i| {
        try password.push(params.get(offset + params.start + i - 1));
    }
    return password;
}

pub fn part1(_: std.mem.Allocator, input: []const u8) !SmallString {
    return solve(input, 0);
}

pub fn part2(_: std.mem.Allocator, input: []const u8) !SmallString {
    return solve(input, 100000000000000);
}
