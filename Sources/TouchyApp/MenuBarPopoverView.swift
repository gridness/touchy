import SwiftUI
import TouchyCore

struct MenuBarPopoverView: View {
    @Bindable var controller: AppController

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection

            if !controller.accessibilityGranted {
                accessibilityBanner
            }

            trackpadVisualizer

            edgeListSection

            Divider()

            tuningDisclosure

            if let error = controller.lastError {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }

            Divider()

            footerSection
        }
        .padding(14)
        .frame(width: 316)
    }

    private var headerSection: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text("Touchy")
                        .font(.system(size: 14, weight: .semibold))
                    Text("v\(TouchyConstants.version)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Text(statusSummaryText)
                    .font(.caption2)
                    .foregroundStyle(statusSummaryColor)
            }
            Spacer()
            Toggle(
                "",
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
    }

    private var accessibilityBanner: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Accessibility required")
                    .font(.caption.weight(.semibold))
                Text("Needed to freeze cursor during edge slides. Resumes automatically.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button("Grant") {
                controller.requestAccessibilityPermission()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(10)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(Color.orange.opacity(0.35), lineWidth: 0.75)
        )
    }

    private var trackpadVisualizer: some View {
        let padHeight: CGFloat = 96
        let stripThickness: CGFloat = max(8, CGFloat(controller.config.tuning.edgeWidth) * 105)

        return GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let cornerInset: CGFloat = max(10, CGFloat(controller.config.tuning.cornerMargin) * h)

            ZStack {
                RoundedRectangle(cornerRadius: 11)
                    .fill(Color.primary.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11)
                            .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                    )

                // Center label
                VStack(spacing: 2) {
                    Text(controller.selectedEdge.displayName + " Edge")
                        .font(.caption.weight(.semibold))
                    Text(edgeActionLabel(for: controller.selectedEdge))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                // Left strip
                edgeStrip(edge: .left)
                    .frame(width: stripThickness, height: max(20, h - cornerInset * 2))
                    .position(x: stripThickness / 2 + 3, y: h / 2)

                // Right strip
                edgeStrip(edge: .right)
                    .frame(width: stripThickness, height: max(20, h - cornerInset * 2))
                    .position(x: w - stripThickness / 2 - 3, y: h / 2)

                // Top strip
                edgeStrip(edge: .top)
                    .frame(width: max(30, w - cornerInset * 2.6), height: stripThickness)
                    .position(x: w / 2, y: stripThickness / 2 + 3)

                // Bottom strip
                edgeStrip(edge: .bottom)
                    .frame(width: max(30, w - cornerInset * 2.6), height: stripThickness)
                    .position(x: w / 2, y: h - stripThickness / 2 - 3)
            }
        }
        .frame(height: padHeight)
    }

    private func edgeStrip(edge: TrackpadEdge) -> some View {
        let binding = controller.config.binding(for: edge)
        let isSelected = controller.selectedEdge == edge
        let isLive = controller.activeGestureEdge == edge

        let fill: Color
        if isLive {
            fill = .accentColor
        } else if binding.isActive && controller.config.enabled {
            fill = isSelected ? .accentColor.opacity(0.85) : .accentColor.opacity(0.45)
        } else if isSelected {
            fill = Color.primary.opacity(0.24)
        } else {
            fill = Color.primary.opacity(0.10)
        }

        return Capsule()
            .fill(fill)
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.15)) {
                    controller.selectedEdge = edge
                }
            }
    }

    private var edgeListSection: some View {
        VStack(spacing: 6) {
            // Compact edge selector tabs with individual quick toggles
            HStack(spacing: 5) {
                ForEach(TrackpadEdge.allCases) { edge in
                    let isSelected = controller.selectedEdge == edge
                    let active = controller.config.binding(for: edge).isActive
                    Button {
                        withAnimation(.easeInOut(duration: 0.14)) {
                            controller.selectedEdge = edge
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(active ? Color.accentColor : Color.secondary.opacity(0.35))
                                .frame(width: 5, height: 5)
                            Text(edge.displayName)
                                .font(.caption.weight(isSelected ? .semibold : .regular))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.04),
                            in: RoundedRectangle(cornerRadius: 6)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(
                                    isSelected ? Color.accentColor.opacity(0.6) : Color.clear,
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            selectedEdgeEditor
        }
    }

    private var selectedEdgeEditor: some View {
        let edge = controller.selectedEdge
        let binding = controller.config.binding(for: edge)

        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("\(edge.displayName) edge")
                    .font(.caption.weight(.semibold))
                Text("(\(edge.axisHint))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Toggle(
                    "",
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
                .controlSize(.mini)
            }

            HStack {
                Text("Action")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Picker(
                    "",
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
                    Text("None").tag("none")
                    ForEach(ActionID.builtIn) { action in
                        Label(action.displayName, systemImage: action.symbolName)
                            .tag(action.rawValue)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .frame(width: 136)
            }

            if binding.action != nil {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Sensitivity")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "%.1fx", binding.sensitivity))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { binding.sensitivity },
                            set: { val in
                                controller.mutateConfig { cfg in
                                    var b = cfg.binding(for: edge)
                                    b.sensitivity = val
                                    cfg.setBinding(b, for: edge)
                                }
                            }
                        ),
                        in: 0.2...3.0,
                        step: 0.1
                    )
                    .controlSize(.small)
                }

                Toggle(
                    "Invert direction",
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
                .font(.caption)
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }

    private var tuningDisclosure: some View {
        DisclosureGroup(isExpanded: $controller.showTuning) {
            VStack(alignment: .leading, spacing: 9) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Edge strip width")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int((controller.config.tuning.edgeWidth * 100).rounded()))%")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { controller.config.tuning.edgeWidth },
                            set: { val in
                                controller.mutateConfig { $0.tuning.edgeWidth = val }
                            }
                        ),
                        in: 0.03...0.20,
                        step: 0.01
                    )
                    .controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Slide deadzone")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int((controller.config.tuning.deadzone * 100).rounded()))%")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { controller.config.tuning.deadzone },
                            set: { val in
                                controller.mutateConfig { $0.tuning.deadzone = val }
                            }
                        ),
                        in: 0.01...0.12,
                        step: 0.01
                    )
                    .controlSize(.small)
                }

                Toggle(
                    "Floating HUD pill",
                    isOn: Binding(
                        get: { controller.config.feedback.showHUD },
                        set: { val in
                            controller.mutateConfig { $0.feedback.showHUD = val }
                        }
                    )
                )
                .font(.caption)
                .controlSize(.small)

                Toggle(
                    "Haptic tick at 0% / 100%",
                    isOn: Binding(
                        get: { controller.config.feedback.haptics },
                        set: { val in
                            controller.mutateConfig { $0.feedback.haptics = val }
                        }
                    )
                )
                .font(.caption)
                .controlSize(.small)

                Toggle(
                    "Launch at Login",
                    isOn: Binding(
                        get: { controller.launchAtLogin },
                        set: { controller.setLaunchAtLogin($0) }
                    )
                )
                .font(.caption)
                .controlSize(.small)

                HStack {
                    Text("~/.config/touchy/config.json")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Reveal") {
                        controller.revealConfigInFinder()
                    }
                    .buttonStyle(.link)
                    .font(.caption2)
                }
            }
            .padding(.top, 8)
        } label: {
            Text("Tuning & General")
                .font(.caption.weight(.semibold))
        }
    }

    private var footerSection: some View {
        HStack {
            HStack(spacing: 5) {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 7, height: 7)
                Text(controller.trackpadConnected ? "Built-in trackpad" : "No built-in trackpad")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Quit") {
                controller.quitApp()
            }
            .buttonStyle(.borderless)
            .font(.caption)
            .keyboardShortcut("q", modifiers: .command)
        }
    }

    private func edgeActionLabel(for edge: TrackpadEdge) -> String {
        let b = controller.config.binding(for: edge)
        if !b.enabled { return "Disabled" }
        return b.action?.displayName ?? "Unbound"
    }

    private var statusSummaryText: String {
        if !controller.config.enabled {
            return "Paused"
        }
        if !controller.accessibilityGranted {
            return "Waiting for Accessibility"
        }
        if !controller.trackpadConnected {
            return "No built-in trackpad detected"
        }
        let activeCount = TrackpadEdge.allCases.filter { controller.config.binding(for: $0).isActive }.count
        return "Active · \(activeCount) edge\(activeCount == 1 ? "" : "s") bound"
    }

    private var statusSummaryColor: Color {
        if !controller.config.enabled { return .secondary }
        if !controller.accessibilityGranted { return .orange }
        if !controller.trackpadConnected { return .secondary }
        return .secondary
    }

    private var statusDotColor: Color {
        if !controller.config.enabled { return .secondary }
        if !controller.accessibilityGranted { return .orange }
        if controller.multitouchActive { return .green }
        return .red
    }
}
