import AppKit
import Combine
import Foundation

public struct FloatingHUDInfo: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case volume(muted: Bool, headphones: Bool)
        case brightness
        case keyboardLight
        case appSwitch(name: String)
        case actionToast(title: String, symbol: String)
    }

    public let kind: Kind
    public let value: Float
    public let id: UUID

    public init(kind: Kind, value: Float) {
        self.kind = kind
        self.value = value
        self.id = UUID()
    }
}

public final class TackpadCoordinator: ObservableObject {
    public let settings: AppSettings
    public let audioController = AudioController()
    public let displayController = DisplayController()
    public let keyboardLightController = KeyboardLightController()
    public let hapticController = HapticController()
    public let permissionsManager = PermissionsManager()
    public let appSwitcherController = AppSwitcherController()
    public let inputInterceptor = InputInterceptor()
    public let multitouchMonitor = MultitouchMonitor()
    public let updateChecker = UpdateChecker()

    public var onUpdateAvailablePrompt: ((ReleaseInfo) -> Void)?

    @Published public var volumeLevel: Float = 0.5
    @Published public var isMuted: Bool = false
    @Published public var outputDeviceKind: OutputDeviceKind = .speaker
    @Published public var brightnessLevel: Float = 0.5
    @Published public var keyboardLightLevel: Float = 0.0

    @Published public var accessibilityGranted: Bool = false
    @Published public var inputMonitoringGranted: Bool = false
    @Published public var externalDisplayCount: Int = 0
    @Published public var attachedTrackpadCount: Int = 0

    @Published public var isZonePreviewVisible: Bool = false
    @Published public var isAppSwitcherVisible: Bool = false
    @Published public var activeHUD: FloatingHUDInfo?
    @Published public var liveTouchPoint: NormalizedPoint?
    public var isObservingLiveTouch: Bool = false

    private let engine = GestureEngine()
    private let processingQueue = DispatchQueue(label: "com.local.tackpad.gesture", qos: .userInteractive)
    private let configLock = NSLock()
    private var cachedConfig: GestureConfig
    private var cancellables: Set<AnyCancellable> = []
    private var statusTimer: Timer?
    private var activationObserver: NSObjectProtocol?
    private var hudDismissWorkItem: DispatchWorkItem?

    public init(settings: AppSettings = AppSettings()) {
        self.settings = settings
        self.cachedConfig = settings.config

        settings.$config
            .sink { [weak self] newConfig in
                guard let self else { return }
                self.configLock.lock()
                self.cachedConfig = newConfig
                self.configLock.unlock()
                if !newConfig.isEnabled {
                    self.processingQueue.async {
                        let actions = self.engine.reset()
                        self.handleActions(actions, config: newConfig)
                    }
                }
            }
            .store(in: &cancellables)
    }

    public func start() {
        inputInterceptor.start()
        refreshSystemState()

        multitouchMonitor.start { [weak self] contacts, timestamp in
            guard let self else { return }
            self.processingQueue.async {
                self.processContacts(contacts, timestamp: timestamp)
            }
        }

        if let devID = multitouchMonitor.primaryDeviceID {
            hapticController.attach(deviceID: devID)
        }
        attachedTrackpadCount = multitouchMonitor.attachedDeviceCount

        statusTimer?.invalidate()
        statusTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshSystemState()
        }

