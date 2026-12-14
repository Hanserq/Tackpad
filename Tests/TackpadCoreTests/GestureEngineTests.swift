import AppKit
import Foundation
import Testing
@testable import TackpadCore

@Test func mtTouchStructSizeMatchesMultitouchABI() {
    #expect(MemoryLayout<MTTouch>.size == 96)
}

@Test func defaultAndSwappedZoneGeometry() {
    var config = GestureConfig()
    config.appSwitchingEnabled = true
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.05, y: 0.5), config: config) == .brightness)
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.95, y: 0.5), config: config) == .volume)
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.5, y: 0.05), config: config) == .keyboardLight)
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.5, y: 0.95), config: config) == .appSwitching)
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.5, y: 0.5), config: config) == nil)

    config.swapSides = true
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.05, y: 0.5), config: config) == .volume)
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.95, y: 0.5), config: config) == .brightness)

    config.bottomQuarterOnly = true
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.05, y: 0.6), config: config) == nil)
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.05, y: 0.15), config: config) == .volume)

    config.swapTopBottom = true
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.5, y: 0.95), config: config) == .keyboardLight)
    #expect(EdgeZoneGeometry.hitTest(point: NormalizedPoint(x: 0.5, y: 0.05), config: config) == .appSwitching)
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

@Test func appScrubBeginStepAndCommitOnLift() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.appSwitchingEnabled = true
    config.hapticFeedback = false
    config.appSwitchingHaptic = true
    let mods = ModifierState()

    let start = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.30, y: 0.95))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(start == [.freezeCursor(true)])

    let engage = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.34, y: 0.95))],
        timestamp: 1.03, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(engage == [.appScrubBegin(initialStep: 1, haptic: true)])

    // Small movement (< 0.105) should not jump to the next app too fast.
    let smallMove = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.41, y: 0.95))],
        timestamp: 1.05, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(smallMove.isEmpty)

    let stepRight = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.45, y: 0.95))],
        timestamp: 1.06, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(stepRight == [.appScrubStep(1, haptic: true)])

    let stepBackLeft = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.33, y: 0.95))],
        timestamp: 1.09, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(stepBackLeft == [.appScrubStep(-1, haptic: true)])

    let lift = engine.processFrame(
        contacts: [],
        timestamp: 1.12, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(lift == [.appScrubEnd(commit: true), .freezeCursor(false)])
}

@Test func appScrubMultiFingerCancelsWithoutCommit() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.appSwitchingEnabled = true
    let mods = ModifierState()

    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.30, y: 0.95))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.34, y: 0.95))],
        timestamp: 1.03, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    let cancel = engine.processFrame(
        contacts: [
            TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.34, y: 0.95)),
            TouchContact(id: 2, state: .makeTouch, position: NormalizedPoint(x: 0.50, y: 0.50)),
        ],
        timestamp: 1.06, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(cancel == [.appScrubEnd(commit: false), .freezeCursor(false)])
}

@Test func appScrubClampsAtLeftAndRightEnds() {
    #expect(AppScrubState.clampedIndex(0, count: 10) == 0)
    #expect(AppScrubState.clampedIndex(-3, count: 10) == 0)
    #expect(AppScrubState.clampedIndex(9, count: 10) == 9)
    #expect(AppScrubState.clampedIndex(14, count: 10) == 9)
}

@Test func appScrubDownwardEntersWindowScrubAndUpwardCollapses() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.appSwitchingEnabled = true
    config.appSwitchingHaptic = true
    let mods = ModifierState()

    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.30, y: 0.96))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.34, y: 0.96))],
        timestamp: 1.03, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )

    // Stay inside top 20% band (y >= 0.80): remains horizontal app scrub, does not trigger tabs.
    let insideAppBand = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.45, y: 0.84))],
        timestamp: 1.05, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(insideAppBand == [.appScrubStep(1, haptic: true)])

    // Cross below 20% mark (y < 0.795) to enter vertical window/tab scrub.
    let enterWin = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.45, y: 0.78))],
        timestamp: 1.07, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(enterWin == [.appScrubWindowEnter(haptic: true)])

    // Continue downward >= 0.060 in the 80% zone to step through tabs.
    let nextWin = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.45, y: 0.71))],
        timestamp: 1.09, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(nextWin == [.appScrubWindowStep(1, haptic: true)])

    // Return up into top 20% (y >= 0.805) to collapse back to app scrub.
    let exitWin = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.45, y: 0.83))],
        timestamp: 1.12, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(exitWin == [.appScrubWindowExit(haptic: true)])

    // Scrubbing horizontally in top 20% works again.
    let horiz = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.56, y: 0.86))],
        timestamp: 1.15, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(horiz == [.appScrubStep(1, haptic: true)])
}

