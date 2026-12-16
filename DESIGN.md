---
name: Touchy
description: Native macOS 26 Tahoe Liquid Glass Control Center menu bar utility and floating edge HUD for MacBook trackpad edge sliders.
colors:
  system-accent: "#0075ed"
  badge-active-glyph: "#ffffff"
  caution-amber: "#ff8d28"
  error-crimson: "#ff3b30"
  glass-surface-light: "#eaeef1"
  glass-surface-dark: "#222429"
  glass-badge-light: "#f5f9fc"
  glass-badge-dark: "#3f4148"
  ink-primary: "#242425"
  ink-secondary: "#6e7175"
  hairline-divider: "#d3d7d9"
  row-hover: "rgba(0, 0, 0, 0.08)"
  row-pressed: "rgba(0, 0, 0, 0.14)"
  hud-track: "rgba(0, 0, 0, 0.16)"
  hud-fill: "rgba(0, 0, 0, 0.90)"
  icon-carbon: "#1c1f24"
  icon-vermilion: "#ee531c"
  icon-bone: "#f2efe9"
typography:
  headline:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "13px"
    fontWeight: 700
    lineHeight: 1.23
  body:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "13px"
    fontWeight: 400
    lineHeight: 1.23
  hud-symbol:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "13px"
    fontWeight: 600
    lineHeight: 1.38
  callout:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: 1.25
  callout-semibold:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "12px"
    fontWeight: 600
    lineHeight: 1.25
  numeric-readout:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: 1.25
    fontFeature: "tnum"
  section-label:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "10px"
    fontWeight: 600
    lineHeight: 1.3
  hud-value:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "10px"
    fontWeight: 500
    lineHeight: 1.4
    fontFeature: "tnum"
  caption:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "10px"
    fontWeight: 400
    lineHeight: 1.3
rounded:
  menubar-rail: "0.75px"
  hud-track: "2.5px"
  menubar-pad: "2.8px"
  row-hover: "7px"
  hud-pill: "22px"
  full: "9999px"
spacing:
  2xs: "2px"
  xs: "4px"
  sm: "6px"
  md: "8px"
  base: "10px"
  lg: "12px"
  xl: "14px"
  hud-edge: "18px"
components:
  popover-shell:
    width: "272px"
    backgroundColor: "{colors.glass-surface-light}"
    textColor: "{colors.ink-primary}"
  edge-badge-active:
    size: "28px"
    backgroundColor: "{colors.system-accent}"
    textColor: "{colors.badge-active-glyph}"
    typography: "{typography.callout-semibold}"
    rounded: "{rounded.full}"
  edge-badge-inactive:
    size: "28px"
    backgroundColor: "{colors.glass-badge-light}"
    textColor: "{colors.ink-secondary}"
    typography: "{typography.callout-semibold}"
    rounded: "{rounded.full}"
  back-button:
    size: "24px"
    backgroundColor: "{colors.glass-badge-light}"
    textColor: "{colors.ink-primary}"
    typography: "{typography.section-label}"
    rounded: "{rounded.full}"
  control-row:
    height: "32px"
    textColor: "{colors.ink-primary}"
    typography: "{typography.body}"
    rounded: "{rounded.row-hover}"
    padding: "0 6px"
  control-row-hover:
    backgroundColor: "{colors.row-hover}"
  control-row-pressed:
    backgroundColor: "{colors.row-pressed}"
  footer-row:
    height: "28px"
    textColor: "{colors.ink-primary}"
    typography: "{typography.body}"
    rounded: "{rounded.row-hover}"
    padding: "0 8px"
  glass-action-button:
    backgroundColor: "{colors.glass-badge-light}"
    textColor: "{colors.ink-primary}"
    typography: "{typography.callout}"
    rounded: "{rounded.full}"
    padding: "4px 10px"
  hud-vertical:
    width: "44px"
    height: "176px"
    backgroundColor: "{colors.glass-surface-light}"
    textColor: "{colors.ink-primary}"
    rounded: "{rounded.hud-pill}"
    padding: "12px 8px"
  hud-horizontal:
    width: "202px"
    height: "44px"
    backgroundColor: "{colors.glass-surface-light}"
    textColor: "{colors.ink-primary}"
    rounded: "{rounded.hud-pill}"
    padding: "10px 14px"
