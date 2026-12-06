//
//  TodayLogView.swift
//  Animations
//

import SwiftUI

/// The daily goal and the drinks logged today, newest first, with swipe to delete.
struct TodayLogView: View {
    @Bindable var store: HydrationStore
    let day: Date

    @Environment(\.calendar) private var calendar
    @Environment(\.dismiss) private var dismiss

    private var newestFirst: [DrinkEntry] {
        store.entries(on: day, calendar: calendar).reversed()
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Daily Goal") {
                    Stepper(value: $store.goal, in: HydrationStore.goalRange, step: HydrationStore.goalStep) {
                        LabeledContent("Goal") {
                            Text(Measurement.milliliters(store.goal), format: .volume)
                        }
                    }
                }

                Section("Today") {
                    ForEach(newestFirst) { entry in
                        LabeledContent {
                            Text(entry.date, format: .dateTime.hour().minute())
                        } label: {
                            Text(Measurement.milliliters(entry.amount), format: .volume)
                        }
                    }
                    .onDelete(perform: delete)
                }
            }
            .overlay {
                if newestFirst.isEmpty {
                    ContentUnavailableView("No Drinks Yet", systemImage: "drop",
                                           description: Text("Log a glass or a bottle to start filling up."))
                }
            }
            .navigationTitle("Today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: close)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func delete(at offsets: IndexSet) {
        let entries = newestFirst
        withAnimation {
            store.remove(Set(offsets.map { entries[$0].id }))
        }
    }

    private func close() {
        dismiss()
    }
}

#Preview {
    TodayLogView(store: HydrationStore(fileURL: URL.temporaryDirectory.appending(path: "preview.json")), day: .now)
}