@Test func appScrubMirroredBottomModeUsesBottom20PercentAndTop80Percent() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.appSwitchingEnabled = true
    config.swapTopBottom = true
    let mods = ModifierState()

    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.30, y: 0.04))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.34, y: 0.04))],
        timestamp: 1.03, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )

    // Still in bottom 20% (y <= 0.20): horizontal scrub only.
    let stayInBottomBand = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.45, y: 0.16))],
        timestamp: 1.05, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(stayInBottomBand == [.appScrubStep(1, haptic: true)])

    // Cross above 20% (y > 0.205): enter vertical tab scrub.
    let enterTabs = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.45, y: 0.22))],
        timestamp: 1.07, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(enterTabs == [.appScrubWindowEnter(haptic: true)])

    // Travel up through 80% zone.
    let stepTab = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.45, y: 0.29))],
        timestamp: 1.09, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(stepTab == [.appScrubWindowStep(1, haptic: true)])

    // Drop back into bottom 20% (y <= 0.195): collapse back to apps.
    let backToApps = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.45, y: 0.15))],
        timestamp: 1.12, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(backToApps == [.appScrubWindowExit(haptic: true)])
}

@Test func legacyGestureConfigDecodesWithDefaultAppSwitchingHaptic() throws {
    let json = #"{"isEnabled":true,"appSwitchingEnabled":true,"hapticFeedback":false}"#
    let decoded = try JSONDecoder().decode(GestureConfig.self, from: Data(json.utf8))
    #expect(decoded.appSwitchingEnabled == true)
    #expect(decoded.hapticFeedback == false)
    #expect(decoded.appSwitchingHaptic == true)
    #expect(decoded.swapTopBottom == false)
    #expect(decoded.topEdgeMode == .clipboardHistory)
}

