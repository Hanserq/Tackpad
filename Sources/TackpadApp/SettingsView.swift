import AppKit
import SwiftUI
import TackpadCore

enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "General"
    case gestures = "Gestures"
    case edgeZones = "Edge Zones"
    case about = "About"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .general: return "slider.horizontal.3"
        case .gestures: return "hand.draw"
        case .edgeZones: return "rectangle.inset.filled"
        case .about: return "info.circle"
        }
    }
}

final class SettingsRouter: ObservableObject {
    @Published var selectedTab: SettingsTab = .general
    @Published var isSidebarVisible: Bool = true
}

struct SettingsView: View {
    @ObservedObject var coordinator: TackpadCoordinator
    @ObservedObject var settings: AppSettings
    @ObservedObject var router: SettingsRouter

    var body: some View {
        HStack(spacing: 0) {
            if router.isSidebarVisible {
                sidebar
                    .frame(width: 156)
                    .background(
                        ZStack {
                            VisualEffectBackground(material: .sidebar, blendingMode: .withinWindow)
                            TackpadTheme.sidebarBackground.opacity(0.84)
                        }
                    )
                    .transition(.move(edge: .leading).combined(with: .opacity))

                Rectangle()
                    .fill(Color.white.opacity(0.06))
                    .frame(width: 1)
            }

            VStack(spacing: 0) {
                topBar

                Divider().overlay(Color.white.opacity(0.06))

                VStack(alignment: .leading, spacing: 12) {
                    switch router.selectedTab {
                    case .general:
                        GeneralSettingsTab(coordinator: coordinator, settings: settings)
                    case .gestures:
                        GesturesSettingsTab(settings: settings)
                    case .edgeZones:
                        EdgeZonesSettingsTab(coordinator: coordinator, settings: settings)
                    case .about:
                        AboutSettingsTab(
                            coordinator: coordinator,
                            settings: settings,
                            updateChecker: coordinator.updateChecker
                        )
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .background(TackpadTheme.windowBackground)
        }
        .frame(width: 690, height: 495)
        .preferredColorScheme(.dark)
        .onAppear {
            coordinator.refreshSystemState()
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    router.isSidebarVisible.toggle()
                }
            } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                    .frame(width: 26, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
            }
            .buttonStyle(.plain)
            .help("Toggle Sidebar (⌘\\)")

            if !router.isSidebarVisible {
                HStack(spacing: 3) {
                    ForEach(SettingsTab.allCases) { tab in
                        let selected = router.selectedTab == tab
                        Button {
                            router.selectedTab = tab
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: tab.symbol)
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(tab.rawValue)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                            }
                            .foregroundColor(selected ? TackpadTheme.sakuraInk : .white.opacity(0.72))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(selected ? AnyShapeStyle(TackpadTheme.sakuraGradient) : AnyShapeStyle(Color.clear))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                )
            } else {
                Text(router.selectedTab.rawValue)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
            }

            Spacer()

            Button {
                settings.config.isEnabled.toggle()
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(settings.config.isEnabled ? TackpadTheme.sakuraLight : .white.opacity(0.35))
                        .frame(width: 6.5, height: 6.5)
                    Text(settings.config.isEnabled ? "Gestures Active" : "Paused")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(settings.config.isEnabled ? TackpadTheme.sakuraLight : TackpadTheme.subtleText)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(
                    Capsule()
                        .fill(settings.config.isEnabled ? TackpadTheme.sakuraPop.opacity(0.16) : Color.white.opacity(0.05))
                )
                .overlay(
                    Capsule()
                        .stroke(settings.config.isEnabled ? TackpadTheme.sakuraPop.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(height: 40)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                TackpadBadgeIcon(size: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Tackpad")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(.white)
                    Text("v1.1.1")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(TackpadTheme.sakuraLight.opacity(0.75))
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)

            ForEach(SettingsTab.allCases) { tab in
                let selected = router.selectedTab == tab
                Button {
                    router.selectedTab = tab
                } label: {
                    HStack(spacing: 8) {
                        Capsule()
                            .fill(selected ? TackpadTheme.sakuraPop : Color.clear)
                            .frame(width: 3, height: 14)

                        Image(systemName: tab.symbol)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(selected ? TackpadTheme.sakuraLight : .white.opacity(0.55))
                            .frame(width: 16)

                        Text(tab.rawValue)
                            .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                            .foregroundColor(selected ? .white : .white.opacity(0.74))
                        Spacer()
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6.5)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selected ? TackpadTheme.sakuraPop.opacity(0.15) : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(selected ? TackpadTheme.sakuraLight.opacity(0.24) : Color.clear, lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Spacer()

            HStack(spacing: 6) {
                Circle()
                    .fill(coordinator.attachedTrackpadCount > 0 ? TackpadTheme.mintStatus : TackpadTheme.brightnessColor)
                    .frame(width: 6, height: 6)
                Text(coordinator.attachedTrackpadCount > 0 ? "Trackpad Ready" : "No Trackpad")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(TackpadTheme.subtleText)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 8)
        .padding(.top, 12)
    }
}

// MARK: - General Tab

private struct GeneralSettingsTab: View {
    @ObservedObject var coordinator: TackpadCoordinator
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("EDGE GESTURES")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.7)
                    .foregroundColor(TackpadTheme.subtleText)
                    .padding(.leading, 3)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    EdgeTileCard(
                        title: "Volume",
                        edgeTag: settings.config.swapSides ? "Left edge" : "Right edge",
                        highlightEdge: settings.config.swapSides ? .left : .right,
                        accent: TackpadTheme.volumeColor,
                        isOn: Binding(
                            get: { settings.config.volumeEnabled },
                            set: { settings.config.volumeEnabled = $0 }
                        )
                    )

                    EdgeTileCard(
                        title: "Brightness",
                        edgeTag: settings.config.swapSides ? "Right edge" : "Left edge",
                        highlightEdge: settings.config.swapSides ? .right : .left,
                        accent: TackpadTheme.brightnessColor,
                        isOn: Binding(
                            get: { settings.config.brightnessEnabled },
                            set: { settings.config.brightnessEnabled = $0 }
                        )
                    )

                    EdgeTileCard(
                        title: "Keyboard light",
                        edgeTag: "Top edge",
                        highlightEdge: .top,
                        accent: TackpadTheme.keyboardColor,
                        isOn: Binding(
                            get: { settings.config.keyboardLightEnabled },
                            set: { settings.config.keyboardLightEnabled = $0 }
                        )
                    )

                    EdgeTileCard(
                        title: "App switching",
                        edgeTag: "Bottom flick · 2× tap",
                        highlightEdge: .bottom,
                        accent: TackpadTheme.appSwitchColor,
                        isOn: Binding(
                            get: { settings.config.appSwitchingEnabled },
                            set: { settings.config.appSwitchingEnabled = $0 }
                        )
                    )
                }
            }

            SettingsCard("System & Permissions") {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Launch at login")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.94))
                        Text("Start Tackpad automatically in your menu bar")
                            .font(.system(size: 10.5))
                            .foregroundColor(TackpadTheme.subtleText)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { settings.launchAtLogin },
                        set: { coordinator.toggleLaunchAtLogin($0) }
                    ))
                    .toggleStyle(SakuraToggleStyle())
                    .labelsHidden()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8.5)

                CardDivider()

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Accessibility")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.94))
                            Text("Locks cursor & blocks pointer drift on edge slides")
                                .font(.system(size: 10.5))
                                .foregroundColor(TackpadTheme.subtleText)
                        }
                        Spacer()

                        HStack(spacing: 6) {
                            Circle()
                                .fill(coordinator.accessibilityGranted ? TackpadTheme.mintStatus : TackpadTheme.brightnessColor)
                                .frame(width: 6.5, height: 6.5)
                            Text(coordinator.accessibilityGranted ? "Granted" : "Needs check")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(coordinator.accessibilityGranted ? TackpadTheme.mintStatus : TackpadTheme.subtleText)

                            if !coordinator.accessibilityGranted {
                                Button("Open Settings…") {
                                    coordinator.permissionsManager.openAccessibilitySettings()
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(TackpadTheme.sakuraInk)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(TackpadTheme.sakuraGradient)
                                )

                                Button("Relaunch") {
                                    coordinator.permissionsManager.relaunchApp()
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(TackpadTheme.sakuraLight)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.white.opacity(0.08))
                                )
                            }
                        }
                    }

