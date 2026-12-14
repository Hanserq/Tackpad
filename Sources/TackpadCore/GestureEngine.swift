import Foundation

public enum TouchState: Int32, Equatable, Sendable {
    case notTracking = 0
    case startInRange = 1
    case hoverInRange = 2
    case makeTouch = 3
    case touching = 4
    case breakTouch = 5
    case lingerInRange = 6
    case outOfRange = 7

    public var isActiveContact: Bool {
        self == .makeTouch || self == .touching
    }
}

public struct TouchContact: Equatable, Sendable {
    public let id: Int32
    public let state: TouchState
    public let position: NormalizedPoint
    public let size: Float

    public init(id: Int32, state: TouchState, position: NormalizedPoint, size: Float = 0.5) {
        self.id = id
        self.state = state
        self.position = position
        self.size = size
    }
}

public struct ModifierState: Equatable, Sendable {
    public var fnHeld: Bool
    public var leftOptionHeld: Bool
    public var shiftHeld: Bool

    public init(fnHeld: Bool = false, leftOptionHeld: Bool = false, shiftHeld: Bool = false) {
        self.fnHeld = fnHeld
        self.leftOptionHeld = leftOptionHeld
        self.shiftHeld = shiftHeld
    }

    public func isActivationSatisfied(for key: ActivationKey) -> Bool {
        switch key {
        case .alwaysOn: return true
        case .holdFn: return fnHeld
        case .holdLeftOption: return leftOptionHeld
        }
    }
}

public enum GestureAction: Equatable, Sendable {
    case freezeCursor(Bool)
    case setVolume(Float, haptic: Bool)
    case setBrightness(Float, haptic: Bool)
    case setKeyboardLight(Float, haptic: Bool)
    case doubleTap(EdgeZone)
    case appScrubBegin(initialStep: Int, haptic: Bool)
    case appScrubStep(Int, haptic: Bool)
    case appScrubWindowEnter(haptic: Bool)
    case appScrubWindowStep(Int, haptic: Bool)
    case appScrubWindowExit(haptic: Bool)
    case appScrubCancelHover(Bool, haptic: Bool)
    case appScrubEnd(commit: Bool)
}

public struct LevelSnapshot: Equatable, Sendable {
    public var volume: Float
    public var brightness: Float
    public var keyboardLight: Float

    public init(volume: Float = 0.5, brightness: Float = 0.5, keyboardLight: Float = 0.5) {
        self.volume = volume
        self.brightness = brightness
        self.keyboardLight = keyboardLight
    }

    public func value(for zone: EdgeZone) -> Float {
        switch zone {
        case .volume: return volume
        case .brightness: return brightness
        case .keyboardLight: return keyboardLight
        case .appSwitching: return 0.0
        }
    }
}

/// Pure deterministic state machine converting raw trackpad contact frames into edge gesture actions.
public final class GestureEngine {
    private enum Phase {
        case idle
        case ignored(touchID: Int32)
        case ignoredMulti
        case pending(
            zone: EdgeZone,
            touchID: Int32,
            startPos: NormalizedPoint,
            startTime: Double,
            maxDisp: Float
        )
        case active(
            zone: EdgeZone,
            touchID: Int32,
            lastPos: NormalizedPoint,
            continuousValue: Float,
            lastEmittedValue: Float,
            lastTickBucket: Int,
            appFlickAnchorX: Float,
            appScrubBaseY: Float,
            appScrubAnchorY: Float,
            isVerticalWindowScrub: Bool,
            isCancelArmed: Bool,
            isCancelHover: Bool
        )
    }

    private struct TapRecord {
        let zone: EdgeZone
        let timestamp: Double
    }

    private var phase: Phase = .idle
    private var previousActiveIDs: Set<Int32> = []
    private var lastTap: TapRecord?
    private var cursorFrozen = false

    private let maxTapDuration: Double = 0.25
    private let maxTapDisplacement: Float = 0.032
    private let doubleTapWindow: Double = 0.38
    private let fullSweepGain: Float = 1.35
    private let fineControlMultiplier: Float = 0.25
    private let appScrubStep: Float = 0.105
    private let appBandFraction: Float = 0.20
    private let appBandHysteresis: Float = 0.005
    private let appWindowScrubStep: Float = 0.060
    private let cancelCornerRadius: Float = 0.065
    private let cancelExitHysteresis: Float = 0.015

