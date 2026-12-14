import Foundation
import Testing
@testable import TackpadCore

@Test func mtTouchStructSizeMatchesMultitouchABI() {
    #expect(MemoryLayout<MTTouch>.size == 96)
}

@Test func defaultAndSwappedZoneGeometry() {
    var config = GestureConfig()
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.05, y: 0.5), config: config) == .brightness)
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.95, y: 0.5), config: config) == .volume)
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.5, y: 0.95), config: config) == .keyboardLight)
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.5, y: 0.5), config: config) == nil)

    config.swapSides = true
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.05, y: 0.5), config: config) == .volume)
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.95, y: 0.5), config: config) == .brightness)

    config.bottomQuarterOnly = true
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.05, y: 0.6), config: config) == nil)
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.05, y: 0.15), config: config) == .volume)
}

@Test func centerTouchSlidingIntoEdgeDoesNotHijack() {
    let engine = GestureEngine()
    let config = GestureConfig()
    let mods = ModifierState()

    let a1 = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.5, y: 0.5))],
        timestamp: 1.0,
        config: config,
        modifiers: mods,
        currentLevels: { LevelSnapshot() }
    )
    let a2 = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.95, y: 0.8))],
        timestamp: 1.05,
        config: config,
        modifiers: mods,
        currentLevels: { LevelSnapshot() }
    )
    #expect(a1.isEmpty)
    #expect(a2.isEmpty)
}

@Test func volumeSlideEngagesFreezesAndRestoresCursor() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.stepSize = .one
    config.edgeSensitivity = .medium
    let mods = ModifierState()

    _ = engine.processFrame(
        contacts: [TouchContact(id: 7, state: .makeTouch, position: NormalizedPoint(x: 0.94, y: 0.20))],
        timestamp: 1.0,
        config: config,
        modifiers: mods,
        currentLevels: { LevelSnapshot(volume: 0.40) }
    )

    let move = engine.processFrame(
        contacts: [TouchContact(id: 7, state: .touching, position: NormalizedPoint(x: 0.94, y: 0.30))],
        timestamp: 1.05,
        config: config,
        modifiers: mods,
        currentLevels: { LevelSnapshot(volume: 0.40) }
    )

    #expect(move.contains(.freezeCursor(true)))
    let volumeAction = move.compactMap { action -> Float? in
        if case .setVolume(let v, _) = action { return v }
        return nil
    }.first
    #expect(volumeAction != nil)
    #expect(abs((volumeAction ?? 0) - 0.54) < 0.011)

    let lift = engine.processFrame(
        contacts: [],
        timestamp: 1.15,
        config: config,
        modifiers: mods,
        currentLevels: { LevelSnapshot(volume: 0.54) }
    )
    #expect(lift == [.freezeCursor(false)])
}

@Test func fineControlWithShiftReducesStepDelta() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.stepSize = .smooth
    config.fineControl = true

    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.94, y: 0.20))],
        timestamp: 1.0,
        config: config,
        modifiers: ModifierState(shiftHeld: true),
        currentLevels: { LevelSnapshot(volume: 0.50) }
    )
    let move = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.94, y: 0.30))],
        timestamp: 1.05,
        config: config,
        modifiers: ModifierState(shiftHeld: true),
        currentLevels: { LevelSnapshot(volume: 0.50) }
    )
    let volumeAction = move.compactMap { action -> Float? in
        if case .setVolume(let v, _) = action { return v }
        return nil
    }.first
    #expect(abs((volumeAction ?? 0) - 0.53375) < 0.002)
}

