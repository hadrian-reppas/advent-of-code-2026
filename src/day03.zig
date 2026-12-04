const std = @import("std");

fn countAlignedSquaresAt(i: usize, j: usize, grid: []const []const u8) u64 {
    var count: u64 = 0;
    for (1..@min(grid.len - i, grid[0].len - j)) |n| {
        if (grid[i + n][j] == '#' and
            grid[i][j + n] == '#' and
            grid[i + n][j + n] == '#')
        {
            count += 1;
        }
    }
    return count;
}

fn countAllSquaresAt(i: usize, j: usize, grid: []const []const u8) u64 {
    const rows, const cols = .{ grid.len, grid[0].len };
    var count: u64 = 0;
    for (0..@min(rows - i, j + 1)) |n| {
        for (1..@min(cols - j, rows - i - n)) |m| {
            if (grid[i + n][j + m] == '#' and
                grid[i + m][j - n] == '#' and
                grid[i + n + m][j + m - n] == '#')
            {
                count += 1;
            }
        }
    }
    return count;
}

fn countSquares(
    gpa: std.mem.Allocator,
    input: []const u8,
    countSquaresAt: fn (i: usize, j: usize, grid: []const []const u8) u64,
) !u64 {
    var reader = std.Io.Reader.fixed(input);
    var rows: std.ArrayList([]const u8) = .empty;
    defer rows.deinit(gpa);
    while (try reader.takeDelimiter('\n')) |row| {
        try rows.append(gpa, row);
    }

    var count: u64 = 0;
    for (0..rows.items.len) |i| {
        for (0..rows.items[0].len) |j| {
            if (rows.items[i][j] == '#') {
                count += countSquaresAt(i, j, rows.items);
            }
        }
    }
    return count;
}

pub fn part1(gpa: std.mem.Allocator, input: []const u8) !u64 {
    return countSquares(gpa, input, countAlignedSquaresAt);
}

pub fn part2(gpa: std.mem.Allocator, input: []const u8) !u64 {
    return countSquares(gpa, input, countAllSquaresAt);
}
