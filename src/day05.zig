const std = @import("std");

const Button = union(enum) {
    append: u8,
    multiply: u8,
    divide: u8,
    replace: struct { from: u8, to: u8 },
    octal,
    backspace,

    fn apply(self: Button, n: u64) u64 {
        return switch (self) {
            .append => |m| 10 * n + m,
            .multiply => |m| n * m,
            .divide => |m| n / m,
            .replace => |r| convertBaseAndReplace(n, 10, r.from, r.to),
            .octal => convertBaseAndReplace(n, 8, 9, 9),
            .backspace => n / 10,
        };
    }
};

fn convertBaseAndReplace(n: u64, base: u8, from: u8, to: u8) u64 {
    var coeff: u64 = 10;
    var out: u64 = if (n % base == from) to else n % base;
    var in = n / base;
    while (in > 0) {
        const d = in % base;
        in /= base;
        out += coeff * if (d == from) to else d;
        coeff *= 10;
    }
    return out;
}

fn parse(gpa: std.mem.Allocator, input: []const u8) ![]Button {
    var reader = std.Io.Reader.fixed(input);
    var buttons: std.ArrayList(Button) = .empty;
    while (try reader.takeDelimiter(' ')) |token| {
        const button = switch (token[1]) {
            '0'...'9' => if (token[2] == '-')
                Button{ .replace = .{
                    .from = token[1] - '0',
                    .to = token[4] - '0',
                } }
            else
                Button{ .append = token[1] - '0' },
            '*' => Button{ .multiply = token[2] - '0' },
            '/' => Button{ .divide = token[2] - '0' },
            'o' => .octal,
            'b' => .backspace,
            else => return error.InvalidInput,
        };
        try buttons.append(gpa, button);
    }
    return buttons.toOwnedSlice(gpa);
}

fn applyAll(
    gpa: std.mem.Allocator,
    numbers: std.AutoHashMap(u64, void),
    buttons: []const Button,
) !std.AutoHashMap(u64, void) {
    var new: std.AutoHashMap(u64, void) = .init(gpa);
    errdefer new.deinit();
    var it = numbers.keyIterator();
    while (it.next()) |n| {
        for (buttons) |button| {
            _ = try new.fetchPut(button.apply(n.*), {});
        }
    }
    return new;
}

fn sum(numbers: std.AutoHashMap(u64, void)) u64 {
    var total: u64 = 0;
    var it = numbers.keyIterator();
    while (it.next()) |n| {
        total += n.*;
    }
    return total;
}

pub fn part1(gpa: std.mem.Allocator, input: []const u8) !u64 {
    const buttons = try parse(gpa, input);
    defer gpa.free(buttons);

    var numbers: std.AutoHashMap(u64, void) = .init(gpa);
    defer numbers.deinit();
    _ = try numbers.fetchPut(0, {});

    for (0..3) |_| {
        var new = try applyAll(gpa, numbers, buttons);
        defer new.deinit();
        var it = new.keyIterator();
        while (it.next()) |n| {
            _ = try numbers.fetchPut(n.*, {});
        }
    }

    return sum(numbers);
}

pub fn part2(gpa: std.mem.Allocator, input: []const u8) !u64 {
    const buttons = try parse(gpa, input);
    defer gpa.free(buttons);

    var numbers: std.AutoHashMap(u64, void) = .init(gpa);
    defer numbers.deinit();
    var queue: std.array_hash_map.Auto(u64, void) = .empty;
    defer queue.deinit(gpa);
    try queue.put(gpa, 0, {});

    while (queue.pop()) |kv| {
        if (numbers.contains(kv.key)) continue;
        _ = try numbers.fetchPut(kv.key, {});
        for (buttons) |button| {
            const n = button.apply(kv.key);
            if (n <= 9999) _ = try queue.put(gpa, n, {});
        }
    }

    return sum(numbers);
}