                    if !coordinator.accessibilityGranted {
                        Text("If Tackpad is already toggled ON after a rebuild, click − then + in Accessibility, then Relaunch.")
                            .font(.system(size: 10))
                            .foregroundColor(TackpadTheme.sakuraLight.opacity(0.72))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8.5)

                CardDivider()

                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Input & Displays")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.94))
                        Text("Built-in trackpad & Retina display active · \(coordinator.externalDisplayCount) external")
                            .font(.system(size: 10.5))
                            .foregroundColor(TackpadTheme.subtleText)
                    }
                    Spacer()

                    let inputActive = coordinator.inputMonitoringGranted || coordinator.attachedTrackpadCount > 0
                    HStack(spacing: 6) {
                        Circle()
                            .fill(inputActive ? TackpadTheme.mintStatus : TackpadTheme.brightnessColor)
                            .frame(width: 6.5, height: 6.5)
                        Text(inputActive ? "Active" : "Check")
                            .font(.system(size: 11.5))
                            .foregroundColor(TackpadTheme.subtleText)

                        if !coordinator.inputMonitoringGranted {
                            Button("Input…") {
                                coordinator.permissionsManager.openInputMonitoringSettings()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(TackpadTheme.sakuraLight)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.white.opacity(0.08))
                            )
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8.5)
            }
        }
    }
}

