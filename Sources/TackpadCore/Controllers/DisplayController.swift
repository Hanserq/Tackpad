import CoreGraphics
import Foundation

public final class DisplayController {
    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias CanChangeBrightnessFn = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias GetALCEnabledFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Bool>) -> Int32
    private typealias SetALCEnabledFn = @convention(c) (CGDirectDisplayID, Bool) -> Int32

    private typealias MsgSendVoidFn = @convention(c) (AnyObject, Selector) -> AnyObject?
    private typealias MsgSendGetStatusFn = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> Bool
    private typealias MsgSendSetBoolFn = @convention(c) (AnyObject, Selector, Bool) -> Bool

    private var dsHandle: UnsafeMutableRawPointer?
    private var cbHandle: UnsafeMutableRawPointer?

    private var getBrightnessFn: GetBrightnessFn?
    private var setBrightnessFn: SetBrightnessFn?
    private var canChangeBrightnessFn: CanChangeBrightnessFn?
    private var getALCFn: GetALCEnabledFn?
    private var setALCFn: SetALCEnabledFn?

    private var blueLightClient: AnyObject?
    private var savedBrightnessBeforeDim: Float = 0.6

    public init() {
        loadDisplayServices()
        loadBlueLightClient()
    }

    deinit {
        if let dsHandle { dlclose(dsHandle) }
        if let cbHandle { dlclose(cbHandle) }
    }

    private func loadDisplayServices() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let handle = dlopen(path, RTLD_LAZY) else { return }
        dsHandle = handle

        if let sym = dlsym(handle, "DisplayServicesGetBrightness") {
            getBrightnessFn = unsafeBitCast(sym, to: GetBrightnessFn.self)
        }
        if let sym = dlsym(handle, "DisplayServicesSetBrightness") {
            setBrightnessFn = unsafeBitCast(sym, to: SetBrightnessFn.self)
        }
        if let sym = dlsym(handle, "DisplayServicesCanChangeBrightness") {
            canChangeBrightnessFn = unsafeBitCast(sym, to: CanChangeBrightnessFn.self)
        }
        if let sym = dlsym(handle, "DisplayServicesAmbientLightCompensationEnabled") {
            getALCFn = unsafeBitCast(sym, to: GetALCEnabledFn.self)
        }
        if let sym = dlsym(handle, "DisplayServicesEnableAmbientLightCompensation") {
            setALCFn = unsafeBitCast(sym, to: SetALCEnabledFn.self)
        }
    }

    private func loadBlueLightClient() {
        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
        guard let handle = dlopen(path, RTLD_LAZY) else { return }
        cbHandle = handle
        guard let cls = NSClassFromString("CBBlueLightClient") as? NSObject.Type else { return }
        blueLightClient = cls.init()
    }

    public func builtinDisplayID() -> CGDirectDisplayID {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        if CGGetOnlineDisplayList(16, &displays, &count) == .success {
            for i in 0..<Int(count) where CGDisplayIsBuiltin(displays[i]) != 0 {
                return displays[i]
            }
        }
        return CGMainDisplayID()
    }

    public func externalDisplayCount() -> Int {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &displays, &count) == .success else { return 0 }
        return (0..<Int(count)).filter { CGDisplayIsBuiltin(displays[$0]) == 0 }.count
    }

    public func getBrightness() -> Float {
        let id = builtinDisplayID()
        guard let fn = getBrightnessFn else { return 0.5 }
        var value: Float = 0.5
        let err = fn(id, &value)
        guard err == 0 else { return 0.5 }
        return min(1.0, max(0.0, value))
    }

    @discardableResult
    public func setBrightness(_ value: Float) -> Bool {
        let clamped = min(1.0, max(0.0, value))
        let id = builtinDisplayID()
        guard let fn = setBrightnessFn else { return false }
        return fn(id, clamped) == 0
    }

    public func toggleDimRestore() -> Float {
        let current = getBrightness()
        if current > 0.05 {
            savedBrightnessBeforeDim = current
            _ = setBrightness(0.0)
            return 0.0
        } else {
            let restored = max(0.25, savedBrightnessBeforeDim)
            _ = setBrightness(restored)
            return restored
        }
    }

    public func toggleAutoBrightness() {
        guard let getALCFn, let setALCFn else { return }
        let id = builtinDisplayID()
        var enabled = false
        if getALCFn(id, &enabled) == 0 {
            _ = setALCFn(id, !enabled)
        }
    }

    public func toggleNightShift() {
        guard let client = blueLightClient,
              let msgSendPtr = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "objc_msgSend") else {
            return
        }
        let getStatusSel = NSSelectorFromString("getBlueLightStatus:")
        let setEnabledSel = NSSelectorFromString("setEnabled:")

        let getFn = unsafeBitCast(msgSendPtr, to: MsgSendGetStatusFn.self)
        let setFn = unsafeBitCast(msgSendPtr, to: MsgSendSetBoolFn.self)

        // Status struct layout starts with: BOOL active; BOOL enabled; ...
        var rawBuffer = [UInt8](repeating: 0, count: 64)
        let ok = rawBuffer.withUnsafeMutableBytes { buf in
            guard let ptr = buf.baseAddress else { return false }
            return getFn(client, getStatusSel, ptr)
        }
        if ok {
            let currentlyEnabled = rawBuffer[1] != 0
            _ = setFn(client, setEnabledSel, !currentlyEnabled)
        }
    }
}
