const std = @import("std");

pub const SourceApp = struct {
    class: []const u8,
    title: []const u8,
    pid: ?u32,
};

pub fn getActiveWindow(allocator: std.mem.Allocator) !SourceApp {
    var child = std.process.Child.init(&.{ "hyprctl", "-j", "activewindow" }, allocator);
    child.stdout_behavior = .Pipe;
    child.stderr_behavior = .Ignore;

    try child.spawn();

    const stdout = child.stdout orelse return error.NoStdout;
    var output_buf: [64 * 1024]u8 = undefined;
    const bytes_read = try stdout.readAll(&output_buf);
    const output = output_buf[0..bytes_read];

    const term = try child.wait();
    if (term.Exited != 0) {
        return error.HyprctlFailed;
    }

    return parseActiveWindow(allocator, output);
}

fn parseActiveWindow(allocator: std.mem.Allocator, json_output: []const u8) !SourceApp {
    const parsed = try std.json.parseFromSlice(std.json.Value, allocator, json_output, .{});
    defer parsed.deinit();

    const root = parsed.value;
    if (root != .object) {
        return error.InvalidJson;
    }

    const obj = root.object;

    const class = blk: {
        if (obj.get("class")) |v| {
            if (v == .string) {
                break :blk try allocator.dupe(u8, v.string);
            }
        }
        break :blk try allocator.dupe(u8, "unknown");
    };

    const title = blk: {
        if (obj.get("title")) |v| {
            if (v == .string) {
                break :blk try allocator.dupe(u8, v.string);
            }
        }
        break :blk try allocator.dupe(u8, "");
    };

    const pid: ?u32 = blk: {
        if (obj.get("pid")) |v| {
            if (v == .integer) {
                break :blk @intCast(v.integer);
            }
        }
        break :blk null;
    };

    return .{
        .class = class,
        .title = title,
        .pid = pid,
    };
}

test "parseActiveWindow" {
    const json =
        \\{
        \\  "address": "0x123",
        \\  "class": "Slack",
        \\  "title": "General - Slack",
        \\  "pid": 12345
        \\}
    ;

    const result = try parseActiveWindow(std.testing.allocator, json);
    defer std.testing.allocator.free(result.class);
    defer std.testing.allocator.free(result.title);

    try std.testing.expectEqualStrings("Slack", result.class);
    try std.testing.expectEqualStrings("General - Slack", result.title);
    try std.testing.expectEqual(@as(u32, 12345), result.pid.?);
}
