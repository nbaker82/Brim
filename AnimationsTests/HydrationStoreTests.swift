//
//  HydrationStoreTests.swift
//  AnimationsTests
//

import Foundation
import Testing
@testable import Animations

struct HydrationStoreTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func makeStore() -> (HydrationStore, URL) {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        return (HydrationStore(fileURL: url), url)
    }

    @Test func totalsOnlyCountTheGivenDay() {
        let (store, _) = makeStore()
        let today = Date.now
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        store.log(500, at: yesterday)
        store.log(250, at: today)
        store.log(250, at: today)
        #expect(store.total(on: today, calendar: calendar) == 500)
        #expect(store.total(on: yesterday, calendar: calendar) == 500)
    }

    @Test func undoRemovesTheLatestDrinkOfTheDay() {
        let (store, _) = makeStore()
        let today = Date.now
        store.log(250, at: today.addingTimeInterval(-60))
        store.log(500, at: today)
        store.undoLast(on: today, calendar: calendar)
        #expect(store.entries(on: today, calendar: calendar).map(\.amount) == [250])
    }

    @Test func drinksAndGoalAreSaved() {
        let (store, url) = makeStore()
        store.goal = 2_500
        store.log(250)
        let reloaded = HydrationStore(fileURL: url)
        #expect(reloaded.goal == 2_500)
        #expect(reloaded.entries == store.entries)
    }

    @Test func damagedFileIsKeptNotOverwritten() throws {
        let (store, url) = makeStore()
        store.log(250)
        let damaged = Data("not json".utf8)
        try damaged.write(to: url)

        let reloaded = HydrationStore(fileURL: url)
        #expect(reloaded.loadFailed)
        #expect(reloaded.entries.isEmpty)
        reloaded.log(500)
        #expect(try Data(contentsOf: reloaded.damagedFileURL) == damaged)
    }

    @Test func loadingDoesNotRewriteTheFile() async throws {
        let (store, url) = makeStore()
        store.log(250)
        let before = try FileManager.default.attributesOfItem(atPath: url.path())[.modificationDate] as? Date
        try await Task.sleep(for: .milliseconds(50))
        _ = HydrationStore(fileURL: url)
        let after = try FileManager.default.attributesOfItem(atPath: url.path())[.modificationDate] as? Date
        #expect(before == after)
    }
}