        if let activationObserver {
            NotificationCenter.default.removeObserver(activationObserver)
        }
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.inputInterceptor.retryDefaultTapOnActivation()
            self?.refreshSystemState()
        }

        updateChecker.startPeriodicChecks(
            isAutoEnabled: { [weak self] in self?.settings.autoCheckUpdates ?? false },
            onNewReleaseFound: { [weak self] release in
                self?.onUpdateAvailablePrompt?(release)
            }
        )
    }

    public func stop() {
        updateChecker.stop()
        statusTimer?.invalidate()
        statusTimer = nil
        if let activationObserver {
            NotificationCenter.default.removeObserver(activationObserver)
            self.activationObserver = nil
        }
        multitouchMonitor.stop()
        hapticController.closeActuator()
        inputInterceptor.stop()
    }

    public func refreshSystemState() {
        let vol = audioController.getVolume()
        let muted = audioController.isMuted()
        let devKind = audioController.outputDeviceKind()
        let bright = displayController.getBrightness()
        let kb = keyboardLightController.getBrightness()
        inputInterceptor.refreshTapModeIfNeeded()
        let ax = permissionsManager.isAccessibilityGranted(
            activeEventTapGranted: inputInterceptor.isDefaultTapActive,
            tapAttempted: inputInterceptor.hasAttemptedStart
        )
        let im = permissionsManager.isInputMonitoringGranted()
        let ext = displayController.externalDisplayCount()

        if multitouchMonitor.attachedDeviceCount == 0 {
            multitouchMonitor.restartDevices()
            if let devID = multitouchMonitor.primaryDeviceID {
                hapticController.attach(deviceID: devID)
            }
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.volumeLevel = vol
            self.isMuted = muted
            self.outputDeviceKind = devKind
            self.brightnessLevel = bright
            self.keyboardLightLevel = kb
            self.accessibilityGranted = ax
            self.inputMonitoringGranted = im
            self.externalDisplayCount = ext
            self.attachedTrackpadCount = self.multitouchMonitor.attachedDeviceCount
        }
    }

    public func setVolumeFromUI(_ value: Float) {
        let clamped = min(1.0, max(0.0, value))
        _ = audioController.setVolume(clamped)
        volumeLevel = clamped
        isMuted = audioController.isMuted()
    }

    public func setBrightnessFromUI(_ value: Float) {
        let clamped = min(1.0, max(0.0, value))
        _ = displayController.setBrightness(clamped)
        brightnessLevel = clamped
    }

    public func setKeyboardLightFromUI(_ value: Float) {
        let clamped = min(1.0, max(0.0, value))
        _ = keyboardLightController.setBrightness(clamped)
        keyboardLightLevel = clamped
    }

    public func toggleLaunchAtLogin(_ enabled: Bool) {
        _ = permissionsManager.setLaunchAtLogin(enabled)
        settings.launchAtLogin = permissionsManager.isLaunchAtLoginEnabled()
    }

    private func processContacts(_ contacts: [TouchContact], timestamp: Double) {
        configLock.lock()
        let cfg = cachedConfig
        configLock.unlock()

        if isObservingLiveTouch {
            let activePoint = contacts.first(where: { $0.state.isActiveContact })?.position
            DispatchQueue.main.async { [weak self] in
                self?.liveTouchPoint = activePoint
            }
        }

        let mods = inputInterceptor.currentModifiers()
        let actions = engine.processFrame(
            contacts: contacts,
            timestamp: timestamp,
            config: cfg,
            modifiers: mods
        ) { [weak self] in
            guard let self else { return LevelSnapshot() }
            return LevelSnapshot(
                volume: self.audioController.getVolume(),
                brightness: self.displayController.getBrightness(),
                keyboardLight: self.keyboardLightController.getBrightness()
            )
        }

        if !actions.isEmpty {
            handleActions(actions, config: cfg)
        }
    }

    private func handleActions(_ actions: [GestureAction], config: GestureConfig) {
        for action in actions {
            switch action {
            case .freezeCursor(let frozen):
                inputInterceptor.setCursorFrozen(frozen)

            case .setVolume(let value, let haptic):
                _ = audioController.setVolume(value)
                if haptic { hapticController.tick(strong: false) }
                let headphones = audioController.outputDeviceKind() == .headphones
                DispatchQueue.main.async {
                    self.volumeLevel = value
                    self.isMuted = false
                    self.presentHUD(.init(kind: .volume(muted: false, headphones: headphones), value: value))
                }

            case .setBrightness(let value, let haptic):
                _ = displayController.setBrightness(value)
                if haptic { hapticController.tick(strong: false) }
                DispatchQueue.main.async {
                    self.brightnessLevel = value
                    self.presentHUD(.init(kind: .brightness, value: value))
                }

            case .setKeyboardLight(let value, let haptic):
                _ = keyboardLightController.setBrightness(value)
                if haptic { hapticController.tick(strong: false) }
                DispatchQueue.main.async {
                    self.keyboardLightLevel = value
                    self.presentHUD(.init(kind: .keyboardLight, value: value))
                }

            case .doubleTap(let zone):
                handleDoubleTap(zone: zone, config: config)

            case .appSwitch(let direction, let haptic):
                if haptic { hapticController.tick(strong: true) }
                DispatchQueue.main.async {
                    if let switched = self.appSwitcherController.switchApp(direction: direction) {
                        let name = switched.localizedName ?? "App"
                        self.presentHUD(.init(kind: .appSwitch(name: name), value: 1.0))
                    }
                }
            }
        }
    }

    private func handleDoubleTap(zone: EdgeZone, config: GestureConfig) {
        switch zone {
        case .volume:
            switch config.volumeDoubleTap {
            case .off:
                break
            case .muteUnmute:
                let muted = audioController.toggleMute()
                if config.hapticFeedback { hapticController.tick(strong: true) }
                let vol = audioController.getVolume()
                let headphones = audioController.outputDeviceKind() == .headphones
                DispatchQueue.main.async {
                    self.isMuted = muted
                    self.volumeLevel = vol
                    self.presentHUD(.init(kind: .volume(muted: muted, headphones: headphones), value: muted ? 0 : vol))
                }
            case .playPause:
                audioController.togglePlayPause()
                if config.hapticFeedback { hapticController.tick(strong: true) }
                DispatchQueue.main.async {
                    self.presentHUD(.init(kind: .actionToast(title: "Play / Pause", symbol: "playpause.fill"), value: 1.0))
                }
            }

        case .brightness:
            switch config.brightnessDoubleTap {
            case .off:
                break
            case .toggleNightShift:
                displayController.toggleNightShift()
                if config.hapticFeedback { hapticController.tick(strong: true) }
                DispatchQueue.main.async {
                    self.presentHUD(.init(kind: .actionToast(title: "Night Shift", symbol: "moon.stars.fill"), value: 1.0))
                }
            case .toggleAutoBrightness:
                displayController.toggleAutoBrightness()
                if config.hapticFeedback { hapticController.tick(strong: true) }
                DispatchQueue.main.async {
                    self.presentHUD(.init(kind: .actionToast(title: "Auto-Brightness", symbol: "sun.max.trianglebadge.exclamationmark"), value: 1.0))
                }
            case .dimRestore:
                let level = displayController.toggleDimRestore()
                if config.hapticFeedback { hapticController.tick(strong: true) }
                DispatchQueue.main.async {
                    self.brightnessLevel = level
                    self.presentHUD(.init(kind: .brightness, value: level))
                }
            }

        case .appSwitching:
            if config.hapticFeedback { hapticController.tick(strong: true) }
            DispatchQueue.main.async {
                self.isAppSwitcherVisible.toggle()
            }

        case .keyboardLight:
            break
        }
    }

    private func presentHUD(_ hud: FloatingHUDInfo) {
        activeHUD = hud
        hudDismissWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.activeHUD = nil
        }
        hudDismissWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.25, execute: item)
    }
}
