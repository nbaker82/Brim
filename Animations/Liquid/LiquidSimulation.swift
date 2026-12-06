//
//  LiquidSimulation.swift
//  Animations
//
//  A 2D particle liquid based on "Particle-based Viscoelastic Fluid Simulation"
//  (Clavet, Beaudoin, Poulin 2005): double density relaxation for pressure and
//  surface tension, plus pairwise viscosity. Bubbles are separate bodies that
//  rise through the particles, push them aside, and splash them when they pop.
//
//  Units: lengths are view points, time is measured in fixed substeps.
//

import Foundation
import simd

final class LiquidSimulation {

    struct Bubble {
        var position: Vec2
        var velocity: Vec2
        var radius: Float
        var targetRadius: Float
        var phase: Float
        var age: Float
    }

    struct Pop {
        var position: Vec2
        var radius: Float
        var age: Float
    }

    /// Something pushing through the liquid: a finger or the automatic swirl spoon.
    struct Stirrer {
        var position: Vec2
        var velocity: Vec2      // points per substep
        var radius: Float
    }

    // MARK: Public state

    /// Unit vector pointing "down" in view space.
    var gravityDirection: Vec2 = [0, 1]
    /// Extra acceleration from shaking the device, in points per substep².
    var externalAcceleration: Vec2 = .zero
    var isBoiling = false
    /// How many particles the vessel should hold. Extra pours in from the top; any surplus drains
    /// from the surface. See `setTargetCount(_:)`.
    private(set) var targetCount: Int

    private(set) var vessel = Vessel(shape: .tank, minX: 0, minY: 0, maxX: 1, maxY: 1, cornerRadius: 0)
    private(set) var positions: [Vec2] = []
    private(set) var velocities: [Vec2] = []
    private(set) var bubbles: [Bubble] = []
    private(set) var pops: [Pop] = []
    private(set) var finger: Stirrer?
    private(set) var spoon: Stirrer?
    /// Increments every substep, so views can tell when there is a new frame to draw.
    private(set) var stepCount = 0

    /// Rest distance between particles.
    private(set) var spacing: Float = 10
    /// Interaction radius.
    private(set) var h: Float = 23

    let stepsPerSecond: Double = 180
    var stepDuration: Float { Float(1 / stepsPerSecond) }

    // MARK: Tunables

    /// How many particles fill `fillFraction` of the vessel. This sets the particle size.
    let capacity: Int
    let fillFraction: Float
    /// The most the vessel will hold, as a multiple of `capacity`.
    let maxFill: Float = 1.3
    let gravityStrength: Float = 0.05
    private let stiffness: Float = 0.12
    private let nearStiffness: Float = 0.5
    private let linearViscosity: Float = 0.02
    private let quadraticViscosity: Float = 0.06
    private let maxBubbles = 70

    // MARK: Private state

    private var previous: [Vec2] = []
    private var restDensity: Float = 1
    private var time: Double = 0
    private var lastTimestamp: Double?
    private var accumulator: Double = 0

    private var pourTimer = 0
    private var pouredSinceBubble = 0
    private var pendingCelebration = false
    private var celebrationSwirls = true
    private var fizzUntil: Double = -.infinity

    private var swirlStart: Double = -.infinity
    private var isSpoonVisible = true
    private var swirlCenter: Vec2 = .zero
    private var swirlRadius: Float = 0
    private let swirlDuration: Double = 3.5

    private var fingerLastPosition: Vec2 = .zero
    private var fingerLastTime: Double = 0
    private var fingerDownPosition: Vec2 = .zero
    private var fingerDownTime: Double = 0

    // Uniform grid for neighbor search, rebuilt every substep.
    private var gridOrigin: Vec2 = .zero
    private var gridColumns = 1
    private var gridRows = 1
    private var cellStart: [Int32] = []
    private var cellEntries: [Int32] = []
    private var particleCell: [Int32] = []

    // Scratch for density relaxation.
    private var neighborIndex = [Int32](repeating: 0, count: 256)
    private var neighborWeight = [Float](repeating: 0, count: 256)
    private var neighborDirection = [Vec2](repeating: .zero, count: 256)

    /// Substeps in a row the liquid has been nearly still under the same gravity.
    private var quietSteps = 0
    private var lastGravity: Vec2 = [0, 1]
    /// How long the liquid must stay nearly still before it counts as at rest: one second.
    private static let stepsToSettle = 180
    /// Average particle speed, in particle spacings per substep, below which the liquid looks still.
    private static let restSpeed: Float = 0.008