@Test func activationKeyGating() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.activationKey = .holdLeftOption

    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.94, y: 0.20))],
        timestamp: 1.0,
        config: config,
        modifiers: ModifierState(leftOptionHeld: false),
        currentLevels: { LevelSnapshot(volume: 0.50) }
    )
    let blocked = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.94, y: 0.40))],
        timestamp: 1.05,
        config: config,
        modifiers: ModifierState(leftOptionHeld: false),
        currentLevels: { LevelSnapshot(volume: 0.50) }
    )
    #expect(blocked.isEmpty)

    _ = engine.processFrame(contacts: [], timestamp: 1.1, config: config, modifiers: ModifierState(), currentLevels: { LevelSnapshot() })
    _ = engine.processFrame(
        contacts: [TouchContact(id: 2, state: .makeTouch, position: NormalizedPoint(x: 0.94, y: 0.20))],
        timestamp: 1.2,
        config: config,
        modifiers: ModifierState(leftOptionHeld: true),
        currentLevels: { LevelSnapshot(volume: 0.50) }
    )
    let allowed = engine.processFrame(
        contacts: [TouchContact(id: 2, state: .touching, position: NormalizedPoint(x: 0.94, y: 0.35))],
        timestamp: 1.25,
        config: config,
        modifiers: ModifierState(leftOptionHeld: true),
        currentLevels: { LevelSnapshot(volume: 0.50) }
    )
    #expect(!allowed.isEmpty)
}

@Test func doubleTapVolumeEdge() {
    let engine = GestureEngine()
    let config = GestureConfig()
    let mods = ModifierState()

    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.94, y: 0.40))],
        timestamp: 1.00, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    let up1 = engine.processFrame(
        contacts: [], timestamp: 1.08, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(up1.isEmpty)

    _ = engine.processFrame(
        contacts: [TouchContact(id: 2, state: .makeTouch, position: NormalizedPoint(x: 0.94, y: 0.41))],
        timestamp: 1.20, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    let up2 = engine.processFrame(
        contacts: [], timestamp: 1.27, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(up2 == [.doubleTap(.volume)])
}

@Test func multiFingerCancelsAndUnfreezes() {
    let engine = GestureEngine()
    let config = GestureConfig()
    let mods = ModifierState()

    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.94, y: 0.20))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.94, y: 0.35))],
        timestamp: 1.05, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    let twoFingers = engine.processFrame(
        contacts: [
            TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.94, y: 0.35)),
            TouchContact(id: 2, state: .makeTouch, position: NormalizedPoint(x: 0.50, y: 0.50)),
        ],
        timestamp: 1.08, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(twoFingers == [.freezeCursor(false)])
}

@Test func appSwitchingBottomFlick() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.appSwitchingEnabled = true
    let mods = ModifierState()

    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.30, y: 0.05))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    let flick = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.45, y: 0.05))],
        timestamp: 1.05, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(flick.contains(.appSwitch(.next, haptic: true)))
}

@Test func perpendicularEscapeCancelsPendingGesture() {
    let engine = GestureEngine()
    let config = GestureConfig()
    let mods = ModifierState()

    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.92, y: 0.50))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    let escaped = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.78, y: 0.51))],
        timestamp: 1.04, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(escaped.isEmpty)
}

@Test func keyboardLightFreezesImmediatelyOnPendingAndSlidesSmoothly() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.freezeCursor = true
    config.edgeSensitivity = .medium
    let mods = ModifierState()

    let start = engine.processFrame(
        contacts: [TouchContact(id: 3, state: .makeTouch, position: NormalizedPoint(x: 0.50, y: 0.94))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot(keyboardLight: 0.40) }
    )
    #expect(start == [.freezeCursor(true)])

    let slide = engine.processFrame(
        contacts: [TouchContact(id: 3, state: .touching, position: NormalizedPoint(x: 0.53, y: 0.94))],
        timestamp: 1.03, config: config, modifiers: mods, currentLevels: { LevelSnapshot(keyboardLight: 0.40) }
    )
    let kbValue = slide.compactMap { action -> Float? in
        if case .setKeyboardLight(let v, _) = action { return v }
        return nil
    }.first
    #expect(kbValue != nil)

    let lift = engine.processFrame(
        contacts: [], timestamp: 1.1, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(lift == [.freezeCursor(false)])
}

