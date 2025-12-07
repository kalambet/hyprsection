const std = @import("std");
const config = @import("config.zig");
const hyprland = @import("hyprland.zig");

pub fn match(rules: []const config.Rule, source: hyprland.SourceApp, url: []const u8) ?[]const u8 {
    for (rules) |rule| {
        if (matchRule(rule, source, url)) {
            return rule.browser;
        }
    }
    return null;
}

fn matchRule(rule: config.Rule, source: hyprland.SourceApp, url: []const u8) bool {
    if (rule.source_class) |class| {
        if (!std.mem.eql(u8, source.class, class)) {
            return false;
        }
    }

    if (rule.scheme) |scheme| {
        const url_scheme = getScheme(url) orelse return false;
        if (!std.mem.eql(u8, url_scheme, scheme)) {
            return false;
        }
    }

    if (rule.url_pattern) |pattern| {
        if (!globMatch(pattern, url)) {
            return false;
        }
    }

    return true;
}

fn getScheme(url: []const u8) ?[]const u8 {
    const idx = std.mem.indexOf(u8, url, "://") orelse return null;
    return url[0..idx];
}

fn globMatch(pattern: []const u8, text: []const u8) bool {
    var pi: usize = 0;
    var ti: usize = 0;
    var star_pi: ?usize = null;
    var star_ti: usize = 0;

    while (ti < text.len) {
        if (pi < pattern.len and (pattern[pi] == '?' or pattern[pi] == text[ti])) {
            pi += 1;
            ti += 1;
        } else if (pi < pattern.len and pattern[pi] == '*') {
            star_pi = pi;
            star_ti = ti;
            pi += 1;
        } else if (star_pi) |sp| {
            pi = sp + 1;
            star_ti += 1;
            ti = star_ti;
        } else {
            return false;
        }
    }

    while (pi < pattern.len and pattern[pi] == '*') {
        pi += 1;
    }

    return pi == pattern.len;
}

test "globMatch basic" {
    try std.testing.expect(globMatch("*", "anything"));
    try std.testing.expect(globMatch("https://github.com/*", "https://github.com/user/repo"));
    try std.testing.expect(globMatch("https://*.google.com/*", "https://mail.google.com/inbox"));
    try std.testing.expect(!globMatch("https://github.com/*", "https://gitlab.com/user"));
}

test "getScheme" {
    try std.testing.expectEqualStrings("https", getScheme("https://example.com").?);
    try std.testing.expectEqualStrings("http", getScheme("http://example.com").?);
    try std.testing.expect(getScheme("example.com") == null);
}

test "matchRule source_class" {
    const rule = config.Rule{
        .name = "test",
        .browser = "chrome",
        .source_class = "Slack",
        .url_pattern = null,
        .scheme = null,
    };

    const slack_source = hyprland.SourceApp{
        .class = "Slack",
        .title = "",
        .pid = null,
    };

    const firefox_source = hyprland.SourceApp{
        .class = "firefox",
        .title = "",
        .pid = null,
    };

    try std.testing.expect(matchRule(rule, slack_source, "https://example.com"));
    try std.testing.expect(!matchRule(rule, firefox_source, "https://example.com"));
}
