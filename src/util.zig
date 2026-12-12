const std = @import("std");

pub fn trimWhitespace(input: []const u8) []const u8 {
    return std.mem.trim(u8, input, &std.ascii.whitespace);
}

pub const Point = struct {
    i: i64,
    j: i64,

    pub fn shift(self: Point, di: i64, dj: i64) Point {
        return .{ .i = self.i + di, .j = self.j + dj };
    }

    pub fn shiftNTimes(comptime n: usize, points: [n]Point, di: i64, dj: i64) [n]Point {
        var out: [n]Point = undefined;
        for (0..n) |i| {
            out[i] = points[i].shift(di, dj);
        }
        return out;
    }

    pub fn format(self: Point, writer: *std.Io.Writer) std.Io.Writer.Error!void {
        try writer.print("{d},{d}", .{ self.i, self.j });
    }
};

pub const SmallString = struct {
    buffer: [256]u8 = undefined,
    len: usize = 0,

    pub fn push(self: *SmallString, c: u8) !void {
        if (self.len == self.buffer.len) return error.StringTooLong;
        self.buffer[self.len] = c;
        self.len += 1;
    }

    pub fn format(self: SmallString, writer: *std.Io.Writer) std.Io.Writer.Error!void {
        try writer.print("{s}", .{self.buffer[0..self.len]});
    }
};
