//
//  LiquidTankView.swift
//  Animations
//

import SwiftUI
import simd

/// The vessel and the liquid inside it. Drives the simulation every frame, turns touches into
/// stirring and bubbles, and points gravity wherever the device says "down" is.
struct LiquidTankView: View {
    let simulation: LiquidSimulation
    let motion: MotionInput
    let shape: VesselShape
    /// Top and bottom colors of the liquid.
    let colors: [Color]
    /// How many particles the vessel should hold; changes pour in or drain out.
    let fillCount: Int

    /// True while the liquid is at rest: the timeline then only ticks often enough to notice a
    /// tilt, a touch or a new drink, and nothing is stepped or redrawn.
    @State private var isIdle = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: isIdle ? 1.0 / 15 : nil)) { timeline in
            let outline = simulation.vessel.path
            let frame = simulation.stepCount

            ZStack {
                outline.fill(.black.opacity(0.35))

                LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
                    .mask { LiquidMetaballs(simulation: simulation, frame: frame) }
                    .clipShape(outline)

                LiquidDetails(simulation: simulation, frame: frame)
                    .clipShape(outline)

                VesselGlass(outline: outline)
            }
            .onChange(of: timeline.date) { _, date in
                step(to: date)
            }
        }
        .contentShape(.rect)
        .gesture(stirGesture)
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { size in
            simulation.setTargetCount(fillCount)
            simulation.resize(width: Float(size.width), height: Float(size.height), shape: shape)
        }
        .onChange(of: fillCount) {
            simulation.setTargetCount(fillCount)
        }
        // Callers supply the label and value; they know what the liquid stands for.
        .accessibilityElement()
        .accessibilityHint("Drag to stir, or tap to release bubbles.")
        .accessibilityAction(named: "Release bubbles", releaseBubbles)
    }

    private var stirGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let point = Vec2(value.location)
                if simulation.finger == nil {
                    simulation.fingerDown(at: point)
                } else {
                    simulation.fingerMoved(to: point)
                }
            }
            .onEnded { value in
                simulation.fingerUp(at: Vec2(value.location))
            }
    }

    private func releaseBubbles() {
        simulation.releaseBubbles(near: simulation.vessel.center)
    }

    private func step(to date: Date) {
        var down: Vec2 = [0, 1]
        var shake: Vec2 = .zero
        // With Reduce Motion on, the liquid stays level instead of following the phone.
        if !reduceMotion {
            // Real devices: smooth tilt from the motion sensors. Simulator: device orientation.
            if let reading = motion.readTilt() {
                down = reading.down
                shake = reading.shake
            } else {
                down = motion.orientationDown()
            }
        }
        let gravity = turn(simulation.gravityDirection, toward: down)

        // Nothing to move: skip the physics and the redraw until something changes.
        let isStill = simulation.isAtRest
            && simd_distance(gravity, simulation.gravityDirection) < 0.02
            && simd_length(shake) < 0.05
        if isIdle != isStill { isIdle = isStill }
        guard !isStill else { return }

        // Shaking the phone pushes the liquid the opposite way, like a real glass.
        simulation.externalAcceleration = -shake * simulation.gravityStrength * 1.5
        simulation.gravityDirection = gravity
        simulation.advance(to: date)
    }

    /// Swings gravity round toward `target` over a few frames instead of snapping, so turning
    /// the phone pours the liquid along the walls rather than dropping it.
    private func turn(_ current: Vec2, toward target: Vec2) -> Vec2 {
        let from = atan2(current.y, current.x)
        var delta = atan2(target.y, target.x) - from
        if delta > .pi { delta -= 2 * .pi }
        if delta < -.pi { delta += 2 * .pi }
        let maxStep: Float = 0.12   // Radians per frame: a quarter turn takes about 13 frames.
        let angle = from + max(-maxStep, min(maxStep, delta))
        return Vec2(cos(angle), sin(angle))
    }
}

private extension Vec2 {
    init(_ point: CGPoint) {
        self.init(Float(point.x), Float(point.y))
    }
}