    /// True once the liquid has settled and nothing is pouring, stirring, swirling or fizzing, so
    /// stepping it further would change nothing anyone could see. Callers can stop stepping and
    /// redrawing until gravity or an input changes.
    var isAtRest: Bool {
        quietSteps >= Self.stepsToSettle
            && positions.count == targetCount
            && !pendingCelebration
            && finger == nil && spoon == nil
            && bubbles.isEmpty && pops.isEmpty
            && !isBoiling && time >= fizzUntil
            && time - swirlStart >= swirlDuration
    }

    // MARK: Setup

    init(capacity: Int = 700, fillFraction: Float = 0.42) {
        self.capacity = capacity
        self.fillFraction = fillFraction
        targetCount = capacity
    }

    var isConfigured: Bool { canvasWidth > 0 }

    /// The canvas size the vessel was last fitted to.
    private var canvasWidth: Float = 0
    private var canvasHeight: Float = 0

    /// Fills a fresh vessel of `shape` fitted to a `width` x `height` canvas.
    func configure(width: Float, height: Float, shape: VesselShape) {
        guard width > 40, height > 40 else { return }
        canvasWidth = width
        canvasHeight = height
        fitVessel(shape: shape)

        positions.removeAll(keepingCapacity: true)
        bubbles.removeAll()
        pops.removeAll()
        spoon = nil
        finger = nil
        swirlStart = -.infinity
        quietSteps = 0

        // Fill a hexagonal lattice from the floor upwards.
        let pad = spacing * 0.5
        let rowHeight = spacing * 0.866
        var y = vessel.maxY - pad
        var row = 0
        fill: while y > vessel.minY {
            var x = vessel.minX + pad + (row % 2 == 0 ? 0 : spacing * 0.5)
            while x < vessel.maxX {
                let p = Vec2(x, y)
                if positions.count >= targetCount { break fill }
                if vessel.contains(p, padding: pad) {
                    positions.append(p + Vec2(.random(in: -0.3...0.3), .random(in: -0.3...0.3)))
                }
                x += spacing
            }
            y -= rowHeight
            row += 1
        }

        previous = positions
        velocities = Array(repeating: .zero, count: positions.count)
        particleCell = Array(repeating: 0, count: positions.count)
        cellEntries = Array(repeating: 0, count: positions.count)
        buildGridStorage()
    }

    /// Fits the vessel to a new canvas size, keeping the liquid that is already in it, so resizing
    /// an iPad window or folding a device reshapes the tank instead of refilling it.
    func resize(width: Float, height: Float, shape: VesselShape) {
        guard isConfigured, shape == vessel.shape else {
            return configure(width: width, height: height, shape: shape)
        }
        guard width > 40, height > 40, width != canvasWidth || height != canvasHeight else { return }
        let old = vessel
        let oldSpacing = spacing
        canvasWidth = width
        canvasHeight = height
        fitVessel(shape: shape)

        // Map every point from the old vessel's box into the new one.
        let oldOrigin = Vec2(old.minX, old.minY)
        let newOrigin = Vec2(vessel.minX, vessel.minY)
        let scale = Vec2(vessel.width / old.width, vessel.height / old.height)
        func map(_ p: Vec2) -> Vec2 { newOrigin + (p - oldOrigin) * scale }

        let pad = spacing * 0.45
        for i in positions.indices {
            positions[i] = vessel.constrain(map(positions[i]), padding: pad)
            previous[i] = vessel.constrain(map(previous[i]), padding: pad)
        }
        let radiusScale = spacing / oldSpacing
        for i in bubbles.indices {
            bubbles[i].radius *= radiusScale
            bubbles[i].targetRadius *= radiusScale
            bubbles[i].position = vessel.constrain(map(bubbles[i].position), padding: bubbles[i].radius + 1)
        }
        pops.removeAll()
        finger = nil
        spoon = nil
        swirlStart = -.infinity
        quietSteps = 0
        buildGridStorage()
    }

    /// Fits the vessel to the canvas and sizes the particles so `capacity` of them
    /// fill `fillFraction` of it.
    private func fitVessel(shape: VesselShape) {
        vessel = .fitting(shape, width: canvasWidth, height: canvasHeight)
        let fillArea = vessel.area * fillFraction
        spacing = (fillArea / (Float(capacity) * 0.866)).squareRoot()
        h = spacing * 2.3
        restDensity = Self.latticeDensity(spacing: spacing, radius: h)
    }