---

# Design System: Touchy

## Overview

**Creative North Star: "The Quiet Control Center Module"**

Touchy sits inside the macOS 26 Tahoe menu bar alongside Apple's Wi-Fi, Sound, Display, and Bluetooth popovers. Every visible element comes straight from AppKit and SwiftUI Tahoe Liquid Glass materials, native SF Symbols, and standard macOS system controls (`MenuBarExtra(.window)`, `GlassEffectContainer`, `.glassEffect(.regular.interactive(), in: .circle)`, `.buttonStyle(.glass)`, and `NSGlassEffectView`). Nothing inside the popover invents custom cards, fake tab pills, nested boxes, or diagnostic banners.

All interaction fits inside a single 272pt-wide popover and a non-activating floating HUD pill anchored near the active screen edge. Opening the popover exposes the master switch, an optional inline Accessibility row only when permission is missing, the four trackpad edges (`Left`, `Right`, `Top`, `Bottom` in `TrackpadEdge.allCases` order under an `Edges` section label), and a two-row native menu footer (`Settings` and `Quit Touchy`). Clicking an edge's 28pt circular glass badge toggles it in place; clicking the row pushes right into per-edge controls (`Action`, `Sensitivity`, `Invert Direction`). No separate Settings window exists.

A few small details in the shipped code differ from the initial surface brief and govern the system going forward: edge rows follow `TrackpadEdge.allCases` (`Left`, `Right`, `Top`, `Bottom`), the root view displays a `10pt` semibold `Edges` label above the list, the footer row reads `Settings` without an ellipsis because it pushes in with a chevron rather than opening a dialog, and the floating HUD hosts SwiftUI content inside AppKit `NSGlassEffectView(style: .regular)` rather than a SwiftUI `.glassEffect` background.

**Key Characteristics:**
- Native macOS 26 Tahoe Liquid Glass chrome on both the `272pt` `MenuBarExtra(.window)` popover and the `NSGlassEffectView` floating edge HUD.
- Single active system accent (`Color.accentColor`) carried only by enabled circular edge badges, active switches, and slider fills.
- Flat divider-separated hierarchy with zero inner cards, zero nested containers, and zero diagnostic readouts in the root view.
- Strict separation between quick toggle (isolated `28pt` circular glass badge) and configuration drill-in (`32pt` full-width hover row).
- Native Light Mode, Dark Mode, Increase Contrast, and Reduce Motion support via dynamic semantic SwiftUI tokens.

## Colors

Touchy delegates nearly all surface and ink rendering to dynamic macOS semantic colors and Liquid Glass refraction, introducing literal RGB stops only in the compiled app icon.

### Primary
- **System Accent** (`#0075ed`): Bound to SwiftUI `Color.accentColor`. Resolves to `#0075ed` in Tahoe Light Mode and backlit cyan-blue `#34c3ff` in Tahoe Dark Mode. Fills enabled `28pt` circular edge badges and tints native `.switch` toggles and `Slider` tracks.
- **Badge Active Glyph** (`#ffffff`): Bound to `Color.white`. Renders SF Symbols inside enabled `28pt` circular edge badges for high contrast against `Color.accentColor` in both appearances.

### Secondary
- **Caution Amber** (`#ff8d28`): Bound to `Color.orange` (`#ff8d28` light, `#ff9230` dark). Reserved exclusively for the `hand.raised.fill` symbol in the conditional Accessibility prompt row.
- **Error Crimson** (`#ff3b30`): Bound to `Color.red` (`#ff3b30` light, `#ff453a` dark). Reserved exclusively for inline error captions (`controller.lastError`) below the edge list.