    private func minCancelCornerDistance(from p: NormalizedPoint, appAtBottom: Bool) -> Float {
        let targetY: Float = appAtBottom ? 0.0 : 1.0
        let leftDist = hypotf(p.x, p.y - targetY)
        let rightDist = hypotf(1.0 - p.x, p.y - targetY)
        return min(leftDist, rightDist)
    }

    private func isInsideCancelCorner(_ p: NormalizedPoint, appAtBottom: Bool) -> Bool {
        minCancelCornerDistance(from: p, appAtBottom: appAtBottom) <= cancelCornerRadius
    }

    private func hasLeftCancelCorner(_ p: NormalizedPoint, appAtBottom: Bool) -> Bool {
        minCancelCornerDistance(from: p, appAtBottom: appAtBottom) >= cancelCornerRadius + cancelExitHysteresis
    }

    public init() {}

    public func reset() -> [GestureAction] {
        var actions: [GestureAction] = []
        if case .active(zone: .appSwitching, _, _, _, _, _, _, _, _, _, _, _) = phase {
            actions.append(.appScrubEnd(commit: false))
        }
        phase = .idle
        previousActiveIDs = []
        lastTap = nil
        if cursorFrozen {
            cursorFrozen = false
            actions.append(.freezeCursor(false))
        }
        return actions
    }

    public func processFrame(
        contacts: [TouchContact],
        timestamp: Double,
        config: GestureConfig,
        modifiers: ModifierState,
        currentLevels: () -> LevelSnapshot
    ) -> [GestureAction] {
        guard config.isEnabled else {
            return reset()
        }

        let activeContacts = contacts.filter { $0.state.isActiveContact && $0.size <= 3.5 }
        let currentActiveIDs = Set(activeContacts.map(\.id))
        defer { previousActiveIDs = currentActiveIDs }

        var actions: [GestureAction] = []

        if activeContacts.count > 1 {
            if case .active(zone: .appSwitching, _, _, _, _, _, _, _, _, _, _, _) = phase {
                actions.append(.appScrubEnd(commit: false))
            }
            phase = .ignoredMulti
            unfreezeIfNeeded(&actions)
            return actions
        }

        if activeContacts.isEmpty {
            if case let .pending(zone, _, _, startTime, maxDisp) = phase {
                handlePossibleTap(zone: zone, startTime: startTime, endTime: timestamp, maxDisp: maxDisp, actions: &actions)
            } else if case let .active(zone, _, _, _, _, _, _, _, _, _, _, isCancelHover) = phase,
                      zone == .appSwitching {
                actions.append(.appScrubEnd(commit: !isCancelHover))
            }
            phase = .idle
            unfreezeIfNeeded(&actions)
            return actions
        }

        let touch = activeContacts[0]
        let isNewContact = (touch.state == .makeTouch) || !previousActiveIDs.contains(touch.id)

        switch phase {
        case .ignoredMulti:
            return actions

        case .ignored(let tid):
            unfreezeIfNeeded(&actions)
            if touch.id != tid && isNewContact {
                startNewTouch(touch, timestamp: timestamp, config: config, modifiers: modifiers, actions: &actions)
            }
            return actions

        case .idle:
            if isNewContact {
                startNewTouch(touch, timestamp: timestamp, config: config, modifiers: modifiers, actions: &actions)
            } else {
                // Finger was already down before engine enabled/reset; ignore until lift.
                phase = .ignored(touchID: touch.id)
            }
            return actions

        case .pending(let zone, let tid, let startPos, let startTime, let prevMaxDisp):
            guard touch.id == tid else {
                phase = .idle
                unfreezeIfNeeded(&actions)
                if isNewContact {
                    startNewTouch(touch, timestamp: timestamp, config: config, modifiers: modifiers, actions: &actions)
                }
                return actions
            }

            let dx = touch.position.x - startPos.x
            let dy = touch.position.y - startPos.y
            let disp = max(prevMaxDisp, hypotf(dx, dy))

            if hasEscapedPerpendicularly(zone: zone, position: touch.position, dx: dx, dy: dy, config: config) {
                phase = .ignored(touchID: tid)
                unfreezeIfNeeded(&actions)
                return actions
            }

            let axial = zone.isVerticalAxis ? abs(dy) : abs(dx)
            let threshold = zone.isVerticalAxis
                ? config.edgeSensitivity.engagementThreshold
                : config.edgeSensitivity.horizontalEngagementThreshold
            if axial >= threshold {
                let snapshot = currentLevels()
                let initial = min(1.0, max(0.0, snapshot.value(for: zone)))
                let tickBucket = Self.tickBucket(for: initial, interval: config.stepSize.hapticInterval)

                if config.freezeCursor && !cursorFrozen {
                    cursorFrozen = true
                    actions.append(.freezeCursor(true))
                }

                if zone == .appSwitching {
                    let initialStep = dx >= 0 ? 1 : 0
                    let appAtBottom = config.swapTopBottom
                    let armed = hasLeftCancelCorner(touch.position, appAtBottom: appAtBottom)
                    actions.append(.appScrubBegin(initialStep: initialStep, haptic: config.appSwitchingHaptic))
                    phase = .active(
                        zone: zone,
                        touchID: tid,
                        lastPos: touch.position,
                        continuousValue: initial,
                        lastEmittedValue: initial,
                        lastTickBucket: tickBucket,
                        appFlickAnchorX: touch.position.x,
                        appScrubBaseY: touch.position.y,
                        appScrubAnchorY: touch.position.y,
                        isVerticalWindowScrub: false,
                        isCancelArmed: armed,
                        isCancelHover: false
                    )
                } else {
                    phase = .active(
                        zone: zone,
                        touchID: tid,
                        lastPos: startPos,
                        continuousValue: initial,
                        lastEmittedValue: initial,
                        lastTickBucket: tickBucket,
                        appFlickAnchorX: startPos.x,
                        appScrubBaseY: startPos.y,
                        appScrubAnchorY: startPos.y,
                        isVerticalWindowScrub: false,
                        isCancelArmed: false,
                        isCancelHover: false
                    )
                    advanceActive(touch: touch, config: config, modifiers: modifiers, actions: &actions)
                }
            } else {
                phase = .pending(zone: zone, touchID: tid, startPos: startPos, startTime: startTime, maxDisp: disp)
            }
            return actions

        case .active(let activeZone, let tid, _, _, _, _, _, _, _, _, _, _):
            guard touch.id == tid else {
                if activeZone == .appSwitching {
                    actions.append(.appScrubEnd(commit: false))
                }
                phase = .idle
                unfreezeIfNeeded(&actions)
                if isNewContact {
                    startNewTouch(touch, timestamp: timestamp, config: config, modifiers: modifiers, actions: &actions)
                }
                return actions
            }
            advanceActive(touch: touch, config: config, modifiers: modifiers, actions: &actions)
            return actions
        }
    }

