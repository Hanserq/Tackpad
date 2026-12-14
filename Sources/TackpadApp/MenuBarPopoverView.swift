import SwiftUI
import TackpadCore

struct MenuBarPopoverView: View {
    @ObservedObject var coordinator: TackpadCoordinator
    @ObservedObject var settings: AppSettings
    @ObservedObject var updateChecker: UpdateChecker
    @ObservedObject var hoverState = HoverItemState()

    let onOpenSettings: () -> Void
    let onTogglePreview: () -> Void
    let onCheckUpdates: () -> Void
    let onDonate: () -> Void
    let onQuit: () -> Void

    private var palette: TackpadPalette {
        TackpadTheme.palette(for: settings.appTheme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            headerSection

            Divider().overlay(Color.white.opacity(0.08))

            liveSlidersSection

            Divider().overlay(Color.white.opacity(0.08))

            edgeGesturesSection

            Divider().overlay(Color.white.opacity(0.08))

            actionsSection
        }
        .padding(13)
        .frame(width: 316)
        .background(
            ZStack {
                VisualEffectBackground(material: .popover, blendingMode: .withinWindow)
                palette.windowBackground.opacity(0.76)
            }
        )
        .environment(\.tackpadPalette, palette)
        .preferredColorScheme(.dark)
        .onAppear {
            coordinator.refreshSystemState()
        }
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            TackpadBadgeIcon(size: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text("Tackpad")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white)

                HStack(spacing: 5) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 6, height: 6)
                    Text(statusSubtitle)
                        .font(.system(size: 11))
                        .foregroundColor(statusSubtitleColor)
                }
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { settings.config.isEnabled },
                set: { settings.config.isEnabled = $0 }
            ))
            .toggleStyle(SakuraToggleStyle())
            .labelsHidden()
        }
    }

    private var statusSubtitle: String {
        if !settings.config.isEnabled {
            return "Gestures paused"
        }
        if coordinator.attachedTrackpadCount == 0 {
            return "No trackpad detected"
        }
        if settings.config.freezeCursor && !coordinator.accessibilityGranted {
            return "Accessibility check"
        }
        return "Gestures active"
    }

    private var statusDotColor: Color {
        if !settings.config.isEnabled {
            return .white.opacity(0.35)
        }
        if coordinator.attachedTrackpadCount == 0 || (settings.config.freezeCursor && !coordinator.accessibilityGranted) {
            return palette.statusWarn
        }
        return palette.accentLight
    }

    private var statusSubtitleColor: Color {
        if settings.config.isEnabled && settings.config.freezeCursor && !coordinator.accessibilityGranted {
            return palette.statusWarn
        }
        return palette.subtleText
    }

    private var liveSlidersSection: some View {
        VStack(spacing: 8) {
            PopoverLevelRow(
                title: "Sound",
                symbol: soundSymbol,
                accent: palette.volumeColor,
                value: coordinator.isMuted ? 0 : coordinator.volumeLevel,
                badgeText: coordinator.isMuted ? "Muted" : "\(Int((coordinator.volumeLevel * 100).rounded()))%",
                onIconTap: {
                    let muted = coordinator.audioController.toggleMute()
                    coordinator.isMuted = muted
                },
                onChange: { coordinator.setVolumeFromUI($0) }
            )

            PopoverLevelRow(
                title: "Display",
                symbol: "sun.max",
                accent: palette.brightnessColor,
                value: coordinator.brightnessLevel,
                badgeText: "\(Int((coordinator.brightnessLevel * 100).rounded()))%",
                onIconTap: nil,
                onChange: { coordinator.setBrightnessFromUI($0) }
            )

            PopoverLevelRow(
                title: "Keyboard light",
                symbol: "keyboard",
                accent: palette.keyboardColor,
                value: coordinator.keyboardLightLevel,
                badgeText: "\(Int((coordinator.keyboardLightLevel * 100).rounded()))%",
                onIconTap: nil,
                onChange: { coordinator.setKeyboardLightFromUI($0) }
            )
        }
    }

    private var soundSymbol: String {
        if coordinator.isMuted {
            return "speaker.slash"
        }
        return coordinator.outputDeviceKind == .headphones ? "headphones" : "laptopcomputer"
    }

    private var edgeGesturesSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("EDGE GESTURES")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.6)
                    .foregroundColor(palette.subtleText)
                Spacer()
                Text(settings.config.activationKey.rawValue)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(palette.accentLight)
            }

            HStack(spacing: 7) {
                QuickEdgeCard(
                    title: "Volume",
                    edgeLabel: settings.config.swapSides ? "Left" : "Right",
                    symbol: "speaker.wave.2",
                    accent: palette.volumeColor,
                    isEnabled: settings.config.volumeEnabled
                ) {
                    settings.config.volumeEnabled.toggle()
                }

                QuickEdgeCard(
                    title: "Brightness",
                    edgeLabel: settings.config.swapSides ? "Right" : "Left",
                    symbol: "sun.max",
                    accent: palette.brightnessColor,
                    isEnabled: settings.config.brightnessEnabled
                ) {
                    settings.config.brightnessEnabled.toggle()
                }

                QuickEdgeCard(
                    title: "Keyboard",
                    edgeLabel: settings.config.swapTopBottom ? "Top" : "Bottom",
                    symbol: "keyboard",
                    accent: palette.keyboardColor,
                    isEnabled: settings.config.keyboardLightEnabled
                ) {
                    settings.config.keyboardLightEnabled.toggle()
                }
            }

            HStack(spacing: 7) {
                Button {
                    settings.config.appSwitchingEnabled.toggle()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: settings.config.topEdgeMode == .clipboardHistory ? "doc.on.clipboard" : "square.on.square")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(settings.config.appSwitchingEnabled ? palette.appSwitchColor : palette.subtleText)
                        Text(settings.config.topEdgeMode == .clipboardHistory ? "Clipboard" : "Apps")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.white.opacity(settings.config.appSwitchingEnabled ? 0.94 : 0.6))
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    settings.config.topEdgeMode = (settings.config.topEdgeMode == .clipboardHistory) ? .appSwitcher : .clipboardHistory
                } label: {
                    Text(settings.config.swapTopBottom ? "Bottom" : "Top")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(palette.subtleText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .help("Switch between Clipboard History and App Switcher")

                Button {
                    settings.config.appSwitchingHaptic.toggle()
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "waveform")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text("Haptic")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(settings.config.appSwitchingHaptic ? palette.accentInk : palette.subtleText)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(settings.config.appSwitchingHaptic ? AnyShapeStyle(palette.accentGradient) : AnyShapeStyle(Color.white.opacity(0.08)))
                    )
                }
                .buttonStyle(.plain)
                .help("Toggle haptic ticks for app switching")

                Button {
                    settings.config.appSwitchingEnabled.toggle()
                } label: {
                    Text(settings.config.appSwitchingEnabled ? "On" : "Off")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(settings.config.appSwitchingEnabled ? palette.accentLight : palette.subtleText)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(settings.config.appSwitchingEnabled ? palette.accentPop.opacity(0.16) : Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(settings.config.appSwitchingEnabled ? palette.accentPop.opacity(0.55) : Color.white.opacity(0.07), lineWidth: 1)
            )
        }
    }

    private var actionsSection: some View {
        VStack(spacing: 4) {
            if let release = updateChecker.availableRelease {
                Button {
                    updateChecker.installAvailableUpdate()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: updateBannerSymbol)
                            .font(.system(size: 12, weight: .semibold))
                        Text(updateBannerTitle(release: release))
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                        Spacer()
                        Text(updateBannerActionText)
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundColor(palette.accentInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(palette.accentGradient)
                    )
                }
                .buttonStyle(.plain)
            }

            PopoverMenuRow(
                id: "preview",
                title: coordinator.isZonePreviewVisible ? "Hide edge zones" : "Show edge zones",
                shortcut: nil,
                trailingText: nil,
                symbol: nil,
                hoverState: hoverState,
                action: onTogglePreview
            )

            PopoverMenuRow(
                id: "coffee",
                title: "Buy Me a Coffee",
                shortcut: nil,
                trailingText: nil,
                symbol: "cup.and.saucer.fill",
                hoverState: hoverState,
                action: onDonate
            )

            PopoverMenuRow(
                id: "updates",
                title: "Check for Updates…",
                shortcut: nil,
                trailingText: updateMenuTrailingText,
                symbol: nil,
                hoverState: hoverState,
                action: onCheckUpdates
            )

            PopoverMenuRow(
                id: "settings",
                title: "Settings...",
                shortcut: "⌘,",
                trailingText: nil,
                symbol: nil,
                hoverState: hoverState,
                action: onOpenSettings
            )

            Divider().overlay(Color.white.opacity(0.07)).padding(.vertical, 2)

            PopoverMenuRow(
                id: "quit",
                title: "Quit Tackpad",
                shortcut: "⌘Q",
                trailingText: nil,
                symbol: nil,
                hoverState: hoverState,
                action: onQuit
            )
        }
    }

    private var updateMenuTrailingText: String? {
        switch updateChecker.status {
        case .checking: return "Checking…"
        case .upToDate: return "Up to date"
        case .updateAvailable(let rel): return "v\(rel.version)"
        case .failed: return "Retry"
        case .idle: return nil
        }
    }

    private var updateBannerSymbol: String {
        switch updateChecker.installState {
        case .idle: return "arrow.down.circle.fill"
        case .downloading: return "arrow.down.circle"
        case .installing: return "arrow.triangle.2.circlepath.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    private func updateBannerTitle(release: ReleaseInfo) -> String {
        switch updateChecker.installState {
        case .idle:
            return "Update v\(release.version) available"
        case .downloading(let progress):
            return "Downloading v\(release.version) (\(Int((progress * 100).rounded()))%)"
        case .installing:
            return "Installing v\(release.version)…"
        case .failed(let message):
            return message
        }
    }

    private var updateBannerActionText: String {
        switch updateChecker.installState {
        case .idle: return "Update"
        case .downloading: return "…"
        case .installing: return "Relaunching"
        case .failed: return "Retry"
        }
    }
}

