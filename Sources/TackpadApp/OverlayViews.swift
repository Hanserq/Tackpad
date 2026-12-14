import AppKit
import Combine
import SwiftUI
import TackpadCore

final class HUDViewModel: ObservableObject {
    @Published var info: FloatingHUDInfo?
}

struct ValueHUDHostView: View {
    @ObservedObject var model: HUDViewModel

    var body: some View {
        if let info = model.info {
            ValueHUDView(info: info)
        }
    }
}

/// Top-center Liquid Glass 16-segment pill matching modern macOS notch HUD style.
struct ValueHUDView: View {
    let info: FloatingHUDInfo

    private let segmentCount = 16

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbolName)
                .font(.system(size: 16.5, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 22, alignment: .center)

            switch info.kind {
            case .appSwitch(let name):
                Text(name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            case .actionToast(let title, _):
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            case .volume(let muted, _):
                segmentedMeter(value: muted ? 0.0 : info.value)
            case .brightness, .keyboardLight:
                segmentedMeter(value: info.value)
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 44)
        .background(
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                Color.black.opacity(0.22)
            }
        )
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.32), Color.white.opacity(0.09)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: .black.opacity(0.35), radius: 16, y: 6)
        .preferredColorScheme(.dark)
    }

    private func segmentedMeter(value: Float) -> some View {
        let clamped = min(1.0, max(0.0, value))
        return HStack(spacing: 2.5) {
            ForEach(0..<segmentCount, id: \.self) { idx in
                let segStart = Float(idx) / Float(segmentCount)
                let segEnd = Float(idx + 1) / Float(segmentCount)
                let fillRatio = CGFloat(min(1.0, max(0.0, (clamped - segStart) / (segEnd - segStart))))

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(Color.white.opacity(0.22))

                        if fillRatio > 0 {
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                .fill(Color.white)
                                .frame(width: geo.size.width * fillRatio)
                        }
                    }
                }
                .frame(width: 9.5, height: 4.5)
            }
        }
    }

    private var symbolName: String {
        switch info.kind {
        case .volume(let muted, let headphones):
            if muted || info.value <= 0.001 { return "speaker.slash.fill" }
            if headphones { return "headphones" }
            return info.value < 0.34 ? "speaker.wave.1.fill" : (info.value < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")
        case .brightness:
            return "sun.max.fill"
        case .keyboardLight:
            return "keyboard"
        case .appSwitch:
            return "square.on.square"
        case .actionToast(_, let symbol):
            return symbol
        }
    }
}

struct EdgeZonesOverlayView: View {
    @ObservedObject var settings: AppSettings
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                TackpadBadgeIcon(size: 22)
                Text("Tackpad Edge Zones")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.white.opacity(0.6))
                }
                .buttonStyle(.plain)
            }

            TrackpadDiagramView(config: settings.config)
                .frame(width: 340, height: 220)

            HStack(spacing: 10) {
                Label(settings.config.activationKey.rawValue, systemImage: "keyboard")
                Text("·")
                Label(settings.config.edgeSensitivity.label, systemImage: "dial.medium")
            }
            .font(.system(size: 11.5))
            .foregroundColor(.white.opacity(0.68))
        }
        .padding(18)
        .background(
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                TackpadTheme.windowBackground.opacity(0.75)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(TackpadTheme.cardBorder, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 24, y: 10)
        .preferredColorScheme(.dark)
    }
}

struct AppSwitcherHUDView: View {
    let apps: [NSRunningApplication]
    let onSelect: (NSRunningApplication) -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Switch App")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.8))
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.white.opacity(0.55))
                }
                .buttonStyle(.plain)
            }

            if apps.isEmpty {
                Text("No running apps")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.6))
                    .padding(12)
            } else {
                HStack(spacing: 10) {
                    ForEach(apps.prefix(8), id: \.processIdentifier) { app in
                        Button {
                            onSelect(app)
                        } label: {
                            VStack(spacing: 6) {
                                if let icon = app.icon {
                                    Image(nsImage: icon)
                                        .resizable()
                                        .frame(width: 42, height: 42)
                                } else {
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color.white.opacity(0.12))
                                        .frame(width: 42, height: 42)
                                }
                                Text(app.localizedName ?? "App")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.white.opacity(0.92))
                                    .lineLimit(1)
                                    .frame(width: 68)
                            }
                            .padding(8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.white.opacity(0.06))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .background(
            ZStack {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                TackpadTheme.windowBackground.opacity(0.78)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(TackpadTheme.cardBorder, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 22, y: 10)
        .preferredColorScheme(.dark)
    }
}