    private func startNewTouch(
        _ touch: TouchContact,
        timestamp: Double,
        config: GestureConfig,
        modifiers: ModifierState,
        actions: inout [GestureAction]
    ) {
        guard modifiers.isActivationSatisfied(for: config.activationKey),
              let zone = EdgeZoneGeometry.hitTest(point: touch.position, config: config) else {
            phase = .ignored(touchID: touch.id)
            return
        }
        // Freeze immediately during pending on horizontal top/bottom strips so wide horizontal
        // slides never drift the cursor left/right before crossing the engagement threshold.
        if !zone.isVerticalAxis && config.freezeCursor && !cursorFrozen {
            cursorFrozen = true
            actions.append(.freezeCursor(true))
        }
        phase = .pending(
            zone: zone,
            touchID: touch.id,
            startPos: touch.position,
            startTime: timestamp,
            maxDisp: 0.0
        )
    }

    private func hasEscapedPerpendicularly(
        zone: EdgeZone,
        position: NormalizedPoint,
        dx: Float,
        dy: Float,
        config: GestureConfig
    ) -> Bool {
        let hitZone = EdgeZoneGeometry.hitTest(point: position, config: config)
        if hitZone != zone {
            // Allow leaving bottom quarter upward if already sliding vertically, otherwise cancel inward escape.
            if zone.isVerticalAxis {
                if abs(dx) > 0.045 && abs(dx) > abs(dy) * 1.2 {
                    return true
                }
                // Check if still within vertical edge X-strip when bottomQuarterOnly is on.
                let w = config.edgeWidth.fraction
                let inLeft = position.x <= w
                let inRight = position.x >= 1.0 - w
                let expectedLeft = config.swapSides ? (zone == .volume) : (zone == .brightness)
                if expectedLeft && !inLeft { return true }
                if !expectedLeft && !inRight { return true }
                return false
            }
            return true
        }

        if zone.isVerticalAxis {
            return abs(dx) > 0.055 && abs(dx) > abs(dy) * 1.35
        } else {
            return abs(dy) > 0.025 && abs(dy) > abs(dx) * 1.15
        }
    }