private enum MiniEdgeSide {
    case left, right, top, bottom
}

private struct EdgeTileCard: View {
    let title: String
    let edgeTag: String
    let highlightEdge: MiniEdgeSide
    let accent: Color
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            MiniTrackpadEdgeGlyph(edge: highlightEdge, accent: isOn ? accent : .white.opacity(0.3))
                .frame(width: 34, height: 24)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white.opacity(isOn ? 0.95 : 0.6))
                Text(edgeTag)
                    .font(.system(size: 10.5))
                    .foregroundColor(TackpadTheme.subtleText)
            }

            Spacer()

            Toggle("", isOn: $isOn)
                .toggleStyle(SakuraToggleStyle())
                .labelsHidden()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(isOn ? accent.opacity(0.08) : TackpadTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(
                    isOn ? accent.opacity(0.32) : Color.white.opacity(0.07),
                    lineWidth: 1
                )
        )
    }
}

private struct MiniTrackpadEdgeGlyph: View {
    let edge: MiniEdgeSide
    let accent: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.black.opacity(0.32))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(Color.white.opacity(0.16), lineWidth: 1)
                )

            Group {
                switch edge {
                case .left:
                    HStack {
                        Capsule().fill(accent).frame(width: 3.5, height: 15)
                        Spacer()
                    }.padding(.leading, 3)
                case .right:
                    HStack {
                        Spacer()
                        Capsule().fill(accent).frame(width: 3.5, height: 15)
                    }.padding(.trailing, 3)
                case .top:
                    VStack {
                        Capsule().fill(accent).frame(width: 20, height: 3.5)
                        Spacer()
                    }.padding(.top, 3)
                case .bottom:
                    VStack {
                        Spacer()
                        Capsule().fill(accent).frame(width: 20, height: 3.5)
                    }.padding(.bottom, 3)
                }
            }
        }
    }
}

// MARK: - Gestures Tab

