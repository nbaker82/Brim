//
//  Measurement+Volume.swift
//  Animations
//

import Foundation

extension Measurement where UnitType == UnitVolume {
    static func milliliters(_ value: Int) -> Self {
        Measurement(value: Double(value), unit: .milliliters)
    }
}

extension FormatStyle where Self == Measurement<UnitVolume>.FormatStyle {
    /// A short volume in the units given, such as "250 mL", formatted for the person's locale.
    static var volume: Self {
        .measurement(width: .abbreviated, usage: .asProvided)
    }
}