    private func buildGridStorage() {
        gridOrigin = Vec2(vessel.minX - h, vessel.minY - h)
        gridColumns = Int((vessel.width + 2 * h) / h) + 1
        gridRows = Int((vessel.height + 2 * h) / h) + 1
        cellStart = Array(repeating: 0, count: gridColumns * gridRows + 1)
    }

    /// Density of a particle in the middle of a resting hexagonal lattice.
    private static func latticeDensity(spacing s: Float, radius h: Float) -> Float {
        var rho: Float = 0
        let rows = Int(h / (s * 0.866)) + 1
        for r in -rows...rows {
            for c in (-rows - 1)...(rows + 1) {
                let x = (Float(c) + (abs(r) % 2 == 1 ? 0.5 : 0)) * s
                let y = Float(r) * s * 0.866
                let d = (x * x + y * y).squareRoot()
                if d > 0, d < h {
                    let w = 1 - d / h
                    rho += w * w
                }
            }
        }
        return rho
    }

    // MARK: Interaction

    func fingerDown(at point: Vec2) {
        fingerDownPosition = point
        fingerDownTime = time
        fingerLastPosition = point
        fingerLastTime = time
        finger = Stirrer(position: point, velocity: .zero, radius: spacing * 1.6)
    }

    func fingerMoved(to point: Vec2) {
        guard var stirrer = finger else { return fingerDown(at: point) }
        let elapsedSteps = Float(max((time - fingerLastTime) * stepsPerSecond, 1))
        let raw = (point - fingerLastPosition) / elapsedSteps
        stirrer.velocity = clampLength(stirrer.velocity * 0.4 + raw * 0.6, h * 0.45)
        stirrer.position = point
        finger = stirrer
        fingerLastPosition = point
        fingerLastTime = time
    }

    /// Ends a touch. A short touch that barely moved counts as a tap and releases bubbles.
    func fingerUp(at point: Vec2) {
        let wasTap = time - fingerDownTime < 0.3 && simd_distance(point, fingerDownPosition) < 10
        finger = nil
        if wasTap { releaseBubbles(near: point) }
    }

    /// Drives a spoon around the middle of the liquid for a few seconds.
    /// With `showingSpoon` false the liquid still swirls, but nothing visible pushes through it.
    func startSwirl(showingSpoon: Bool = true) {
        isSpoonVisible = showingSpoon
        guard let bounds = liquidBounds() else { return }
        swirlCenter = (bounds.min + bounds.max) / 2
        let extent = bounds.max - bounds.min
        swirlRadius = max(min(extent.x, extent.y) * 0.32, spacing * 3)
        swirlStart = time
    }

    /// Releases a small cluster of bubbles at `point`, or on the floor below it if `point` is not in the liquid.
    func releaseBubbles(near point: Vec2) {
        var origin = vessel.constrain(point, padding: spacing)
        if fluidCount(near: origin, radius: h) < 6 {
            let side = Vec2(-gravityDirection.y, gravityDirection.x)
            let across = simd_dot(point - vessel.center, side) / (vessel.width / 2)
            origin = vessel.floorPoint(down: gravityDirection, across: max(-1, min(1, across)), padding: spacing * 2)
        }
        for _ in 0..<Int.random(in: 4...7) {
            let jitter = Vec2(.random(in: -1...1), .random(in: -1...1)) * spacing * 1.5
            spawnBubble(at: origin + jitter, size: .random(in: 0.7...1.6))
        }
    }

    /// Sets how many particles the vessel should hold, up to `maxFill` times `capacity`.
    /// The difference pours in from the top, or drains away from the surface, over the next frames.
    func setTargetCount(_ count: Int) {
        targetCount = min(max(count, 0), Int(Float(capacity) * maxFill))
    }

    /// Swirls and fizzes the liquid once the current pour has finished. With `swirling` false
    /// (for Reduce Motion) it only fizzes briefly.
    func celebrateWhenSettled(swirling: Bool = true) {
        pendingCelebration = true
        celebrationSwirls = swirling
    }

    // MARK: Pouring

