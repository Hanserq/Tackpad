import AppKit
import Foundation

public struct MTPoint {
    public var x: Float
    public var y: Float
}

public struct MTVector {
    public var position: MTPoint
    public var velocity: MTPoint
}

/// Binary-compatible layout with Apple MultitouchSupport.framework contact entries (96 bytes on 64-bit).
public struct MTTouch {
    public var frame: Int32
    public var timestamp: Double
    public var identifier: Int32
    public var state: Int32
    public var fingerID: Int32
    public var handID: Int32
    public var normalizedVector: MTVector
    public var size: Float
    public var zero1: Int32
    public var angle: Float
    public var majorAxis: Float
    public var minorAxis: Float
    public var absoluteVector: MTVector
    public var zero2: Int32
    public var zero3: Int32
    public var zDensity: Float
}

public final class MultitouchMonitor {
    public typealias FrameHandler = (_ contacts: [TouchContact], _ timestamp: Double) -> Void

    private typealias MTDeviceRef = UnsafeMutableRawPointer
    private typealias MTFrameCallback = @convention(c) (
        MTDeviceRef?,
        UnsafeRawPointer?,
        Int32,
        Double,
        Int32,
        UnsafeMutableRawPointer?
    ) -> Int32

    private typealias CreateListFn = @convention(c) () -> Unmanaged<CFArray>?
    private typealias StartFn = @convention(c) (MTDeviceRef, Int32) -> Int32
    private typealias StopFn = @convention(c) (MTDeviceRef) -> Int32
    private typealias IsBuiltInFn = @convention(c) (MTDeviceRef) -> Bool
    private typealias GetDeviceIDFn = @convention(c) (MTDeviceRef, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias RegisterWithRefconFn = @convention(c) (MTDeviceRef, MTFrameCallback, UnsafeMutableRawPointer?) -> Bool
    private typealias UnregisterFn = @convention(c) (MTDeviceRef, MTFrameCallback) -> Bool

    private var mtHandle: UnsafeMutableRawPointer?
    private var createListFn: CreateListFn?
    private var startFn: StartFn?
    private var stopFn: StopFn?
    private var isBuiltInFn: IsBuiltInFn?
    private var getDeviceIDFn: GetDeviceIDFn?
    private var registerWithRefconFn: RegisterWithRefconFn?
    private var unregisterFn: UnregisterFn?

    private var activeDevices: [MTDeviceRef] = []
    private var wakeObserver: NSObjectProtocol?
    private var frameHandler: FrameHandler?

    public private(set) var attachedDeviceCount: Int = 0
    public private(set) var primaryDeviceID: UInt64?

    public init() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        if let handle = dlopen(path, RTLD_LAZY) {
            mtHandle = handle
            if let s = dlsym(handle, "MTDeviceCreateList") {
                createListFn = unsafeBitCast(s, to: CreateListFn.self)
            }
            if let s = dlsym(handle, "MTDeviceStart") {
                startFn = unsafeBitCast(s, to: StartFn.self)
            }
            if let s = dlsym(handle, "MTDeviceStop") {
                stopFn = unsafeBitCast(s, to: StopFn.self)
            }
            if let s = dlsym(handle, "MTDeviceIsBuiltIn") {
                isBuiltInFn = unsafeBitCast(s, to: IsBuiltInFn.self)
            }
            if let s = dlsym(handle, "MTDeviceGetDeviceID") {
                getDeviceIDFn = unsafeBitCast(s, to: GetDeviceIDFn.self)
            }
            if let s = dlsym(handle, "MTRegisterContactFrameCallbackWithRefcon") {
                registerWithRefconFn = unsafeBitCast(s, to: RegisterWithRefconFn.self)
            }
            if let s = dlsym(handle, "MTUnregisterContactFrameCallback") {
                unregisterFn = unsafeBitCast(s, to: UnregisterFn.self)
            }
        }
    }

    deinit {
        stop()
        if let mtHandle { dlclose(mtHandle) }
    }

    public func start(onFrame: @escaping FrameHandler) {
        stop()
        frameHandler = onFrame
        attachAllTrackpads()

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // Rebind after system sleep/wake so trackpad stream stays alive.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                self?.restartDevices()
            }
        }
    }

    public func restartDevices() {
        detachAllTrackpads()
        attachAllTrackpads()
    }

    public func stop() {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        detachAllTrackpads()
        frameHandler = nil
    }

    private func attachAllTrackpads() {
        guard let createListFn, let startFn, let registerWithRefconFn,
              let cfArray = createListFn()?.takeRetainedValue() else {
            attachedDeviceCount = 0
            primaryDeviceID = nil
            return
        }

        let count = CFArrayGetCount(cfArray)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        var devices: [MTDeviceRef] = []
        var chosenID: UInt64?

        for idx in 0..<count {
            guard let raw = CFArrayGetValueAtIndex(cfArray, idx) else { continue }
            let dev = UnsafeMutableRawPointer(mutating: raw)
            // Retain CFTypeRef manually for lifecycle ownership.
            _ = Unmanaged<AnyObject>.fromOpaque(dev).retain()

            _ = registerWithRefconFn(dev, Self.contactCallback, refcon)
            _ = startFn(dev, 0)
            devices.append(dev)

            var devID: UInt64 = 0
            if let getDeviceIDFn, getDeviceIDFn(dev, &devID) == 0 {
                if chosenID == nil || (isBuiltInFn?(dev) == true) {
                    chosenID = devID
                }
            }
        }

        activeDevices = devices
        attachedDeviceCount = devices.count
        primaryDeviceID = chosenID
    }

    private func detachAllTrackpads() {
        for dev in activeDevices {
            _ = unregisterFn?(dev, Self.contactCallback)
            _ = stopFn?(dev)
            Unmanaged<AnyObject>.fromOpaque(dev).release()
        }
        activeDevices.removeAll()
        attachedDeviceCount = 0
        primaryDeviceID = nil
    }

    private func receiveFrame(touches: UnsafeRawPointer?, count: Int32, timestamp: Double) {
        guard let handler = frameHandler else { return }
        var contacts: [TouchContact] = []
        if let touches, count > 0 {
            let typedTouches = touches.bindMemory(to: MTTouch.self, capacity: Int(count))
            contacts.reserveCapacity(Int(count))
            for i in 0..<Int(count) {
                let t = typedTouches[i]
                let state = TouchState(rawValue: t.state) ?? .notTracking
                let pos = NormalizedPoint(x: t.normalizedVector.position.x, y: t.normalizedVector.position.y)
                contacts.append(TouchContact(id: t.identifier, state: state, position: pos, size: t.size))
            }
        }
        handler(contacts, timestamp)
    }

    private static let contactCallback: MTFrameCallback = { _, touches, count, timestamp, _, refcon in
        guard let refcon else { return 0 }
        let monitor = Unmanaged<MultitouchMonitor>.fromOpaque(refcon).takeUnretainedValue()
        monitor.receiveFrame(touches: touches, count: count, timestamp: timestamp)
        return 0
    }
}
