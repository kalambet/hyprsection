const std = @import("std");
const config = @import("config.zig");

pub fn launch(allocator: std.mem.Allocator, browser: config.Browser, url: []const u8) !void {
    const command = try substituteUrl(allocator, browser.command, url);
    defer allocator.free(command);

    const args = try parseCommand(allocator, command);
    defer {
        for (args) |arg| {
            allocator.free(arg);
        }
        allocator.free(args);
    }

    var child = std.process.Child.init(args, allocator);
    child.stdin_behavior = .Ignore;
    child.stdout_behavior = .Ignore;
    child.stderr_behavior = .Ignore;

    try child.spawn();
}

fn substituteUrl(allocator: std.mem.Allocator, command: []const u8, url: []const u8) ![]const u8 {
    var result: std.ArrayList(u8) = .empty;
    errdefer result.deinit(allocator);

    var i: usize = 0;
    while (i < command.len) {
        if (i + 5 <= command.len and std.mem.eql(u8, command[i .. i + 5], "{url}")) {
            try result.appendSlice(allocator, url);
            i += 5;
        } else {
            try result.append(allocator, command[i]);
            i += 1;
        }
    }

    return result.toOwnedSlice(allocator);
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

test "substituteUrl" {
    const result = try substituteUrl(std.testing.allocator, "firefox --new-tab {url}", "https://example.com");
    defer std.testing.allocator.free(result);

    try std.testing.expectEqualStrings("firefox --new-tab https://example.com", result);
}

test "substituteUrl no placeholder" {
    const result = try substituteUrl(std.testing.allocator, "firefox", "https://example.com");
    defer std.testing.allocator.free(result);

    try std.testing.expectEqualStrings("firefox", result);
}
