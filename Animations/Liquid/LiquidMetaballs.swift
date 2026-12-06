//
//  LiquidMetaballs.swift
//  Animations
//

import SwiftUI

/// The liquid body: particles blurred together and cut with an alpha threshold, drawn in white
/// so it can be used as a mask.
struct LiquidMetaballs: View {
    let simulation: LiquidSimulation
    /// The simulation step being drawn. Canvas only redraws when what its closure captures
    /// changes, and the simulation is a reference type, so this tells it there is a new frame.
    let frame: Int

    var body: some View {
        Canvas { context, _ in
            _ = frame
            let radius = CGFloat(simulation.spacing) * 1.05
            context.addFilter(.alphaThreshold(min: 0.5, color: .white))
            context.addFilter(.blur(radius: radius * 0.75))
            context.drawLayer { layer in
                var blobs = Path()
                for p in simulation.positions {
                    blobs.addEllipse(in: CGRect(x: CGFloat(p.x) - radius, y: CGFloat(p.y) - radius,
                                                width: radius * 2, height: radius * 2))
                }
                layer.fill(blobs, with: .color(.white))

                // Cut bubbles out of the liquid so they read as pockets of air.
                var holes = Path()
                for bubble in simulation.bubbles {
                    let r = CGFloat(bubble.radius)
                    holes.addEllipse(in: CGRect(x: CGFloat(bubble.position.x) - r, y: CGFloat(bubble.position.y) - r,
                                                width: r * 2, height: r * 2))
                }
                layer.blendMode = .destinationOut
                layer.fill(holes, with: .color(.white))
            }
        }
    }
}
