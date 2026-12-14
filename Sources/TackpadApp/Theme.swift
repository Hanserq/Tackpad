import AppKit
import Combine
import SwiftUI

enum TackpadLinks {
    static let repositoryURL = URL(string: "https://github.com/Hanserq/Tackpad")!
    static let supportURL = URL(string: "https://github.com/Hanserq/Tackpad#support")!
}

enum TackpadTheme {
    // Candy-bar Sakura Pink: poppy red-pink paired with creamy whitish-pink highlights.
    static let sakuraPop = Color(red: 1.00, green: 0.45, blue: 0.56)
    static let sakuraLight = Color(red: 1.00, green: 0.81, blue: 0.86)
    static let sakuraBlush = Color(red: 1.00, green: 0.64, blue: 0.72)
    static let sakuraInk = Color(red: 0.14, green: 0.04, blue: 0.07)

    static let sakuraGradient = LinearGradient(
        colors: [sakuraLight, sakuraPop],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let volumeColor = Color(red: 1.00, green: 0.46, blue: 0.58)
    static let brightnessColor = Color(red: 1.00, green: 0.85, blue: 0.81)
    static let keyboardColor = Color(red: 1.00, green: 0.68, blue: 0.77)
    static let appSwitchColor = Color(red: 0.96, green: 0.34, blue: 0.47)
    static let mintStatus = Color(red: 0.48, green: 0.92, blue: 0.72)

    static let windowBackground = Color(red: 0.075, green: 0.063, blue: 0.072)
    static let sidebarBackground = Color(red: 0.095, green: 0.080, blue: 0.092)
    static let cardBackground = Color(red: 0.145, green: 0.120, blue: 0.138).opacity(0.75)
    static let cardBorder = LinearGradient(
        colors: [Color(red: 1.0, green: 0.86, blue: 0.90).opacity(0.16), Color.white.opacity(0.04)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let subtleText = Color(red: 0.94, green: 0.86, blue: 0.89).opacity(0.56)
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

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.15, green: 0.114, blue: 0.137),
                            Color(red: 0.071, green: 0.051, blue: 0.067),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [TackpadTheme.sakuraLight.opacity(0.32), Color.white.opacity(0.08)],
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
                            colors: [Color(red: 1.0, green: 0.894, blue: 0.863), Color(red: 1.0, green: 0.702, blue: 0.600)],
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
                            colors: [TackpadTheme.sakuraLight, TackpadTheme.sakuraPop],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: max(2.2, size * 0.085), height: size * 0.38)
                    .shadow(color: TackpadTheme.sakuraPop.opacity(0.45), radius: size * 0.10)
                    .padding(.trailing, size * 0.24)
            }
        }
        .frame(width: size, height: size)
    }
}

struct SettingsCard<Content: View>: View {
    let title: String?
    @ViewBuilder let content: Content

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
                    .foregroundColor(TackpadTheme.subtleText)
                    .padding(.leading, 3)
            }

            VStack(spacing: 0) {
                content
            }
            .background(TackpadTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(TackpadTheme.cardBorder, lineWidth: 1)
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
                                ? AnyShapeStyle(TackpadTheme.sakuraGradient)
                                : AnyShapeStyle(Color.white.opacity(0.16))
                        )
                        .overlay(
                            Capsule()
                                .stroke(
                                    configuration.isOn ? TackpadTheme.sakuraLight.opacity(0.55) : Color.white.opacity(0.08),
                                    lineWidth: 1
                                )
                        )
                        .frame(width: 36, height: 20)

                    Circle()
                        .fill(configuration.isOn ? Color.white : Color.white.opacity(0.88))
                        .frame(width: 16, height: 16)
                        .padding(2)
                        .shadow(color: .black.opacity(0.28), radius: 1.5, y: 1)
                }
            }
            .buttonStyle(.plain)
        }
    }
}
