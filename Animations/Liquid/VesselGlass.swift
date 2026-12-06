//
//  VesselGlass.swift
//  Animations
//

import SwiftUI

/// The glass wall of the vessel: a thin rim plus a soft reflection down the left side.
struct VesselGlass: View {
    let outline: Path

    var body: some View {
        ZStack {
            outline.stroke(.white.opacity(0.35), lineWidth: 2)
            outline
                .stroke(LinearGradient(colors: [.white.opacity(0.35), .clear],
                                       startPoint: .leading, endPoint: .center),
                        lineWidth: 10)
                .blur(radius: 6)
                .clipShape(outline)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
