import Foundation
import Combine

public enum ActivationKey: String, CaseIterable, Codable, Identifiable, Sendable {
    case alwaysOn = "Always on"
    case holdFn = "Hold fn"
    case holdLeftOption = "Hold Left ⌥"

    public var id: String { rawValue }
}

public enum StepSizeOption: String, CaseIterable, Codable, Identifiable, Sendable {
    case smooth = "Smooth"
    case one = "1%"
    case two = "2%"
    case five = "5%"
    case ten = "10%"

    public var id: String { rawValue }

    /// Step fraction in 0...1, or nil for continuous smooth output.
    public var fraction: Float? {
        switch self {
        case .smooth: return nil
        case .one: return 0.01
        case .two: return 0.02
        case .five: return 0.05
        case .ten: return 0.10
        }
    }

    /// Haptic tick spacing in 0...1.
    public var hapticInterval: Float {
        switch self {
        case .smooth, .one, .two: return 0.02
        case .five: return 0.05
        case .ten: return 0.10
        }
    }
}

public enum EdgeSensitivity: Int, CaseIterable, Codable, Identifiable, Sendable {
    case high = 0
    case medium = 1
    case low = 2

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .high: return "High"
        case .medium: return "Medium"
        case .low: return "Low"
        }
    }

    /// Minimum normalized axial slide distance before gesture engages.
    public var engagementThreshold: Float {
        switch self {
        case .high: return 0.018
        case .medium: return 0.038
        case .low: return 0.068
        }
    }

    /// Compensates for wide MacBook trackpad aspect ratio (~1.6:1) on top/bottom edges.
    public var horizontalEngagementThreshold: Float {
        switch self {
        case .high: return 0.010
        case .medium: return 0.020
        case .low: return 0.036
        }
    }
}

public enum EdgeWidth: Int, CaseIterable, Codable, Identifiable, Sendable {
    case narrow = 0
    case normal = 1
    case wide = 2

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .narrow: return "Narrow"
        case .normal: return "Normal"
        case .wide: return "Wide"
        }
    }

    /// Normalized trackpad margin fraction (0...1).
    public var fraction: Float {
        switch self {
        case .narrow: return 0.08
        case .normal: return 0.13
        case .wide: return 0.19
        }
    }
}

public enum VolumeDoubleTapAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case off = "Off"
    case muteUnmute = "Mute / Unmute"
    case playPause = "Play / Pause"

    public var id: String { rawValue }
}

public enum BrightnessDoubleTapAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case off = "Off"
    case toggleNightShift = "Toggle Night Shift"
    case toggleAutoBrightness = "Toggle Auto-Brightness"
    case dimRestore = "Dim / Restore"

    public var id: String { rawValue }
}

public enum AppTheme: String, CaseIterable, Codable, Identifiable, Sendable {
    case pinkBlush = "Pink Blush"
    case monochrome = "Monochrome"

    public var id: String { rawValue }
}

public enum TopEdgeMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case clipboardHistory = "Clipboard History"
    case appSwitcher = "App Switcher"

    public var id: String { rawValue }
}

public struct GestureConfig: Equatable, Codable, Sendable {
    public var isEnabled: Bool = true
    public var volumeEnabled: Bool = true
    public var brightnessEnabled: Bool = true
    public var keyboardLightEnabled: Bool = true
    public var appSwitchingEnabled: Bool = false
    public var topEdgeMode: TopEdgeMode = .clipboardHistory

    public var activationKey: ActivationKey = .alwaysOn
    public var hapticFeedback: Bool = true
    public var appSwitchingHaptic: Bool = true
    public var fineControl: Bool = true
    public var stepSize: StepSizeOption = .one
    public var freezeCursor: Bool = true

    public var volumeDoubleTap: VolumeDoubleTapAction = .off
    public var brightnessDoubleTap: BrightnessDoubleTapAction = .off

