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

/// Crisp 18x18 macOS menu bar template icon matching SF Symbols optical stroke weight.
private func makeMenuBarIcon(enabled: Bool, warning: Bool) -> NSImage {
    let size = NSSize(width: 18, height: 18)
    let image = NSImage(size: size, flipped: false) { _ in
        let color: NSColor = enabled ? .black : NSColor.black.withAlphaComponent(0.42)
        color.setStroke()
        color.setFill()

        let padRect = NSRect(x: 1.75, y: 3.25, width: 14.5, height: 11.5)
        let padPath = NSBezierPath(roundedRect: padRect, xRadius: 2.8, yRadius: 2.8)
        padPath.lineWidth = 1.25
        padPath.stroke()

        let leftRail = NSBezierPath(roundedRect: NSRect(x: 3.7, y: 5.6, width: 1.5, height: 6.8), xRadius: 0.75, yRadius: 0.75)
        leftRail.fill()

        let rightRail = NSBezierPath(roundedRect: NSRect(x: 12.8, y: 5.6, width: 1.5, height: 6.8), xRadius: 0.75, yRadius: 0.75)
        rightRail.fill()

        if warning {
            let dot = NSBezierPath(ovalIn: NSRect(x: 7.8, y: 7.8, width: 2.4, height: 2.4))
            dot.fill()
        }
        return true
    }
    image.isTemplate = true
    return image
}
