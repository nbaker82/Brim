//
//  Vessel.swift
//  Animations
//

import simd

/// The container the liquid lives in. All geometry is in view points, y pointing down.
struct Vessel {
    var shape: VesselShape
    var minX: Float
    var minY: Float
    var maxX: Float
    var maxY: Float
    var cornerRadius: Float

    var width: Float { maxX - minX }
    var height: Float { maxY - minY }
    var center: Vec2 { Vec2((minX + maxX) / 2, (minY + maxY) / 2) }

    var area: Float {
        switch shape {
        case .tank: width * height - (4 - .pi) * cornerRadius * cornerRadius
        case .globe: .pi * (width / 2) * (width / 2)
        }
    }

    /// Fits a vessel of the given shape inside a canvas of `width` x `height` points.
    static func fitting(_ shape: VesselShape, width: Float, height: Float, inset: Float = 14) -> Vessel {
        switch shape {
        case .tank:
            return Vessel(shape: .tank,
                          minX: inset, minY: inset,
                          maxX: width - inset, maxY: height - inset,
                          cornerRadius: 34)
        case .globe:
            let side = min(width, height) - inset * 2
            let x = (width - side) / 2
            let y = (height - side) / 2
            return Vessel(shape: .globe,
                          minX: x, minY: y,
                          maxX: x + side, maxY: y + side,
                          cornerRadius: side / 2)
        }
    }

    /// Returns the closest point to `p` that is at least `padding` inside the vessel wall.
    func constrain(_ p: Vec2, padding: Float) -> Vec2 {
        switch shape {
        case .tank:
            let lo = Vec2(minX + padding, minY + padding)
            let hi = Vec2(maxX - padding, maxY - padding)
            let radius = max(cornerRadius - padding, 0)
            var q = simd_clamp(p, lo, hi)
            let core = simd_clamp(q, lo + radius, hi - radius)
            let offset = q - core
            let length = simd_length(offset)
            if length > radius, length > 0 {
                q = core + offset / length * radius
            }
            return q
        case .globe:
            let c = center
            let radius = width / 2 - padding
            let offset = p - c
            let length = simd_length(offset)
            return length > radius ? c + offset / length * radius : p
        }
    }

    func contains(_ p: Vec2, padding: Float) -> Bool {
        constrain(p, padding: padding) == p
    }

    /// A point on the floor of the vessel, relative to the current "down" direction.
    /// `across` runs from -1 to 1 along the floor.
    func floorPoint(down: Vec2, across: Float, padding: Float) -> Vec2 {
        let side = Vec2(-down.y, down.x)
        let reach = max(width, height)
        let span = (shape == .tank ? width / 2 - cornerRadius : width * 0.3)
        return constrain(center + down * reach + side * across * span, padding: padding)
    }
}
