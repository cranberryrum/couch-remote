import CoreMotion
import RemoteKit
import SwiftUI
import UIKit

/// The setting that swaps the glass trackpad for the air pad (off by default).
enum AirMouseSetting {
    static let key = "airMouse"
}

/// Points the Mac's pointer by moving the phone. Hold a finger on the glass and turn the phone:
/// turning left or right moves the pointer sideways, tilting it up or down moves it up or down.
/// Let go and the pointer stays put. A quick tap clicks; a two-finger tap right-clicks.
struct AirPadView: UIViewRepresentable {
    let client: RemoteClient
    /// Pointing started (true) or stopped (false).
    var onPointing: (Bool) -> Void = { _ in }

    func makeUIView(context: Context) -> AirPadUIView {
        let view = AirPadUIView()
        view.send = { [client] message in client.send(message) }
        view.onPointing = onPointing
        return view
    }

    func updateUIView(_ view: AirPadUIView, context: Context) {
        view.onPointing = onPointing
    }

    static func dismantleUIView(_ view: AirPadUIView, coordinator: ()) {
        view.stopPointing()
    }
}

final class AirPadUIView: UIView {
    var send: (Message) -> Void = { _ in }
    var onPointing: (Bool) -> Void = { _ in }

    // Mac points per radian of turn at slow speeds; faster turns go further (like a mouse).
    private static let gain: Double = 1100
    private static let acceleration: Double = 0.6
    /// Hand tremor below this (rad/s) is ignored, so a held pointer doesn't wander.
    private static let deadZone: Double = 0.025
    /// A touch shorter than this, without pointing, is a tap.
    private static let holdDelay: TimeInterval = 0.16
    private static let updateInterval: TimeInterval = 1.0 / 90

