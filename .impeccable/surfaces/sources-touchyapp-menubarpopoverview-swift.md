---
version: 1
slug: "sources-touchyapp-menubarpopoverview-swift"
primary_target: "Sources/TouchyApp/MenuBarPopoverView.swift"
related_targets: ["Sources/TouchyApp/EdgeHUDPanel.swift","Sources/TouchyApp/TouchyApp.swift"]
---

# Touchy Menu Bar Popover and Floating Edge HUD

- **Mode:** Operate
- **Scope:** `Sources/TouchyApp/MenuBarPopoverView.swift`, `Sources/TouchyApp/EdgeHUDPanel.swift`, `Sources/TouchyApp/TouchyApp.swift`, `Sources/TouchyApp/AppController.swift`
- **Audience & job:** MacBook users toggling or adjusting trackpad edge sliders from the menu bar, and receiving quiet live feedback while sliding along a trackpad edge.
- **Constraints:** macOS 26+ (Tahoe) only, native SwiftUI + AppKit Liquid Glass (`LC_BUILD_VERSION` stamped >= 26.0), everything inside the `MenuBarExtra(.window)` popover (no separate Settings window), zero unnecessary metadata, Light and Dark Mode native.

## Direction contract

- **THESIS:** Touchy looks and behaves like a first-party macOS Tahoe Control Center module, refusing third-party dashboard cards, fake tab pills, nested boxes, and diagnostic clutter.
- **OWN-WORLD:** Native macOS 26 Liquid Glass (`MenuBarExtra(.window)` backed by Tahoe refractive popover chrome, `GlassEffectContainer` + `.glassEffect(.regular.interactive(), in: .circle)` interactive action badges, `NSGlassEffectView` / `.glassEffect(.regular, in: .capsule)` floating edge HUD, SF Pro semantic system typography, semantic foreground hierarchy, single system accent tint when active).
- **STORY:** Opening Touchy shows the master switch and the four trackpad edges immediately; clicking an edge's circular glass badge toggles it in place; clicking an edge row pushes smoothly into its action, sensitivity, and invert controls; Settings and Quit sit as standard native full-width hover menu rows at the bottom.
- **FIRST VIEWPORT:** A compact 272pt-wide Control Center popover: top master row (`Touchy` + native Liquid Glass switch), conditional Accessibility prompt row only when ungranted, hairline divider, four native Control Center rows (`Right`, `Left`, `Top`, `Bottom`) with 28pt circular glass SF Symbol toggles, edge name, short action subtitle (`Volume`, `Brightness`, `Off`), and trailing disclosure chevron, hairline divider, and two native full-width hover rows (`Settings…` and `Quit Touchy`).
- **FORM:** `seed: none (pinned)` — user pinned: "make it mac native and liquid glass", "feels bloated, it displays too much information i actualy don't need to see", and "Native Control Center style: master toggle at top, clean edge rows with live action icons and inline toggles, drill-in subview for per-edge tuning and settings, native hoverable menu footer".
- **FINISH:** "unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance"
