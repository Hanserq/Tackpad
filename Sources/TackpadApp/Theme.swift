import AppKit
import Combine
import SwiftUI
import TackpadCore

enum TackpadLinks {
    static let repositoryURL = URL(string: "https://github.com/Hanserq/Tackpad")!
    static let supportURL = URL(string: "https://github.com/Hanserq/Tackpad#support")!
}

enum TackpadDeveloper {
    static let name = "Hanser"
}

enum TackpadSupport {
    /// Shows an in-app thank-you message while external tip links are paused.
    static func showPausedTipMessage() {
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = "Thank You"
            alert.informativeText = "Your thought to give something to me was so great that I'm fulfilled.\n\nTips are paused for now — enjoy Tackpad!"
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
    }
}

struct TackpadPalette: Equatable {
    let accentPop: Color
    let accentLight: Color
    let accentInk: Color
    let accentGradientColors: [Color]

    let volumeColor: Color
    let brightnessColor: Color
    let keyboardColor: Color
    let appSwitchColor: Color
    let statusOk: Color
    let statusWarn: Color

    let windowBackground: Color
    let sidebarBackground: Color
    let cardBackground: Color
    let cardBorderTop: Color
    let cardBorderBottom: Color
    let subtleText: Color

    let badgeBgTop: Color
    let badgeBgBottom: Color
    let badgeLeftTop: Color
    let badgeLeftBottom: Color
    let badgeRightTop: Color
    let badgeRightBottom: Color

    let diagramTop: Color
    let diagramBottom: Color

    let isMonochrome: Bool