    private func advanceActive(
        touch: TouchContact,
        config: GestureConfig,
        modifiers: ModifierState,
        actions: inout [GestureAction]
    ) {
        guard case let .active(zone, tid, lastPos, continuous, lastEmitted, lastBucket, flickAnchorX, baseY, anchorY, isVertical, cancelArmed, cancelHover) = phase else {
            return
        }

        if zone == .appSwitching {
            let appAtBottom = config.swapTopBottom
            let armed = cancelArmed || hasLeftCancelCorner(touch.position, appAtBottom: appAtBottom)
            let inCancelZone = isInsideCancelCorner(touch.position, appAtBottom: appAtBottom)
            let outOfCancelZone = hasLeftCancelCorner(touch.position, appAtBottom: appAtBottom)

            // 20% edge band is reserved for horizontal app scrubbing; remaining 80% is for window/tab scrubbing.
            let enterTabsCrossed = appAtBottom
                ? (touch.position.y > (appBandFraction + appBandHysteresis))
                : (touch.position.y < (1.0 - appBandFraction - appBandHysteresis))
            let exitToAppsCrossed = appAtBottom
                ? (touch.position.y <= (appBandFraction - appBandHysteresis))
                : (touch.position.y >= (1.0 - appBandFraction + appBandHysteresis))

            if isVertical {
                if exitToAppsCrossed {
                    actions.append(.appScrubWindowExit(haptic: config.appSwitchingHaptic))
                    let enterCancel = armed && inCancelZone
                    if enterCancel {
                        actions.append(.appScrubCancelHover(true, haptic: config.appSwitchingHaptic))
                    }
                    phase = .active(
                        zone: zone,
                        touchID: tid,
                        lastPos: touch.position,
                        continuousValue: continuous,
                        lastEmittedValue: lastEmitted,
                        lastTickBucket: lastBucket,
                        appFlickAnchorX: touch.position.x,
                        appScrubBaseY: touch.position.y,
                        appScrubAnchorY: touch.position.y,
                        isVerticalWindowScrub: false,
                        isCancelArmed: armed,
                        isCancelHover: enterCancel
                    )
                    return
                }

                let vStep = (config.fineControl && modifiers.shiftHeld)
                    ? appWindowScrubStep * 1.6
                    : appWindowScrubStep
                // Advance forward through the list as finger travels deeper into the 80% zone.
                let signedTravel = appAtBottom
                    ? (touch.position.y - anchorY)
                    : (anchorY - touch.position.y)
                var nextAnchorY = anchorY
                let delta = Int(signedTravel / vStep)
                if delta != 0 {
                    actions.append(.appScrubWindowStep(delta, haptic: config.appSwitchingHaptic))
                    nextAnchorY += (appAtBottom ? 1.0 : -1.0) * Float(delta) * vStep
                }
                phase = .active(
                    zone: zone,
                    touchID: tid,
                    lastPos: touch.position,
                    continuousValue: continuous,
                    lastEmittedValue: lastEmitted,
                    lastTickBucket: lastBucket,
                    appFlickAnchorX: flickAnchorX,
                    appScrubBaseY: baseY,
                    appScrubAnchorY: nextAnchorY,
                    isVerticalWindowScrub: true,
                    isCancelArmed: armed,
                    isCancelHover: false
                )
                return
            }

            if !cancelHover && armed && inCancelZone {
                actions.append(.appScrubCancelHover(true, haptic: config.appSwitchingHaptic))
                phase = .active(
                    zone: zone,
                    touchID: tid,
                    lastPos: touch.position,
                    continuousValue: continuous,
                    lastEmittedValue: lastEmitted,
                    lastTickBucket: lastBucket,
                    appFlickAnchorX: flickAnchorX,
                    appScrubBaseY: baseY,
                    appScrubAnchorY: anchorY,
                    isVerticalWindowScrub: false,
                    isCancelArmed: armed,
                    isCancelHover: true
                )
                return
            }

            var effectiveAnchorX = flickAnchorX
            var effectiveBaseY = baseY
            if cancelHover {
                if !outOfCancelZone {
                    phase = .active(
                        zone: zone,
                        touchID: tid,
                        lastPos: touch.position,
                        continuousValue: continuous,
                        lastEmittedValue: lastEmitted,
                        lastTickBucket: lastBucket,
                        appFlickAnchorX: flickAnchorX,
                        appScrubBaseY: baseY,
                        appScrubAnchorY: anchorY,
                        isVerticalWindowScrub: false,
                        isCancelArmed: armed,
                        isCancelHover: true
                    )
                    return
                }
                actions.append(.appScrubCancelHover(false, haptic: config.appSwitchingHaptic))
                effectiveAnchorX = touch.position.x
                effectiveBaseY = touch.position.y
            }

            if enterTabsCrossed {
                actions.append(.appScrubWindowEnter(haptic: config.appSwitchingHaptic))
                phase = .active(
                    zone: zone,
                    touchID: tid,
                    lastPos: touch.position,
                    continuousValue: continuous,
                    lastEmittedValue: lastEmitted,
                    lastTickBucket: lastBucket,
                    appFlickAnchorX: effectiveAnchorX,
                    appScrubBaseY: effectiveBaseY,
                    appScrubAnchorY: touch.position.y,
                    isVerticalWindowScrub: true,
                    isCancelArmed: armed,
                    isCancelHover: false
                )
                return
            }

            let stepWidth = (config.fineControl && modifiers.shiftHeld)
                ? appScrubStep * 1.75
                : appScrubStep
            let diff = touch.position.x - effectiveAnchorX
            var nextAnchor = effectiveAnchorX
            var nextBaseY = effectiveBaseY
            let delta = Int(diff / stepWidth)
            if delta != 0 {
                actions.append(.appScrubStep(delta, haptic: config.appSwitchingHaptic))
                nextAnchor += Float(delta) * stepWidth
                nextBaseY = touch.position.y
            }
            phase = .active(
                zone: zone,
                touchID: tid,
                lastPos: touch.position,
                continuousValue: continuous,
                lastEmittedValue: lastEmitted,
                lastTickBucket: lastBucket,
                appFlickAnchorX: nextAnchor,
                appScrubBaseY: nextBaseY,
                appScrubAnchorY: anchorY,
                isVerticalWindowScrub: false,
                isCancelArmed: armed,
                isCancelHover: false
            )
            return
        }

        let rawDelta = zone.isVerticalAxis
            ? (touch.position.y - lastPos.y)
            : (touch.position.x - lastPos.x)
        let fineMultiplier: Float = (config.fineControl && modifiers.shiftHeld) ? fineControlMultiplier : 1.0
        let updatedContinuous = min(1.0, max(0.0, continuous + rawDelta * fullSweepGain * fineMultiplier))

        let outputValue: Float
        if let step = config.stepSize.fraction {
            outputValue = min(1.0, max(0.0, (updatedContinuous / step).rounded() * step))
        } else {
            outputValue = updatedContinuous
        }

        let newBucket = Self.tickBucket(for: outputValue, interval: config.stepSize.hapticInterval)
        let crossedTick = newBucket != lastBucket
        let haptic = crossedTick && config.hapticFeedback

        var nextEmitted = lastEmitted
        if abs(outputValue - lastEmitted) >= 0.001 || crossedTick {
            nextEmitted = outputValue
            switch zone {
            case .volume:
                actions.append(.setVolume(outputValue, haptic: haptic))
            case .brightness:
                actions.append(.setBrightness(outputValue, haptic: haptic))
            case .keyboardLight:
                actions.append(.setKeyboardLight(outputValue, haptic: haptic))
            case .appSwitching:
                break
            }
        }

        phase = .active(
            zone: zone,
            touchID: tid,
            lastPos: touch.position,
            continuousValue: updatedContinuous,
            lastEmittedValue: nextEmitted,
            lastTickBucket: newBucket,
            appFlickAnchorX: flickAnchorX,
            appScrubBaseY: baseY,
            appScrubAnchorY: anchorY,
            isVerticalWindowScrub: isVertical,
            isCancelArmed: cancelArmed,
            isCancelHover: cancelHover
        )
    }

    private func handlePossibleTap(
        zone: EdgeZone,
        startTime: Double,
        endTime: Double,
        maxDisp: Float,
        actions: inout [GestureAction]
    ) {
        let duration = endTime - startTime
        guard duration >= 0, duration <= maxTapDuration, maxDisp <= maxTapDisplacement else {
            return
        }
        if let prev = lastTap, prev.zone == zone, (endTime - prev.timestamp) <= doubleTapWindow {
            lastTap = nil
            actions.append(.doubleTap(zone))
        } else {
            lastTap = TapRecord(zone: zone, timestamp: endTime)
        }
    }

    private func unfreezeIfNeeded(_ actions: inout [GestureAction]) {
        if cursorFrozen {
            cursorFrozen = false
            actions.append(.freezeCursor(false))
        }
    }

    private static func tickBucket(for value: Float, interval: Float) -> Int {
        Int((value / interval).rounded())
    }
}