### Neutral
- **Glass Surface Light** (`#eaeef1`): Rendered appearance of Tahoe `MenuBarExtra(.window)` and `NSGlassEffectView(style: .regular)` over light desktop wallpaper.
- **Glass Surface Dark** (`#222429`): Rendered appearance of Tahoe `MenuBarExtra(.window)` (`#222429`) and `NSGlassEffectView(style: .regular)` (`#23252a`) over dark desktop wallpaper.
- **Glass Badge Light** (`#f5f9fc`): Resting Light Mode surface of `.glassEffect(.regular.interactive(), in: .circle)` on inactive `28pt` edge badges, the `24pt` subview back button, and `.buttonStyle(.glass)` buttons.
- **Glass Badge Dark** (`#3f4148`): Resting Dark Mode surface of `.glassEffect(.regular.interactive(), in: .circle)` on inactive `28pt` edge badges, the `24pt` subview back button, and `.buttonStyle(.glass)` buttons.
- **Ink Primary** (`#242425`): Bound to `Color.primary` (`#242425` light, `#e5e5e7` dark). Used for headers, active edge titles, menu items, control labels, and the active Edge HUD icon.
- **Ink Secondary** (`#6e7175`): Bound to `Color.secondary` (`#6e7175` light, `#989aa0` dark). Used for section headings (`Edges`, `Action`, `Gesture`), action readouts (`Brightness`, `Volume`, `Off`), disclosure chevrons, `⌘Q`, numeric slider readouts, inactive badge glyphs, muted HUD icons, and edge titles when the master switch is off.
- **Hairline Divider** (`#d3d7d9`): Native SwiftUI `Divider()` (`#d3d7d9` light, `#38393e` dark) separating vertical sections inside the popover.
- **Row Hover** (`rgba(0, 0, 0, 0.08)`): Bound to `Color.primary.opacity(0.08)` (flips to `rgba(255, 255, 255, 0.08)` in Dark Mode) for hovered `ControlCenterRowButtonStyle` rows.
- **Row Pressed** (`rgba(0, 0, 0, 0.14)`): Bound to `Color.primary.opacity(0.14)` (flips to `rgba(255, 255, 255, 0.14)` in Dark Mode) for pressed `ControlCenterRowButtonStyle` rows.
- **HUD Track** (`rgba(0, 0, 0, 0.16)`): Bound to `Color.primary.opacity(0.16)` (resolves to `#cbced1` light, `#404246` dark) for the unfilled `5pt` capsule meter track inside `EdgeHUDContentView`.
- **HUD Fill** (`rgba(0, 0, 0, 0.90)`): Bound to `Color.primary.opacity(0.9)` (resolves to `#303132` light, `#d2d2d3` dark) for the active `5pt` capsule meter fill inside `EdgeHUDContentView`.
- **Icon Carbon** (`#1c1f24`), **Icon Vermilion** (`#ee531c`), **Icon Bone** (`#f2efe9`): Solid flat sRGB palette for the compiled `.icns` Carbon Split Whorl mark in `scripts/generate-icon.swift` (`63.5%` matte carbon left ground, `36.5%` vermilion-orange right edge band, and `4`-arch geometric fingerprint flipping bone-to-carbon cleanly at the seam).

### Named Rules

**The Single-Accent Glass Rule.** Only active controls carry chromatic accent color (`Color.accentColor` on enabled circular edge badges, active switches, and slider fills). Inactive edge badges stay uncolored Liquid Glass (`Color.clear` beneath `.glassEffect(.regular.interactive(), in: .circle)`), and the floating Edge HUD stays strictly monochromatic (`Color.primary` opacity tiers) so live feedback never competes with foreground content.

**The Semantic-Over-Hex Rule.** Never hardcode light or dark hex values inside SwiftUI views. Express every runtime color through dynamic SwiftUI semantic tokens (`Color.primary`, `Color.secondary`, `Color.accentColor`, `Color.orange`, `Color.red`, `Color.white`) and opacity multipliers so Tahoe Light Mode, Dark Mode, and Increase Contrast work automatically. Hardcoded RGB stops belong only in offline raster generators (`scripts/generate-icon.swift`).

## Typography

