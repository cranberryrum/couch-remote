import RemoteKit
import SwiftUI
import UIKit

struct TrackpadView: UIViewRepresentable {
    let client: RemoteClient
    /// The colour of the fading line a finger leaves on the glass.
    var traceColor: UIColor

    func makeUIView(context: Context) -> TrackpadUIView {
        let view = TrackpadUIView()
        view.send = { [client] message in client.send(message) }
        view.used = { [client] gesture in client.usage?.used(gesture, .gesture) }
        view.trace.color = traceColor
        return view
    }

    func updateUIView(_ uiView: TrackpadUIView, context: Context) {
        uiView.trace.color = traceColor
    }
}

/// Draws where fingers have been: a fine line that tapers to nothing at its tail, with a soft glow
/// around it, so it blurs away behind the finger in under half a second. A faint light sits under
/// the fingertip. It only redraws while a trail is visible, and never takes touches.
final class TouchTraceView: UIView {
    var color = UIColor.red { didSet { setNeedsDisplay() } }

    private struct Sample { let point: CGPoint; let time: CFTimeInterval }
    private var trails: [ObjectIdentifier: [Sample]] = [:]
    private var down: Set<ObjectIdentifier> = []
    private var link: CADisplayLink?
    private static let lifetime: CFTimeInterval = 0.42
    private static let maxWidth: CGFloat = 2.6

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func add(_ point: CGPoint, for touch: UITouch) {
        let id = ObjectIdentifier(touch)
        down.insert(id)
        trails[id, default: []].append(Sample(point: point, time: CACurrentMediaTime()))
        startLink()
    }

    func lift(_ touch: UITouch) {
        down.remove(ObjectIdentifier(touch))
    }

    private func startLink() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(step))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func step() {
        let now = CACurrentMediaTime()
        for key in trails.keys {
            trails[key]?.removeAll { now - $0.time > Self.lifetime }
            if trails[key]?.isEmpty == true, !down.contains(key) { trails[key] = nil }
        }
        setNeedsDisplay()
        if trails.isEmpty && down.isEmpty {
            link?.invalidate()
            link = nil
        }
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let now = CACurrentMediaTime()
        for (id, samples) in trails {
            if samples.count > 1, let ribbon = Self.ribbon(samples, now: now) {
                // The glow, then the crisp core on top.
                context.saveGState()
                context.setShadow(offset: .zero, blur: 12, color: color.withAlphaComponent(0.9).cgColor)
                context.setFillColor(color.withAlphaComponent(0.55).cgColor)
                context.addPath(ribbon)
                context.fillPath()
                context.restoreGState()
                context.setFillColor(color.withAlphaComponent(0.95).cgColor)
                context.addPath(ribbon)
                context.fillPath()
            }
            if down.contains(id), let last = samples.last {
                let colors = [color.withAlphaComponent(0.22).cgColor, color.withAlphaComponent(0).cgColor] as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                    context.drawRadialGradient(gradient, startCenter: last.point, startRadius: 0, endCenter: last.point, endRadius: 22, options: [])
                }
            }
        }
    }

    /// A filled outline around the smoothed path, widest at the finger and tapering to a point at the
    /// tail, with curves through the midpoints so it never shows joints.
    private static func ribbon(_ samples: [Sample], now: CFTimeInterval) -> CGPath? {
        let n = samples.count
        // Light smoothing: each point is a weighted average of itself and its neighbours.
        let points: [CGPoint] = samples.indices.map { i in
            let a = samples[max(0, i - 1)].point, p = samples[i].point, b = samples[min(n - 1, i + 1)].point
            return CGPoint(x: (a.x + 2 * p.x + b.x) / 4, y: (a.y + 2 * p.y + b.y) / 4)
        }
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0..<n {
            let a = points[max(0, i - 1)], b = points[min(n - 1, i + 1)]
            var nx = -(b.y - a.y), ny = b.x - a.x
            let length = max(hypot(nx, ny), 0.0001)
            nx /= length; ny /= length
            let life = max(0, 1 - (now - samples[i].time) / lifetime)
            let eased = life * life * (3 - 2 * life)
            let taper = pow(CGFloat(i) / CGFloat(max(1, n - 1)), 0.6)
            let w = maxWidth * CGFloat(eased) * taper
            left.append(CGPoint(x: points[i].x + nx * w, y: points[i].y + ny * w))
            right.append(CGPoint(x: points[i].x - nx * w, y: points[i].y - ny * w))
        }
        let path = CGMutablePath()
        path.move(to: left[0])
        for i in 1..<max(1, n - 1) {
            path.addQuadCurve(to: mid(left[i], left[i + 1]), control: left[i])
        }
        path.addLine(to: left[n - 1])
        path.addLine(to: right[n - 1])
        for i in stride(from: n - 2, to: 0, by: -1) {
            path.addQuadCurve(to: mid(right[i], right[i - 1]), control: right[i])
        }
        path.addLine(to: right[0])
        path.closeSubpath()
        return path
    }

    private static func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }
}

