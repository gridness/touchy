# Touchy

macOS menu bar utility that turns the edges of a built-in MacBook trackpad into continuous sliders.

Default bindings:
- Right edge: slide up/down to adjust output volume (mutes at 0%).
- Left edge: slide up/down to adjust built-in display brightness.
- Top and bottom edges: available, unbound by default.

All four edges can be enabled, disabled, inverted, and tuned from the menu bar popover or the `touchy` CLI.

## How it works

Touchy reads raw touch frames from the built-in trackpad via `MultitouchSupport` and controls volume (`CoreAudio`) and built-in display brightness (`DisplayServices`) continuously.

To stay out of the way of normal pointer movement:
- A slide only starts if a single finger lands inside an active edge strip (outside the corners) and travels past a small deadzone along the edge axis within a 32 degree cone.
- Once engaged, Touchy freezes cursor movement through an Accessibility `CGEventTap` and warps the pointer back to the touch-down point.
- Taps, inward cursor moves, center-to-edge drifts, palms, and multi-finger gestures pass through untouched.
- A slim translucent HUD pill appears near the active screen edge, with a haptic tick at 0% and 100%.

## Requirements

- Apple Silicon Mac (`arm64`) with a built-in trackpad
- macOS 26.0 (Tahoe) or later
- Accessibility permission (for cursor freezing while an edge slide is active)

## Install

### Homebrew (recommended)

```bash
brew install --cask gridness/oosama/touchy
xattr -dr com.apple.quarantine /Applications/Touchy.app
```

This installs `/Applications/Touchy.app`, the `touchy` CLI on your `PATH`, and shell completions for Bash, Zsh, and Fish. Because builds are ad-hoc signed without an Apple Developer certificate, clearing the quarantine attribute avoids Gatekeeper prompts on first launch. If you download the DMG manually from [GitHub Releases](https://github.com/gridness/touchy/releases), run the same `xattr` command after copying to `/Applications`.

On first launch, click the Touchy menu bar icon and grant **Accessibility** permission in **System Settings > Privacy & Security > Accessibility**. Touchy stays paused until granted and starts working automatically as soon as you flip the switch. Touchy checks for EdDSA-signed updates automatically via Sparkle (configurable in **Settings**).

## CLI usage

Both the menu bar app and the CLI share `~/.config/touchy/config.json` and sync changes live.

```bash
touchy status                           # live app, permission, trackpad, and edge status
touchy status --json                    # machine-readable status
touchy enable [left|right|top|bottom]   # enable globally or for one edge
touchy disable [left|right|top|bottom]  # disable globally or for one edge
touchy toggle [left|right|top|bottom]   # flip enabled state
touchy bind top volume --sensitivity 1.5 --invert
touchy unbind top
touchy config path                      # print config file path
touchy config show                      # print config JSON
touchy config get tuning.edgeWidth
touchy config set tuning.edgeWidth 0.10
touchy config reset
touchy start                            # launch Touchy.app
touchy quit                             # stop Touchy.app
touchy monitor                          # stream live edge gesture events (add --raw for coordinates)
touchy completions <bash|zsh|fish>      # print shell completion script
```

The Homebrew cask installs Tab completions for Bash, Zsh, and Fish automatically. For manual installation, run `touchy completions bash`, `touchy completions zsh`, or `touchy completions fish`.

## Config format

Stored at `~/.config/touchy/config.json`:

```json
{
  "edges": {
    "bottom": { "enabled": false, "invert": false, "sensitivity": 1.2 },
    "left": { "action": "brightness", "enabled": true, "invert": false, "sensitivity": 1.2 },
    "right": { "action": "volume", "enabled": true, "invert": false, "sensitivity": 1.2 },
    "top": { "enabled": false, "invert": false, "sensitivity": 1.2 }
  },
  "enabled": true,
  "feedback": {
    "haptics": true,
    "showHUD": true
  },
  "tuning": {
    "cornerMargin": 0.08,
    "deadzone": 0.04,
    "edgeWidth": 0.07,
    "maxAngleDegrees": 32,
    "palmMaxAxisMM": 22
  },
  "version": 1
}
```

## Build from source

Requires Swift 6 (Xcode or macOS Command Line Tools):

```bash
swift test
./scripts/build-app.sh
./scripts/package-dmg.sh
```

Outputs land in `dist/Touchy.app` and `dist/Touchy_<version>_arm64.dmg`.

## License

Licensed under the [King Public License No Claude 1.0 (KPLNC-1.0)](LICENSE).
