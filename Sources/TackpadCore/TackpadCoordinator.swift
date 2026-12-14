import AppKit
import ApplicationServices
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

public struct AppScrubState: Equatable, @unchecked Sendable {
    public let apps: [NSRunningApplication]
    public var selectedIndex: Int
    public var windowsByPID: [pid_t: [AppWindowItem]]
    public var browserTabsFetchedPIDs: Set<pid_t>
    public var isWindowListPeeked: Bool
    public var isWindowSelectionActive: Bool
    public var selectedWindowIndex: Int
    public var isCancelHover: Bool

    public init(
        apps: [NSRunningApplication],
        selectedIndex: Int,
        windowsByPID: [pid_t: [AppWindowItem]] = [:],
        browserTabsFetchedPIDs: Set<pid_t> = [],
        isWindowListPeeked: Bool = false,
        isWindowSelectionActive: Bool = false,
        selectedWindowIndex: Int = 0,
        isCancelHover: Bool = false
    ) {
        self.apps = apps
        self.selectedIndex = selectedIndex
        self.windowsByPID = windowsByPID
        self.browserTabsFetchedPIDs = browserTabsFetchedPIDs
        self.isWindowListPeeked = isWindowListPeeked
        self.isWindowSelectionActive = isWindowSelectionActive
        self.selectedWindowIndex = selectedWindowIndex
        self.isCancelHover = isCancelHover
    }

    public var selectedAppWindows: [AppWindowItem] {
        guard apps.indices.contains(selectedIndex) else { return [] }
        return windowsByPID[apps[selectedIndex].processIdentifier] ?? []
    }

    public static func clampedIndex(_ raw: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(count - 1, max(0, raw))
    }
}

public struct ClipboardScrubState: Equatable, Sendable {
    public var items: [ClipboardItem]
    public var deletedItems: [ClipboardItem]
    public var selectedOffset: Int
    public var isTrashRevealed: Bool
    public var actions: [ClipboardAction]
    public var isActionMenuOpen: Bool
    public var selectedActionIndex: Int
    public var isHoldMode: Bool
    public var isCancelHover: Bool
    public var selectedItemIDs: [UUID]

    public init(
        items: [ClipboardItem],
        deletedItems: [ClipboardItem] = [],
        selectedOffset: Int = 0,
        isTrashRevealed: Bool = false,
        actions: [ClipboardAction] = [],
        isActionMenuOpen: Bool = false,
        selectedActionIndex: Int = 0,
        isHoldMode: Bool = false,
        isCancelHover: Bool = false,
        selectedItemIDs: [UUID] = []
    ) {
        self.items = items
        self.deletedItems = deletedItems
        self.selectedOffset = selectedOffset
        self.isTrashRevealed = isTrashRevealed
        self.actions = actions
        self.isActionMenuOpen = isActionMenuOpen
        self.selectedActionIndex = selectedActionIndex
        self.isHoldMode = isHoldMode
        self.isCancelHover = isCancelHover
        self.selectedItemIDs = selectedItemIDs
    }

    public func isItemSelected(_ id: UUID) -> Bool {
        selectedItemIDs.contains(id)
    }

    public mutating func toggleHoldSelection(for id: UUID) {
        if let idx = selectedItemIDs.firstIndex(of: id) {
            selectedItemIDs.remove(at: idx)
        } else {
            selectedItemIDs.append(id)
        }
    }

    public var selectedItemsInOrder: [ClipboardItem] {
        let allById = Dictionary(uniqueKeysWithValues: (items + deletedItems).map { ($0.id, $0) })
        return selectedItemIDs.compactMap { allById[$0] }
    }

    public var isEmpty: Bool {
        items.isEmpty && deletedItems.isEmpty
    }

    public var minOffset: Int {
        isTrashRevealed ? -deletedItems.count : 0
    }

    public var maxOffset: Int {
        items.isEmpty ? (isTrashRevealed && !deletedItems.isEmpty ? -1 : 0) : items.count - 1
    }

    public var isOnDeletedItem: Bool {
        isTrashRevealed && selectedOffset < 0
    }

    public var selectedItem: ClipboardItem? {
        if selectedOffset >= 0 {
            return items.indices.contains(selectedOffset) ? items[selectedOffset] : nil
        } else if isTrashRevealed {
            let trashIdx = -selectedOffset - 1
            return deletedItems.indices.contains(trashIdx) ? deletedItems[trashIdx] : nil
        }
        return nil
    }

    public func clampedOffset(_ raw: Int) -> Int {
        min(maxOffset, max(minOffset, raw))
    }

