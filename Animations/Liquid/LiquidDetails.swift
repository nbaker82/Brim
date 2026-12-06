//
//  LiquidDetails.swift
//  Animations
//

import SwiftUI
import simd

/// Foam on fast-moving liquid, bubble rims, pops and the stirrers, drawn over the liquid body.
struct LiquidDetails: View {
    let simulation: LiquidSimulation
    /// The simulation step being drawn; see `LiquidMetaballs.frame`.
    let frame: Int

    var body: some View {
        Canvas { context, _ in
            _ = frame
            drawFoam(in: &context)
            drawBubbles(in: &context)
            drawPops(in: &context)
            drawStirrers(in: &context)
        }
    }

    private func drawFoam(in context: inout GraphicsContext) {
        let r = CGFloat(simulation.spacing) * 0.22
        let threshold = simulation.h * 0.09
        var foam = Path()
        for (p, v) in zip(simulation.positions, simulation.velocities) where simd_length(v) > threshold {
            foam.addEllipse(in: CGRect(x: CGFloat(p.x) - r, y: CGFloat(p.y) - r, width: r * 2, height: r * 2))
        }
        context.fill(foam, with: .color(.white.opacity(0.35)))
    }

    private func drawBubbles(in context: inout GraphicsContext) {
        for bubble in simulation.bubbles {
            let r = CGFloat(bubble.radius)
            let center = CGPoint(x: CGFloat(bubble.position.x), y: CGFloat(bubble.position.y))
            let wobble = CGFloat(sin(bubble.phase * 1.7)) * 0.08
            let rect = CGRect(x: center.x - r * (1 + wobble), y: center.y - r * (1 - wobble),
                              width: r * 2 * (1 + wobble), height: r * 2 * (1 - wobble))
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.08)))
            context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.75)), lineWidth: max(1, r * 0.14))
            let glint = CGRect(x: center.x - r * 0.55, y: center.y - r * 0.6, width: r * 0.45, height: r * 0.35)
            context.fill(Path(ellipseIn: glint), with: .color(.white.opacity(0.85)))
        }
    }

    private func drawPops(in context: inout GraphicsContext) {
        for pop in simulation.pops {
            let progress = CGFloat(pop.age / 0.45)
            let r = CGFloat(pop.radius) * (1 + progress * 1.8)
            let ring = Path(ellipseIn: CGRect(x: CGFloat(pop.position.x) - r, y: CGFloat(pop.position.y) - r,
                                              width: r * 2, height: r * 2))
            context.stroke(ring, with: .color(.white.opacity(0.7 * (1 - progress))), lineWidth: 1.5)
        }
    }

    private func drawStirrers(in context: inout GraphicsContext) {
        for stirrer in [simulation.finger, simulation.spoon].compactMap({ $0 }) where stirrer.radius > 1 {
            let r = CGFloat(stirrer.radius)
            let rect = CGRect(x: CGFloat(stirrer.position.x) - r, y: CGFloat(stirrer.position.y) - r,
                              width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.18)))
            context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.6)), lineWidth: 1.5)
        }
    }
}
