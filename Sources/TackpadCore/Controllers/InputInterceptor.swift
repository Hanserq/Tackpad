import ApplicationServices
import CoreGraphics
import Foundation

public final class InputInterceptor {
    // NX_DEVICELALTKEYMASK (Left Option device flag in CGEventFlags)
    private static let leftAltDeviceMask: UInt64 = 0x00000020

    private let lock = NSLock()
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var activeTapIsDefault = false

    public var isDefaultTapActive: Bool { activeTapIsDefault }

    private var cursorFrozen = false
    private var modifiers = ModifierState()

    public init() {}

    deinit {
        stop()
    }

    public func start() {
        let wantsDefault = AXIsProcessTrusted() || CGPreflightPostEventAccess()
        if eventTap != nil && activeTapIsDefault == wantsDefault {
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
        // Attempt active filter tap first whenever trusted (or verify directly); fall back to listenOnly.
        var createdModeDefault = true
        var tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: Self.tapCallback,
            userInfo: selfPtr
        )
        if tap == nil {
            createdModeDefault = false
            tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .listenOnly,
                eventsOfInterest: mask,
                callback: Self.tapCallback,
                userInfo: selfPtr
            )
        }
        guard let tap else { return }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        activeTapIsDefault = createdModeDefault
    }

    public func stop() {
        setCursorFrozen(false)
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        activeTapIsDefault = false
    }

    public func refreshTapModeIfNeeded() {
        let canFilter = AXIsProcessTrusted() || CGPreflightPostEventAccess()
        if eventTap == nil || (!activeTapIsDefault && canFilter) {
            start()
        }
    }

    /// Re-attempts creating a `.defaultTap` when returning from System Settings.
    public func retryDefaultTapOnActivation() {
        if !activeTapIsDefault {
            stop()
            start()
        }
    }

    public func setCursorFrozen(_ frozen: Bool) {
        lock.lock()
        let changed = (cursorFrozen != frozen)
        cursorFrozen = frozen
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
            if let tap = eventTap {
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
        lock.unlock()

        if isFrozen {
            switch type {
            case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .scrollWheel:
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
