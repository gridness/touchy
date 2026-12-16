import AppKit
import SwiftUI
import TouchyCore

@MainActor
final class TouchyAppDelegate: NSObject, NSApplicationDelegate {
    let controller = AppController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        // Prevent duplicate GUI instances
        let bundleID = Bundle.main.bundleIdentifier ?? TouchyConstants.bundleIdentifier
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        if running.count > 1 {
            NSApp.terminate(nil)
            return
        }

        controller.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.stop()
    }
}

@main
struct TouchyApp: App {
    @NSApplicationDelegateAdaptor(TouchyAppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(controller: appDelegate.controller)
        } label: {
            Image(nsImage: makeMenuBarIcon(
                enabled: appDelegate.controller.config.enabled,
                warning: !appDelegate.controller.accessibilityGranted && appDelegate.controller.config.enabled
            ))
        }
        .menuBarExtraStyle(.window)
    }
}

/// Draws a crisp 18x18 template icon showing a trackpad outline with left/right edge rails.
private func makeMenuBarIcon(enabled: Bool, warning: Bool) -> NSImage {
    let size = NSSize(width: 18, height: 18)
    let image = NSImage(size: size, flipped: false) { _ in
        let color: NSColor = enabled ? .black : NSColor.black.withAlphaComponent(0.45)
        color.setStroke()
        color.setFill()

        // Outer trackpad frame
        let padRect = NSRect(x: 1.5, y: 3.0, width: 15.0, height: 12.0)
        let padPath = NSBezierPath(roundedRect: padRect, xRadius: 2.6, yRadius: 2.6)
        padPath.lineWidth = 1.35
        padPath.stroke()

        // Left edge rail
        let leftRail = NSBezierPath(roundedRect: NSRect(x: 3.6, y: 5.5, width: 1.6, height: 7.0), xRadius: 0.8, yRadius: 0.8)
        leftRail.fill()

        // Right edge rail
        let rightRail = NSBezierPath(roundedRect: NSRect(x: 12.8, y: 5.5, width: 1.6, height: 7.0), xRadius: 0.8, yRadius: 0.8)
        rightRail.fill()

        if warning {
            // Small dot indicator in upper-right inside pad when waiting for Accessibility
            let dot = NSBezierPath(ovalIn: NSRect(x: 7.7, y: 7.7, width: 2.6, height: 2.6))
            dot.fill()
        }
        return true
    }
    image.isTemplate = true
    return image
}
