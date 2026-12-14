const std = @import("std");

const Instr = struct {
    const Kind = enum { add, sub };
    const Guard = union(enum) { none, lt: i64, gt: i64 };

    kind: Kind,
    value: i64,
    guard: Guard,

    fn apply(self: Instr, acc: i64) i64 {
        switch (self.guard) {
            .gt => |v| if (acc <= v) return acc,
            .lt => |v| if (acc >= v) return acc,
            else => {},
        }
        return if (self.kind == .add) acc + self.value else self.value - acc;
    }

    fn invert(self: Instr, interval: Interval, out: *std.ArrayList(Interval)) void {
        const v = self.value;
        switch (self.guard) {
            .gt => |g| {
                appendIfNonEmpty(out, interval.start, @min(g, interval.end));
                switch (self.kind) {
                    .add => self.invertSimple(@max(v + g + 1, interval.start), interval.end, out),
                    .sub => self.invertSimple(interval.start, @min(v - g - 1, interval.end), out),
                }
            },
            .lt => |g| {
                appendIfNonEmpty(out, @max(g, interval.start), interval.end);
                switch (self.kind) {
                    .add => self.invertSimple(interval.start, @min(v + g - 1, interval.end), out),
                    .sub => self.invertSimple(@max(v - g + 1, interval.start), interval.end, out),
                }
            },
            .none => self.invertSimple(interval.start, interval.end, out),
        }
    }

    fn invertSimple(self: Instr, start: i64, end: i64, out: *std.ArrayList(Interval)) void {
        switch (self.kind) {
            .add => appendIfNonEmpty(out, start - self.value, end - self.value),
            .sub => appendIfNonEmpty(out, self.value - end, self.value - start),
        }
    }

    fn appendIfNonEmpty(out: *std.ArrayList(Interval), start: i64, end: i64) void {
        if (start <= end) out.appendAssumeCapacity(.{ .start = start, .end = end });
    }
};

fn parseInstr(line: []const u8) !Instr {
    var reader = std.Io.Reader.fixed(line);
    var instr: Instr = undefined;
    _ = try reader.take("acc = ".len);
    const token = try reader.takeDelimiter(' ') orelse return error.InvalidInput;
    if (token[0] == 'a') {
        instr.kind = .add;
        _ = try reader.take("+ ".len);
        const value = try reader.takeDelimiterExclusive(' ');
        instr.value = try std.fmt.parseInt(i64, value, 10);
    } else {
        instr.kind = .sub;
        instr.value = try std.fmt.parseInt(i64, token, 10);
        _ = try reader.take("- acc".len);
    }
    if (reader.buffered().len > 0) {
        const tokens = try reader.take(" if acc < ".len);
        const value = try std.fmt.parseInt(i64, reader.buffered(), 10);
        instr.guard = if (tokens[8] == '<') .{ .lt = value } else .{ .gt = value };
    } else {
        instr.guard = .none;
    }
    return instr;
}

fn parse(gpa: std.mem.Allocator, input: []const u8) ![]Instr {
    var reader = std.Io.Reader.fixed(input);
    var instrs: std.ArrayList(Instr) = .empty;
    errdefer instrs.deinit(gpa);
    while (try reader.takeDelimiter('\n')) |line| {
        try instrs.append(gpa, try parseInstr(line));
    }
    return instrs.toOwnedSlice(gpa);
}

const Interval = struct {
    start: i64,
    end: i64,

    fn lessThan(_: void, a: Interval, b: Interval) bool {
        return a.start < b.start;
    }
};

const IntervalSet = struct {
    intervals: []const Interval,

    fn init(gpa: std.mem.Allocator, intervals: []Interval) !IntervalSet {
        std.mem.sort(Interval, intervals, {}, Interval.lessThan);
        var normalized: std.ArrayList(Interval) = try .initCapacity(gpa, intervals.len);
        errdefer normalized.deinit(gpa);
        for (intervals) |interval| {
            if (normalized.items.len == 0 or normalized.getLast().end + 1 < interval.start) {
                normalized.appendAssumeCapacity(interval);
            } else {
                const last = &normalized.items[normalized.items.len - 1];
                last.end = @max(last.end, interval.end);
            }
        }
        return .{ .intervals = try normalized.toOwnedSlice(gpa) };
    }

    fn deinit(self: IntervalSet, gpa: std.mem.Allocator) void {
        gpa.free(self.intervals);
    }

    fn count(self: IntervalSet) usize {
        var total: usize = 0;
        for (self.intervals) |interval| {
            total += @as(usize, @intCast(interval.end - interval.start)) + 1;
        }
        return total;
    }
};

pub fn part1(gpa: std.mem.Allocator, input: []const u8) !i64 {
    const instrs = try parse(gpa, input);
    defer gpa.free(instrs);
    var acc: i64 = 2026;
    for (instrs) |instr| acc = instr.apply(acc);
    return acc;
}

pub fn part2(gpa: std.mem.Allocator, input: []const u8) !usize {
    const instrs = try parse(gpa, input);
    defer gpa.free(instrs);
    var start = [1]Interval{.{ .start = 2026, .end = 2026 }};
    var set: IntervalSet = try .init(gpa, &start);
    defer set.deinit(gpa);
    for (0..instrs.len) |i| {
        const instr = instrs[instrs.len - i - 1];
        var intervals: std.ArrayList(Interval) = try .initCapacity(gpa, 2 * set.intervals.len);
        defer intervals.deinit(gpa);
        for (set.intervals) |interval| instr.invert(interval, &intervals);

        const next: IntervalSet = try .init(gpa, intervals.items);
        set.deinit(gpa);
        set = next;
    }
    return set.count();
}