/// Raw multi-touch surface. A "session" runs from first finger down to last finger up.
///
/// - 1 finger drags the cursor (deltas coalesced and sent once per display frame).
/// - 2 fingers scroll (with synthesized momentum); a quick still 2-finger touch is a right click.
/// - A quick still 1-finger touch is a left click; repeated taps escalate the click count.
/// - Tap, then touch down again quickly and move: a drag (button held until lift-off).
/// - Two fingers moving apart / together: pinch, which zooms the page (⌘= / ⌘-) a step at a time.
/// - 3 fingers swipe like a Mac trackpad: up is Mission Control, down is App Exposé, and
///   left / right move between desktops and full-screen apps. One action per swipe.
/// - 4+ fingers are ignored.
final class TrackpadUIView: UIView {
    var send: (Message) -> Void = { _ in }
    /// Names a gesture for the usage events, where `send` only shows the keys it became.
    var used: (String) -> Void = { _ in }
    let trace = TouchTraceView()

    private enum Mode {
        case idle
        case pointer
        case scroll
        case pinch
        case swipe
        case spent // gesture finished (or unsupported); ignore until every finger lifts
    }

    private struct Momentum {
        var velocity: CGVector
        var hasBegun = false
    }

    private var mode = Mode.idle
    private var touchStarts: [UITouch: CGPoint] = [:]
    private var sessionStart: TimeInterval = 0
    private var maxTouches = 0
    private var maxTravel: CGFloat = 0

    // Pointer
    private var pointerEngaged = false
    private var heldBackPointer = CGVector.zero
    private var pendingMove = CGVector.zero
    private var lastPointerTimestamp: TimeInterval = 0

    // Scroll
    private var scrollCentroid: CGPoint?
    private var scrollBegan = false
    private var heldBackScroll = CGVector.zero
    private var pendingScroll = CGVector.zero
    private var nextScrollPhase = ScrollPhase.began
    private var scrollSamples: [(time: TimeInterval, delta: CGVector)] = []
    private var momentum: Momentum?

    // Taps
    private var lastTap: (time: TimeInterval, count: Int)?

    // Pinch (two-finger zoom). The classifier decides scroll vs. pinch before a scroll begins.
    private var classifier: TwoFingerClassifier?
    private var pinchSteps = StepAccumulator(stepSize: Double(Tuning.pinchStepDistance))
    private var pinchLastSpread: CGFloat = 0
    private let selectionHaptic = UISelectionFeedbackGenerator()

    // Three-finger swipe (Mission Control, App Exposé, desktops).
    private var swipe: ThreeFingerSwipe?
    private let swipeHaptic = UIImpactFeedbackGenerator(style: .medium)

    // Glide ticks: a faint haptic every `Tuning.glideTickDistance` points a finger travels.
    private var glideTravel: CGFloat = 0

    // Drag (tap-then-hold-and-move)
    private var dragCandidate = false
    private var isDragging = false

    private var displayLink: CADisplayLink?
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        trace.frame = bounds
        trace.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(trace)
        // While the link is still up: after it, there's nobody to tell.
        NotificationCenter.default.addObserver(
            self, selector: #selector(settle), name: UIApplication.willResignActiveNotification, object: nil
        )
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Ends whatever is under way on the Mac (a glide, a drag, a scroll) when the trackpad goes away.
    @objc private func settle() {
        stopMomentum()
        endDragIfNeeded()
        endScroll(at: 0, glides: false)
        pendingMove = .zero
        if mode != .idle { mode = .spent }
        if window == nil {
            touchStarts.removeAll()
            mode = .idle
        }
    }

    // MARK: Display link