private struct GesturesSettingsTab: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsCard("Trigger & Precision") {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Activation Key")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.94))
                        Text("Only start edge gestures while held")
                            .font(.system(size: 10.5))
                            .foregroundColor(TackpadTheme.subtleText)
                    }
                    Spacer()

                    HStack(spacing: 3) {
                        ForEach(ActivationKey.allCases) { key in
                            let selected = settings.config.activationKey == key
                            Button {
                                settings.config.activationKey = key
                            } label: {
                                Text(shortLabel(for: key))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(selected ? TackpadTheme.sakuraInk : .white.opacity(0.75))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(selected ? AnyShapeStyle(TackpadTheme.sakuraGradient) : AnyShapeStyle(Color.clear))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8.5)

                CardDivider()

                CompactToggleRow(
                    title: "Haptic feedback",
                    subtitle: "Crisp trackpad ticks as levels change",
                    isOn: Binding(
                        get: { settings.config.hapticFeedback },
                        set: { settings.config.hapticFeedback = $0 }
                    )
                )

                CardDivider()

                CompactToggleRow(
                    title: "Fine control",
                    subtitle: "Hold ⇧ while sliding for 4× finer adjustments",
                    isOn: Binding(
                        get: { settings.config.fineControl },
                        set: { settings.config.fineControl = $0 }
                    )
                )

                CardDivider()

                CompactToggleRow(
                    title: "Freeze cursor while adjusting",
                    subtitle: "Lock pointer movement during active edge slides",
                    isOn: Binding(
                        get: { settings.config.freezeCursor },
                        set: { settings.config.freezeCursor = $0 }
                    )
                )

                CardDivider()

                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Steps")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.94))
                        Text("Snap levels to fixed increments")
                            .font(.system(size: 10.5))
                            .foregroundColor(TackpadTheme.subtleText)
                    }
                    Spacer()

                    HStack(spacing: 3) {
                        ForEach(StepSizeOption.allCases) { opt in
                            let selected = settings.config.stepSize == opt
                            Button {
                                settings.config.stepSize = opt
                            } label: {
                                Text(opt.rawValue)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(selected ? TackpadTheme.sakuraInk : .white.opacity(0.75))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4.5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(selected ? AnyShapeStyle(TackpadTheme.sakuraGradient) : AnyShapeStyle(Color.clear))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8.5)
            }

            SettingsCard("Double-Tap Actions") {
                HStack {
                    Text("Volume edge double-tap")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.94))
                    Spacer()
                    HStack(spacing: 3) {
                        ForEach(VolumeDoubleTapAction.allCases) { act in
                            let selected = settings.config.volumeDoubleTap == act
                            Button {
                                settings.config.volumeDoubleTap = act
                            } label: {
                                Text(shortVolumeTapLabel(act))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(selected ? TackpadTheme.sakuraInk : .white.opacity(0.75))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4.5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(selected ? AnyShapeStyle(TackpadTheme.sakuraGradient) : AnyShapeStyle(Color.clear))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8.5)

                CardDivider()

                HStack {
                    Text("Brightness edge double-tap")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.94))
                    Spacer()
                    SakuraMenuPicker(
                        selection: Binding(
                            get: { settings.config.brightnessDoubleTap },
                            set: { settings.config.brightnessDoubleTap = $0 }
                        ),
                        options: BrightnessDoubleTapAction.allCases,
                        label: { $0.rawValue }
                    )
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8.5)
            }
        }
    }

    private func shortLabel(for key: ActivationKey) -> String {
        switch key {
        case .alwaysOn: return "Always"
        case .holdFn: return "fn"
        case .holdLeftOption: return "Left ⌥"
        }
    }

    private func shortVolumeTapLabel(_ act: VolumeDoubleTapAction) -> String {
        switch act {
        case .off: return "Off"
        case .muteUnmute: return "Mute"
        case .playPause: return "Play / Pause"
        }
    }
}

// MARK: - Edge Zones Tab