**Display / Body / Label-Mono Fonts:** `-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif` (macOS native SF Pro via SwiftUI semantic text styles). Touchy uses no custom display font and no point sizes above `13pt`; hierarchy relies on weight (`400`, `500`, `600`, `700`), semantic foreground contrast (`.primary` vs `.secondary`), and tabular numerals (`.monospacedDigit()`).

### Hierarchy
- **Headline** (`700`, `13px`, line-height `1.23`): SwiftUI `.headline`. Master popover title (`Touchy`) and pushed subview titles (`Left Edge`, `Right Edge`, `Settings`).
- **Body** (`400`, `13px`, line-height `1.23`): SwiftUI `.body`. Edge names (`Left`, `Right`, `Top`, `Bottom`), footer menu items (`Settings`, `Quit Touchy`), and control labels (`Sensitivity`, `Invert Direction`, `Edge Width`, `Deadzone`, `Edge HUD`, `Bound Haptics`, `Launch at Login`, `Reveal Config File`).
- **HUD Symbol** (`600`, `13px`, line-height `1.38`): SwiftUI `.body.weight(.semibold)`. Dynamic SF Symbol inside the floating Edge HUD (`speaker.slash.fill`, `speaker.wave.1.fill`, `speaker.wave.2.fill`, `speaker.wave.3.fill`, `sun.min.fill`, `sun.max.fill`).
- **Callout** (`400`, `12px`, line-height `1.25`): SwiftUI `.callout`. Edge action subtitle (`Brightness`, `Volume`, `Off`), keyboard shortcut hint (`⌘Q`), and the `arrow.up.forward.square` glyph on `Reveal Config File`.
- **Callout Semibold** (`600`, `12px`, line-height `1.25`): SwiftUI `.callout.weight(.semibold)`. Accessibility prompt title (`Accessibility`), Accessibility warning glyph (`hand.raised.fill`), and the SF Symbol centered inside each `28pt` circular edge toggle badge.
- **Numeric Readout** (`400`, `12px`, line-height `1.25`, `tnum`): SwiftUI `.callout.monospacedDigit()` in `.secondary`. Live slider values (`1.2×`, `8%`, `4%`) aligned trailing opposite each slider label.
- **Section Label** (`600`, `10px`, line-height `1.3`): SwiftUI `.caption.weight(.semibold)`. Short section headers (`Edges`, `Action`, `Gesture`) in `.secondary`, trailing disclosure chevrons (`chevron.right`), and the `24pt` subview back button chevron (`chevron.left`) in `.primary`.
- **HUD Value** (`500`, `10px`, line-height `1.4`, `tnum`): SwiftUI `.caption.weight(.medium).monospacedDigit()` at `Color.primary.opacity(0.82)`. Integer `0` to `100` readout anchored at the bottom (`14pt` height) or trailing end (`minWidth: 26pt`) of the Edge HUD pill.
- **Caption** (`400`, `10px`, line-height `1.3`): SwiftUI `.caption`. Single-line Accessibility helper (`Freeze cursor on slide`) in `.secondary` and inline error captions in `.red`.

### Named Rules

**The Tabular Live-Value Rule.** Every number that updates during scrubbing or edge sliding (`Sensitivity`, `Edge Width`, `Deadzone`, and the `0` to `100` HUD readout) must apply `.monospacedDigit()` (`font-feature-settings: "tnum"`). Proportional digits jitter horizontally during continuous HID updates; audit any live numeric `Text` for `.monospacedDigit()`.

## Layout

Touchy has two fixed-geometry native surfaces and no fluid multi-column grid or responsive breakpoints:

