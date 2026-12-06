//
//  Vec2.swift
//  Animations
//

import simd

/// A 2D point or vector in view points, y pointing down.
typealias Vec2 = SIMD2<Float>

/// Shortens `v` to at most `limit` long, keeping its direction.
@inline(__always)
func clampLength(_ v: Vec2, _ limit: Float) -> Vec2 {
    let length2 = simd_length_squared(v)
    guard length2 > limit * limit else { return v }
    return v * (limit / length2.squareRoot())
}