private struct EdgeZonesSettingsTab: View {
    @ObservedObject var coordinator: TackpadCoordinator
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsCard {
                VStack(spacing: 10) {
                    TrackpadDiagramView(
                        config: settings.config,
                        liveTouch: coordinator.liveTouchPoint
                    )
                    .frame(width: 280, height: 158)

                    HStack(spacing: 8) {
                        LegendPill(color: TackpadTheme.brightnessColor, label: "Brightness")
                        LegendPill(color: TackpadTheme.volumeColor, label: "Volume")
                        LegendPill(color: TackpadTheme.keyboardColor, label: "Keyboard")
                        if settings.config.appSwitchingEnabled {
                            LegendPill(color: TackpadTheme.appSwitchColor, label: "Apps")
                        }

                        Spacer()

                        Button {
                            coordinator.isZonePreviewVisible.toggle()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: coordinator.isZonePreviewVisible ? "eye.slash" : "eye")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(coordinator.isZonePreviewVisible ? "Hide Preview" : "Preview on Screen")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(TackpadTheme.sakuraInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(TackpadTheme.sakuraGradient)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                }
                .padding(.vertical, 12)
            }

            SettingsCard("Zone Tuning") {
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 10) {
                        CompactSteppedSlider(
                            title: "Edge sensitivity",
                            labels: EdgeSensitivity.allCases.map(\.label),
                            selectedIndex: Binding(
                                get: { settings.config.edgeSensitivity.rawValue },
                                set: { settings.config.edgeSensitivity = EdgeSensitivity(rawValue: $0) ?? .medium }
                            )
                        )

                        CompactSteppedSlider(
                            title: "Edge width",
                            labels: EdgeWidth.allCases.map(\.label),
                            selectedIndex: Binding(
                                get: { settings.config.edgeWidth.rawValue },
                                set: { settings.config.edgeWidth = EdgeWidth(rawValue: $0) ?? .normal }
                            )
                        )
                    }
                    .frame(maxWidth: .infinity)

                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(width: 1)

                    VStack(spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Swap sides")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(.white.opacity(0.94))
                                Text("Brightness right, volume left")
                                    .font(.system(size: 10))
                                    .foregroundColor(TackpadTheme.subtleText)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { settings.config.swapSides },
                                set: { settings.config.swapSides = $0 }
                            ))
                            .toggleStyle(SakuraToggleStyle())
                            .labelsHidden()
                        }

                        CardDivider()

                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Bottom quarter only")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(.white.opacity(0.94))
                                Text("Thumb-reach zone only")
                                    .font(.system(size: 10))
                                    .foregroundColor(TackpadTheme.subtleText)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { settings.config.bottomQuarterOnly },
                                set: { settings.config.bottomQuarterOnly = $0 }
                            ))
                            .toggleStyle(SakuraToggleStyle())
                            .labelsHidden()
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(12)
            }
        }
        .onAppear {
            coordinator.isObservingLiveTouch = true
        }
        .onDisappear {
            coordinator.isObservingLiveTouch = false
            coordinator.liveTouchPoint = nil
        }
    }
}

struct TrackpadDiagramView: View {
    let config: GestureConfig
    var liveTouch: NormalizedPoint? = nil

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let rects = EdgeZoneGeometry.activeZoneRects(for: config)

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.14, green: 0.12, blue: 0.14),
                                Color(red: 0.09, green: 0.075, blue: 0.09),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [TackpadTheme.sakuraLight.opacity(0.28), Color.white.opacity(0.08)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1.5
                            )
                    )

                ForEach(rects.indices, id: \.self) { idx in
                    let r = rects[idx]
                    let rx = CGFloat(r.minX) * w
                    let rw = CGFloat(r.maxX - r.minX) * w
                    let ry = CGFloat(1.0 - r.maxY) * h
                    let rh = CGFloat(r.maxY - r.minY) * h
                    let zColor = color(for: r.zone)

                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(zColor.opacity(config.isEnabled ? 0.25 : 0.10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(zColor.opacity(config.isEnabled ? 0.85 : 0.35), lineWidth: 1.2)
                            )
                            .padding(3)

                        Image(systemName: symbol(for: r.zone))
                            .font(.system(size: min(rw, rh) * 0.40, weight: .semibold))
                            .foregroundColor(zColor)
                    }
                    .frame(width: rw, height: rh)
                    .offset(x: rx, y: ry)
                }

                if let touch = liveTouch {
                    let tx = CGFloat(min(1, max(0, touch.x))) * w
                    let ty = CGFloat(1.0 - min(1, max(0, touch.y))) * h
                    ZStack {
                        Circle()
                            .fill(TackpadTheme.sakuraPop.opacity(0.35))
                            .frame(width: 22, height: 22)
                        Circle()
                            .fill(TackpadTheme.sakuraLight)
                            .frame(width: 10, height: 10)
                            .shadow(color: TackpadTheme.sakuraPop, radius: 6)
                    }
                    .position(x: tx, y: ty)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
    }

    private func color(for zone: EdgeZone) -> Color {
        switch zone {
        case .brightness: return TackpadTheme.brightnessColor
        case .volume: return TackpadTheme.volumeColor
        case .keyboardLight: return TackpadTheme.keyboardColor
        case .appSwitching: return TackpadTheme.appSwitchColor
        }
    }

    private func symbol(for zone: EdgeZone) -> String {
        switch zone {
        case .brightness: return "sun.max.fill"
        case .volume: return "speaker.wave.2.fill"
        case .keyboardLight: return "keyboard"
        case .appSwitching: return "square.on.square"
        }
    }
}

