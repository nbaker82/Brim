//
//  HydrationStore.swift
//  Animations
//

import Foundation

/// The drinks someone has logged and their daily goal, saved as JSON in the app's documents folder.
@Observable
final class HydrationStore {
    /// Every saved drink, oldest first. Only the last 30 days are kept.
    private(set) var entries: [DrinkEntry] = []

    /// Daily goal in milliliters.
    var goal = 2_000 {
        didSet { save() }
    }

    /// Set when saving fails, so the screen can tell the person.
    var saveFailed = false

    /// Set when the saved file exists but can't be read. The file is kept beside the new one
    /// instead of being overwritten.
    var loadFailed = false

    static let goalRange = 500...5_000
    static let goalStep = 250

    @ObservationIgnored private let fileURL: URL
    /// True while reading the file, so restoring the goal doesn't write the file straight back.
    @ObservationIgnored private var isLoading = false

    init(fileURL: URL = URL.documentsDirectory.appending(path: "hydration.json")) {
        self.fileURL = fileURL
        load()
    }

    /// Drinks logged on the same day as `day`, oldest first.
    func entries(on day: Date, calendar: Calendar) -> [DrinkEntry] {
        entries.filter { calendar.isDate($0.date, inSameDayAs: day) }
    }

    /// Total milliliters logged on the same day as `day`.
    func total(on day: Date, calendar: Calendar) -> Int {
        entries(on: day, calendar: calendar).reduce(0) { $0 + $1.amount }
    }

    func log(_ amount: Int, at date: Date = .now) {
        entries.append(DrinkEntry(amount: amount, date: date))
        save()
    }

    /// Removes the most recent drink logged on the same day as `day`.
    func undoLast(on day: Date, calendar: Calendar) {
        guard let last = entries(on: day, calendar: calendar).last else { return }
        remove([last.id])
    }

    func remove(_ ids: Set<UUID>) {
        entries.removeAll { ids.contains($0.id) }
        save()
    }

    // MARK: Saving

    private struct Snapshot: Codable {
        var entries: [DrinkEntry]
        var goal: Int
    }

    /// Where an unreadable save file is moved, so the next save can't overwrite it.
    var damagedFileURL: URL {
        fileURL.appendingPathExtension("damaged")
    }

    private func load() {
        // No file yet just means a first launch.
        guard let data = try? Data(contentsOf: fileURL) else { return }
        do {
            let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
            let cutoff = Date.now.addingTimeInterval(-30 * 24 * 60 * 60)
            entries = snapshot.entries.filter { $0.date >= cutoff }
            isLoading = true
            goal = snapshot.goal
            isLoading = false
        } catch {
            try? FileManager.default.removeItem(at: damagedFileURL)
            try? FileManager.default.moveItem(at: fileURL, to: damagedFileURL)
            loadFailed = true
        }
    }

    private func save() {
        guard !isLoading else { return }
        do {
            let data = try JSONEncoder().encode(Snapshot(entries: entries, goal: goal))
            try data.write(to: fileURL, options: .atomic)
        } catch {
            saveFailed = true
        }
    }
}
