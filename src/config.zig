const std = @import("std");

pub const Browser = struct {
    id: []const u8,
    name: []const u8,
    command: []const u8,
    icon: ?[]const u8 = null,
};

pub const Rule = struct {
    name: []const u8,
    browser: []const u8,
    source_class: ?[]const u8 = null,
    url_pattern: ?[]const u8 = null,
    scheme: ?[]const u8 = null,
};

pub const UiConfig = struct {
    command: []const u8 = "walker --dmenu -p 'Open URL in…'",
};

pub const Config = struct {
    allocator: std.mem.Allocator,
    default_browser: []const u8,
    browsers: []Browser,
    rules: []Rule,
    ui: UiConfig,

    arena: *std.heap.ArenaAllocator,

    pub fn deinit(self: *const Config) void {
        self.arena.deinit();
        self.allocator.destroy(self.arena);
    }

    pub fn getBrowser(self: *const Config, id: []const u8) ?Browser {
        for (self.browsers) |browser| {
            if (std.mem.eql(u8, browser.id, id)) {
                return browser;
            }
        }
        return null;
    }
};

pub fn load(allocator: std.mem.Allocator) !Config {
    const arena = try allocator.create(std.heap.ArenaAllocator);
    arena.* = std.heap.ArenaAllocator.init(allocator);
    errdefer {
        arena.deinit();
        allocator.destroy(arena);
    }

    const arena_alloc = arena.allocator();

    const config_path = try getConfigPath(arena_alloc);
    const content = std.fs.openFileAbsolute(config_path, .{}) catch |err| switch (err) {
        error.FileNotFound => return createDefaultConfig(allocator, arena),
        else => return err,
    };
    defer content.close();

    const file_content = try content.readToEndAlloc(arena_alloc, 1024 * 1024);

    return try parseToml(allocator, arena, file_content);
}

fn getConfigPath(allocator: std.mem.Allocator) ![]const u8 {
    const xdg_config = std.posix.getenv("XDG_CONFIG_HOME");
    if (xdg_config) |xdg| {
        return try std.fmt.allocPrint(allocator, "{s}/hyprsection/config.toml", .{xdg});
    }

    const home = std.posix.getenv("HOME") orelse return error.NoHomeDir;
    return try std.fmt.allocPrint(allocator, "{s}/.config/hyprsection/config.toml", .{home});
}

fn createDefaultConfig(allocator: std.mem.Allocator, arena: *std.heap.ArenaAllocator) Config {
    const arena_alloc = arena.allocator();

    const browsers = arena_alloc.alloc(Browser, 1) catch unreachable;
    browsers[0] = .{
        .id = "firefox",
        .name = "Firefox",
        .command = "firefox --new-tab {url}",
        .icon = null,
    };

    const rules_arr = arena_alloc.alloc(Rule, 0) catch unreachable;

    return .{
        .allocator = allocator,
        .default_browser = "firefox",
        .browsers = browsers,
        .rules = rules_arr,
        .ui = .{},
        .arena = arena,
    };
}