    private func updateFillLevel() {
        if positions.count < targetCount {
            pour()
        } else if positions.count > targetCount {
            for _ in 0..<min(2, positions.count - targetCount) {
                drainTopParticle()
            }
        } else if pendingCelebration {
            pendingCelebration = false
            if celebrationSwirls {
                startSwirl(showingSpoon: false)
                fizzUntil = time + 2.5
            } else {
                fizzUntil = time + 1.2
            }
        }
    }

    /// Emits a stream two particles wide from the top of the vessel, every few substeps so the
    /// new particles never land on top of each other.
    private func pour() {
        pourTimer += 1
        guard pourTimer >= 3 else { return }
        pourTimer = 0

        let up = upDirection
        let side = Vec2(-up.y, up.x)
        let spout = vessel.constrain(vessel.center + up * max(vessel.width, vessel.height), padding: spacing * 1.5)
        for offset: Float in [-0.55, 0.55] where positions.count < targetCount {
            let p = spout + side * (offset * spacing + .random(in: -0.5...0.5))
            positions.append(p)
            previous.append(p)
            velocities.append(gravityDirection * 2.5)
            particleCell.append(0)
            cellEntries.append(0)
        }

        pouredSinceBubble += 1
        if pouredSinceBubble >= 5 {
            pouredSinceBubble = 0
            addBubble(belowSpout: spout)
        }
    }

    /// Adds a bubble just under the surface where the stream lands, as if it carried air in.
    private func addBubble(belowSpout spout: Vec2) {
        var point = spout
        let steps = Int(max(vessel.width, vessel.height) / spacing)
        for _ in 0..<steps {
            point += gravityDirection * spacing
            guard vessel.contains(point, padding: spacing) else { return }
            // The falling stream is too thin to reach this count; the body of liquid is not.
            if fluidCount(near: point, radius: h) >= 14 {
                spawnBubble(at: point + gravityDirection * spacing * 2, size: .random(in: 0.6...1.2))
                return
            }
        }
    }

    /// Removes the particle highest up the vessel, so the level drops from the surface.
    private func drainTopParticle() {
        let up = upDirection
        var top = 0
        var topHeight = -Float.infinity
        for i in positions.indices {
            let height = simd_dot(positions[i], up)
            if height > topHeight {
                topHeight = height
                top = i
            }
        }
        // Swap with the last particle so removal is cheap. The grid is rebuilt before it is next used.
        let last = positions.count - 1
        positions[top] = positions[last]
        previous[top] = previous[last]
        velocities[top] = velocities[last]
        positions.removeLast()
        previous.removeLast()
        velocities.removeLast()
        particleCell.removeLast()
        cellEntries.removeLast()
    }

    // MARK: Stepping

    /// Advances the simulation to wall-clock `date`, running fixed substeps.
    func advance(to date: Date) {
        let now = date.timeIntervalSinceReferenceDate
        guard let last = lastTimestamp else {
            lastTimestamp = now
            return
        }
        lastTimestamp = now
        let elapsed = now - last
        guard elapsed > 0, isConfigured else { return }
        accumulator += min(elapsed, 1.0 / 30)
        let dt = 1 / stepsPerSecond
        var steps = 0
        while accumulator >= dt, steps < 6 {
            substep()
            accumulator -= dt
            steps += 1
        }
        if steps == 6 { accumulator = 0 }
    }

    /// Runs `count` substeps immediately. Useful for tests and warming up.
    func run(steps count: Int) {
        for _ in 0..<count { substep() }
    }

    private func substep() {
        stepCount += 1
        time += 1 / stepsPerSecond
        updateFillLevel()
        let n = positions.count

        // External forces.
        let acceleration = gravityDirection * gravityStrength + externalAcceleration
        let maxSpeed = h * 0.4
        for i in 0..<n {
            velocities[i] = clampLength(velocities[i] + acceleration, maxSpeed)
        }

        updateSpoon()
        var stirrers: [Stirrer] = []
        if let finger { stirrers.append(finger) }
        if let spoon { stirrers.append(spoon) }

        buildGrid()
        for stirrer in stirrers { drag(with: stirrer) }
        applyViscosity()

        // Predict positions.
        for i in 0..<n {
            previous[i] = positions[i]
            positions[i] += velocities[i]
        }

        buildGrid()
        relaxDensity()
        for stirrer in stirrers { pushParticles(outOf: stirrer.position, radius: stirrer.radius) }
        updateBubbles()
        if isBoiling || time < fizzUntil { boil() }

        let pad = spacing * 0.45
        for i in 0..<n {
            positions[i] = vessel.constrain(positions[i], padding: pad)
            velocities[i] = positions[i] - previous[i]
        }

        updatePops()
        if var stirrer = finger {
            // A finger held still stops dragging the liquid along.
            stirrer.velocity *= 0.92
            finger = stirrer
        }
        updateQuietSteps()
    }

