//
//  Vessel+Path.swift
//  Animations
//

import SwiftUI

extension Vessel {
    /// The vessel's outline, matching the walls the simulation keeps the liquid inside.
    var path: Path {
        let rect = CGRect(x: CGFloat(minX), y: CGFloat(minY), width: CGFloat(width), height: CGFloat(height))
        return switch shape {
        case .tank: Path(roundedRect: rect, cornerRadius: CGFloat(cornerRadius), style: .circular)
        case .globe: Path(ellipseIn: rect)
        }
    }
}
