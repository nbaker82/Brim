//
//  HydrationView.swift
//  Animations
//

import SwiftUI

/// Brim: a water tracker where the glass is your day. Logging a drink pours it in, undoing drains
/// it out, and reaching the goal swirls and fizzes the water. Tilt the phone to slosh it around.
struct HydrationView: View {
    @State private var store = HydrationStore()
    @State private var simulation = LiquidSimulation(capacity: 600, fillFraction: 0.52)
    @State private var motion = MotionInput()
    @State private var today = Date.now
    @State private var isShowingLog = false
    @State private var goalCelebrations = 0

    @Environment(\.calendar) private var calendar
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let glass = 250
    private static let bottle = 500
    private static let waterColors = [Color(red: 0.45, green: 0.86, blue: 1.0),
                                      Color(red: 0.05, green: 0.36, blue: 0.86)]

    private var total: Int {
        store.total(on: today, calendar: calendar)
    }

    private var progress: Double {
        Double(total) / Double(store.goal)
    }

    /// How many particles show today's progress. A full goal fills the glass to `capacity`,
    /// with room to go over.
    private var fillCount: Int {
        Int((min(progress, Double(simulation.maxFill)) * Double(simulation.capacity)).rounded())
    }

    /// The drink buttons sit side by side, or stack at accessibility text sizes.
    private var drinkLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
    }

    /// The tilt hint is left out when Reduce Motion keeps the water level, and at accessibility
    /// text sizes, where the tank needs the room more.
    private var showsTiltHint: Bool {
        !reduceMotion && !dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        VStack {
            HydrationHeader(total: total, goal: store.goal,
                            canUndo: total > 0, onUndo: undo, onShowLog: showLog)

            LiquidTankView(simulation: simulation, motion: motion, shape: .tank,
                           colors: Self.waterColors, fillCount: fillCount)
                .accessibilityLabel("Today's water")
                .accessibilityValue(Text("\(progress, format: .percent.precision(.fractionLength(0))) of your daily goal"))

            if showsTiltHint {
                Text("Tilt to slosh it around", comment: "Hint below the water tank: tilting the device moves the water.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            GlassEffectContainer {
                drinkLayout {
                    DrinkButton(title: "Glass", symbol: "drop.fill", amount: Self.glass, action: logGlass)
                    DrinkButton(title: "Bottle", symbol: "waterbottle.fill", amount: Self.bottle, action: logBottle)
                }
            }
        }
        .padding(.horizontal)
        .background {
            RadialGradient(colors: [Color(red: 0.06, green: 0.14, blue: 0.24), .black],
                           center: .top, startRadius: 40, endRadius: 700)
                .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $isShowingLog) {
            TodayLogView(store: store, day: today)
        }
        .alert("Couldn't Save Your Drinks", isPresented: $store.saveFailed) {
        } message: {
            Text("Your latest change may be lost when you close the app.")
        }
        .alert("Couldn't Read Your Saved Drinks", isPresented: $store.loadFailed) {
        } message: {
            Text("Brim kept the damaged file and is starting a fresh history.")
        }
        .sensoryFeedback(.impact(weight: .light), trigger: store.entries.count)
        .sensoryFeedback(.success, trigger: goalCelebrations)
        .onChange(of: scenePhase) {
            // Roll over to a new day when coming back to the app after midnight.
            if scenePhase == .active { today = .now }
        }
        .onAppear(perform: motion.startTilt)
        .onDisappear(perform: motion.stopTilt)
    }

    private func logGlass() {
        log(Self.glass)
    }

    private func logBottle() {
        log(Self.bottle)
    }

    private func log(_ amount: Int) {
        today = .now
        let wasBelowGoal = total < store.goal
        withAnimation {
            store.log(amount)
        }
        if wasBelowGoal, total >= store.goal {
            simulation.celebrateWhenSettled(swirling: !reduceMotion)
            goalCelebrations += 1
        }
    }

    private func undo() {
        withAnimation {
            store.undoLast(on: today, calendar: calendar)
        }
    }

    private func showLog() {
        isShowingLog = true
    }
}

#Preview {
    HydrationView()
}