- **Menu Bar Popover (`272px` fixed width):** `MenuBarPopoverView` locks width to `272pt` (`.frame(width: 272).clipped()`) and sizes height dynamically to the active `PopoverRoute` (`.root`, `.edge(TrackpadEdge)`, `.settings`).
- **Popover Margin & Section Rhythm:** Content headers, dividers, section labels, and subview form stacks align on a `14pt` (`xl`) horizontal inset. The `Edges` list insets `8pt` (`md`) horizontally so `ControlCenterRowButtonStyle` hover pills align visually with the `14pt` text column (`8pt + 6pt = 14pt`). Footer action stacks inset `6pt` (`sm`) horizontally with `8pt` internal row padding (`6pt + 8pt = 14pt`), keeping every left text edge locked to the exact `14pt` vertical rail.
- **Section Heading Asymmetry:** Section labels sit closer to the controls they name than to the divider above them: `Edges` uses `10pt` top padding and `4pt` bottom padding; `Gesture` uses `12pt` top padding and `6pt` bottom padding; `Action` and slider label-to-control gaps use `5pt`.
- **Vertical Density:** Root header pads `12pt` top and `10pt` bottom. Subview headers pad `12pt` horizontally and `10pt` vertically with `8pt` element spacing. Edge rows stack with `2pt` (`2xs`) vertical spacing inside `GlassEffectContainer(spacing: 8)` and `2pt` vertical / `6pt` leading / `2pt` trailing padding per row. Footer rows stack with `1pt` spacing and `6pt` vertical container padding. Subview control groups use `14pt` spacing in Edge Detail and `12pt` (sliders) / `10pt` (toggles) in Settings.
- **Floating Edge HUD (`44×176px` vertical, `202×44px` horizontal):** Anchored `18pt` (`hud-edge`) inside the active display's `visibleFrame` (the screen containing `NSEvent.mouseLocation`, falling back to `NSScreen.main`). Left and right edges center vertically (`midY`) on the vertical `44×176pt` pill (`12pt` vertical, `8pt` horizontal padding, `10pt` stack gap, `5×104pt` meter track). Top and bottom edges center horizontally (`midX`) on the horizontal `202×44pt` pill (`10pt` vertical, `14pt` horizontal padding, `10pt` stack gap, `108×5pt` meter track).

## Elevation & Depth

Depth comes from macOS 26 Tahoe's real optical glass layers and window compositor shadows rather than nested card backgrounds or manual CSS-style elevation ladders.

- **Layer 0 (Desktop Backdrop):** Wallpaper and foreground apps beneath the menu bar and HUD.
- **Layer 1 (Refractive Glass Containers):** The `MenuBarExtra(.window)` popover and the borderless `NonActivatingHUDPanel` (`level = .statusBar`, `NSGlassEffectView(style: .regular)`, `hasShadow = true`) float above Layer 0 with native Tahoe refraction, specular rim highlights, and compositor shadow.
- **Layer 2 (Interactive Glass Controls):** Inside the popover, circular `28pt` edge toggle badges (`GlassEffectContainer(spacing: 8)` + `.glassEffect(.regular.interactive(), in: .circle)`), the `24pt` subview back button, and the small `.buttonStyle(.glass)` `Allow` button lift gently via native Tahoe glass refraction.
- **Layer 3 (Tonal Hover & Press Feedback):** Full-width interactive rows stay completely transparent at rest and reveal a subtle continuous rounded highlight only on pointer hover (`Color.primary.opacity(0.08)`) or press (`Color.primary.opacity(0.14)`).

**Shadow Vocabulary:**
- `compositor-popover-shadow`: macOS Tahoe `MenuBarExtra(.window)` native window shadow (`0 18px 40px rgba(0, 0, 0, 0.22)` visual equivalent; supplied by AppKit, never hand-coded in SwiftUI).
- `compositor-hud-shadow`: `NonActivatingHUDPanel.hasShadow = true` (`0 12px 28px rgba(0, 0, 0, 0.24)` visual equivalent; paired with `NSGlassEffectView(style: .regular)` rim).
- `icon-tile-drop`: `0 14px 28px rgba(0, 0, 0, 0.30)` at 1024px (`offset: (0, -0.014s)`, `blur: 0.028s`, `alpha: 0.30` in `scripts/generate-icon.swift`). Single soft drop shadow under the app icon squircle tile.

### Named Rules

**The No-Boxed-Chrome Rule.** Never wrap popover sections, settings rows, or the Accessibility prompt in rounded cards, `.background(.quaternary)` panels, or bordered group boxes. Separate sections only with `14pt`-inset `Divider()` hairlines and spacing, reserving refractive glass capsules and circles strictly for discrete interactive badges, back navigation, glass action buttons, and the floating HUD.

