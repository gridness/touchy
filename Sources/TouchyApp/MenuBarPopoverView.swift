import SwiftUI
import TouchyCore

struct MenuBarPopoverView: View {
    @Bindable var controller: AppController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            switch controller.route {
            case .root:
                rootView
                    .transition(routeTransition)
            case let .edge(edge):
                edgeDetailView(edge: edge)
                    .transition(routeTransition)
            case .settings:
                settingsView
                    .transition(routeTransition)
            }
        }
        .frame(width: 272)
        .clipped()
        .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: controller.route)
        .onDisappear {
            RowHoverTracker.shared.hoveredID = nil
            controller.isNavigatingForward = false
            controller.route = .root
        }
    }

    private var routeTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        let insertionEdge: Edge = controller.isNavigatingForward ? .trailing : .leading
        let removalEdge: Edge = controller.isNavigatingForward ? .leading : .trailing
        return .asymmetric(
            insertion: .move(edge: insertionEdge).combined(with: .opacity),
            removal: .move(edge: removalEdge).combined(with: .opacity)
        )
    }

    // MARK: - Root Control Center View

    private var rootView: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Master header
            HStack(alignment: .center) {
                Text("Touchy")
                    .font(.headline)
                Spacer()
                Toggle(
                    "Enable Touchy",
                    isOn: Binding(
                        get: { controller.config.enabled },
                        set: { enabled in
                            controller.mutateConfig { $0.enabled = enabled }
                        }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 10)

            // Conditional flat inline Accessibility prompt (hidden once granted)
            if !controller.accessibilityGranted {
                sectionDivider
                accessibilityRow
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }

            sectionDivider

            // Edges section (more space above heading than below)
            Text("Edges")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 4)

            GlassEffectContainer(spacing: 8) {
                VStack(spacing: 2) {
                    ForEach(TrackpadEdge.allCases) { edge in
                        edgeRow(for: edge)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 8)

            if let error = controller.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }

            sectionDivider

            // Native full-width menu footer
            VStack(spacing: 1) {
                Button {
                    RowHoverTracker.shared.hoveredID = nil
                    controller.navigate(to: .settings)
                } label: {
                    HStack {
                        Text("Settings")
                            .font(.body)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(ControlCenterRowButtonStyle(id: "footer-settings"))

                Button {
                    controller.quitApp()
                } label: {
                    HStack {
                        Text("Quit Touchy")
                            .font(.body)
                        Spacer()
                        Text("⌘Q")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(ControlCenterRowButtonStyle(id: "footer-quit"))
                .keyboardShortcut("q", modifiers: .command)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
        }
    }

    private var accessibilityRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.raised.fill")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.orange)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text("Accessibility")
                    .font(.callout.weight(.semibold))
                Text("Freeze cursor on slide")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button("Allow") {
                controller.requestAccessibilityPermission()
            }
            .buttonStyle(.glass)
            .controlSize(.small)
        }
    }

    private func edgeRow(for edge: TrackpadEdge) -> some View {
        let binding = controller.config.binding(for: edge)
        let isActive = binding.isActive && controller.config.enabled
        let isLive = controller.activeGestureEdge == edge

        return HStack(spacing: 6) {
            // Circular Liquid Glass toggle badge (Control Center style, isolated from drill-in hover)
            Button {
                controller.toggleEdgeQuick(edge)
            } label: {
                edgeBadge(
                    symbol: iconName(for: edge, action: binding.action),
                    isActive: isActive,
                    isLive: isLive
                )
            }
            .buttonStyle(BadgePressButtonStyle())
            .accessibilityLabel("Toggle \(edge.displayName) edge")
            .accessibilityValue(rowValueText(for: binding))

            // Scoped drill-in target with native hover + pressed state
            Button {
                RowHoverTracker.shared.hoveredID = nil
                controller.navigate(to: .edge(edge))
            } label: {
                HStack(spacing: 6) {
                    Text(edge.displayName)
                        .font(.body)
                        .foregroundStyle(controller.config.enabled ? .primary : .secondary)

                    Spacer(minLength: 4)

                    Text(rowValueText(for: binding))
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(ControlCenterRowButtonStyle(id: "edge-\(edge.rawValue)", horizontalPadding: 6, minHeight: 32))
            .accessibilityLabel("Configure \(edge.displayName) edge")
        }
        .padding(.leading, 6)
        .padding(.trailing, 2)
        .padding(.vertical, 2)
    }

    // MARK: - Edge Detail Subview

    private func edgeDetailView(edge: TrackpadEdge) -> some View {
        let binding = controller.config.binding(for: edge)

        return VStack(alignment: .leading, spacing: 0) {
            subviewHeader(title: "\(edge.displayName) Edge") {
                Toggle(
                    "Enable \(edge.displayName) edge",
                    isOn: Binding(
                        get: { binding.enabled },
                        set: { enabled in
                            controller.mutateConfig { cfg in
                                var b = cfg.binding(for: edge)
                                b.enabled = enabled
                                if enabled && b.action == nil {
                                    b.action = edge == .left ? .brightness : .volume
                                }
                                cfg.setBinding(b, for: edge)
                            }
                        }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            sectionDivider

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Action")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Picker(
                        "Action",
                        selection: Binding<String>(
                            get: { binding.action?.rawValue ?? "none" },
                            set: { raw in
                                controller.mutateConfig { cfg in
                                    var b = cfg.binding(for: edge)
                                    if raw == "none" {
                                        b.action = nil
                                        b.enabled = false
                                    } else {
                                        b.action = ActionID(rawValue: raw)
                                        b.enabled = true
                                    }
                                    cfg.setBinding(b, for: edge)
                                }
                            }
                        )
                    ) {
                        Text("Off").tag("none")
                        ForEach(ActionID.builtIn) { action in
                            Text(action.displayName).tag(action.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }

                if binding.action != nil {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("Sensitivity")
                                    .font(.body)
                                Spacer()
                                Text(String(format: "%.1f×", binding.sensitivity))
                                    .font(.callout.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Slider(
                                value: Binding(
                                    get: { binding.sensitivity },
                                    set: { val in
                                        let snapped = (val * 10).rounded() / 10
                                        controller.mutateConfig { cfg in
                                            var b = cfg.binding(for: edge)
                                            b.sensitivity = snapped
                                            cfg.setBinding(b, for: edge)
                                        }
                                    }
                                ),
                                in: 0.2...3.0
                            )
                        }

                        HStack {
                            Text("Invert Direction")
                                .font(.body)
                            Spacer()
                            Toggle(
                                "Invert Direction",
                                isOn: Binding(
                                    get: { binding.invert },
                                    set: { inv in
                                        controller.mutateConfig { cfg in
                                            var b = cfg.binding(for: edge)
                                            b.invert = inv
                                            cfg.setBinding(b, for: edge)
                                        }
                                    }
                                )
                            )
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                        }
                    }
                    .disabled(!binding.enabled)
                    .opacity(binding.enabled ? 1.0 : 0.45)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 14)
        }
    }

    // MARK: - Settings Subview

    private var settingsView: some View {
        VStack(alignment: .leading, spacing: 0) {
            subviewHeader(title: "Settings") {
                EmptyView()
            }

            sectionDivider

            VStack(alignment: .leading, spacing: 0) {
                Text("Gesture")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 12)
                    .padding(.bottom, 6)

                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("Edge Width")
                                .font(.body)
                            Spacer()
                            Text("\(Int((controller.config.tuning.edgeWidth * 100).rounded()))%")
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { controller.config.tuning.edgeWidth },
                                set: { val in
                                    let snapped = (val * 100).rounded() / 100
                                    controller.mutateConfig { $0.tuning.edgeWidth = snapped }
                                }
                            ),
                            in: 0.03...0.20
                        )
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("Deadzone")
                                .font(.body)
                            Spacer()
                            Text("\(Int((controller.config.tuning.deadzone * 100).rounded()))%")
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { controller.config.tuning.deadzone },
                                set: { val in
                                    let snapped = (val * 100).rounded() / 100
                                    controller.mutateConfig { $0.tuning.deadzone = snapped }
                                }
                            ),
                            in: 0.01...0.12
                        )
                    }
                }
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 14)

            sectionDivider

            VStack(spacing: 10) {
                toggleRow(
                    title: "Edge HUD",
                    isOn: Binding(
                        get: { controller.config.feedback.showHUD },
                        set: { val in
                            controller.mutateConfig { $0.feedback.showHUD = val }
                        }
                    )
                )
                toggleRow(
                    title: "Bound Haptics",
                    isOn: Binding(
                        get: { controller.config.feedback.haptics },
                        set: { val in
                            controller.mutateConfig { $0.feedback.haptics = val }
                        }
                    )
                )
                toggleRow(
                    title: "Launch at Login",
                    isOn: Binding(
                        get: { controller.launchAtLogin },
                        set: { controller.setLaunchAtLogin($0) }
                    )
                )
                toggleRow(
                    title: "Automatic Updates",
                    isOn: Binding(
                        get: { controller.updater.automaticallyChecksForUpdates },
                        set: { controller.updater.automaticallyChecksForUpdates = $0 }
                    )
                )
                .disabled(!controller.updater.isAvailable)
                .opacity(controller.updater.isAvailable ? 1.0 : 0.45)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            sectionDivider

            VStack(spacing: 1) {
                Button {
                    controller.updater.checkForUpdates()
                } label: {
                    HStack {
                        Text("Check for Updates…")
                            .font(.body)
                        Spacer()
                        Text("v\(TouchyConstants.version)")
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(ControlCenterRowButtonStyle(id: "settings-updates"))
                .disabled(!controller.updater.canCheckForUpdates)
                .opacity(controller.updater.canCheckForUpdates ? 1.0 : 0.45)

                Button {
                    controller.revealConfigInFinder()
                } label: {
                    HStack {
                        Text("Reveal Config File")
                            .font(.body)
                        Spacer()
                        Image(systemName: "arrow.up.forward.square")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(ControlCenterRowButtonStyle(id: "settings-reveal"))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
        }
    }

    // MARK: - Shared Native Primitives

    private func subviewHeader<Trailing: View>(
        title: String,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 8) {
            Button {
                controller.navigate(to: .root)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 24, height: 24)
                    .contentShape(Circle())
                    .glassEffect(.regular.interactive(), in: .circle)
            }
            .buttonStyle(BadgePressButtonStyle())
            .accessibilityLabel("Back")
            .keyboardShortcut(.escape, modifiers: [])

            Text(title)
                .font(.headline)

            Spacer()

            trailing()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func toggleRow(title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.body)
            Spacer()
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private var sectionDivider: some View {
        Divider()
            .padding(.horizontal, 14)
    }

    private func edgeBadge(symbol: String, isActive: Bool, isLive: Bool) -> some View {
        Image(systemName: symbol)
            .font(.callout.weight(.semibold))
            .foregroundStyle(isActive ? Color.white : Color.secondary)
            .frame(width: 28, height: 28)
            .background(
                Circle()
                    .fill(isActive ? Color.accentColor : Color.clear)
            )
            .contentShape(Circle())
            .glassEffect(.regular.interactive(), in: .circle)
            .scaleEffect(isLive && !reduceMotion ? 1.08 : 1.0)
            .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: isLive)
    }

    private func iconName(for edge: TrackpadEdge, action: ActionID?) -> String {
        if let action {
            return action.symbolName
        }
        return edge.isVertical ? "arrow.up.and.down" : "arrow.left.and.right"
    }

    private func rowValueText(for binding: EdgeBinding) -> String {
        guard binding.enabled, let action = binding.action else {
            return "Off"
        }
        return action.displayName
    }
}

// MARK: - Native Hover & Pressed Row Button Styles

@MainActor
@Observable
private final class RowHoverTracker {
    static let shared = RowHoverTracker()
    var hoveredID: String?
}

private struct ControlCenterRowButtonStyle: ButtonStyle {
    let id: String
    var horizontalPadding: CGFloat = 8
    var minHeight: CGFloat = 28

    func makeBody(configuration: Configuration) -> some View {
        let tracker = RowHoverTracker.shared
        let isHovered = tracker.hoveredID == id
        let highlightOpacity: Double = configuration.isPressed ? 0.14 : (isHovered ? 0.08 : 0.0)

        return configuration.label
            .padding(.horizontal, horizontalPadding)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(highlightOpacity))
            )
            .onHover { hovering in
                if hovering {
                    tracker.hoveredID = id
                } else if tracker.hoveredID == id {
                    tracker.hoveredID = nil
                }
            }
    }
}

private struct BadgePressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.78 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
    }
}
