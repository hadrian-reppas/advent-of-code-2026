const std = @import("std");

fn minInstructions(gpa: std.mem.Allocator, code: []const u8) !u64 {
    const instrs = try gpa.alloc(u8, code.len);
    defer gpa.free(instrs);
    for (1..code.len) |i| {
        @memset(instrs[0..i], 0);
        var valid = true;
        for (code, 0..) |c, j| {
            if (c == '?') continue;
            const instr = &instrs[j % i];
            if (instr.* != 0 and instr.* != c) {
                valid = false;
                break;
            }
            instr.* = c;
        }
        if (valid) return @intCast(i);
    }
    return @intCast(code.len);
}

pub fn part1(gpa: std.mem.Allocator, input: []const u8) !u64 {
    var reader = std.Io.Reader.fixed(input);
    var total: u64 = 0;
    while (try reader.takeDelimiter('\n')) |line| {
        total += try minInstructions(gpa, line);
    }
    return total;
}

pub fn part2(gpa: std.mem.Allocator, input: []const u8) !u64 {
    var combined = try gpa.alloc(u8, input.len);
    defer gpa.free(combined);
    const removed = std.mem.replace(u8, input, "\n", "", combined);
    return minInstructions(gpa, combined[0 .. input.len - removed]);
}