private struct PopoverLevelRow: View {
    let title: String
    let symbol: String
    let accent: Color
    let value: Float
    let badgeText: String
    let onIconTap: (() -> Void)?
    let onChange: (Float) -> Void
    @Environment(\.tackpadPalette) private var palette

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if let onIconTap {
                    Button(action: onIconTap) {
                        Image(systemName: symbol)
                            .font(.system(size: 11.5))
                            .foregroundColor(accent)
                            .frame(width: 16)
                    }
                    .buttonStyle(.plain)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 11.5))
                        .foregroundColor(accent)
                        .frame(width: 16)
                }
            }

            Text(title)
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.9))
                .frame(width: 82, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.12))
                        .frame(height: 6)

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [palette.accentLight.opacity(0.9), accent],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(6, geo.size.width * CGFloat(min(1, max(0, value)))), height: 6)
                }
                .frame(height: 16)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            let ratio = Float(min(1, max(0, drag.location.x / max(1, geo.size.width))))
                            onChange(ratio)
                        }
                )
            }
            .frame(height: 16)

            Text(badgeText)
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundColor(palette.subtleText)
                .frame(width: 38, alignment: .trailing)
        }
    }
}

private struct QuickEdgeCard: View {
    let title: String
    let edgeLabel: String
    let symbol: String
    let accent: Color
    let isEnabled: Bool
    let action: () -> Void
    @Environment(\.tackpadPalette) private var palette

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3.5) {
                Image(systemName: symbol)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(isEnabled ? accent : .white.opacity(0.38))

                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(isEnabled ? 0.95 : 0.48))
                    .lineLimit(1)

                Text(edgeLabel)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(isEnabled ? palette.accentLight.opacity(0.85) : .white.opacity(0.3))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isEnabled ? accent.opacity(0.16) : Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(isEnabled ? accent.opacity(0.6) : Color.white.opacity(0.07), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct PopoverMenuRow: View {
    let id: String
    let title: String
    let shortcut: String?
    let trailingText: String?
    let symbol: String?
    @ObservedObject var hoverState: HoverItemState
    let action: () -> Void
    @Environment(\.tackpadPalette) private var palette

    var body: some View {
        let hovering = hoverState.hoveredRowID == id
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundColor(.white.opacity(0.92))
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 11))
                        .foregroundColor(palette.accentLight)
                }
                Spacer()
                if let trailingText {
                    Text(trailingText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(palette.accentLight)
                }
                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 11.5))
                        .foregroundColor(.white.opacity(0.42))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(hovering ? palette.accentPop.opacity(0.18) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            if isHovering {
                hoverState.hoveredRowID = id
            } else if hoverState.hoveredRowID == id {
                hoverState.hoveredRowID = nil
            }
        }
    }
}