    private let motion = CMMotionManager()
    // Its own feel, unlike the trackpad's light taps: a firm lock-on, notches as the pointer
    // travels, a soft let-go, and a crisp click.
    private let lockOn = UIImpactFeedbackGenerator(style: .rigid)
    private let notch = UIImpactFeedbackGenerator(style: .light)
    private let letGo = UIImpactFeedbackGenerator(style: .soft)
    private let clickHaptic = UIImpactFeedbackGenerator(style: .rigid)
    /// Mac points of travel between notches.
    private static let notchSpacing: Double = 90
    private var travel: Double = 0
    private var lastNotch: TimeInterval = 0
    private var holdTimer: Timer?
    private var touchStart: TimeInterval = 0
    private var maxTouches = 0
    private var isPointing = false
    private var smoothed = CGVector.zero
    private var remainder = CGVector.zero
    private var lastTap: (time: TimeInterval, count: Int)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityLabel = "Air mouse"
        accessibilityHint = "Touch and hold, then move the phone to move the pointer. Tap to click."
        accessibilityTraits = .allowsDirectInteraction
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let count = fingersDown(event)
        if maxTouches == 0 {
            touchStart = touches.first?.timestamp ?? CACurrentMediaTime()
            lockOn.prepare()
            clickHaptic.prepare()
            holdTimer = Timer.scheduledTimer(withTimeInterval: Self.holdDelay, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.startPointing() }
            }
        }
        maxTouches = max(maxTouches, count)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(event, cancelled: false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(event, cancelled: true)
    }

    /// Fingers on the glass. `allTouches` would also count ones holding a key elsewhere.
    private func fingersDown(_ event: UIEvent?) -> Int {
        event?.touches(for: self)?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? 0
    }

    private func finish(_ event: UIEvent?, cancelled: Bool) {
        guard fingersDown(event) == 0 else { return }
        holdTimer?.invalidate()
        holdTimer = nil
        if !isPointing, !cancelled { tap(at: CACurrentMediaTime()) }
        stopPointing()
        maxTouches = 0
    }

    private func tap(at time: TimeInterval) {
        switch maxTouches {
        case 1:
            var count = 1
            if let last = lastTap, time - last.time < Tuning.doubleTapInterval { count = min(last.count + 1, 3) }
            lastTap = (time, count)
            send(.click(.left, count: UInt8(count)))
            clickHaptic.impactOccurred(intensity: 0.9)
        case 2:
            lastTap = nil
            send(.click(.right, count: 1))
            clickHaptic.impactOccurred(intensity: 0.9)
        default:
            break
        }
    }

    // MARK: Motion

    private func startPointing() {
        // Two fingers held is a right click in the making, not pointing.
        guard maxTouches == 1, motion.isDeviceMotionAvailable, !isPointing else { return }
        isPointing = true
        lastTap = nil
        smoothed = .zero
        remainder = .zero
        travel = 0
        lockOn.impactOccurred(intensity: 1)
        notch.prepare()
        letGo.prepare()
        onPointing(true)
        motion.deviceMotionUpdateInterval = Self.updateInterval
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            MainActor.assumeIsolated { self?.moved(data) }
        }
    }

    func stopPointing() {
        holdTimer?.invalidate()
        holdTimer = nil
        guard isPointing else { return }
        isPointing = false
        motion.stopDeviceMotionUpdates()
        letGo.impactOccurred(intensity: 0.5)
        onPointing(false)
    }

    private func moved(_ data: CMDeviceMotion) {
        let rate = data.rotationRate
        let g = data.gravity
        // Turning about the real vertical (gravity), whichever way the phone is tilted; positive is
        // counterclockwise seen from above, which is "left".
        let gravityLength = max(sqrt(g.x * g.x + g.y * g.y + g.z * g.z), 0.0001)
        let yaw = -(rate.x * g.x + rate.y * g.y + rate.z * g.z) / gravityLength
        // Tilting the top of the screen up or down: turning about the screen's left-right axis, which
        // is the device's own only when it's held upright (an iPad can be held any way round).
        let pitch: Double = switch window?.windowScene?.effectiveGeometry.interfaceOrientation {
        case .landscapeLeft: rate.y
        case .landscapeRight: -rate.y
        case .portraitUpsideDown: -rate.x
        default: rate.x
        }

        let dx = -Self.shaped(yaw)
        let dy = -Self.shaped(pitch)
        // A little smoothing takes the edge off hand shake without adding noticeable lag.
        smoothed = CGVector(dx: smoothed.dx * 0.35 + dx * 0.65, dy: smoothed.dy * 0.35 + dy * 0.65)

        let seconds = Self.updateInterval
        remainder.dx += smoothed.dx * seconds
        remainder.dy += smoothed.dy * seconds
        let whole = CGVector(dx: remainder.dx.rounded(.towardZero), dy: remainder.dy.rounded(.towardZero))
        guard whole != .zero else { return }
        remainder.dx -= whole.dx
        remainder.dy -= whole.dy
        send(.move(dx: Float(whole.dx), dy: Float(whole.dy)))
        tickIfTravelled(hypot(whole.dx, whole.dy), at: data.timestamp)
    }

    /// A faint notch every so often as the pointer travels, like a scroll wheel. Capped so a fast
    /// sweep doesn't turn into a buzz.
    private func tickIfTravelled(_ distance: Double, at time: TimeInterval) {
        travel += distance
        guard travel >= Self.notchSpacing else { return }
        travel = 0
        guard time - lastNotch > 0.045 else { return }
        lastNotch = time
        notch.impactOccurred(intensity: 0.3)
        notch.prepare()
    }

    /// Radians per second to Mac points per second: nothing inside the dead zone, then faster
    /// turns travel further per radian.
    private static func shaped(_ rate: Double) -> Double {
        let magnitude = abs(rate) - deadZone
        guard magnitude > 0 else { return 0 }
        let speed = magnitude * gain * (1 + acceleration * magnitude)
        return rate < 0 ? -speed : speed
    }
}
