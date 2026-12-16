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
    var isVisible: Bool = false
}

private struct EdgeHUDView: View {
    let state: EdgeHUDState

    var body: some View {
        Group {
            if state.edge.isVertical {
                verticalPill
            } else {
                horizontalPill
            }
        }
        .opacity(state.isVisible ? 1.0 : 0.0)
        .scaleEffect(state.isVisible ? 1.0 : 0.94)
        .animation(.easeOut(duration: 0.14), value: state.isVisible)
    }

    private var verticalPill: some View {
        VStack(spacing: 10) {
            Image(systemName: state.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(state.isMuted ? .secondary : .primary)
                .frame(height: 18)

            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(Color.primary.opacity(0.14))

                    Capsule()
                        .fill(state.isMuted ? Color.secondary.opacity(0.45) : Color.primary.opacity(0.9))
                        .frame(height: max(4, geo.size.height * CGFloat(clampedValue)))
                }
            }
            .frame(width: 6, height: 106)

            Text("\(Int((clampedValue * 100).rounded()))")
                .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(height: 12)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 10)
        .frame(width: 44, height: 176)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(0.22), radius: 12, x: 0, y: 4)
        .padding(14)
    }

    private var horizontalPill: some View {
        HStack(spacing: 10) {
            Image(systemName: state.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(state.isMuted ? .secondary : .primary)
                .frame(width: 18)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.14))

                    Capsule()
                        .fill(state.isMuted ? Color.secondary.opacity(0.45) : Color.primary.opacity(0.9))
                        .frame(width: max(4, geo.size.width * CGFloat(clampedValue)))
                }
            }
            .frame(width: 112, height: 6)

            Text("\(Int((clampedValue * 100).rounded()))")
                .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 22, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: 196, height: 42)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(0.22), radius: 12, x: 0, y: 4)
        .padding(14)
    }

    private var clampedValue: Double {
        min(max(state.value, 0.0), 1.0)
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
    private var hostingView: NSHostingView<EdgeHUDView>?
    private var hideWorkItem: DispatchWorkItem?

    func show(edge: TrackpadEdge, result: ActionUpdateResult) {
        hideWorkItem?.cancel()
        hideWorkItem = nil

        state.edge = edge
        state.symbolName = result.symbolName
        state.label = result.label
        state.value = result.value
        state.isMuted = result.isMuted

        let panel = ensurePanel()
        position(panel: panel, for: edge)
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
        state.isVisible = true
    }

    func scheduleHide(delay: TimeInterval = 0.75) {
        hideWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.state.isVisible = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                guard let self, !self.state.isVisible else { return }
                self.panel?.orderOut(nil)
            }
        }
        hideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    func hideImmediately() {
        hideWorkItem?.cancel()
        hideWorkItem = nil
        state.isVisible = false
        panel?.orderOut(nil)
    }

    private func ensurePanel() -> NonActivatingHUDPanel {
        if let panel {
            return panel
        }
        let panel = NonActivatingHUDPanel(
            contentRect: NSRect(x: 0, y: 0, width: 72, height: 204),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        panel.hidesOnDeactivate = false

        let host = NSHostingView(rootView: EdgeHUDView(state: state))
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = host

        self.panel = panel
        self.hostingView = host
        return panel
    }

    private func position(panel: NonActivatingHUDPanel, for edge: TrackpadEdge) {
        let screen = targetScreen()
        let frame = screen.visibleFrame
        let size: NSSize = edge.isVertical
            ? NSSize(width: 72, height: 204)
            : NSSize(width: 224, height: 70)

        let inset: CGFloat = 6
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