@Test func clipboardHistoryCapsUnpinnedAt30AndKeepsPinnedItems() throws {
    let tempURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("tackpad-clip-test-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: tempURL) }

    let controller = ClipboardHistoryController(storageURL: tempURL)
    controller.recordText("Pinned note")
    let pinnedID = try #require(controller.items.first?.id)
    controller.togglePin(id: pinnedID)
    #expect(controller.items.first?.isPinned == true)

    for i in 1...35 {
        controller.recordText("Item \(i)")
    }

    // Latest item is at index 0, 30 unpinned items retained, plus the 1 pinned item = 31 total.
    #expect(controller.items.first?.text == "Item 35")
    #expect(controller.items.filter { !$0.isPinned }.count == 30)
    #expect(controller.items.contains(where: { $0.id == pinnedID && $0.isPinned }))

    // Unpinning trims back to 30 unpinned items.
    controller.togglePin(id: pinnedID)
    #expect(controller.items.count == 30)
    #expect(!controller.items.contains(where: { $0.id == pinnedID }))
}

@Test func clipboardHistoryDetectsLinksCleansURLAndDeduplicates() {
    let controller = ClipboardHistoryController(storageURL: nil)
    controller.recordText("https://example.com/watch?v=123&utm_source=x&si=abc")

    let linkItem = controller.items.first
    #expect(linkItem?.kind == .link)
    let cleaned = linkItem?.url.map(ClipboardHistoryController.cleanURL)
    #expect(cleaned?.absoluteString == "https://example.com/watch?v=123")

    let actions = linkItem.map(controller.actions(for:)) ?? []
    #expect(actions.contains(where: { $0.kind == .openInBrowser }))
    #expect(actions.contains(where: { $0.kind == .pasteCleanURL }))
    #expect(actions.contains(where: { $0.kind == .share }))

    if let id = linkItem?.id {
        controller.togglePin(id: id)
    }
    controller.recordText("Some plain text")
    #expect(controller.items.count == 2)
    #expect(controller.items[0].kind == .text)

    // Re-copying the pinned link moves it back to index 0 while preserving pinned status.
    controller.recordText("https://example.com/watch?v=123&utm_source=x&si=abc")
    #expect(controller.items.count == 2)
    #expect(controller.items[0].kind == .link)
    #expect(controller.items[0].isPinned == true)
}

@Test func clipboardHistoryKeepsLast5DeletedItemsAndRestoresByMinusOffset() {
    let controller = ClipboardHistoryController(storageURL: nil)
    for i in 1...7 {
        controller.recordText("Clip \(i)")
    }
    let all = controller.items
    for item in all.reversed() {
        controller.deleteItem(id: item.id)
    }

    // Only the 5 most recently deleted items stay in trash (newest deleted at index 0 -> offset -1).
    #expect(controller.items.isEmpty)
    #expect(controller.deletedItems.count == 5)
    #expect(controller.deletedItems[0].text == "Clip 7")
    #expect(controller.deletedItems[4].text == "Clip 3")

    // Trash stays hidden until user deliberately pushes left at offset 0.
    var scrub = ClipboardScrubState(items: controller.items, deletedItems: controller.deletedItems, selectedOffset: 0, isTrashRevealed: false)
    #expect(scrub.isTrashRevealed == false)
    #expect(scrub.selectedItem == nil)

    let revealed = scrub.stepHorizontally(-1)
    #expect(revealed.moved == true)
    #expect(revealed.justRevealedTrash == true)
    #expect(scrub.isTrashRevealed == true)
    #expect(scrub.selectedOffset == -1)
    #expect(scrub.selectedItem?.text == "Clip 7")

    let stepToMinus2 = scrub.stepHorizontally(-1)
    #expect(stepToMinus2.moved == true)
    #expect(scrub.selectedItem?.text == "Clip 6")
    #expect(scrub.clampedOffset(-9) == -5)

    // With active items, scrubbing back from index 2 -> 0 stops at 0 first without immediately exposing trash.
    var activeScrub = ClipboardScrubState(items: [controller.deletedItems[0], controller.deletedItems[1], controller.deletedItems[2]], deletedItems: controller.deletedItems, selectedOffset: 2, isTrashRevealed: false)
    let hitWall = activeScrub.stepHorizontally(-3)
    #expect(hitWall == (true, false))
    #expect(activeScrub.selectedOffset == 0)
    #expect(activeScrub.isTrashRevealed == false)

    let pushPastWall = activeScrub.stepHorizontally(-1)
    #expect(pushPastWall == (true, true))
    #expect(activeScrub.isTrashRevealed == true)
    #expect(activeScrub.selectedOffset == -1)

    let restored = controller.restoreDeletedItem(id: controller.deletedItems[1].id)
    #expect(restored?.text == "Clip 6")
    #expect(controller.items.first?.text == "Clip 6")
    #expect(controller.deletedItems.count == 4)

    controller.permanentlyDeleteFromTrash(id: controller.deletedItems[0].id)
    #expect(controller.deletedItems.count == 3)
}

@Test func clipboardHistoryCapturesMultipleFilesAsSingleItem() {
    let controller = ClipboardHistoryController(storageURL: nil)
    let urls = (1...5).map { URL(fileURLWithPath: "/tmp/file-\($0).txt") }
    controller.recordFileURLs(urls)

    #expect(controller.items.count == 1)
    let item = controller.items[0]
    #expect(item.kind == .file)
    #expect(item.previewTitle == "5 files")
    #expect(item.allFileURLs == urls)
    #expect((controller.shareItems(for: item) as? [URL]) == urls)

    // Unresolved file-reference path does not crash and normal POSIX paths resolve cleanly.
    let resolved = ClipboardItem.resolveStoredFilePath("/tmp/sample.jpg")
    #expect(resolved?.path == "/tmp/sample.jpg")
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
        contacts: [TouchContact(id: 3, state: .makeTouch, position: NormalizedPoint(x: 0.50, y: 0.06))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot(keyboardLight: 0.40) }
    )
    #expect(start == [.freezeCursor(true)])

    let slide = engine.processFrame(
        contacts: [TouchContact(id: 3, state: .touching, position: NormalizedPoint(x: 0.53, y: 0.06))],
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

@Test func keyboardLightUpwardEscapeUnfreezesImmediately() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.freezeCursor = true
    let mods = ModifierState()

    let start = engine.processFrame(
        contacts: [TouchContact(id: 4, state: .makeTouch, position: NormalizedPoint(x: 0.50, y: 0.06))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(start == [.freezeCursor(true)])

    let escape = engine.processFrame(
        contacts: [TouchContact(id: 4, state: .touching, position: NormalizedPoint(x: 0.502, y: 0.16))],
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

@Test func appThemeDefaultsToPinkBlushAndPersistsMonochrome() {
    let suiteName = "com.local.tackpad.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let initial = AppSettings(defaults: defaults)
    #expect(initial.appTheme == .pinkBlush)

    initial.appTheme = .monochrome

    let reloaded = AppSettings(defaults: defaults)
    #expect(reloaded.appTheme == .monochrome)
}

@Test func clipboardHistoryCapturesImageFileThumbnailAndWritesUniformFileObjects() throws {
    let dir = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("tackpad-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    // Create a minimal valid 2x2 PNG file on disk.
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: 2,
        pixelsHigh: 2,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    let pngData = rep.representation(using: .png, properties: [:])!
    let img1 = dir.appendingPathComponent("photo1.jpg")
    let img2 = dir.appendingPathComponent("photo2.png")
    try pngData.write(to: img1)
    try pngData.write(to: img2)

    let controller = ClipboardHistoryController(storageURL: nil)
    controller.recordFileURLs([img1])
    #expect(controller.items.count == 1)
    #expect(controller.items[0].kind == .file)
    #expect(controller.items[0].thumbnailData != nil)

    controller.recordFileURLs([img1, img2])
    #expect(controller.items.count == 2)
    #expect(controller.items[0].allFileURLs.count == 2)
}

@Test func clipboardHoldUpActionAppearsAfterDeleteAndMultiSelectPreservesOrder() {
    let controller = ClipboardHistoryController(storageURL: nil)
    controller.recordText("first")
    controller.recordText("second")
    controller.recordText("third")

    let actions = controller.actions(for: controller.items[0])
    #expect(actions.count >= 2)
    #expect(actions[actions.count - 2].kind == .delete)
    #expect(actions.last?.kind == .holdUp)
    #expect(actions.last?.title == "Hold Up")

    var state = ClipboardScrubState(items: controller.items)
    let oldest = controller.items[2]
    let newest = controller.items[0]
    state.toggleHoldSelection(for: oldest.id)
    state.toggleHoldSelection(for: newest.id)
    #expect(state.isItemSelected(oldest.id))
    #expect(state.isItemSelected(newest.id))
    #expect(state.selectedItemsInOrder.map(\.id) == [oldest.id, newest.id])

    state.toggleHoldSelection(for: oldest.id)
    #expect(!state.isItemSelected(oldest.id))
    #expect(state.selectedItemsInOrder.map(\.id) == [newest.id])
}

@Test func topCornersCancelOnLiftWhileTopCenterEdgeContinuesScrubbing() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.appSwitchingEnabled = true
    config.appSwitchingHaptic = true
    let mods = ModifierState()

    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.30, y: 0.94))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.34, y: 0.94))],
        timestamp: 1.03, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )

    // Scrubbing near the top-center rim (y = 0.98, x = 0.46) must NOT trigger cancel.
    let scrubTopCenter = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.46, y: 0.98))],
        timestamp: 1.05, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(scrubTopCenter == [.appScrubStep(1, haptic: true)])

    // Moving into the top-right circular corner (0.97, 0.96) enters cancel hover.
    let enterRightCorner = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.97, y: 0.96))],
        timestamp: 1.08, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(enterRightCorner == [.appScrubCancelHover(true, haptic: true)])

    // Pulling back out of the corner resumes scrubbing.
    let exitCorner = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.85, y: 0.94))],
        timestamp: 1.11, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(exitCorner == [.appScrubCancelHover(false, haptic: true)])

    // Moving into the top-left circular corner (0.03, 0.96) enters cancel hover and cancels on lift.
    let enterLeftCorner = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.03, y: 0.96))],
        timestamp: 1.14, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(enterLeftCorner == [.appScrubCancelHover(true, haptic: true)])

    let lift = engine.processFrame(
        contacts: [],
        timestamp: 1.17, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(lift == [.appScrubEnd(commit: false), .freezeCursor(false)])
}