    public mutating func stepHorizontally(_ delta: Int) -> (moved: Bool, justRevealedTrash: Bool) {
        guard delta != 0 else { return (false, false) }
        if !isTrashRevealed {
            if delta < 0 && selectedOffset == 0 && !deletedItems.isEmpty {
                isTrashRevealed = true
                selectedOffset = -1
                return (true, true)
            }
            let clamped = min(max(0, items.count - 1), max(0, selectedOffset + delta))
            guard clamped != selectedOffset else { return (false, false) }
            selectedOffset = clamped
            return (true, false)
        } else {
            let clamped = clampedOffset(selectedOffset + delta)
            guard clamped != selectedOffset else { return (false, false) }
            selectedOffset = clamped
            return (true, false)
        }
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
    public let clipboardController = ClipboardHistoryController()
    public let inputInterceptor = InputInterceptor()
    public let multitouchMonitor = MultitouchMonitor()
    public let updateChecker = UpdateChecker()

    public var onUpdateAvailablePrompt: ((ReleaseInfo) -> Void)?
    public var onShareClipboardItem: ((ClipboardItem) -> Void)?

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
    @Published public var appScrubState: AppScrubState?
    @Published public var clipboardScrubState: ClipboardScrubState?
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
    private var appScrubHoverWorkItem: DispatchWorkItem?
    private var appScrubBrowserFetchWorkItem: DispatchWorkItem?
    private let appWindowHoverDelay: TimeInterval = 1.8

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
        clipboardController.startMonitoring()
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
        clipboardController.stopMonitoring()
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

            case .appScrubBegin(let initialStep, let haptic):
                DispatchQueue.main.async {
                    if self.clipboardScrubState?.isHoldMode == true {
                        return
                    }
                    self.activeHUD = nil
                    self.hudDismissWorkItem?.cancel()
                    self.isAppSwitcherVisible = false

                    if config.topEdgeMode == .clipboardHistory {
                        self.appScrubState = nil
                        self.clipboardController.capturePasteboardIfChanged()
                        let items = self.clipboardController.items
                        let deleted = self.clipboardController.deletedItems
                        guard !items.isEmpty || !deleted.isEmpty else {
                            self.presentHUD(.init(kind: .actionToast(title: "Clipboard empty", symbol: "doc.on.clipboard"), value: 1.0))
                            return
                        }
                        self.clipboardScrubState = ClipboardScrubState(
                            items: items,
                            deletedItems: deleted,
                            selectedOffset: 0,
                            isTrashRevealed: false
                        )
                        if haptic {
                            self.hapticController.tick(strong: true)
                        }
                        return
                    }

                    self.clipboardScrubState = nil
                    let apps = self.appSwitcherController.orderedRunningApps()
                    guard !apps.isEmpty else { return }
                    let idx = AppScrubState.clampedIndex(initialStep, count: apps.count)
                    self.appScrubState = AppScrubState(apps: apps, selectedIndex: idx)
                    self.scheduleWindowFetchAndPeek(for: apps[idx], expectedIndex: idx)
                    if haptic {
                        self.hapticController.tick(strong: true)
                    }
                }

            case .appScrubStep(let delta, let haptic):
                DispatchQueue.main.async {
                    if var clipState = self.clipboardScrubState, !clipState.isEmpty {
                        if clipState.isHoldMode { return }
                        let outcome = clipState.stepHorizontally(delta)
                        guard outcome.moved else { return }
                        clipState.isActionMenuOpen = false
                        clipState.selectedActionIndex = 0
                        clipState.actions = []
                        self.clipboardScrubState = clipState
                        if haptic {
                            self.hapticController.tick(strong: outcome.justRevealedTrash)
                        }
                        return
                    }

                    guard var state = self.appScrubState, !state.apps.isEmpty else { return }
                    let nextIdx = AppScrubState.clampedIndex(state.selectedIndex + delta, count: state.apps.count)
                    guard nextIdx != state.selectedIndex else { return }
                    state.selectedIndex = nextIdx
                    state.isWindowListPeeked = false
                    state.isWindowSelectionActive = false
                    state.selectedWindowIndex = 0
                    self.appScrubState = state
                    self.scheduleWindowFetchAndPeek(for: state.apps[nextIdx], expectedIndex: nextIdx)
                    if haptic {
                        self.hapticController.tick(strong: false)
                    }
                }

            case .appScrubWindowEnter(let haptic):
                DispatchQueue.main.async {
                    if var clipState = self.clipboardScrubState,
                       let item = clipState.selectedItem {
                        if clipState.isHoldMode { return }
                        let actions = clipState.isOnDeletedItem
                            ? self.clipboardController.deletedActions(for: item)
                            : self.clipboardController.actions(for: item)
                        guard !actions.isEmpty else { return }
                        clipState.actions = actions
                        clipState.isActionMenuOpen = true
                        clipState.selectedActionIndex = 0
                        self.clipboardScrubState = clipState
                        if haptic {
                            self.hapticController.tick(strong: true)
                        }
                        return
                    }

                    self.appScrubHoverWorkItem?.cancel()
                    self.appScrubBrowserFetchWorkItem?.cancel()
                    guard var state = self.appScrubState,
                          state.apps.indices.contains(state.selectedIndex) else { return }
                    let app = state.apps[state.selectedIndex]
                    let pid = app.processIdentifier
                    if state.windowsByPID[pid] == nil {
                        state.windowsByPID[pid] = self.appSwitcherController.windows(for: app, includeBrowserTabs: false)
                    }
                    var wins = state.windowsByPID[pid] ?? []
                    if wins.isEmpty {
                        wins = [AppWindowItem(id: "app-\(pid)", title: app.localizedName ?? "App", isFullScreen: false, isMinimized: false)]
                        state.windowsByPID[pid] = wins
                    }
                    state.isWindowListPeeked = true
                    state.isWindowSelectionActive = true
                    state.selectedWindowIndex = 0
                    self.appScrubState = state
                    if haptic {
                        self.hapticController.tick(strong: true)
                    }
                    if self.appSwitcherController.isSupportedBrowser(app), !state.browserTabsFetchedPIDs.contains(pid) {
                        self.fetchBrowserTabsNow(for: app)
                    }
                }

            case .appScrubWindowStep(let delta, let haptic):
                DispatchQueue.main.async {
                    if var clipState = self.clipboardScrubState,
                       clipState.isActionMenuOpen,
                       !clipState.actions.isEmpty {
                        if clipState.isHoldMode { return }
                        let nextAct = AppScrubState.clampedIndex(clipState.selectedActionIndex + delta, count: clipState.actions.count)
                        guard nextAct != clipState.selectedActionIndex else { return }
                        clipState.selectedActionIndex = nextAct
                        self.clipboardScrubState = clipState
                        if haptic {
                            self.hapticController.tick(strong: false)
                        }
                        return
                    }

                    guard var state = self.appScrubState, state.isWindowSelectionActive else { return }
                    let wins = state.selectedAppWindows
                    guard !wins.isEmpty else { return }
                    let nextWinIdx = AppScrubState.clampedIndex(state.selectedWindowIndex + delta, count: wins.count)
                    guard nextWinIdx != state.selectedWindowIndex else { return }
                    state.selectedWindowIndex = nextWinIdx
                    self.appScrubState = state
                    if haptic {
                        self.hapticController.tick(strong: false)
                    }
                }

            case .appScrubWindowExit(let haptic):
                DispatchQueue.main.async {
                    if var clipState = self.clipboardScrubState {
                        if clipState.isHoldMode { return }
                        clipState.isActionMenuOpen = false
                        clipState.selectedActionIndex = 0
                        self.clipboardScrubState = clipState
                        if haptic {
                            self.hapticController.tick(strong: false)
                        }
                        return
                    }

                    guard var state = self.appScrubState,
                          state.apps.indices.contains(state.selectedIndex) else { return }
                    state.isWindowSelectionActive = false
                    state.isWindowListPeeked = false
                    state.selectedWindowIndex = 0
                    self.appScrubState = state
                    let idx = state.selectedIndex
                    self.scheduleWindowFetchAndPeek(for: state.apps[idx], expectedIndex: idx)
                    if haptic {
                        self.hapticController.tick(strong: false)
                    }
                }

            case .appScrubCancelHover(let isCanceling, let haptic):
                DispatchQueue.main.async {
                    if var clipState = self.clipboardScrubState {
                        if clipState.isHoldMode { return }
                        guard clipState.isCancelHover != isCanceling else { return }
                        clipState.isCancelHover = isCanceling
                        self.clipboardScrubState = clipState
                        if haptic {
                            self.hapticController.tick(strong: isCanceling)
                        }
                        return
                    }

                    guard var state = self.appScrubState,
                          state.isCancelHover != isCanceling else { return }
                    state.isCancelHover = isCanceling
                    self.appScrubState = state
                    if haptic {
                        self.hapticController.tick(strong: isCanceling)
                    }
                }

            case .appScrubEnd(let commit):
                DispatchQueue.main.async {
                    self.appScrubHoverWorkItem?.cancel()
                    self.appScrubHoverWorkItem = nil
                    self.appScrubBrowserFetchWorkItem?.cancel()
                    self.appScrubBrowserFetchWorkItem = nil

                    if let clipState = self.clipboardScrubState {
                        if clipState.isHoldMode { return }
                        guard commit, let item = clipState.selectedItem else {
                            self.clipboardScrubState = nil
                            return
                        }
                        if clipState.isActionMenuOpen,
                           clipState.actions.indices.contains(clipState.selectedActionIndex),
                           clipState.actions[clipState.selectedActionIndex].kind == .holdUp {
                            var held = clipState
                            held.isHoldMode = true
                            held.isActionMenuOpen = false
                            held.actions = []
                            held.selectedActionIndex = 0
                            held.selectedItemIDs = []
                            self.clipboardScrubState = held
                            if config.appSwitchingHaptic {
                                self.hapticController.tick(strong: true)
                            }
                            return
                        }
                        self.clipboardScrubState = nil
                        self.executeClipboardSelection(item: item, state: clipState, haptic: config.appSwitchingHaptic)
                        return
                    }

                    guard let state = self.appScrubState else { return }
                    self.appScrubState = nil
                    guard commit, state.apps.indices.contains(state.selectedIndex) else { return }
                    let targetApp = state.apps[state.selectedIndex]
                    let wins = state.selectedAppWindows
                    let chosenItem: AppWindowItem?
                    if state.isWindowSelectionActive, wins.indices.contains(state.selectedWindowIndex) {
                        chosenItem = wins[state.selectedWindowIndex]
                    } else if wins.count == 1, wins[0].isFullScreen {
                        chosenItem = wins[0]
                    } else {
                        chosenItem = nil
                    }

                    if chosenItem != nil || state.selectedIndex != 0 || !targetApp.isActive {
                        if config.appSwitchingHaptic {
                            self.hapticController.tick(strong: true)
                        }
                        self.appSwitcherController.activate(targetApp, windowItem: chosenItem)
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
            if config.appSwitchingHaptic { hapticController.tick(strong: true) }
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

    private func executeClipboardSelection(item: ClipboardItem, state: ClipboardScrubState, haptic: Bool) {
        let actionKind: ClipboardActionKind
        if state.isActionMenuOpen, state.actions.indices.contains(state.selectedActionIndex) {
            actionKind = state.actions[state.selectedActionIndex].kind
        } else {
            actionKind = state.isOnDeletedItem ? .restore : .paste
        }

        if haptic {
            hapticController.tick(strong: true)
        }

        switch actionKind {
        case .paste:
            let pasted = clipboardController.pasteItem(item, cleanURL: false)
            if !pasted {
                presentHUD(.init(kind: .actionToast(title: "Copied (enable Accessibility to paste)", symbol: "doc.on.clipboard"), value: 1.0))
            }
        case .restore:
            if let restored = clipboardController.restoreDeletedItem(id: item.id) {
                clipboardController.copyToPasteboard(restored)
                presentHUD(.init(kind: .actionToast(title: "Restored to Latest", symbol: "arrow.uturn.backward.circle.fill"), value: 1.0))
            }
        case .restoreAndPaste:
            if let restored = clipboardController.restoreDeletedItem(id: item.id) {
                let pasted = clipboardController.pasteItem(restored, cleanURL: false)
                if !pasted {
                    presentHUD(.init(kind: .actionToast(title: "Restored & Copied", symbol: "arrow.uturn.backward.circle.fill"), value: 1.0))
                }
            }
        case .pasteCleanURL:
            let pasted = clipboardController.pasteItem(item, cleanURL: true)
            if !pasted {
                presentHUD(.init(kind: .actionToast(title: "Copied Clean URL", symbol: "sparkles"), value: 1.0))
            }
        case .openInBrowser:
            if let url = item.url {
                NSWorkspace.shared.open(url)
            }
        case .saveImageToDownloads:
            if clipboardController.saveImageToDownloads(item) != nil {
                presentHUD(.init(kind: .actionToast(title: "Saved to Downloads", symbol: "arrow.down.to.line"), value: 1.0))
            }
        case .revealInFinder:
            let urls = item.allFileURLs
            if !urls.isEmpty {
                NSWorkspace.shared.activateFileViewerSelecting(urls)
            }
        case .copyOnly:
            clipboardController.copyToPasteboard(item)
            presentHUD(.init(kind: .actionToast(title: "Copied", symbol: "doc.on.doc"), value: 1.0))
        case .share:
            onShareClipboardItem?(item)
        case .togglePin:
            let wasPinned = item.isPinned
            clipboardController.togglePin(id: item.id)
            presentHUD(.init(kind: .actionToast(title: wasPinned ? "Unpinned" : "Pinned", symbol: wasPinned ? "pin.slash" : "pin.fill"), value: 1.0))
        case .delete:
            clipboardController.deleteItem(id: item.id)
            presentHUD(.init(kind: .actionToast(title: "Moved to Trash (−1)", symbol: "trash"), value: 1.0))
        case .deleteForever:
            clipboardController.permanentlyDeleteFromTrash(id: item.id)
            presentHUD(.init(kind: .actionToast(title: "Deleted Forever", symbol: "trash.slash"), value: 1.0))
        case .holdUp:
            break
        }
    }

    public func toggleHoldItemSelection(id: UUID) {
        guard var state = clipboardScrubState, state.isHoldMode else { return }
        state.toggleHoldSelection(for: id)
        clipboardScrubState = state
        if settings.config.appSwitchingHaptic {
            hapticController.tick(strong: false)
        }
    }

    public func copyHoldSelection() {
        guard let state = clipboardScrubState, state.isHoldMode else { return }
        let chosen = state.selectedItemsInOrder
        guard !chosen.isEmpty else { return }
        if settings.config.appSwitchingHaptic {
            hapticController.tick(strong: true)
        }
        if clipboardController.copyItems(chosen) {
            let label = chosen.count == 1 ? "Copied 1 item" : "Copied \(chosen.count) items"
            presentHUD(.init(kind: .actionToast(title: label, symbol: "doc.on.doc"), value: 1.0))
        }
    }

    public func pasteHoldSelection() {
        guard let state = clipboardScrubState, state.isHoldMode else { return }
        let chosen = state.selectedItemsInOrder
        guard !chosen.isEmpty else { return }
        if settings.config.appSwitchingHaptic {
            hapticController.tick(strong: true)
        }
        let pasted = clipboardController.pasteItems(chosen)
        if !pasted {
            presentHUD(.init(kind: .actionToast(title: "Copied (enable Accessibility to paste)", symbol: "doc.on.clipboard"), value: 1.0))
        }
    }

    public func finishHoldMode() {
        guard clipboardScrubState?.isHoldMode == true else { return }
        clipboardScrubState = nil
        if settings.config.appSwitchingHaptic {
            hapticController.tick(strong: false)
        }
    }

    private func scheduleWindowFetchAndPeek(for app: NSRunningApplication, expectedIndex: Int) {
        appScrubHoverWorkItem?.cancel()
        appScrubBrowserFetchWorkItem?.cancel()
        let pid = app.processIdentifier

        if appScrubState?.windowsByPID[pid] == nil {
            DispatchQueue.global(qos: .userInteractive).async { [weak self] in
                guard let self else { return }
                let fetched = self.appSwitcherController.windows(for: app, includeBrowserTabs: false)
                DispatchQueue.main.async {
                    guard var state = self.appScrubState else { return }
                    if !state.browserTabsFetchedPIDs.contains(pid) {
                        state.windowsByPID[pid] = fetched
                        self.appScrubState = state
                    }
                }
            }
        }

        if appSwitcherController.isSupportedBrowser(app),
           !(appScrubState?.browserTabsFetchedPIDs.contains(pid) ?? false) {
            let tabWork = DispatchWorkItem { [weak self] in
                guard let self,
                      let state = self.appScrubState,
                      state.selectedIndex == expectedIndex else { return }
                self.fetchBrowserTabsNow(for: app)
            }
            appScrubBrowserFetchWorkItem = tabWork
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: tabWork)
        }

        let item = DispatchWorkItem { [weak self] in
            guard let self,
                  var state = self.appScrubState,
                  state.selectedIndex == expectedIndex,
                  !state.isWindowSelectionActive else { return }
            let wins = state.windowsByPID[pid] ?? self.appSwitcherController.windows(for: app, includeBrowserTabs: false)
            state.windowsByPID[pid] = wins
            if wins.count > 1 || wins.contains(where: \.isFullScreen) {
                state.isWindowListPeeked = true
            }
            self.appScrubState = state
        }
        appScrubHoverWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + appWindowHoverDelay, execute: item)
    }

    private func fetchBrowserTabsNow(for app: NSRunningApplication) {
        let pid = app.processIdentifier
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            guard let self else { return }
            let fetched = self.appSwitcherController.windows(for: app, includeBrowserTabs: true)
            DispatchQueue.main.async {
                guard var state = self.appScrubState else { return }
                state.browserTabsFetchedPIDs.insert(pid)
                if !fetched.isEmpty {
                    state.windowsByPID[pid] = fetched
                    state.selectedWindowIndex = AppScrubState.clampedIndex(state.selectedWindowIndex, count: fetched.count)
                }
                self.appScrubState = state
            }
        }
    }
}
