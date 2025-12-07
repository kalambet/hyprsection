Initial commit: Hyprsection browser picker for Hyprland

A rule-based browser picker for Hyprland/Wayland, inspired by Velja (macOS)
and Junction (Linux). Designed for Omarchy with Walker integration.

Features:
- Rule-based URL routing by source application or URL patterns
- Hyprland integration via hyprctl activewindow
- Walker dmenu picker UI with icon support
- TOML configuration
- Glob pattern matching for URLs
- Desktop file registration as default browser

Components:
- main.zig: CLI parsing, orchestration, --install command
- config.zig: TOML config parser
- hyprland.zig: Active window detection via hyprctl
- rules.zig: Rule matching engine with glob support
- picker.zig: Walker dmenu integration
- launcher.zig: Browser spawning with {url} substitution

Usage:
  hyprsection <url>         # Auto-select via rules or default
  hyprsection --pick <url>  # Show Walker picker
  hyprsection --install     # Register as default browser