## Shapes

Every geometric contour uses continuous curvature (`RoundedRectangle(..., style: .continuous)` or superellipse math) so nested corners nest concentrically against Tahoe's glass shells.

- **Circular Interactive Targets (`9999px` / `.circle`):** `28×28pt` edge toggle badges and `24×24pt` subview back button.
- **Continuous Hover Rails (`7px` radius):** `ControlCenterRowButtonStyle` clip and fill (`RoundedRectangle(cornerRadius: 7, style: .continuous)`).
- **Floating HUD Capsule (`22px` radius):** `NSGlassEffectView.cornerRadius = min(size.width, size.height) / 2.0`, producing true stadium pills on both `44×176pt` and `202×44pt` orientations.
- **HUD Meter Capsule (`2.5px` radius):** `5pt`-wide `Capsule` track and fill (`max(5, length * value)` ensures a clean circular minimum fill before muting at `<= 0.001`).
- **Menu Bar Template Icon (`18×18pt`):** Drawn in `TouchyApp.swift` (`image.isTemplate = true`) with a `14.5×11.5pt` outer trackpad outline (`2.8pt` corner radius, `1.25pt` stroke), two `1.5×6.8pt` vertical edge rails (`0.75pt` radius) inset inside left and right edges, `0.42` alpha when disabled, and a `2.4×2.4pt` centered dot when enabled without Accessibility permission.
- **App Icon Superellipse (`n = 4.6`, Carbon Split Whorl):** Drawn programmatically in `scripts/generate-icon.swift` on the macOS HIG `824/1024` grid (`100/1024` margin) using a `240`-segment continuous superellipse (`n = 4.6`). Inside the squircle, solid matte carbon (`#1c1f24`, left `63.5%`) meets a solid vermilion-orange edge band (`#ee531c`, right `36.5%`), straddled by `4` bold concentric rounded-cap Swiss fingerprint arches (`3.6%` stroke width, `6.8%` pitch) that invert from warm bone (`#f2efe9`) to carbon cleanly at 90 degrees across the seam.

## Components

### Popover Shell & Navigation
The single `272pt`-wide Control Center container managing all three routes (`.root`, `.edge(TrackpadEdge)`, `.settings`) inside `MenuBarExtra(.window)`.
- **Geometry:** `272pt` fixed width, clipped bounds, vertical `VStack(spacing: 0)`.
- **Motion & States:** Route pushes slide along `.trailing`/`.leading` combined with `.opacity` using `.snappy(duration: 0.22)`. Under `accessibilityReduceMotion`, transitions degrade to `.opacity` with animation disabled. Closing the popover clears `RowHoverTracker.shared.hoveredID` and resets `route` to `.root`.

### Master Header & Subview Header
Compact top bars anchoring identity, back navigation, and the current scope's enable switch.
- **Master Header:** `Touchy` (`.headline`) leading, small native `.switch` trailing (`Toggle("Enable Touchy").labelsHidden().toggleStyle(.switch).controlSize(.small)`). Padding: `14pt` horizontal, `12pt` top, `10pt` bottom.
- **Subview Header:** `24×24pt` circular interactive glass back button (`chevron.left`, `.caption.weight(.semibold)`, `.glassEffect(.regular.interactive(), in: .circle)`, `Esc` keyboard shortcut, `BadgePressButtonStyle`), `8pt` gap, title (`"\(edge.displayName) Edge"` or `"Settings"`, `.headline`), spacer, optional trailing small `.switch` on edge detail views. Padding: `12pt` horizontal, `10pt` vertical.

