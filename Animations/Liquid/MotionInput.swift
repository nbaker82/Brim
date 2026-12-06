//
//  MotionInput.swift
//  Animations
//

import CoreMotion
import UIKit
import simd

/// Works out which way is "down" on screen so the liquid pours toward the ground.
///
/// Two sources:
/// - Device orientation (portrait, landscape, upside down). Always on, and works in the
///   Simulator via Device > Rotate.
/// - The motion sensors: smooth, continuous tilt plus shake. Real devices only; preferred when present.
final class MotionInput {
    private let manager = CMMotionManager()
    private var lastTiltDown: Vec2 = [0, 1]
    private var lastOrientationDown: Vec2 = [0, 1]

    func startTilt() {
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60
        manager.startDeviceMotionUpdates()
    }

    func stopTilt() {
        UIDevice.current.endGeneratingDeviceOrientationNotifications()
        manager.stopDeviceMotionUpdates()
    }

    /// "Down" in screen space (y grows downward) from how the device is being held.
    /// Face up or face down keeps the last known direction.
    func orientationDown() -> Vec2 {
        let deviceDown: Vec2? = switch UIDevice.current.orientation {
        case .portrait: [0, 1]
        case .portraitUpsideDown: [0, -1]
        case .landscapeLeft: [-1, 0]    // Top of the device turned to the left.
        case .landscapeRight: [1, 0]    // Top of the device turned to the right.
        default: nil
        }
        if let deviceDown {
            lastOrientationDown = toInterface(deviceDown)
        }
        return lastOrientationDown
    }

    /// Down direction from the motion sensors and shake acceleration in g, both in screen space.
    func readTilt() -> (down: Vec2, shake: Vec2)? {
        guard let motion = manager.deviceMotion else { return nil }
        let gravity = Vec2(Float(motion.gravity.x), Float(-motion.gravity.y))
        // Lying flat there is no clear "down" in the screen plane; keep the last one.
        if simd_length(gravity) > 0.2 {
            lastTiltDown = toInterface(simd_normalize(gravity))
        }
        let shake = Vec2(Float(motion.userAcceleration.x), Float(-motion.userAcceleration.y))
        return (lastTiltDown, toInterface(shake))
    }

    /// Converts a vector in the device's portrait axes into the axes of the on-screen interface,
    /// which differ when the interface itself has rotated (iPad).
    private func toInterface(_ v: Vec2) -> Vec2 {
        // The window the person is using; with two windows open on iPad, the other may be rotated differently.
        let scene = UIApplication.shared.connectedScenes
            .first { $0.activationState == .foregroundActive } as? UIWindowScene
        return switch scene?.effectiveGeometry.interfaceOrientation ?? .portrait {
        case .portraitUpsideDown: -v
        case .landscapeRight: Vec2(v.y, -v.x)
        case .landscapeLeft: Vec2(-v.y, v.x)
        default: v
        }
    }
}