private struct LegendPill: View {
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6.5, height: 6.5)
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(.white.opacity(0.82))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(Color.white.opacity(0.05)))
    }
}

private struct CompactSteppedSlider: View {
    let title: String
    let labels: [String]
    @Binding var selectedIndex: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.92))
                Spacer()
                Text(labels[min(labels.count - 1, max(0, selectedIndex))])
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(TackpadTheme.sakuraLight)
            }

            GeometryReader { geo in
                let trackW = geo.size.width
                let stepW = trackW / CGFloat(max(1, labels.count - 1))
                let knobX = CGFloat(selectedIndex) * stepW

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                        .frame(height: 5)

                    Capsule()
                        .fill(TackpadTheme.sakuraGradient)
                        .frame(width: max(5, knobX), height: 5)

                    HStack {
                        ForEach(0..<labels.count, id: \.self) { i in
                            Circle()
                                .fill(Color.white.opacity(0.35))
                                .frame(width: 5, height: 5)
                            if i < labels.count - 1 {
                                Spacer()
                            }
                        }
                    }

                    Circle()
                        .fill(Color.white)
                        .frame(width: 14, height: 14)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                        .offset(x: max(0, min(trackW - 14, knobX - 7)))
                }
                .frame(height: 16)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let ratio = value.location.x / max(1, trackW)
                            let idx = Int((ratio * CGFloat(labels.count - 1)).rounded())
                            selectedIndex = min(labels.count - 1, max(0, idx))
                        }
                )
            }
            .frame(height: 16)

            HStack {
                ForEach(0..<labels.count, id: \.self) { i in
                    Button {
                        selectedIndex = i
                    } label: {
                        Text(labels[i])
                            .font(.system(size: 10, weight: selectedIndex == i ? .semibold : .regular))
                            .foregroundColor(selectedIndex == i ? TackpadTheme.sakuraLight : TackpadTheme.subtleText)
                    }
                    .buttonStyle(.plain)
                    if i < labels.count - 1 {
                        Spacer()
                    }
                }
            }
        }
    }
}

// MARK: - About Tab

private struct AboutSettingsTab: View {
    @ObservedObject var coordinator: TackpadCoordinator
    @ObservedObject var settings: AppSettings
    @ObservedObject var updateChecker: UpdateChecker

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsCard {
                HStack(spacing: 12) {
                    TackpadBadgeIcon(size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tackpad")
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundColor(.white)
                        Text("Version \(updateChecker.currentVersion) · Free & offline macOS trackpad utility")
                            .font(.system(size: 11))
                            .foregroundColor(TackpadTheme.subtleText)
                        Text("Everything stays on your Mac · No accounts or tracking")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(TackpadTheme.sakuraLight)
                    }
                    Spacer()
                }
                .padding(12)
            }

