# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users

Apple Silicon MacBook users who adjust system volume and display brightness frequently during work and want instant one-finger trackpad edge control without lifting their hands to function keys or hunting menu bar sliders.

## Product Purpose

Touchy is a macOS menu bar utility and companion CLI (`touchy`) that binds built-in MacBook trackpad edges to continuous system sliders. Success means edge slides feel indistinguishable from a built-in macOS feature and the menu bar popover stays calm, sparse, and immediately scannable.

## Positioning

Reads raw built-in trackpad contact frames (`MultitouchSupport`) with physical aspect-ratio deadzone and 32-degree angle filtering, freezing pointer motion via Accessibility `CGEventTap` and cursor disassociation so 1-finger edge slides never disturb cursor position, clicks, taps, or multi-finger gestures.

## Operating Context

Lives permanently in the macOS 26+ Tahoe menu bar as an `LSUIElement` accessory app alongside Apple's Control Center popovers (Wi-Fi, Sound, Display, Bluetooth). Paired with `~/.config/touchy/config.json` and the `touchy` CLI for scripted or terminal control.

## Capabilities and Constraints

- Requires Apple Silicon (`arm64`) Mac with built-in trackpad and macOS 26.0 (Tahoe) or later.
- Native Swift 6 via SwiftPM with zero third-party dependencies, ad-hoc signed, distributed as DMG via GitHub Releases (`gridness/touchy`, KPLNC-1.0) and Homebrew Cask (`gridness/homebrew-oosama`).
- All 4 edges (`left`, `right`, `top`, `bottom`) are configurable and individually toggleable; defaults are `right` = volume (`CoreAudio`, mutes at 0%), `left` = brightness (`DisplayServices`), `top` and `bottom` = unbound.
- Extensible `ContinuousAction` protocol.
- Everything lives inside the menu bar popover (no separate Settings window), plus a non-activating floating HUD pill anchored near the active screen edge and optional 0%/100% haptic bound tick.
- Gestures pause cleanly until Accessibility permission is granted and resume live without restart.

## Brand Commitments

- Name: Touchy (`dev.gridness.touchy`).
- Visual commitment pinned by user: macOS 26+ native Apple Control Center aesthetic and genuine Liquid Glass materials, minimal surface density with zero unnecessary metadata or boxed chrome.

## Evidence on Hand

- Live native implementation in `Sources/TouchyCore/`, `Sources/TouchyApp/`, `Sources/TouchyCLI/`, and 16 passing unit tests in `Tests/TouchyCoreTests/`.
- Published repo at `https://github.com/gridness/touchy` and Homebrew cask at `gridness/homebrew-oosama`.

## Product Principles

- Feel built into macOS, never like a third-party widget bolted on top.
- Show only what helps the current task; push tuning and secondary controls into drill-in views.
- Protect normal pointer, tap, palm, and multi-finger interactions before triggering any edge gesture.
- Keep menu bar UI and `touchy` CLI strictly in sync through one config file.

## Accessibility & Inclusion

- Supports macOS Light Mode, Dark Mode, Increase Contrast, and Reduce Motion (`accessibilityReduceMotion`).
- Full keyboard navigation and VoiceOver labels on every interactive row and control.