    /// Counts how long the liquid has been nearly still; any change of gravity starts the count again.
    private func updateQuietSteps() {
        guard gravityDirection == lastGravity, !positions.isEmpty else {
            lastGravity = gravityDirection
            quietSteps = positions.isEmpty ? Self.stepsToSettle : 0
            return
        }
        var sum: Float = 0
        for v in velocities { sum += simd_length_squared(v) }
        let rms = (sum / Float(velocities.count)).squareRoot()
        quietSteps = rms < Self.restSpeed * spacing ? quietSteps + 1 : 0
    }

    // MARK: Neighbor grid

    @inline(__always)
    private func cell(of p: Vec2) -> (Int, Int) {
        let local = (p - gridOrigin) / h
        let x = min(max(Int(local.x), 0), gridColumns - 1)
        let y = min(max(Int(local.y), 0), gridRows - 1)
        return (x, y)
    }

    private func buildGrid() {
        let n = positions.count
        let cellCount = gridColumns * gridRows
        positions.withUnsafeBufferPointer { pos in
        cellStart.withUnsafeMutableBufferPointer { start in
        cellEntries.withUnsafeMutableBufferPointer { entries in
        particleCell.withUnsafeMutableBufferPointer { cells in
            for c in 0...cellCount { start[c] = 0 }
            for i in 0..<n {
                let (x, y) = cell(of: pos[i])
                let c = y * gridColumns + x
                cells[i] = Int32(c)
                start[c + 1] += 1
            }
            for c in 0..<cellCount { start[c + 1] += start[c] }
            // Fill using start[c] as a cursor, then shift back.
            for i in 0..<n {
                let c = Int(cells[i])
                entries[Int(start[c])] = Int32(i)
                start[c] += 1
            }
            for c in stride(from: cellCount, to: 0, by: -1) { start[c] = start[c - 1] }
            start[0] = 0
        }}}}
    }

    /// Calls `body(index, offset, distance)` for each particle within `radius` of `point`.
    @inline(__always)
    private func forEachParticle(near point: Vec2, radius: Float, _ body: (Int, Vec2, Float) -> Void) {
        let reach = Int((radius / h).rounded(.up))
        let (cx, cy) = cell(of: point)
        let r2 = radius * radius
        for gy in max(cy - reach, 0)...min(cy + reach, gridRows - 1) {
            for gx in max(cx - reach, 0)...min(cx + reach, gridColumns - 1) {
                let c = gy * gridColumns + gx
                for k in Int(cellStart[c])..<Int(cellStart[c + 1]) {
                    let j = Int(cellEntries[k])
                    let offset = positions[j] - point
                    let d2 = simd_length_squared(offset)
                    if d2 < r2 { body(j, offset, d2.squareRoot()) }
                }
            }
        }
    }

    private func fluidCount(near point: Vec2, radius: Float) -> Int {
        var count = 0
        forEachParticle(near: point, radius: radius) { _, _, _ in count += 1 }
        return count
    }

    // MARK: Fluid dynamics

    private func applyViscosity() {
        let n = positions.count
        let h = self.h, h2 = h * h, invH = 1 / h
        let sigma = linearViscosity, beta = quadraticViscosity
        let columns = gridColumns, rows = gridRows
        positions.withUnsafeBufferPointer { pos in
        velocities.withUnsafeMutableBufferPointer { vel in
        cellStart.withUnsafeBufferPointer { start in
        cellEntries.withUnsafeBufferPointer { entries in
            for i in 0..<n {
                let pi = pos[i]
                let (cx, cy) = cell(of: pi)
                for gy in max(cy - 1, 0)...min(cy + 1, rows - 1) {
                    for gx in max(cx - 1, 0)...min(cx + 1, columns - 1) {
                        let c = gy * columns + gx
                        for k in Int(start[c])..<Int(start[c + 1]) {
                            let j = Int(entries[k])
                            if j <= i { continue }
                            let offset = pos[j] - pi
                            let d2 = simd_length_squared(offset)
                            if d2 >= h2 || d2 < 1e-6 { continue }
                            let d = d2.squareRoot()
                            let dir = offset / d
                            let u = simd_dot(vel[i] - vel[j], dir)
                            if u <= 0 { continue }
                            let impulse = dir * ((1 - d * invH) * (sigma * u + beta * u * u) * 0.5)
                            vel[i] -= impulse
                            vel[j] += impulse
                        }
                    }
                }
            }
        }}}}
    }

