//
//  DrinkButton.swift
//  Animations
//

import SwiftUI

/// A glass button that logs a drink of a fixed size.
struct DrinkButton: View {
    let title: LocalizedStringResource
    let symbol: String
    let amount: Int
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Icon above the text normally; beside it at accessibility text sizes, to save height.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize ? AnyLayout(HStackLayout()) : AnyLayout(VStackLayout())
    }

    var body: some View {
        Button(action: action) {
            layout {
                Image(systemName: symbol)
                    .font(.title2)
                    .accessibilityHidden(true)
                VStack {
                    Text(title)
                        .font(.headline)
                    Text(Measurement.milliliters(amount), format: .volume)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .accessibilityHint("Adds it to today's total.")
    }
}

#Preview {
    DrinkButton(title: "Glass", symbol: "drop.fill", amount: 250) {}
        .padding()
}