            SettingsCard("Updates") {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Check for updates every 7 days")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.94))
                        Text("Off = never checks GitHub unless you click Check Now")
                            .font(.system(size: 10))
                            .foregroundColor(TackpadTheme.subtleText)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { settings.autoCheckUpdates },
                        set: { settings.autoCheckUpdates = $0 }
                    ))
                    .toggleStyle(SakuraToggleStyle())
                    .labelsHidden()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                CardDivider()

                HStack {
                    Text(updateStatusText)
                        .font(.system(size: 11.5))
                        .foregroundColor(updateChecker.availableRelease != nil ? TackpadTheme.sakuraLight : TackpadTheme.subtleText)
                    Spacer()

                    HStack(spacing: 8) {
                        if let release = updateChecker.availableRelease {
                            Button(settingsInstallButtonTitle(release: release)) {
                                updateChecker.installAvailableUpdate()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(TackpadTheme.sakuraInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(TackpadTheme.sakuraGradient)
                            )
                        }

                        Button("Check Now") {
                            updateChecker.checkNow(manual: true) { release in
                                coordinator.onUpdateAvailablePrompt?(release)
                            }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(TackpadTheme.sakuraLight)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }

            SettingsCard("Support") {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text("Donate to the Developer")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.94))
                        Text("Tackpad is completely free to use. Tips help support future updates.")
                            .font(.system(size: 10))
                            .foregroundColor(TackpadTheme.subtleText)
                    }
                    Spacer()
                    Button {
                        NSWorkspace.shared.open(TackpadLinks.supportURL)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "cup.and.saucer.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Buy Me a Coffee")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundColor(TackpadTheme.sakuraInk)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5.5)
                        .background(
                            Capsule().fill(TackpadTheme.sakuraGradient)
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8.5)
            }

            SettingsCard("Runtime & Bundle") {
                HStack {
                    Text("Trackpad hardware")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.92))
                    Spacer()
                    Text(coordinator.attachedTrackpadCount > 0 ? "\(coordinator.attachedTrackpadCount) multitouch trackpad active" : "Not attached")
                        .font(.system(size: 11.5))
                        .foregroundColor(TackpadTheme.subtleText)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7.5)

                CardDivider()

                HStack {
                    Text("App bundle")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.92))
                    Spacer()

                    HStack(spacing: 8) {
                        Button("Reveal in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(TackpadTheme.sakuraInk)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(TackpadTheme.sakuraGradient)
                        )

                        Button("Relaunch") {
                            coordinator.permissionsManager.relaunchApp()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(TackpadTheme.sakuraLight)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7.5)
            }
        }
    }

    private func settingsInstallButtonTitle(release: ReleaseInfo) -> String {
        switch updateChecker.installState {
        case .idle:
            return "Update to v\(release.version)"
        case .downloading(let progress):
            return "Downloading \(Int((progress * 100).rounded()))%…"
        case .installing:
            return "Installing…"
        case .failed:
            return "Retry Update"
        }
    }

    private var updateStatusText: String {
        if case .failed(let msg) = updateChecker.installState {
            return "Update failed: \(msg)"
        }
        switch updateChecker.status {
        case .idle:
            if let last = updateChecker.lastCheckDate {
                let fmt = RelativeDateTimeFormatter()
                fmt.unitsStyle = .short
                return "Last checked \(fmt.localizedString(for: last, relativeTo: Date()))"
            }
            return "Checks GitHub Releases weekly"
        case .checking:
            return "Checking GitHub Releases…"
        case .upToDate(let v):
            return "You're up to date (v\(v))"
        case .updateAvailable(let rel):
            return "Update v\(rel.version) available"
        case .failed(let msg):
            return "Check failed: \(msg)"
        }
    }
}

// MARK: - Shared Controls

private struct CompactToggleRow: View {
    let title: String
    let subtitle: String?
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.94))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(TackpadTheme.subtleText)
                }
            }
            Spacer()
            Toggle("", isOn: $isOn)
                .toggleStyle(SakuraToggleStyle())
                .labelsHidden()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8.5)
    }
}

private struct SakuraMenuPicker<Option: Hashable & Identifiable>: View {
    @Binding var selection: Option
    let options: [Option]
    let label: (Option) -> String

    var body: some View {
        Menu {
            ForEach(options) { option in
                Button {
                    selection = option
                } label: {
                    if option == selection {
                        Label(label(option), systemImage: "checkmark")
                    } else {
                        Text(label(option))
                    }
                }
            }
        } label: {
            HStack(spacing: 7) {
                Text(label(selection))
                    .font(.system(size: 11.5, weight: .semibold))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
            }
            .foregroundColor(TackpadTheme.sakuraLight)
            .padding(.horizontal, 10)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(TackpadTheme.sakuraPop.opacity(0.16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(TackpadTheme.sakuraPop.opacity(0.35), lineWidth: 1)
                    )
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }
}
