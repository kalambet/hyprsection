const std = @import("std");
const config = @import("config.zig");

pub fn show(allocator: std.mem.Allocator, cfg: config.Config) !?[]const u8 {
    const cmd_parts = try parseCommand(allocator, cfg.ui.command);
    defer allocator.free(cmd_parts);

    var child = std.process.Child.init(cmd_parts, allocator);
    child.stdin_behavior = .Pipe;
    child.stdout_behavior = .Pipe;
    child.stderr_behavior = .Ignore;

    try child.spawn();

    const stdin = child.stdin orelse return error.NoStdin;
    var writer_buf: [4096]u8 = undefined;
    var writer = stdin.writer(&writer_buf);

    for (cfg.browsers) |browser| {
        if (browser.icon) |icon| {
            try writer.interface.print("{s}\x00icon\x1f{s}\n", .{ browser.name, icon });
        } else {
            try writer.interface.print("{s}\n", .{browser.name});
        }
    }
    try writer.interface.flush();
    child.stdin.?.close();
    child.stdin = null;

    const stdout = child.stdout orelse return error.NoStdout;
    var output_buf: [4096]u8 = undefined;
    const bytes_read = stdout.readAll(&output_buf) catch 0;
    const output = output_buf[0..bytes_read];

    const term = try child.wait();
    if (term.Exited != 0) {
        return null;
    }

    const selection = std.mem.trim(u8, output, " \t\r\n");
    if (selection.len == 0) {
        return null;
    }

    for (cfg.browsers) |browser| {
        if (std.mem.eql(u8, browser.name, selection)) {
            return browser.id;
        }
    }

    return null;
}

fn parseCommand(allocator: std.mem.Allocator, command: []const u8) ![]const []const u8 {
    var parts: std.ArrayList([]const u8) = .empty;
    errdefer parts.deinit(allocator);

    var i: usize = 0;
    while (i < command.len) {
        while (i < command.len and (command[i] == ' ' or command[i] == '\t')) {
            i += 1;
        }

        if (i >= command.len) break;

        if (command[i] == '\'' or command[i] == '"') {
            const quote = command[i];
            i += 1;
            const start = i;
            while (i < command.len and command[i] != quote) {
                i += 1;
            }
            try parts.append(allocator, try allocator.dupe(u8, command[start..i]));
            if (i < command.len) i += 1;
        } else {
            const start = i;
            while (i < command.len and command[i] != ' ' and command[i] != '\t') {
                i += 1;
            }
            try parts.append(allocator, try allocator.dupe(u8, command[start..i]));
        }
    }

    return parts.toOwnedSlice(allocator);
}

test "parseCommand basic" {
    const cmd = try parseCommand(std.testing.allocator, "walker --dmenu -p 'Open URL'");
    defer {
        for (cmd) |part| {
            std.testing.allocator.free(part);
        }
        std.testing.allocator.free(cmd);
    }

    try std.testing.expectEqual(@as(usize, 4), cmd.len);
    try std.testing.expectEqualStrings("walker", cmd[0]);
    try std.testing.expectEqualStrings("--dmenu", cmd[1]);
    try std.testing.expectEqualStrings("-p", cmd[2]);
    try std.testing.expectEqualStrings("Open URL", cmd[3]);
}
