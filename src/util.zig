const std = @import("std");

pub fn trimWhitespace(input: []const u8) []const u8 {
    return std.mem.trim(u8, input, &std.ascii.whitespace);
}