@Test func bottomCornersCancelInSwappedMode() {
    let engine = GestureEngine()
    var config = GestureConfig()
    config.appSwitchingEnabled = true
    config.swapTopBottom = true
    let mods = ModifierState()

    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .makeTouch, position: NormalizedPoint(x: 0.30, y: 0.04))],
        timestamp: 1.0, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    _ = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.34, y: 0.04))],
        timestamp: 1.03, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )

    // Bottom center rim (y = 0.01, x = 0.46) continues scrubbing normally.
    let bottomCenterScrub = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.46, y: 0.01))],
        timestamp: 1.05, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(bottomCenterScrub == [.appScrubStep(1, haptic: true)])

    // Bottom-right corner (0.97, 0.03) enters cancel hover and lifts without commit.
    let enterBottomCorner = engine.processFrame(
        contacts: [TouchContact(id: 1, state: .touching, position: NormalizedPoint(x: 0.97, y: 0.03))],
        timestamp: 1.08, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(enterBottomCorner == [.appScrubCancelHover(true, haptic: true)])

    let lift = engine.processFrame(
        contacts: [],
        timestamp: 1.10, config: config, modifiers: mods, currentLevels: { LevelSnapshot() }
    )
    #expect(lift == [.appScrubEnd(commit: false), .freezeCursor(false)])
}
