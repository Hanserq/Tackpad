import AppKit
import Foundation

public final class HapticController {
    private typealias CreateActuatorFn = @convention(c) (UInt64) -> UnsafeMutableRawPointer?
    private typealias OpenActuatorFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias CloseActuatorFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias ActuateFn = @convention(c) (UnsafeMutableRawPointer, Int32, UInt32, Float, Float) -> Int32

    private var mtHandle: UnsafeMutableRawPointer?
    private var createActuatorFn: CreateActuatorFn?
    private var openActuatorFn: OpenActuatorFn?
    private var closeActuatorFn: CloseActuatorFn?
    private var actuateFn: ActuateFn?

    private var actuator: UnsafeMutableRawPointer?
    private var actuatorOpen = false
    private var lastTickTime: CFAbsoluteTime = 0

    public init() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        if let handle = dlopen(path, RTLD_LAZY) {
            mtHandle = handle
            if let s = dlsym(handle, "MTActuatorCreateFromDeviceID") {
                createActuatorFn = unsafeBitCast(s, to: CreateActuatorFn.self)
            }
            if let s = dlsym(handle, "MTActuatorOpen") {
                openActuatorFn = unsafeBitCast(s, to: OpenActuatorFn.self)
            }
            if let s = dlsym(handle, "MTActuatorClose") {
                closeActuatorFn = unsafeBitCast(s, to: CloseActuatorFn.self)
            }
            if let s = dlsym(handle, "MTActuatorActuate") {
                actuateFn = unsafeBitCast(s, to: ActuateFn.self)
            }
        }
    }

    deinit {
        closeActuator()
        if let mtHandle { dlclose(mtHandle) }
    }

    public func attach(deviceID: UInt64) {
        closeActuator()
        guard let createActuatorFn, let openActuatorFn else { return }
        if let act = createActuatorFn(deviceID) {
            if openActuatorFn(act) == 0 {
                actuator = act
                actuatorOpen = true
            } else {
                Unmanaged<AnyObject>.fromOpaque(act).release()
            }
        }
    }

    public func closeActuator() {
        if let actuator {
            if actuatorOpen, let closeActuatorFn {
                _ = closeActuatorFn(actuator)
            }
            Unmanaged<AnyObject>.fromOpaque(actuator).release()
            self.actuator = nil
            self.actuatorOpen = false
        }
    }

    public func tick(strong: Bool = false) {
        let now = CFAbsoluteTimeGetCurrent()
        // Cap tick rate so rapid swipes feel crisp instead of buzzing continuously.
        if now - lastTickTime < 0.014 {
            return
        }
        lastTickTime = now

        if actuatorOpen, let actuator, let actuateFn {
            // Actuation IDs: 1 = subtle light click, 6 = medium alignment click
            let id: Int32 = strong ? 6 : 1
            if actuateFn(actuator, id, 0, 0.0, 0.0) == 0 {
                return
            }
        }

        DispatchQueue.main.async {
            let pattern: NSHapticFeedbackManager.FeedbackPattern = strong ? .levelChange : .alignment
            NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
        }
    }
}
