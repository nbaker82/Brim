//
//  AnimationsTests.swift
//  AnimationsTests
//
//  Created by Nicholas Baker on 12/3/26.
//

import Testing
import simd
@testable import Animations

struct LiquidSimulationTests {

    @Test(arguments: VesselShape.allCases)
    func liquidStaysInsideVesselAndFinite(shape: VesselShape) {
        let simulation = LiquidSimulation()
        simulation.configure(width: 370, height: 560, shape: shape)
        #expect(simulation.positions.count == simulation.capacity)

        simulation.run(steps: 360)
        simulation.startSwirl()
        simulation.isBoiling = true
        simulation.run(steps: 540)

        for p in simulation.positions {
            #expect(p.x.isFinite && p.y.isFinite)
            #expect(simulation.vessel.contains(p, padding: 0))
        }
    }

    @Test func bubblesRiseAndPop() {
        let simulation = LiquidSimulation()
        simulation.configure(width: 370, height: 560, shape: .tank)
        simulation.run(steps: 360)

        simulation.releaseBubbles(near: [185, 530])
        #expect(!simulation.bubbles.isEmpty)
        let startY = simulation.bubbles.map(\.position.y).reduce(0, +) / Float(simulation.bubbles.count)

        simulation.run(steps: 60)
        if !simulation.bubbles.isEmpty {
            let y = simulation.bubbles.map(\.position.y).reduce(0, +) / Float(simulation.bubbles.count)
            #expect(y < startY, "Bubbles should rise")
        }

        simulation.run(steps: 900)
        #expect(simulation.bubbles.isEmpty, "Bubbles should pop at the surface")
    }

    @Test func quickTouchReleasesBubblesAndDragStirs() {
        let simulation = LiquidSimulation()
        simulation.configure(width: 370, height: 560, shape: .tank)
        simulation.run(steps: 360)

        simulation.fingerDown(at: [185, 480])
        simulation.run(steps: 10)
        simulation.fingerUp(at: [186, 480])
        #expect(!simulation.bubbles.isEmpty, "A tap should release bubbles")

        simulation.run(steps: 900)
        simulation.fingerDown(at: [60, 470])
        for x in stride(from: 60, through: 300, by: 20) {
            simulation.fingerMoved(to: [Float(x), 470])
            simulation.run(steps: 3)
        }
        simulation.fingerUp(at: [300, 470])
        #expect(simulation.bubbles.isEmpty, "A drag should not release bubbles")
        let meanVX = simulation.velocities.map(\.x).reduce(0, +) / Float(simulation.velocities.count)
        #expect(meanVX > 0.05, "Dragging right should push the liquid right")
    }

    @Test func resizingKeepsTheLiquid() {
        let simulation = LiquidSimulation()
        simulation.configure(width: 370, height: 560, shape: .tank)
        simulation.run(steps: 360)
        let count = simulation.positions.count

        simulation.resize(width: 700, height: 500, shape: .tank)
        #expect(simulation.positions.count == count)
        #expect(simulation.vessel.width > 600)
        for p in simulation.positions {
            #expect(simulation.vessel.contains(p, padding: 0))
        }

        simulation.run(steps: 360)
        for p in simulation.positions {
            #expect(p.x.isFinite && p.y.isFinite)
        }
    }

    @Test func pouringAndDrainingReachTheTarget() {
        let simulation = LiquidSimulation(capacity: 600, fillFraction: 0.52)
        simulation.setTargetCount(150)
        simulation.configure(width: 370, height: 560, shape: .tank)
        #expect(simulation.positions.count == 150)

        simulation.setTargetCount(300)
        simulation.run(steps: 720)
        #expect(simulation.positions.count == 300)

        simulation.setTargetCount(100)
        simulation.run(steps: 360)
        #expect(simulation.positions.count == 100)
        for p in simulation.positions {
            #expect(p.x.isFinite && p.y.isFinite)
            #expect(simulation.vessel.contains(p, padding: 0))
        }
    }

    @Test func emptyGlassStillRuns() {
        let simulation = LiquidSimulation(capacity: 600, fillFraction: 0.52)
        simulation.setTargetCount(0)
        simulation.configure(width: 370, height: 560, shape: .tank)
        simulation.run(steps: 60)
        #expect(simulation.positions.isEmpty)
        simulation.setTargetCount(80)
        simulation.run(steps: 360)
        #expect(simulation.positions.count == 80)
    }

    @Test func tiltingMovesTheLiquid() {
        let simulation = LiquidSimulation()
        simulation.configure(width: 370, height: 560, shape: .tank)
        simulation.run(steps: 360)
        simulation.gravityDirection = [1, 0]
        simulation.run(steps: 540)
        let meanX = simulation.positions.map(\.x).reduce(0, +) / Float(simulation.positions.count)
        #expect(meanX > 185 + 40)
    }

    /// Runs until the liquid is at rest, or gives up after `seconds` of simulated time.
    private func settle(_ simulation: LiquidSimulation, within seconds: Int = 30) -> Bool {
        for _ in 0..<(seconds * 180) where !simulation.isAtRest {
            simulation.run(steps: 1)
        }
        return simulation.isAtRest
    }

    @Test(arguments: [300, 600, 780])
    func liquidComesToRestAndWakesOnChanges(fill: Int) {
        let simulation = LiquidSimulation(capacity: 600, fillFraction: 0.52)
        simulation.setTargetCount(fill)
        simulation.configure(width: 370, height: 558, shape: .tank)
        #expect(!simulation.isAtRest)
        #expect(settle(simulation))

        simulation.setTargetCount(fill - 40)
        #expect(!simulation.isAtRest, "A drink being undone should wake it")
        #expect(settle(simulation))

        simulation.fingerDown(at: [185, 500])
        #expect(!simulation.isAtRest, "A touch should wake it")
        simulation.fingerUp(at: [185, 500])
        #expect(settle(simulation))

        simulation.gravityDirection = [1, 0]
        simulation.run(steps: 1)
        #expect(!simulation.isAtRest, "Tilting should wake it")
    }

    @Test func emptyGlassIsAtRest() {
        let simulation = LiquidSimulation(capacity: 600, fillFraction: 0.52)
        simulation.setTargetCount(0)
        simulation.configure(width: 370, height: 558, shape: .tank)
        simulation.run(steps: 1)
        #expect(simulation.isAtRest)
    }

    @Test func reducedMotionCelebrationFizzesWithoutSwirling() {
        let simulation = LiquidSimulation(capacity: 600, fillFraction: 0.52)
        simulation.configure(width: 370, height: 558, shape: .tank)
        #expect(settle(simulation))

        simulation.celebrateWhenSettled(swirling: false)
        #expect(!simulation.isAtRest)
        var sawBubbles = false
        for _ in 0..<180 {
            simulation.run(steps: 1)
            #expect(simulation.spoon == nil)
            sawBubbles = sawBubbles || !simulation.bubbles.isEmpty
        }
        #expect(sawBubbles, "It should still fizz")
        #expect(settle(simulation))
    }
}