### Edge Row & Circular Glass Badge
Control Center dual-target row splitting quick enable/disable from configuration drill-in.
- **Anatomy:** `HStack(spacing: 6)` padded `6pt` leading, `2pt` trailing, `2pt` vertical, grouped inside `GlassEffectContainer(spacing: 8)`.
- **Circular Glass Badge (`28×28pt`):** Displays the bound action symbol (`speaker.wave.2.fill`, `sun.max.fill`, or `slider.horizontal.3`) or unbound axis glyph (`arrow.up.and.down` for vertical edges, `arrow.left.and.right` for horizontal edges) in `.callout.weight(.semibold)`. Active state (`binding.isActive && controller.config.enabled`) fills the circle with `Color.accentColor` and `Color.white` glyph beneath `.glassEffect(.regular.interactive(), in: .circle)`; inactive state uses `Color.clear` fill and `Color.secondary` glyph. Clicking toggles the edge immediately (or navigates to edge detail when unbound).
- **States:** Pressing scales the badge to `0.94` at `0.78` opacity (`0.10s` ease-out). Active live trackpad sliding pulses the matching badge to `1.08` scale (`.snappy(duration: 0.16)`, suppressed under `accessibilityReduceMotion`).
- **Drill-In Target (`minHeight: 32pt`):** Uses `ControlCenterRowButtonStyle(horizontalPadding: 6, minHeight: 32)`. Shows edge name (`.body`, `.primary` when master enabled, `.secondary` when disabled), trailing status (`Brightness`, `Volume`, or `Off` in `.callout` `.secondary`), and `chevron.right` (`.caption.weight(.semibold)` `.secondary`). Hover fills `7pt` continuous rounded background with `Color.primary.opacity(0.08)`; press fills `0.14`.

### Accessibility Prompt Row
Flat inline permission prompt inserted between the master header and `Edges` only while `controller.accessibilityGranted == false`.
- **Anatomy:** `HStack(spacing: 10)` padded `14pt` horizontal, `10pt` vertical, bounded top and bottom by `14pt`-inset `Divider()`. Leading `28×28pt` `hand.raised.fill` (`.callout.weight(.semibold)`, `Color.orange`), stacked `Accessibility` (`.callout.weight(.semibold)`) + `Freeze cursor on slide` (`.caption`, `.secondary`, `lineLimit(1)`, `1pt` gap), trailing `Allow` button (`.buttonStyle(.glass).controlSize(.small)`).
- **States:** Disappears automatically via `1.0s` polling once Accessibility is granted, resuming gestures without restart.

### Native Footer Menu Rows
Full-width macOS menu items at the bottom of Root (`Settings`, `Quit Touchy`) and Settings (`Reveal Config File`).
- **Anatomy:** `ControlCenterRowButtonStyle(horizontalPadding: 8, minHeight: 28)` inside `6pt` horizontal and `6pt` vertical padding (`1pt` vertical stack gap). Leading label in `.body`; trailing `chevron.right` (`.caption.weight(.semibold)` `.secondary`), `⌘Q` (`.callout` `.secondary`, `.keyboardShortcut("q", modifiers: .command)`), or `arrow.up.forward.square` (`.callout` `.secondary`).
- **States:** Single-active hover tracking via `RowHoverTracker.shared` (`Color.primary.opacity(0.08)` hover, `0.14` pressed, `7pt` continuous radius), cleared on click and popover close.

### Edge Detail & Settings Controls
Native macOS form controls pushed inside the `272pt` popover without nested boxes.
- **Action Picker (Edge Detail):** `Action` label (`.caption.weight(.semibold)` `.secondary`) `5pt` above a native `.pickerStyle(.segmented)` control (`Off`, `Volume`, `Brightness`). Selecting `Off` clears the action and disables the edge; selecting an action enables it.
- **Sliders:** `Sensitivity` (`0.2...3.0`, `0.1` step, `%.1f×` readout) in Edge Detail; `Edge Width` (`0.03...0.20`, `1%` step) and `Deadzone` (`0.01...0.12`, `1%` step) in Settings. Label in `.body`, live value in `.callout.monospacedDigit()` `.secondary`, `5pt` gap above standard macOS `Slider`.
- **Switch Rows:** `Invert Direction` (Edge Detail) and `Edge HUD`, `Bound Haptics`, `Launch at Login` (Settings) pair `.body` label with `.toggleStyle(.switch).controlSize(.small)`.
- **Disabled State:** In Edge Detail, `Sensitivity` and `Invert Direction` render `.disabled(!binding.enabled)` at `0.45` opacity when an action is assigned but toggled off.