@Test func keyboardLightDownwardEscapeUnfreezesImmediately() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.freezeCursor = true
    let mods = ModifierState()

    let start = engine.processFrame(
        contacts: [TouchContact(id: 4, state: .makeTouch, position: NormalizedPoint(x: 0.50, y: 0.94))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(start == [.freezeCursor(true)])

    let escape = engine.processFrame(
        contacts: [TouchContact(id: 4, state: .touching, position: NormalizedPoint(x: 0.502, y: 0.84))],
        timestamp: 1.03, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(escape == [.freezeCursor(false)])
}

@Test func updateVersionComparisonAndSevenDaySchedule() {
    #expect(UpdateScheduleLogic.isNewerVersion("v1.0.1", than: "1.0.0"))
    #expect(UpdateScheduleLogic.isNewerVersion("1.10.0", than: "1.2.0"))
    #expect(!UpdateScheduleLogic.isNewerVersion("v1.0.0", than: "1.0.0"))
    #expect(!UpdateScheduleLogic.isNewerVersion("0.9.9", than: "1.0.0"))

    let now = Date()
    let sixDaysAgo = now.addingTimeInterval(-6 * 24 * 60 * 60)
    let eightDaysAgo = now.addingTimeInterval(-8 * 24 * 60 * 60)

    #expect(!UpdateScheduleLogic.shouldRunScheduledCheck(autoEnabled: false, lastCheck: nil, now: now))
    #expect(!UpdateScheduleLogic.shouldRunScheduledCheck(autoEnabled: false, lastCheck: eightDaysAgo, now: now))
    #expect(UpdateScheduleLogic.shouldRunScheduledCheck(autoEnabled: true, lastCheck: nil, now: now))
    #expect(!UpdateScheduleLogic.shouldRunScheduledCheck(autoEnabled: true, lastCheck: sixDaysAgo, now: now))
    #expect(UpdateScheduleLogic.shouldRunScheduledCheck(autoEnabled: true, lastCheck: eightDaysAgo, now: now))
}

@Test func accessibilityStatusReflectsActiveTapWhenAttempted() {
    let pm = PermissionsManager()
    #expect(!pm.isAccessibilityGranted(activeEventTapGranted: false, tapAttempted: true))
    #expect(pm.isAccessibilityGranted(activeEventTapGranted: true, tapAttempted: true))
}

@Test func updateAssetSelectionPrefersZipForCurrentArchAndValidatesHost() {
    let armZip = URL(string: "https://github.com/Hanserq/Tackpad/releases/download/v1.1.0/Tackpad-v1.1.0-arm64.zip")!
    let uniZip = URL(string: "https://github.com/Hanserq/Tackpad/releases/download/v1.1.0/Tackpad-v1.1.0-universal.zip")!
    let armDmg = URL(string: "https://github.com/Hanserq/Tackpad/releases/download/v1.1.0/Tackpad-v1.1.0-arm64.dmg")!
    let badHost = URL(string: "https://evil.example.com/Tackpad-v1.1.0-arm64.zip")!
    let httpURL = URL(string: "http://github.com/Hanserq/Tackpad/releases/download/v1.1.0/Tackpad-v1.1.0-arm64.zip")!

    #expect(UpdateScheduleLogic.isAllowedAssetURL(armZip))
    #expect(UpdateScheduleLogic.isAllowedAssetURL(URL(string: "https://objects.githubusercontent.com/some/asset.zip")!))
    #expect(!UpdateScheduleLogic.isAllowedAssetURL(badHost))
    #expect(!UpdateScheduleLogic.isAllowedAssetURL(httpURL))

    let assets: [(name: String, url: URL)] = [
        ("Tackpad-v1.1.0-arm64.dmg", armDmg),
        ("Tackpad-v1.1.0-universal.zip", uniZip),
        ("Tackpad-v1.1.0-arm64.zip", armZip),
        ("Tackpad-v1.1.0-evil.zip", badHost),
    ]

    #expect(UpdateScheduleLogic.selectPreferredZipAsset(from: assets, isArm64: true)?.name == "Tackpad-v1.1.0-arm64.zip")
    #expect(UpdateScheduleLogic.selectPreferredZipAsset(from: assets, isArm64: false)?.name == "Tackpad-v1.1.0-universal.zip")
    #expect(UpdateScheduleLogic.selectPreferredZipAsset(from: [("Tackpad.dmg", armDmg), ("bad.zip", badHost)], isArm64: true) == nil)
}
