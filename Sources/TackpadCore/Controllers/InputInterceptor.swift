import ApplicationServices
import CoreGraphics
import Foundation

public final class InputInterceptor {
    // NX_DEVICELALTKEYMASK (Left Option device flag in CGEventFlags)
    private static let leftAltDeviceMask: UInt64 = 0x00000020

    private let lock = NSLock()
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var tapRunLoop: CFRunLoop?
    private var activeTapIsDefault = false
    private var activeTapLocation: CGEventTapLocation = .cghidEventTap
    private var tapStartAttempted = false

    public var isDefaultTapActive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return activeTapIsDefault
    }

    public var hasAttemptedStart: Bool {
        lock.lock()
        defer { lock.unlock() }
        return tapStartAttempted
    }

    private var cursorFrozen = false
    private var frozenAnchor: CGPoint?
    private var modifiers = ModifierState()

    public init() {}

    deinit {
        stop()
    }

    public func start() {
        let wantsDefault = AXIsProcessTrusted() || CGPreflightPostEventAccess()
        lock.lock()
        let alreadyRunning = (eventTap != nil && activeTapIsDefault == wantsDefault)
        lock.unlock()
        if alreadyRunning {
            return
        }
        stop()

        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.mouseMoved.rawValue) |
            (1 << CGEventType.leftMouseDragged.rawValue) |
            (1 << CGEventType.rightMouseDragged.rawValue) |
            (1 << CGEventType.otherMouseDragged.rawValue) |
            (1 << CGEventType.scrollWheel.rawValue)

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        // Prefer .cghidEventTap so pointer deltas are intercepted before WindowServer moves the cursor sprite
        // (CGAssociateMouseAndMouseCursorPosition only locks the cursor while the app is foreground).
        var createdModeDefault = true
        var createdLocation: CGEventTapLocation = .cghidEventTap
        var tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: Self.tapCallback,
            userInfo: selfPtr
        )
        if tap == nil {
            createdLocation = .cgSessionEventTap
            tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: Self.tapCallback,
                userInfo: selfPtr
            )
        }
        if tap == nil {
            createdModeDefault = false
            createdLocation = .cgSessionEventTap
            tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .listenOnly,
                eventsOfInterest: mask,
                callback: Self.tapCallback,
                userInfo: selfPtr
            )
        }

        lock.lock()
        tapStartAttempted = true
        lock.unlock()

        guard let tap else { return }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        guard let source else {
            CFMachPortInvalidate(tap)
            return
        }

        let readySem = DispatchSemaphore(value: 0)
        var createdRunLoop: CFRunLoop?

        let thread = Thread {
            let rl = CFRunLoopGetCurrent()
            CFRunLoopAddSource(rl, source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            createdRunLoop = rl
            readySem.signal()
            CFRunLoopRun()
        }
        thread.name = "com.local.tackpad.eventTap"
        thread.qualityOfService = .userInteractive
        thread.start()
        readySem.wait()

        lock.lock()
        eventTap = tap
        runLoopSource = source
        tapRunLoop = createdRunLoop
        activeTapIsDefault = createdModeDefault
        activeTapLocation = createdLocation
        lock.unlock()
    }

    public func stop() {
        setCursorFrozen(false)

        lock.lock()
        let source = runLoopSource
        let rl = tapRunLoop
        let tap = eventTap
        runLoopSource = nil
        tapRunLoop = nil
        eventTap = nil
        activeTapIsDefault = false
        lock.unlock()

        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let rl, let source {
            CFRunLoopPerformBlock(rl, CFRunLoopMode.commonModes.rawValue) {
                CFRunLoopRemoveSource(rl, source, .commonModes)
                CFRunLoopStop(rl)
            }
            CFRunLoopWakeUp(rl)
        }
    }

    public func refreshTapModeIfNeeded() {
        let canFilter = AXIsProcessTrusted() || CGPreflightPostEventAccess()
        lock.lock()
        let tap = eventTap
        let isDefault = activeTapIsDefault
        lock.unlock()

        if let tap, !CGEvent.tapIsEnabled(tap: tap) {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        if (tap == nil && (canFilter || CGPreflightListenEventAccess())) || (!isDefault && canFilter) {
            start()
        }
    }

    /// Re-attempts creating a `.defaultTap` when returning from System Settings.
    public func retryDefaultTapOnActivation() {
        lock.lock()
        let isDefault = activeTapIsDefault
        lock.unlock()
        if !isDefault {
            stop()
            start()
        }
    }

    public func setCursorFrozen(_ frozen: Bool) {
        let anchorPoint: CGPoint? = frozen ? CGEvent(source: nil)?.location : nil

        lock.lock()
        let changed = (cursorFrozen != frozen)
        cursorFrozen = frozen
        frozenAnchor = frozen ? (frozenAnchor ?? anchorPoint) : nil
        lock.unlock()

        if changed {
            CGAssociateMouseAndMouseCursorPosition(frozen ? 0 : 1)
        }
    }

    public func currentModifiers() -> ModifierState {
        // Combine live HID flags with last observed event tap state for rock-solid fn/Left Option detection.
        let hidFlags = CGEventSource.flagsState(.hidSystemState)
        let fn = hidFlags.contains(.maskSecondaryFn)
        let shift = hidFlags.contains(.maskShift)
        let leftOpt = hidFlags.contains(.maskAlternate) && ((hidFlags.rawValue & Self.leftAltDeviceMask) != 0)

        lock.lock()
        let tapMods = modifiers
        lock.unlock()

        return ModifierState(
            fnHeld: fn || tapMods.fnHeld,
            leftOptionHeld: leftOpt || tapMods.leftOptionHeld,
            shiftHeld: shift || tapMods.shiftHeld
        )
    }

    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            lock.lock()
            let tap = eventTap
            lock.unlock()
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .flagsChanged {
            let flags = event.flags
            let fn = flags.contains(.maskSecondaryFn)
            let shift = flags.contains(.maskShift)
            let leftOpt = flags.contains(.maskAlternate) && ((flags.rawValue & Self.leftAltDeviceMask) != 0)
            lock.lock()
            modifiers = ModifierState(fnHeld: fn, leftOptionHeld: leftOpt, shiftHeld: shift)
            lock.unlock()
            return Unmanaged.passUnretained(event)
        }

        lock.lock()
        let isFrozen = cursorFrozen
        let anchor = frozenAnchor
        let tapLocation = activeTapLocation
        lock.unlock()

        if isFrozen {
            switch type {
            case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
                // Pin cursor position when backgrounded (CGAssociateMouseAndMouseCursorPosition only applies
                // while foreground, and .cgSessionEventTap runs after WindowServer updates cursor position).
                if let anchor {
                    let loc = event.location
                    if tapLocation != .cghidEventTap || abs(loc.x - anchor.x) > 0.5 || abs(loc.y - anchor.y) > 0.5 {
                        CGWarpMouseCursorPosition(anchor)
                    }
                }
                return nil
            case .scrollWheel:
                return nil
            default:
                break
            }
        }

        return Unmanaged.passUnretained(event)
    }

    private static let tapCallback: CGEventTapCallBack = { proxy, type, event, refcon in
        guard let refcon else {
            return Unmanaged.passUnretained(event)
        }
        let interceptor = Unmanaged<InputInterceptor>.fromOpaque(refcon).takeUnretainedValue()
        return interceptor.handleEvent(proxy: proxy, type: type, event: event)
    }
}
