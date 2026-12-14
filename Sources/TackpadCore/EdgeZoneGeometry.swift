import Foundation

public enum EdgeZone: String, Equatable, Hashable, Sendable {
    case brightness
    case volume
    case keyboardLight
    case appSwitching

    public var isVerticalAxis: Bool {
        self == .brightness || self == .volume
    }
}

public struct NormalizedPoint: Equatable, Sendable {
    public var x: Float
    public var y: Float

    public init(x: Float, y: Float) {
        self.x = x
        self.y = y
    }
}

public struct NormalizedZoneRect: Equatable, Sendable {
    public let zone: EdgeZone
    /// Normalized trackpad coordinates where (0, 0) is bottom-left and (1, 1) is top-right.
    public let minX: Float
    public let maxX: Float
    public let minY: Float
    public let maxY: Float

    public func contains(_ p: NormalizedPoint) -> Bool {
        p.x >= minX && p.x <= maxX && p.y >= minY && p.y <= maxY
    }
}

public enum EdgeZoneGeometry {
    /// Returns active edge zone rectangles in normalized bottom-left trackpad coordinates.
    public static func activeZoneRects(for config: GestureConfig) -> [NormalizedZoneRect] {
        let w = config.edgeWidth.fraction
        let verticalMinY: Float = 0.0
        let verticalMaxY: Float = config.bottomQuarterOnly ? 0.28 : 1.0

        var rects: [NormalizedZoneRect] = []

        let leftZone: EdgeZone = config.swapSides ? .volume : .brightness
        let rightZone: EdgeZone = config.swapSides ? .brightness : .volume

        let leftEnabled = (leftZone == .volume) ? config.volumeEnabled : config.brightnessEnabled
        let rightEnabled = (rightZone == .volume) ? config.volumeEnabled : config.brightnessEnabled

        if leftEnabled {
            rects.append(NormalizedZoneRect(zone: leftZone, minX: 0.0, maxX: w, minY: verticalMinY, maxY: verticalMaxY))
        }
        if rightEnabled {
            rects.append(NormalizedZoneRect(zone: rightZone, minX: 1.0 - w, maxX: 1.0, minY: verticalMinY, maxY: verticalMaxY))
        }
        let horizontalH = max(0.09, w * 0.85)
        let keyboardAtTop = config.swapTopBottom

        if config.keyboardLightEnabled {
            let minY: Float = keyboardAtTop ? (1.0 - horizontalH) : 0.0
            let maxY: Float = keyboardAtTop ? 1.0 : horizontalH
            rects.append(NormalizedZoneRect(zone: .keyboardLight, minX: w, maxX: 1.0 - w, minY: minY, maxY: maxY))
        }
        if config.appSwitchingEnabled {
            let appAtBottom = config.swapTopBottom
            let minY: Float = appAtBottom ? 0.0 : (1.0 - horizontalH)
            let maxY: Float = appAtBottom ? horizontalH : 1.0
            rects.append(NormalizedZoneRect(zone: .appSwitching, minX: w, maxX: 1.0 - w, minY: minY, maxY: maxY))
        }

        return rects
    }

    public static func hitTest(point: NormalizedPoint, config: GestureConfig) -> EdgeZone? {
        for rect in activeZoneRects(for: config) where rect.contains(point) {
            return rect.zone
        }
        return nil
    }
}
