# Hyprsection

A browser picker for Hyprland, similar to [Velja](https://sindresorhus.com/velja) (macOS) or [Junction](https://github.com/sonnyp/Junction) (Linux).

## Features

- **Rule-based routing**: Automatically open URLs in specific browsers based on source application or URL patterns
- **Walker integration**: Uses Walker as the picker UI (perfect for Omarchy)
- **Hyprland native**: Detects source application via `hyprctl activewindow`
- **Simple TOML config**: Easy to configure and extend

## Installation

### Build from source

```bash
zig build -Doptimize=ReleaseFast
```

### Install

```bash
# Copy binary
sudo cp zig-out/bin/hyprsection /usr/local/bin/

# Or install to user directory
cp zig-out/bin/hyprsection ~/.local/bin/

# Register as default browser
hyprsection --install
```

### Manual registration

```bash
# Copy desktop file
cp hyprsection.desktop ~/.local/share/applications/

# Set as default handler
xdg-mime default hyprsection.desktop x-scheme-handler/http
xdg-mime default hyprsection.desktop x-scheme-handler/https
```

## Configuration

Copy the example config to `~/.config/hyprsection/config.toml`:

```bash
mkdir -p ~/.config/hyprsection
cp config.example.toml ~/.config/hyprsection/config.toml
```

### Example config

```toml
default_browser = "firefox"

[browsers.firefox]
name = "Firefox"
command = "firefox --new-tab {url}"
icon = "/usr/share/icons/hicolor/48x48/apps/firefox.png"

[browsers.chrome]
name = "Google Chrome"
command = "google-chrome-stable --new-tab {url}"

[ui]
command = "walker --dmenu -p 'Open URL in…'"

[[rules]]
name = "Slack → Chrome"
source_class = "Slack"
browser = "chrome"

[[rules]]
name = "GitHub → Firefox"
url_pattern = "https://github.com/*"
browser = "firefox"
```

## Usage

### Normal usage (automatic)

When set as default browser, hyprsection automatically:
1. Detects which app triggered the URL open
2. Checks rules for a match
3. Opens in matched browser or falls back to `default_browser`

### Manual picker (hotkey)

Add to your Hyprland config:

```conf
# ~/.config/hypr/hyprland.conf
bind = SUPER, Z, exec, hyprsection --pick $(wl-paste)
```

Press `SUPER+Z` with a URL in clipboard to show the browser picker.

### CLI

```bash
hyprsection <url>              # Auto-select via rules
hyprsection --pick <url>       # Show picker UI
hyprsection --install          # Register as default browser
hyprsection --version          # Show version
hyprsection --help             # Show help
```

## Rule Matchers

| Matcher | Description | Example |
|---------|-------------|---------|
| `source_class` | Hyprland window class | `"Slack"`, `"Code"`, `"discord"` |
| `url_pattern` | Glob pattern on URL | `"https://github.com/*"` |
| `scheme` | URL scheme | `"https"`, `"http"`, `"mailto"` |

Rules are processed top-to-bottom; first match wins.

## Finding Window Classes

To find the class name of an application:

```bash
hyprctl activewindow | grep class
```

## License

GPL-3.0