    var accentGradient: LinearGradient {
        LinearGradient(
            colors: accentGradientColors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var cardBorder: LinearGradient {
        LinearGradient(
            colors: [cardBorderTop, cardBorderBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var nsWindowBackground: NSColor {
        isMonochrome
            ? NSColor(white: 0.055, alpha: 1.0)
            : NSColor(red: 0.075, green: 0.063, blue: 0.072, alpha: 1.0)
    }

    static let pinkBlush = TackpadPalette(
        accentPop: Color(red: 1.00, green: 0.45, blue: 0.56),
        accentLight: Color(red: 1.00, green: 0.81, blue: 0.86),
        accentInk: Color(red: 0.14, green: 0.04, blue: 0.07),
        accentGradientColors: [
            Color(red: 1.00, green: 0.81, blue: 0.86),
            Color(red: 1.00, green: 0.45, blue: 0.56),
        ],
        volumeColor: Color(red: 1.00, green: 0.46, blue: 0.58),
        brightnessColor: Color(red: 1.00, green: 0.85, blue: 0.81),
        keyboardColor: Color(red: 1.00, green: 0.68, blue: 0.77),
        appSwitchColor: Color(red: 0.96, green: 0.34, blue: 0.47),
        statusOk: Color(red: 0.48, green: 0.92, blue: 0.72),
        statusWarn: Color(red: 1.00, green: 0.85, blue: 0.81),
        windowBackground: Color(red: 0.075, green: 0.063, blue: 0.072),
        sidebarBackground: Color(red: 0.095, green: 0.080, blue: 0.092),
        cardBackground: Color(red: 0.145, green: 0.120, blue: 0.138).opacity(0.75),
        cardBorderTop: Color(red: 1.0, green: 0.86, blue: 0.90).opacity(0.16),
        cardBorderBottom: Color.white.opacity(0.04),
        subtleText: Color(red: 0.94, green: 0.86, blue: 0.89).opacity(0.56),
        badgeBgTop: Color(red: 0.15, green: 0.114, blue: 0.137),
        badgeBgBottom: Color(red: 0.071, green: 0.051, blue: 0.067),
        badgeLeftTop: Color(red: 1.0, green: 0.894, blue: 0.863),
        badgeLeftBottom: Color(red: 1.0, green: 0.702, blue: 0.600),
        badgeRightTop: Color(red: 1.00, green: 0.81, blue: 0.86),
        badgeRightBottom: Color(red: 1.00, green: 0.45, blue: 0.56),
        diagramTop: Color(red: 0.14, green: 0.12, blue: 0.14),
        diagramBottom: Color(red: 0.09, green: 0.075, blue: 0.09),
        isMonochrome: false
    )

    static let monochrome = TackpadPalette(
        accentPop: Color(white: 0.90),
        accentLight: Color(white: 0.96),
        accentInk: Color(white: 0.06),
        accentGradientColors: [
            Color.white,
            Color(white: 0.78),
        ],
        volumeColor: Color(white: 0.94),
        brightnessColor: Color(white: 0.78),
        keyboardColor: Color(white: 0.64),
        appSwitchColor: Color(white: 0.86),
        statusOk: Color(white: 0.92),
        statusWarn: Color(white: 0.56),
        windowBackground: Color(white: 0.055),
        sidebarBackground: Color(white: 0.085),
        cardBackground: Color(white: 0.125).opacity(0.82),
        cardBorderTop: Color.white.opacity(0.16),
        cardBorderBottom: Color.white.opacity(0.04),
        subtleText: Color.white.opacity(0.54),
        badgeBgTop: Color(white: 0.15),
        badgeBgBottom: Color(white: 0.06),
        badgeLeftTop: Color(white: 0.96),
        badgeLeftBottom: Color(white: 0.70),
        badgeRightTop: Color(white: 0.86),
        badgeRightBottom: Color(white: 0.56),
        diagramTop: Color(white: 0.13),
        diagramBottom: Color(white: 0.07),
        isMonochrome: true
    )
}

private struct TackpadPaletteKey: EnvironmentKey {
    static let defaultValue: TackpadPalette = .pinkBlush
}

extension EnvironmentValues {
    var tackpadPalette: TackpadPalette {
        get { self[TackpadPaletteKey.self] }
        set { self[TackpadPaletteKey.self] = newValue }
    }
}

enum TackpadTheme {
    static func palette(for theme: AppTheme) -> TackpadPalette {
        switch theme {
        case .pinkBlush: return .pinkBlush
        case .monochrome: return .monochrome
        }
    }
}

final class HoverItemState: ObservableObject {
    @Published var hoveredRowID: String?
}

struct VisualEffectBackground: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    init(
        material: NSVisualEffectView.Material = .hudWindow,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    ) {
        self.material = material
        self.blendingMode = blendingMode
    }

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

struct TackpadBadgeIcon: View {
    var size: CGFloat = 32
    @Environment(\.tackpadPalette) private var palette

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [palette.badgeBgTop, palette.badgeBgBottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [palette.accentLight.opacity(0.32), Color.white.opacity(0.08)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )

            RoundedRectangle(cornerRadius: size * 0.13, style: .continuous)
                .stroke(Color.white.opacity(0.24), lineWidth: max(1.0, size * 0.04))
                .frame(width: size * 0.68, height: size * 0.56)

            HStack {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [palette.badgeLeftTop, palette.badgeLeftBottom],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: max(2.2, size * 0.085), height: size * 0.38)
                    .padding(.leading, size * 0.24)

                Spacer()

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [palette.badgeRightTop, palette.badgeRightBottom],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: max(2.2, size * 0.085), height: size * 0.38)
                    .shadow(color: palette.accentPop.opacity(0.45), radius: size * 0.10)
                    .padding(.trailing, size * 0.24)
            }
        }
        .frame(width: size, height: size)
    }
}

struct SettingsCard<Content: View>: View {
    let title: String?
    @ViewBuilder let content: Content
    @Environment(\.tackpadPalette) private var palette

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let title {
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.7)
                    .foregroundColor(palette.subtleText)
                    .padding(.leading, 3)
            }

            VStack(spacing: 0) {
                content
            }
            .background(palette.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(palette.cardBorder, lineWidth: 1)
            )
        }
    }
}

struct CardDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.065))
            .frame(height: 1)
            .padding(.horizontal, 12)
    }
}

struct SakuraToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        ThemedToggleBody(configuration: configuration)
    }
}

private struct ThemedToggleBody: View {
    let configuration: ToggleStyle.Configuration
    @Environment(\.tackpadPalette) private var palette

    var body: some View {
        HStack {
            configuration.label
            Button {
                withAnimation(.easeInOut(duration: 0.14)) {
                    configuration.isOn.toggle()
                }
            } label: {
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(
                            configuration.isOn
                                ? AnyShapeStyle(palette.accentGradient)
                                : AnyShapeStyle(Color.white.opacity(0.16))
                        )
                        .overlay(
                            Capsule()
                                .stroke(
                                    configuration.isOn ? palette.accentLight.opacity(0.55) : Color.white.opacity(0.08),
                                    lineWidth: 1
                                )
                        )
                        .frame(width: 36, height: 20)

                    Circle()
                        .fill(
                            configuration.isOn
                                ? (palette.isMonochrome ? Color(white: 0.10) : Color.white)
                                : Color.white.opacity(0.88)
                        )
                        .frame(width: 16, height: 16)
                        .padding(2)
                        .shadow(color: .black.opacity(0.28), radius: 1.5, y: 1)
                }
            }
            .buttonStyle(.plain)
        }
    }
}