    private func relaxDensity() {
        let n = positions.count
        let h = self.h, h2 = h * h, invH = 1 / h
        let k = stiffness, kNear = nearStiffness, rho0 = restDensity
        let columns = gridColumns, rows = gridRows
        let neighborCapacity = neighborIndex.count
        positions.withUnsafeMutableBufferPointer { pos in
        cellStart.withUnsafeBufferPointer { start in
        cellEntries.withUnsafeBufferPointer { entries in
        neighborIndex.withUnsafeMutableBufferPointer { nIndex in
        neighborWeight.withUnsafeMutableBufferPointer { nWeight in
        neighborDirection.withUnsafeMutableBufferPointer { nDir in
            for i in 0..<n {
                let pi = pos[i]
                let (cx, cy) = cell(of: pi)
                var rho: Float = 0
                var rhoNear: Float = 0
                var count = 0
                for gy in max(cy - 1, 0)...min(cy + 1, rows - 1) {
                    for gx in max(cx - 1, 0)...min(cx + 1, columns - 1) {
                        let c = gy * columns + gx
                        for e in Int(start[c])..<Int(start[c + 1]) {
                            let j = Int(entries[e])
                            if j == i { continue }
                            let offset = pos[j] - pi
                            let d2 = simd_length_squared(offset)
                            if d2 >= h2 || d2 < 1e-8 || count == neighborCapacity { continue }
                            let d = d2.squareRoot()
                            let w = 1 - d * invH
                            rho += w * w
                            rhoNear += w * w * w
                            nIndex[count] = Int32(j)
                            nWeight[count] = w
                            nDir[count] = offset / d
                            count += 1
                        }
                    }
                }
                let pressure = k * (rho - rho0)
                let nearPressure = kNear * rhoNear
                var displacement = Vec2.zero
                for m in 0..<count {
                    let w = nWeight[m]
                    let push = nDir[m] * ((pressure * w + nearPressure * w * w) * 0.5)
                    pos[Int(nIndex[m])] += push
                    displacement -= push
                }
                pos[i] += displacement
            }
        }}}}}}
    }

    // MARK: Stirring

    private func updateSpoon() {
        let elapsed = time - swirlStart
        guard elapsed >= 0, elapsed < swirlDuration else {
            spoon = nil
            return
        }
        // Ease in and out so the spoon enters and leaves gently.
        let progress = Float(elapsed / swirlDuration)
        let envelope = min(1, progress * 6) * min(1, (1 - progress) * 6)
        let angularSpeed: Float = 2 * .pi * 1.1     // radians per second
        let angle = angularSpeed * Float(elapsed)
        let radius = swirlRadius * (0.6 + 0.4 * envelope)
        let offset = Vec2(cos(angle), sin(angle)) * radius
        let tangent = Vec2(-sin(angle), cos(angle)) * radius * angularSpeed * stepDuration
        spoon = Stirrer(position: swirlCenter + offset,
                        velocity: clampLength(tangent * envelope, h * 0.45),
                        radius: isSpoonVisible ? spacing * 1.5 * envelope : 0)
    }

    /// Pulls nearby particle velocities toward the stirrer's velocity.
    private func drag(with stirrer: Stirrer) {
        let reach = max(stirrer.radius, spacing) * 3.2
        forEachParticle(near: stirrer.position, radius: reach) { j, _, d in
            let w = 1 - d / reach
            velocities[j] += (stirrer.velocity - velocities[j]) * (0.22 * w)
        }
    }

    private func pushParticles(outOf center: Vec2, radius: Float) {
        guard radius > 0.5 else { return }
        let limit = radius + spacing * 0.45
        forEachParticle(near: center, radius: limit) { j, offset, d in
            let dir = d > 1e-4 ? offset / d : Vec2(0, -1)
            positions[j] = center + dir * limit
        }
    }

    // MARK: Bubbles

    private var upDirection: Vec2 { -gravityDirection }