    public var edgeSensitivity: EdgeSensitivity = .medium
    public var edgeWidth: EdgeWidth = .normal
    public var swapSides: Bool = false
    public var swapTopBottom: Bool = false
    public var bottomQuarterOnly: Bool = false

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = GestureConfig()
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? d.isEnabled
        volumeEnabled = try c.decodeIfPresent(Bool.self, forKey: .volumeEnabled) ?? d.volumeEnabled
        brightnessEnabled = try c.decodeIfPresent(Bool.self, forKey: .brightnessEnabled) ?? d.brightnessEnabled
        keyboardLightEnabled = try c.decodeIfPresent(Bool.self, forKey: .keyboardLightEnabled) ?? d.keyboardLightEnabled
        appSwitchingEnabled = try c.decodeIfPresent(Bool.self, forKey: .appSwitchingEnabled) ?? d.appSwitchingEnabled
        topEdgeMode = try c.decodeIfPresent(TopEdgeMode.self, forKey: .topEdgeMode) ?? d.topEdgeMode
        activationKey = try c.decodeIfPresent(ActivationKey.self, forKey: .activationKey) ?? d.activationKey
        hapticFeedback = try c.decodeIfPresent(Bool.self, forKey: .hapticFeedback) ?? d.hapticFeedback
        appSwitchingHaptic = try c.decodeIfPresent(Bool.self, forKey: .appSwitchingHaptic) ?? d.appSwitchingHaptic
        fineControl = try c.decodeIfPresent(Bool.self, forKey: .fineControl) ?? d.fineControl
        stepSize = try c.decodeIfPresent(StepSizeOption.self, forKey: .stepSize) ?? d.stepSize
        freezeCursor = try c.decodeIfPresent(Bool.self, forKey: .freezeCursor) ?? d.freezeCursor
        volumeDoubleTap = try c.decodeIfPresent(VolumeDoubleTapAction.self, forKey: .volumeDoubleTap) ?? d.volumeDoubleTap
        brightnessDoubleTap = try c.decodeIfPresent(BrightnessDoubleTapAction.self, forKey: .brightnessDoubleTap) ?? d.brightnessDoubleTap
        edgeSensitivity = try c.decodeIfPresent(EdgeSensitivity.self, forKey: .edgeSensitivity) ?? d.edgeSensitivity
        edgeWidth = try c.decodeIfPresent(EdgeWidth.self, forKey: .edgeWidth) ?? d.edgeWidth
        swapSides = try c.decodeIfPresent(Bool.self, forKey: .swapSides) ?? d.swapSides
        swapTopBottom = try c.decodeIfPresent(Bool.self, forKey: .swapTopBottom) ?? d.swapTopBottom
        bottomQuarterOnly = try c.decodeIfPresent(Bool.self, forKey: .bottomQuarterOnly) ?? d.bottomQuarterOnly
    }
}

public final class AppSettings: ObservableObject {
    private static let defaultsKey = "com.local.tackpad.gestureConfig.v1"
    private static let launchAtLoginKey = "com.local.tackpad.launchAtLogin"
    private static let autoCheckUpdatesKey = "com.local.tackpad.autoCheckUpdates"
    private static let appThemeKey = "com.local.tackpad.appTheme"
    private let defaults: UserDefaults

    @Published public var config: GestureConfig {
        didSet { persistConfig() }
    }

    @Published public var launchAtLogin: Bool {
        didSet { defaults.set(launchAtLogin, forKey: Self.launchAtLoginKey) }
    }

    @Published public var autoCheckUpdates: Bool {
        didSet { defaults.set(autoCheckUpdates, forKey: Self.autoCheckUpdatesKey) }
    }

    @Published public var appTheme: AppTheme {
        didSet { defaults.set(appTheme.rawValue, forKey: Self.appThemeKey) }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.defaultsKey),
           let decoded = try? JSONDecoder().decode(GestureConfig.self, from: data) {
            self.config = decoded
        } else {
            self.config = GestureConfig()
        }
        self.launchAtLogin = defaults.bool(forKey: Self.launchAtLoginKey)
        if defaults.object(forKey: Self.autoCheckUpdatesKey) == nil {
            self.autoCheckUpdates = true
        } else {
            self.autoCheckUpdates = defaults.bool(forKey: Self.autoCheckUpdatesKey)
        }
        if let rawTheme = defaults.string(forKey: Self.appThemeKey),
           let theme = AppTheme(rawValue: rawTheme) {
            self.appTheme = theme
        } else {
            self.appTheme = .pinkBlush
        }
    }

    private func persistConfig() {
        if let encoded = try? JSONEncoder().encode(config) {
            defaults.set(encoded, forKey: Self.defaultsKey)
        }
    }
}
