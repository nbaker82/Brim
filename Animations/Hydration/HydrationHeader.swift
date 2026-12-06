//
//  HydrationHeader.swift
//  Animations
//

import SwiftUI

/// Today's total and progress toward the goal, with Undo and the log.
struct HydrationHeader: View {
    let total: Int
    let goal: Int
    let canUndo: Bool
    let onUndo: () -> Void
    let onShowLog: () -> Void

    private var progress: Double {
        Double(total) / Double(goal)
    }

    var body: some View {
        // The buttons share the title's row, so the total and status get the full width and wrap
        // instead of truncating at large text sizes.
        VStack(alignment: .leading) {
            HStack {
                Text("Brim")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                Spacer()

                GlassEffectContainer {
                    HStack {
                        Button("Undo Last Drink", systemImage: "arrow.uturn.backward", action: onUndo)
                            .disabled(!canUndo)
                        Button("Today's Drinks", systemImage: "list.bullet", action: onShowLog)
                    }
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                }
            }

            Text(Measurement.milliliters(total), format: .volume)
                .font(.largeTitle)
                .fontDesign(.rounded)
                .bold()
                .contentTransition(.numericText(value: Double(total)))

            if progress >= 1 {
                Label("Daily goal reached", systemImage: "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.cyan)
            } else {
                Text("\(progress, format: .percent.precision(.fractionLength(0))) of \(Measurement.milliliters(goal), format: .volume)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText(value: progress))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Wrap rather than truncate when the tank below competes for height.
        .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview {
    HydrationHeader(total: 1_250, goal: 2_000, canUndo: true, onUndo: {}, onShowLog: {})
        .padding()
}