    private func spawnBubble(at point: Vec2, size: Float) {
        guard bubbles.count < maxBubbles else { return }
        let target = spacing * 0.55 * size
        bubbles.append(Bubble(position: vessel.constrain(point, padding: target + 1),
                              velocity: .zero,
                              radius: target * 0.35,
                              targetRadius: target,
                              phase: .random(in: 0...(2 * .pi)),
                              age: 0))
    }

    private func boil() {
        let perStep = 16 / Float(stepsPerSecond)
        guard Float.random(in: 0...1) < perStep else { return }
        let point = vessel.floorPoint(down: gravityDirection,
                                      across: .random(in: -1...1),
                                      padding: spacing * 1.2)
        guard fluidCount(near: point, radius: h) >= 6 else { return }
        spawnBubble(at: point, size: .random(in: 0.5...1.4))
    }

    private func updateBubbles() {
        guard !bubbles.isEmpty else { return }
        let up = upDirection
        let side = Vec2(-up.y, up.x)
        let dt = stepDuration
        var i = 0
        while i < bubbles.count {
            var b = bubbles[i]
            b.age += dt
            b.radius += (b.targetRadius - b.radius) * 0.03
            b.phase += 0.09

            // Look at the liquid around the bubble.
            let reach = b.radius + h
            var above = 0, below = 0, total = 0
            var flow = Vec2.zero
            let band = b.radius * 0.3
            forEachParticle(near: b.position, radius: reach) { j, offset, _ in
                total += 1
                flow += velocities[j]
                let height = simd_dot(offset, up)
                if height > band { above += 1 } else if height < -band { below += 1 }
            }

            // Pop once it breaks the surface or ends up out of the liquid.
            let surfaced = Float(above) < Float(below) * 0.18
            if b.age > 0.12, total < 5 || surfaced {
                pop(b)
                bubbles.remove(at: i)
                continue
            }

            if total > 0 {
                b.velocity = b.velocity * 0.9 + (flow / Float(total)) * 0.1
            }
            b.velocity += up * (0.03 + 0.004 * b.radius)
            b.velocity += side * (sin(b.phase) * 0.025)
            b.velocity = clampLength(b.velocity, h * 0.3)
            b.position = vessel.constrain(b.position + b.velocity, padding: b.radius + 1)

            pushParticles(outOf: b.position, radius: b.radius)
            bubbles[i] = b
            i += 1
        }
        mergeBubbles()
    }

    private func mergeBubbles() {
        var a = 0
        while a < bubbles.count {
            var b = a + 1
            while b < bubbles.count {
                let first = bubbles[a], second = bubbles[b]
                if simd_distance(first.position, second.position) < (first.radius + second.radius) * 0.85 {
                    let areaA = first.radius * first.radius
                    let areaB = second.radius * second.radius
                    var merged = first
                    merged.position = (first.position * areaA + second.position * areaB) / (areaA + areaB)
                    merged.velocity = (first.velocity * areaA + second.velocity * areaB) / (areaA + areaB)
                    merged.radius = (areaA + areaB).squareRoot()
                    merged.targetRadius = min((first.targetRadius * first.targetRadius
                                               + second.targetRadius * second.targetRadius).squareRoot(),
                                              spacing * 2.2)
                    bubbles[a] = merged
                    bubbles.remove(at: b)
                } else {
                    b += 1
                }
            }
            a += 1
        }
    }

    /// Splashes the particles around a bursting bubble up and out.
    private func pop(_ bubble: Bubble) {
        pops.append(Pop(position: bubble.position, radius: bubble.radius, age: 0))
        let up = upDirection
        let reach = bubble.radius * 2.2 + spacing * 1.5
        let strength = min(bubble.radius / spacing, 1.6) * 1.1
        forEachParticle(near: bubble.position, radius: reach) { j, offset, d in
            let w = 1 - d / reach
            let outward = d > 1e-4 ? offset / d : up
            previous[j] -= (up * 0.8 + outward * 0.45) * (strength * w)
        }
    }

    private func updatePops() {
        let dt = stepDuration
        for i in pops.indices { pops[i].age += dt }
        pops.removeAll { $0.age > 0.45 }
    }

    // MARK: Helpers

    private func liquidBounds() -> (min: Vec2, max: Vec2)? {
        guard var lo = positions.first else { return nil }
        var hi = lo
        for p in positions {
            lo = simd_min(lo, p)
            hi = simd_max(hi, p)
        }
        return (lo, hi)
    }
}