fn parseToml(allocator: std.mem.Allocator, arena: *std.heap.ArenaAllocator, content: []const u8) !Config {
    const arena_alloc = arena.allocator();

    var cfg = Config{
        .allocator = allocator,
        .default_browser = "firefox",
        .browsers = &.{},
        .rules = &.{},
        .ui = .{},
        .arena = arena,
    };

    var browsers: std.ArrayList(Browser) = .empty;
    var rules_list: std.ArrayList(Rule) = .empty;

    var lines = std.mem.splitScalar(u8, content, '\n');
    var current_section: ?[]const u8 = null;
    var current_browser_id: ?[]const u8 = null;
    var current_browser: ?Browser = null;
    var current_rule: ?Rule = null;

    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t\r");

        if (trimmed.len == 0 or trimmed[0] == '#') continue;

        if (std.mem.startsWith(u8, trimmed, "[[rules]]")) {
            if (current_rule) |rule| {
                try rules_list.append(arena_alloc, rule);
            }
            current_rule = Rule{ .name = "", .browser = "" };
            current_section = "rules";
            current_browser_id = null;
            continue;
        }

        if (std.mem.startsWith(u8, trimmed, "[browsers.")) {
            if (current_browser) |browser| {
                try browsers.append(arena_alloc, browser);
            }
            const end = std.mem.indexOf(u8, trimmed, "]") orelse continue;
            current_browser_id = trimmed[10..end];
            current_browser = Browser{
                .id = current_browser_id.?,
                .name = "",
                .command = "",
                .icon = null,
            };
            current_section = "browser";
            continue;
        }

        if (std.mem.startsWith(u8, trimmed, "[ui]")) {
            if (current_browser) |browser| {
                try browsers.append(arena_alloc, browser);
                current_browser = null;
            }
            current_section = "ui";
            continue;
        }

        if (std.mem.startsWith(u8, trimmed, "[")) {
            if (current_browser) |browser| {
                try browsers.append(arena_alloc, browser);
                current_browser = null;
            }
            current_section = null;
            continue;
        }

        const eq_idx = std.mem.indexOf(u8, trimmed, "=") orelse continue;
        const key = std.mem.trim(u8, trimmed[0..eq_idx], " \t");
        var value = std.mem.trim(u8, trimmed[eq_idx + 1 ..], " \t");

        if (value.len >= 2 and value[0] == '"' and value[value.len - 1] == '"') {
            value = value[1 .. value.len - 1];
        }
        if (value.len >= 2 and value[0] == '\'' and value[value.len - 1] == '\'') {
            value = value[1 .. value.len - 1];
        }

        if (current_section == null) {
            if (std.mem.eql(u8, key, "default_browser")) {
                cfg.default_browser = try arena_alloc.dupe(u8, value);
            }
        } else if (std.mem.eql(u8, current_section.?, "browser")) {
            if (current_browser) |*browser| {
                if (std.mem.eql(u8, key, "name")) {
                    browser.name = try arena_alloc.dupe(u8, value);
                } else if (std.mem.eql(u8, key, "command")) {
                    browser.command = try arena_alloc.dupe(u8, value);
                } else if (std.mem.eql(u8, key, "icon")) {
                    browser.icon = try arena_alloc.dupe(u8, value);
                }
            }
        } else if (std.mem.eql(u8, current_section.?, "rules")) {
            if (current_rule) |*rule| {
                if (std.mem.eql(u8, key, "name")) {
                    rule.name = try arena_alloc.dupe(u8, value);
                } else if (std.mem.eql(u8, key, "browser")) {
                    rule.browser = try arena_alloc.dupe(u8, value);
                } else if (std.mem.eql(u8, key, "source_class")) {
                    rule.source_class = try arena_alloc.dupe(u8, value);
                } else if (std.mem.eql(u8, key, "url_pattern")) {
                    rule.url_pattern = try arena_alloc.dupe(u8, value);
                } else if (std.mem.eql(u8, key, "scheme")) {
                    rule.scheme = try arena_alloc.dupe(u8, value);
                }
            }
        } else if (std.mem.eql(u8, current_section.?, "ui")) {
            if (std.mem.eql(u8, key, "command")) {
                cfg.ui.command = try arena_alloc.dupe(u8, value);
            }
        }
    }

    if (current_browser) |browser| {
        try browsers.append(arena_alloc, browser);
    }
    if (current_rule) |rule| {
        try rules_list.append(arena_alloc, rule);
    }

    cfg.browsers = try browsers.toOwnedSlice(arena_alloc);
    cfg.rules = try rules_list.toOwnedSlice(arena_alloc);

    return cfg;
}

test "parseToml basic" {
    const content =
        \\default_browser = "firefox"
        \\
        \\[browsers.firefox]
        \\name = "Firefox"
        \\command = "firefox {url}"
        \\
        \\[[rules]]
        \\name = "Slack"
        \\source_class = "Slack"
        \\browser = "chrome"
    ;

    const arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    const arena_ptr = try std.testing.allocator.create(std.heap.ArenaAllocator);
    arena_ptr.* = arena;
    defer {
        arena_ptr.deinit();
        std.testing.allocator.destroy(arena_ptr);
    }

    const cfg = try parseToml(std.testing.allocator, arena_ptr, content);

    try std.testing.expectEqualStrings("firefox", cfg.default_browser);
    try std.testing.expectEqual(@as(usize, 1), cfg.browsers.len);
    try std.testing.expectEqual(@as(usize, 1), cfg.rules.len);
}