    override func didMoveToWindow() {
        super.didMoveToWindow()
        displayLink?.invalidate()
        displayLink = nil
        guard window != nil else { return settle() }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        flushMove()
        flushScroll()
        stepMomentum(frameDuration: link.targetTimestamp - link.timestamp)

        if touchStarts.isEmpty && momentum == nil && pendingMove == .zero && pendingScroll == .zero {
            link.isPaused = true
        }
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        stopMomentum()
        displayLink?.isPaused = false

        if touchStarts.isEmpty {
            beginSession(at: touches.first?.timestamp ?? 0)
            haptic.prepare()
        }
        for touch in touches {
            touchStarts[touch] = touch.location(in: self)
            trace.add(touch.location(in: self), for: touch)
        }
        maxTouches = max(maxTouches, touchStarts.count)

        switch touchStarts.count {
        case 1:
            lastPointerTimestamp = touches.first?.timestamp ?? 0
        case 2:
            if mode == .pointer {
                if isDragging {
                    // A second finger lands mid-drag: let go and ignore the rest of the gesture.
                    endDrag()
                    mode = .spent
                } else {
                    mode = .scroll
                    let c = centroid()
                    scrollCentroid = c
                    let spread = fingerSpread()
                    pinchLastSpread = spread
                    pinchSteps.reset()
                    classifier = TwoFingerClassifier(
                        startDistance: Double(spread), startX: Double(c.x), startY: Double(c.y),
                        slop: Double(Tuning.tapSlop), pinchBias: Double(Tuning.pinchBias)
                    )
                    selectionHaptic.prepare()
                }
            }
        case 3 where !isDragging && [.pointer, .scroll, .pinch].contains(mode):
            // Fingers rarely land together, so a third finger can turn a fresh two-finger touch
            // into a swipe. Anything the first two already started is wrapped up first.
            if mode == .scroll { endScroll(at: touches.first?.timestamp ?? 0, glides: false) }
            heldBackScroll = .zero
            heldBackPointer = .zero
            pendingMove = .zero
            classifier = nil
            let c = centroid()
            swipe = ThreeFingerSwipe(startX: Double(c.x), startY: Double(c.y), distance: Double(Tuning.swipeDistance))
            swipeHaptic.prepare()
            mode = .swipe
        default:
            endDragIfNeeded()
            if mode == .scroll { endScroll(at: touches.first?.timestamp ?? 0, glides: false) }
            mode = .spent
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            for sample in event?.coalescedTouches(for: touch) ?? [touch] {
                trace.add(sample.location(in: self), for: touch)
            }
        }
        for touch in touches {
            guard let start = touchStarts[touch] else { continue }
            let p = touch.location(in: self)
            maxTravel = max(maxTravel, hypot(p.x - start.x, p.y - start.y))
        }
        if mode == .pointer || mode == .scroll, let touch = touches.first, touchStarts[touch] != nil {
            let p = touch.location(in: self), q = touch.previousLocation(in: self)
            glideTravel += hypot(p.x - q.x, p.y - q.y)
            if glideTravel >= Tuning.glideTickDistance {
                glideTravel = 0
                Haptics.glideTick()
            }
        }

        switch mode {
        case .pointer:
            guard let touch = touches.first, touchStarts[touch] != nil else { return }
            let p = touch.location(in: self)
            let q = touch.previousLocation(in: self)
            let delta = CGVector(dx: p.x - q.x, dy: p.y - q.y)
            let dt = touch.timestamp - lastPointerTimestamp
            lastPointerTimestamp = touch.timestamp

            if pointerEngaged {
                add(accelerated(delta, dt: dt), to: &pendingMove)
            } else {
                add(delta, to: &heldBackPointer)
                if maxTravel > Tuning.tapSlop {
                    pointerEngaged = true
                    if dragCandidate && maxTouches == 1 { beginDrag() }
                    // It built up since the touch began, not in this one frame: timing it by the frame
                    // would make a slow start look fast, and the pointer hop.
                    add(accelerated(heldBackPointer, dt: touch.timestamp - sessionStart), to: &pendingMove)
                    heldBackPointer = .zero
                }
            }
        case .scroll:
            guard touchStarts.count == 2, let previous = scrollCentroid else { return }
            let c = centroid()
            scrollCentroid = c
            if !scrollBegan, var classifier {
                let intent = classifier.update(distance: Double(fingerSpread()), centroidX: Double(c.x), centroidY: Double(c.y))
                self.classifier = classifier
                if intent == .pinch {
                    heldBackScroll = .zero
                    mode = .pinch
                    updatePinch()
                    return
                }
            }
            let delta = CGVector(
                dx: (c.x - previous.x) * Tuning.scrollGain,
                dy: (c.y - previous.y) * Tuning.scrollGain
            )
            if scrollBegan {
                add(delta, to: &pendingScroll)
                scrollSamples.append((touches.first?.timestamp ?? 0, delta))
                if scrollSamples.count > 30 { scrollSamples.removeFirst(scrollSamples.count - 30) }
            } else {
                add(delta, to: &heldBackScroll)
                // A scroll starts once the fingers have moved *and* the classifier says "scroll".
                if maxTravel > Tuning.tapSlop, classifier?.intent != .undecided {
                    scrollBegan = true
                    add(heldBackScroll, to: &pendingScroll)
                    heldBackScroll = .zero
                }
            }
        case .pinch:
            guard touchStarts.count == 2 else { return }
            updatePinch()
        case .swipe:
            guard touchStarts.count == 3, var swipe else { return }
            let c = centroid()
            let direction = swipe.update(centroidX: Double(c.x), centroidY: Double(c.y))
            self.swipe = swipe
            if let direction { perform(direction) }
        case .idle, .spent:
            break
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(touches, cancelled: false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(touches, cancelled: true)
    }

    private func finish(_ touches: Set<UITouch>, cancelled: Bool) {
        let endTime = touches.map(\.timestamp).max() ?? sessionStart
        for touch in touches {
            touchStarts[touch] = nil
            trace.lift(touch)
        }

        if mode == .scroll && touchStarts.count < 2 {
            endScroll(at: endTime, glides: !cancelled)
            mode = .spent
        }
        if mode == .pinch && touchStarts.count < 2 {
            mode = .spent
        }
        if mode == .swipe && touchStarts.count < 3 {
            swipe = nil
            mode = .spent
        }
        if touchStarts.isEmpty {
            endDragIfNeeded()
            if !cancelled { evaluateTap(endTime: endTime) }
            mode = .idle
        }
    }

    // MARK: Session

    private func beginSession(at time: TimeInterval) {
        mode = .pointer
        glideTravel = 0
        sessionStart = time
        maxTouches = 0
        maxTravel = 0
        pointerEngaged = false
        heldBackPointer = .zero
        // Touching down again soon after a tap arms a drag (it fires once the finger moves).
        dragCandidate = lastTap.map { time - $0.time < Tuning.doubleTapInterval } ?? false
        isDragging = false
        scrollBegan = false
        heldBackScroll = .zero
        scrollCentroid = nil
        scrollSamples.removeAll()
        nextScrollPhase = .began
    }

    private func centroid() -> CGPoint {
        let points = touchStarts.keys.map { $0.location(in: self) }
        guard !points.isEmpty else { return .zero }
        let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        return CGPoint(x: sum.x / CGFloat(points.count), y: sum.y / CGFloat(points.count))
    }

    private func add(_ delta: CGVector, to total: inout CGVector) {
        total.dx += delta.dx
        total.dy += delta.dy
    }

    // MARK: Pinch

    /// Distance between the two fingers.
    private func fingerSpread() -> CGFloat {
        let points = touchStarts.keys.map { $0.location(in: self) }
        guard points.count == 2 else { return pinchLastSpread }
        return hypot(points[0].x - points[1].x, points[0].y - points[1].y)
    }

    /// Fingers apart zoom in (⌘=), together zoom out (⌘-), one step per `Tuning.pinchStepDistance`.
    private func updatePinch() {
        let spread = fingerSpread()
        let steps = pinchSteps.add(Double(spread - pinchLastSpread))
        pinchLastSpread = spread
        guard steps != 0 else { return }
        used("pinch")
        for _ in 0..<abs(steps) {
            send(.key(steps > 0 ? .equal : .minus, modifiers: .command))
        }
        selectionHaptic.selectionChanged()
    }

    // MARK: Three-finger swipe

    /// The same shortcuts macOS gives the trackpad swipes. Fingers moving left bring in the
    /// desktop on the right, as on a Mac trackpad.
    private func perform(_ direction: ThreeFingerSwipe.Direction) {
        let key: KeyCode = switch direction {
        case .up: .arrowUp
        case .down: .arrowDown
        case .left: .arrowRight
        case .right: .arrowLeft
        }
        send(.key(key, modifiers: .control))
        used("three_finger_swipe")
        swipeHaptic.impactOccurred()
    }

    // MARK: Pointer

    private func flushMove() {
        guard pendingMove != .zero else { return }
        send(.move(dx: Float(pendingMove.dx), dy: Float(pendingMove.dy)))
        pendingMove = .zero
    }

    private func beginDrag() {
        isDragging = true
        lastTap = nil // this touch is a drag, not the second half of a double-click
        send(.button(.left, .down))
        haptic.impactOccurred()
    }

    /// Releases the button after the last queued motion, so the drop lands where the finger was.
    private func endDrag() {
        flushMove()
        send(.button(.left, .up))
        isDragging = false
    }

    private func endDragIfNeeded() {
        if isDragging { endDrag() }
    }

    private func accelerated(_ delta: CGVector, dt: TimeInterval) -> CGVector {
        let seconds = max(dt, 1.0 / 240)
        let speed = hypot(delta.dx, delta.dy) / seconds
        let gain = min(Tuning.maxPointerGain, Tuning.pointerSensitivity * (1 + Tuning.pointerAcceleration * speed))
        return CGVector(dx: delta.dx * gain, dy: delta.dy * gain)
    }

    // MARK: Taps

    private func evaluateTap(endTime: TimeInterval) {
        let isTap = endTime - sessionStart < Tuning.tapMaxDuration
            && maxTravel <= Tuning.tapSlop
            && !scrollBegan
        guard isTap else { return }

        switch maxTouches {
        case 1:
            var count = 1
            if let last = lastTap, endTime - last.time < Tuning.doubleTapInterval {
                count = min(last.count + 1, 3)
            }
            lastTap = (endTime, count)
            send(.click(.left, count: UInt8(count)))
            haptic.impactOccurred()
        case 2:
            lastTap = nil
            send(.click(.right, count: 1))
            haptic.impactOccurred()
        default:
            break
        }
    }

    // MARK: Scroll + momentum

    private func flushScroll() {
        guard pendingScroll != .zero else { return }
        send(.scroll(dx: Float(pendingScroll.dx), dy: Float(pendingScroll.dy), phase: nextScrollPhase))
        nextScrollPhase = .changed
        pendingScroll = .zero
    }

    /// `glides`: false when another gesture takes over, so the page doesn't run on under it.
    private func endScroll(at time: TimeInterval, glides: Bool) {
        guard scrollBegan else { return }
        flushScroll()
        send(.scroll(dx: 0, dy: 0, phase: .ended))
        scrollBegan = false

        // Release velocity over the last 100 ms of finger motion.
        let window: TimeInterval = 0.1
        guard glides else { return scrollSamples.removeAll() }
        var sum = CGVector.zero
        for sample in scrollSamples where time - sample.time <= window { add(sample.delta, to: &sum) }
        scrollSamples.removeAll()
        let velocity = CGVector(dx: sum.dx / window, dy: sum.dy / window)
        if hypot(velocity.dx, velocity.dy) >= Tuning.momentumStartSpeed {
            momentum = Momentum(velocity: velocity)
            displayLink?.isPaused = false
        }
    }

    private func stepMomentum(frameDuration: TimeInterval) {
        guard var m = momentum else { return }
        let dt = max(frameDuration, 1.0 / 240)
        if hypot(m.velocity.dx, m.velocity.dy) < Tuning.momentumStopSpeed {
            send(.scroll(dx: 0, dy: 0, phase: .momentumEnded))
            momentum = nil
            return
        }
        send(.scroll(
            dx: Float(m.velocity.dx * dt),
            dy: Float(m.velocity.dy * dt),
            phase: m.hasBegun ? .momentumChanged : .momentumBegan
        ))
        m.hasBegun = true
        let decay = exp(-Tuning.momentumDecay * dt)
        m.velocity = CGVector(dx: m.velocity.dx * decay, dy: m.velocity.dy * decay)
        momentum = m
    }

    private func stopMomentum() {
        guard let m = momentum else { return }
        if m.hasBegun { send(.scroll(dx: 0, dy: 0, phase: .momentumEnded)) }
        momentum = nil
    }
}
