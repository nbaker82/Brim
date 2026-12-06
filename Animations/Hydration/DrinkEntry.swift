//
//  DrinkEntry.swift
//  Animations
//

import Foundation

/// One logged drink.
struct DrinkEntry: Identifiable, Codable, Equatable {
    let id: UUID
    /// Volume in milliliters.
    let amount: Int
    let date: Date

    init(id: UUID = UUID(), amount: Int, date: Date) {
        self.id = id
        self.amount = amount
        self.date = date
    }
}
