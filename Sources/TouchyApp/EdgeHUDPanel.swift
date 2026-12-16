import AppKit
import SwiftUI
import TouchyCore

@MainActor
@Observable
final class EdgeHUDState {
    var edge: TrackpadEdge = .right
    var symbolName: String = "speaker.wave.2.fill"
    var label: String = "Volume"
    var value: Double = 0.5
    var isMuted: Bool = false
}

struct EdgeHUDContentView: View {
    let state: EdgeHUDState

    var body: some View {
        Group {
            if state.edge.isVertical {
                verticalContent
            } else {
                horizontalContent
            }
        }
    }

    private var verticalContent: some View {
        VStack(spacing: 10) {
            Image(systemName: state.symbolName)
                .font(.body.weight(.semibold))
                .foregroundStyle(state.isMuted ? .secondary : .primary)
                .contentTransition(.symbolEffect(.replace))
                .frame(height: 18)

            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(Color.primary.opacity(0.16))

                    if hasActiveFill {
                        Capsule()
                            .fill(Color.primary.opacity(0.9))
                            .frame(height: max(5, geo.size.height * CGFloat(clampedValue)))
                    }
                }
            }
            .frame(width: 5, height: 104)

            Text("\(Int((clampedValue * 100).rounded()))")
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(.primary.opacity(0.82))
                .fixedSize()
                .frame(height: 14)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .frame(width: 44, height: 176)
    }

    private var horizontalContent: some View {
        HStack(spacing: 10) {
            Image(systemName: state.symbolName)
                .font(.body.weight(.semibold))
                .foregroundStyle(state.isMuted ? .secondary : .primary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 18)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.16))

                    if hasActiveFill {
                        Capsule()
                            .fill(Color.primary.opacity(0.9))
                            .frame(width: max(5, geo.size.width * CGFloat(clampedValue)))
                    }
                }
            }
            .frame(width: 108, height: 5)

            Text("\(Int((clampedValue * 100).rounded()))")
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(.primary.opacity(0.82))
                .fixedSize()
                .frame(minWidth: 26, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: 202, height: 44)
    }

    private var clampedValue: Double {
        min(max(state.value, 0.0), 1.0)
    }

    private var hasActiveFill: Bool {
        !state.isMuted && clampedValue > 0.001
    }
}

private final class NonActivatingHUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class EdgeHUDController {
    private let state = EdgeHUDState()
    private var panel: NonActivatingHUDPanel?
    private var glassView: NSGlassEffectView?
    private var hostingView: NSHostingView<EdgeHUDContentView>?
    private var hideWorkItem: DispatchWorkItem?
    private var hideGeneration: UInt64 = 0
    private var isShowing: Bool = false

    func show(edge: TrackpadEdge, result: ActionUpdateResult) {
        hideWorkItem?.cancel()
        hideWorkItem = nil
        hideGeneration &+= 1

        let edgeChanged = (state.edge != edge)
        state.edge = edge
        state.symbolName = result.symbolName
        state.label = result.label
        state.value = result.value
        state.isMuted = result.isMuted

        let panel = ensurePanel()
        let wasAlreadyShowing = isShowing && panel.isVisible
        if !wasAlreadyShowing || edgeChanged {
            position(panel: panel, for: edge)
            panel.orderFrontRegardless()
        }

        isShowing = true

        // Only start the fade-in transition when entering from hidden/fading-out.
        // Never restart NSAnimationContext on 120Hz .changed frames, or alpha stays pinned mid-fade.
        if !wasAlreadyShowing {
            let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            if reduceMotion {
                panel.alphaValue = 1.0
            } else {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.12
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    panel.animator().alphaValue = 1.0
                }
            }
        }
    }

    func scheduleHide(delay: TimeInterval = 0.75) {
        hideWorkItem?.cancel()
        hideGeneration &+= 1
        let expectedGen = hideGeneration

        let item = DispatchWorkItem { [weak self] in
            guard let self, self.hideGeneration == expectedGen, let panel = self.panel else { return }
            self.isShowing = false
            let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            if reduceMotion {
                panel.alphaValue = 0.0
                panel.orderOut(nil)
            } else {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.18
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    panel.animator().alphaValue = 0.0
                } completionHandler: { [weak self] in
                    Task { @MainActor in
                        guard let self, self.hideGeneration == expectedGen, !self.isShowing else { return }
                        self.panel?.orderOut(nil)
                    }
                }
            }
        }
        hideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    func hideImmediately() {
        hideWorkItem?.cancel()
        hideWorkItem = nil
        hideGeneration &+= 1
        isShowing = false
        panel?.alphaValue = 0.0
        panel?.orderOut(nil)
    }

    private func ensurePanel() -> NonActivatingHUDPanel {
        if let panel {
            return panel
        }
        let initialRect = NSRect(x: 0, y: 0, width: 44, height: 176)
        let panel = NonActivatingHUDPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        panel.hidesOnDeactivate = false
        panel.alphaValue = 0.0

        let glass = NSGlassEffectView(frame: initialRect)
        glass.style = .regular
        glass.cornerRadius = 22
        glass.autoresizingMask = [.width, .height]

        let host = NSHostingView(rootView: EdgeHUDContentView(state: state))
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        host.frame = initialRect
        host.autoresizingMask = [.width, .height]

        glass.contentView = host
        panel.contentView = glass

        self.panel = panel
        self.glassView = glass
        self.hostingView = host
        return panel
    }

    private func position(panel: NonActivatingHUDPanel, for edge: TrackpadEdge) {
        let screen = targetScreen()
        let frame = screen.visibleFrame
        let size: NSSize = edge.isVertical
            ? NSSize(width: 44, height: 176)
            : NSSize(width: 202, height: 44)

        glassView?.cornerRadius = min(size.width, size.height) / 2.0

        let inset: CGFloat = 18
        let origin: NSPoint
        switch edge {
        case .left:
            origin = NSPoint(
                x: frame.minX + inset,
                y: frame.midY - size.height / 2
            )
        case .right:
            origin = NSPoint(
                x: frame.maxX - size.width - inset,
                y: frame.midY - size.height / 2
            )
        case .top:
            origin = NSPoint(
                x: frame.midX - size.width / 2,
                y: frame.maxY - size.height - inset
            )
        case .bottom:
            origin = NSPoint(
                x: frame.midX - size.width / 2,
                y: frame.minY + inset
            )
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    private func targetScreen() -> NSScreen {
        let mouseLocation = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens[0]
    }
}