### Floating Edge HUD Pill (Signature Component)
A borderless, non-activating `NSPanel` (`ignoresMouseEvents = true`, `canBecomeKey = false`, `level = .statusBar`, `.canJoinAllSpaces`, `.fullScreenAuxiliary`) wrapped in `NSGlassEffectView(style: .regular)` that floats `18pt` off the active screen edge during a slide.
- **Vertical Variant (Left / Right Edges):** `44×176pt`, `22pt` corner radius, `12pt` vertical and `8pt` horizontal padding, `10pt` stack spacing: `18pt`-tall SF Symbol (`.body.weight(.semibold)`), `5×104pt` bottom-aligned capsule meter, `14pt`-tall `0` to `100` integer readout (`.caption.weight(.medium).monospacedDigit()`, `Color.primary.opacity(0.82)`).
- **Horizontal Variant (Top / Bottom Edges):** `202×44pt`, `22pt` corner radius, `10pt` vertical and `14pt` horizontal padding, `10pt` stack spacing: `18pt`-wide SF Symbol, `108×5pt` leading-aligned capsule meter, `minWidth: 26pt` trailing-aligned integer readout.
- **Meter & States:** Track uses `Color.primary.opacity(0.16)`; active fill uses `Color.primary.opacity(0.9)` with minimum `5pt` dimension and hides completely when `isMuted` or `value <= 0.001` (switching symbol foreground from `.primary` to `.secondary`). Appears over `0.14s` (`easeOut`), dwells `0.75s` after lift, and dismisses over `0.18s` (`easeInEaseOut`); under `accessibilityDisplayShouldReduceMotion`, alpha snaps immediately (`0.0` / `1.0`).

## Do's and Don'ts

### Do:
- **Do** keep the popover fixed at `272pt` width and align every primary text column to the `14pt` horizontal inset rail (`14pt` direct, `8pt + 6pt` on edge rows, `6pt + 8pt` on footer rows).
- **Do** use genuine Tahoe Liquid Glass (`MenuBarExtra(.window)`, `GlassEffectContainer(spacing: 8)`, `.glassEffect(.regular.interactive(), in: .circle)`, `.buttonStyle(.glass)`, and `NSGlassEffectView(style: .regular)`) instead of manual blur or translucent grey rectangles.
- **Do** isolate each edge's `28pt` circular toggle badge from its `32pt` drill-in row button so quick toggle never triggers row hover or navigation.
- **Do** apply `.monospacedDigit()` (`tnum`) to every live numeric readout (`1.2×`, `8%`, `4%`, HUD `0` to `100`).
- **Do** hide the Accessibility prompt row completely once `accessibilityGranted` turns true, and push per-edge tuning and settings into `.edge(...)` and `.settings` subviews.
- **Do** guard route transitions, live badge pulses, and HUD fades against `accessibilityReduceMotion` / `accessibilityDisplayShouldReduceMotion`.

### Don't:
- **Don't** wrap popover sections, edge rows, or settings controls in boxed cards, nested backgrounds, or bordered panels.
- **Don't** add a separate macOS Settings window, custom tab bar, or diagnostic status strip (trackpad dimensions, HID frame rate, IPC socket path) to the popover.
- **Don't** tint the floating Edge HUD with `Color.accentColor` or custom hues; keep the HUD pill monochromatic (`Color.primary` at `16%`, `82%`, and `90%` opacity).
- **Don't** hardcode Light or Dark Mode hex colors inside SwiftUI views when a macOS semantic token (`Color.primary`, `Color.secondary`, `Color.accentColor`, `Color.orange`, `Color.red`) applies.
- **Don't** add ellipses to push-in rows that already end with a `chevron.right` disclosure icon (`Settings`, not `Settings…`).
- **Don't** allow `EdgeHUDPanel` to steal key focus or intercept pointer events (`canBecomeKey = false`, `ignoresMouseEvents = true`).
