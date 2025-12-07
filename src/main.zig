const std = @import("std");
const config = @import("config.zig");
const hyprland = @import("hyprland.zig");
const rules = @import("rules.zig");
const picker = @import("picker.zig");
const launcher = @import("launcher.zig");

const version = "0.1.0";

const Args = struct {
    url: ?[]const u8 = null,
    pick: bool = false,
    install: bool = false,
    show_version: bool = false,
    show_help: bool = false,
};

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const args = try parseArgs(allocator);

    if (args.show_help) {
        printHelp();
        return;
    }

    if (args.show_version) {
        var stdout_writer = std.fs.File.stdout().writer(&.{});
        try stdout_writer.interface.print("hyprsection {s}\n", .{version});
        return;
    }

    if (args.install) {
        try installDesktopFile(allocator);
        return;
    }

    const url = args.url orelse {
        std.log.err("No URL provided", .{});
        printHelp();
        std.process.exit(1);
    };

    const cfg = config.load(allocator) catch |err| {
        std.log.err("Failed to load config: {}", .{err});
        std.process.exit(1);
    };
    defer cfg.deinit();

    const browser_id: []const u8 = blk: {
        if (args.pick) {
            break :blk try picker.show(allocator, cfg) orelse {
                std.log.info("Picker cancelled", .{});
                return;
            };
        }

        const source = hyprland.getActiveWindow(allocator) catch |err| {
            std.log.warn("Failed to get active window: {}, using default browser", .{err});
            break :blk cfg.default_browser;
        };

        if (rules.match(cfg.rules, source, url)) |matched_browser| {
            break :blk matched_browser;
        }

        break :blk cfg.default_browser;
    };

    const browser = cfg.getBrowser(browser_id) orelse {
        std.log.err("Browser '{s}' not found in config", .{browser_id});
        std.process.exit(1);
    };

    launcher.launch(allocator, browser, url) catch |err| {
        std.log.err("Failed to launch browser: {}", .{err});
        std.process.exit(1);
    };
}

fn parseArgs(allocator: std.mem.Allocator) !Args {
    var args_iter = try std.process.argsWithAllocator(allocator);
    defer args_iter.deinit();

    _ = args_iter.next(); // skip program name

    var result = Args{};

    while (args_iter.next()) |arg| {
        if (std.mem.eql(u8, arg, "--pick") or std.mem.eql(u8, arg, "-p")) {
            result.pick = true;
        } else if (std.mem.eql(u8, arg, "--install")) {
            result.install = true;
        } else if (std.mem.eql(u8, arg, "--version") or std.mem.eql(u8, arg, "-v")) {
            result.show_version = true;
        } else if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            result.show_help = true;
        } else if (!std.mem.startsWith(u8, arg, "-")) {
            result.url = arg;
        }
    }

    return result;
}

fn printHelp() void {
    const help =
        \\hyprsection - Browser picker for Hyprland
        \\
        \\USAGE:
        \\    hyprsection [OPTIONS] <URL>
        \\
        \\OPTIONS:
        \\    -p, --pick      Show browser picker (Walker)
        \\    --install       Register as default browser
        \\    -v, --version   Show version
        \\    -h, --help      Show this help
        \\
        \\EXAMPLES:
        \\    hyprsection https://example.com
        \\    hyprsection --pick https://example.com
        \\
        \\CONFIG:
        \\    ~/.config/hyprsection/config.toml
        \\
    ;
    var stdout_writer = std.fs.File.stdout().writer(&.{});
    stdout_writer.interface.writeAll(help) catch {};
}

fn installDesktopFile(allocator: std.mem.Allocator) !void {
    const home = std.posix.getenv("HOME") orelse return error.NoHomeDir;
    const desktop_path = try std.fmt.allocPrint(
        allocator,
        "{s}/.local/share/applications/hyprsection.desktop",
        .{home},
    );
    defer allocator.free(desktop_path);

    const exe_path = try std.fs.selfExePathAlloc(allocator);
    defer allocator.free(exe_path);

    const desktop_content = try std.fmt.allocPrint(allocator,
        \\[Desktop Entry]
        \\Name=Hyprsection
        \\Comment=Browser picker for Hyprland
        \\Exec={s} %u
        \\Terminal=false
        \\Type=Application
        \\Categories=Network;WebBrowser;
        \\MimeType=x-scheme-handler/http;x-scheme-handler/https;
        \\NoDisplay=true
        \\
    , .{exe_path});
    defer allocator.free(desktop_content);

    const dir_path = try std.fmt.allocPrint(allocator, "{s}/.local/share/applications", .{home});
    defer allocator.free(dir_path);
    std.fs.makeDirAbsolute(dir_path) catch |err| switch (err) {
        error.PathAlreadyExists => {},
        else => return err,
    };

    const file = try std.fs.createFileAbsolute(desktop_path, .{});
    defer file.close();
    try file.writeAll(desktop_content);

    std.log.info("Created {s}", .{desktop_path});

    const cmds = [_]struct { []const []const u8 }{
        .{&.{ "xdg-mime", "default", "hyprsection.desktop", "x-scheme-handler/http" }},
        .{&.{ "xdg-mime", "default", "hyprsection.desktop", "x-scheme-handler/https" }},
    };

    for (cmds) |cmd| {
        var child = std.process.Child.init(cmd[0], allocator);
        _ = child.spawnAndWait() catch |err| {
            std.log.warn("Failed to run xdg-mime: {}", .{err});
        };
    }

    std.log.info("Registered as default browser", .{});
}

test "parseArgs" {
    // Basic test placeholder
}
