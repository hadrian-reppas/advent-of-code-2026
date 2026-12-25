const std = @import("std");

pub fn main(init: std.process.Init) !void {
    try run(@import("day01.zig"), "day01", init.gpa, init.io);
    try run(@import("day02.zig"), "day02", init.gpa, init.io);
    try run(@import("day03.zig"), "day03", init.gpa, init.io);
    try run(@import("day04.zig"), "day04", init.gpa, init.io);
    try run(@import("day05.zig"), "day05", init.gpa, init.io);
    try run(@import("day06.zig"), "day06", init.gpa, init.io);
    try run(@import("day07.zig"), "day07", init.gpa, init.io);
    try run(@import("day08.zig"), "day08", init.gpa, init.io);
    try run(@import("day09.zig"), "day09", init.gpa, init.io);
    try run(@import("day10.zig"), "day10", init.gpa, init.io);
    try run(@import("day11.zig"), "day11", init.gpa, init.io);
    try run(@import("day12.zig"), "day12", init.gpa, init.io);
}

fn run(
    comptime module: type,
    comptime day: []const u8,
    gpa: std.mem.Allocator,
    io: std.Io,
) !void {
    const input = try std.Io.Dir.cwd().readFileAlloc(
        io,
        "inputs/" ++ day ++ ".txt",
        gpa,
        .unlimited,
    );
    defer gpa.free(input);

    const p1 = try module.part1(gpa, input);
    const p2 = try module.part2(gpa, input);

    var buffer: [256]u8 = undefined;
    var stdout_writer = std.Io.File.stdout().writer(io, &buffer);
    const stdout = &stdout_writer.interface;
    try stdout.print(
        "{s}:\n  part1: " ++ spec(@TypeOf(p1)) ++ "\n  part2: " ++ spec(@TypeOf(p2)) ++ "\n",
        .{ day, p1, p2 },
    );
    try stdout.flush();
}

fn spec(comptime T: type) []const u8 {
    return if (std.meta.hasMethod(T, "format")) "{f}" else "{}";
}
