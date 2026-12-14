import Foundation

public final class KeyboardLightController {
    private typealias CopyIDsFn = @convention(c) (AnyObject, Selector) -> Unmanaged<NSArray>?
    private typealias GetBrightnessFn = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetBrightnessFn = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

    private var cbHandle: UnsafeMutableRawPointer?
    private var client: AnyObject?
    private var cachedKeyboardID: UInt64 = 1

    public init() {
        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
        if let handle = dlopen(path, RTLD_LAZY) {
            cbHandle = handle
            if let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type {
                client = cls.init()
                refreshKeyboardID()
            }
        }
    }

    deinit {
        if let cbHandle { dlclose(cbHandle) }
    }

    private func msgSendPtr() -> UnsafeMutableRawPointer? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "objc_msgSend")
    }

    private func refreshKeyboardID() {
        guard let client, let ptr = msgSendPtr() else { return }
        let sel = NSSelectorFromString("copyKeyboardBacklightIDs")
        let fn = unsafeBitCast(ptr, to: CopyIDsFn.self)
        if let ids = fn(client, sel)?.takeRetainedValue() as? [NSNumber], let first = ids.first {
            cachedKeyboardID = first.uint64Value
        }
    }

    public func isAvailable() -> Bool {
        client != nil
    }

    public func getBrightness() -> Float {
        guard let client, let ptr = msgSendPtr() else { return 0.0 }
        let sel = NSSelectorFromString("brightnessForKeyboard:")
        let fn = unsafeBitCast(ptr, to: GetBrightnessFn.self)
        let value = fn(client, sel, cachedKeyboardID)
        if value.isNaN || value < 0 { return 0.0 }
        return min(1.0, max(0.0, value))
    }

    @discardableResult
    public func setBrightness(_ value: Float) -> Bool {
        guard let client, let ptr = msgSendPtr() else { return false }
        let clamped = min(1.0, max(0.0, value))
        let sel = NSSelectorFromString("setBrightness:forKeyboard:")
        let fn = unsafeBitCast(ptr, to: SetBrightnessFn.self)
        return fn(client, sel, clamped, cachedKeyboardID)
    }
}
