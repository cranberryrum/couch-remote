import AppKit
import OSLog
import RemoteKit

/// Makes the pointer easier to see from the couch: bigger while the phone is connected, and a
/// brief blow-up to find it. Uses the same live cursor scale as macOS's Accessibility pointer size
/// and "shake to locate" (a private SkyLight call, looked up at run time so a future macOS without
/// it just does nothing). The pointer never goes below the size set in Accessibility, and goes
/// back to it when the phone leaves, when the app quits, and at launch (in case we crashed).
final class PointerSize {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias SetScale = @convention(c) (Int32, Float) -> Int32

    private let connection: Int32?
    private let setScale: SetScale?
    /// What the phone asked for (1 = the Mac's own size).
    private var requested: Float = 1
    private var finding: Task<Void, Never>?
    private var quitObserver: NSObjectProtocol?
    private let log = Logger(subsystem: "com.adityakolte.couchremote.mac", category: "pointer")

    /// macOS's largest live scale.
    private static let maxScale: Float = 8

    init() {
        let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
        connection = dlsym(skyLight, "SLSMainConnectionID").map { unsafeBitCast($0, to: MainConnection.self)() }
        setScale = dlsym(skyLight, "SLSSetCursorScale").map { unsafeBitCast($0, to: SetScale.self) }
        if setScale == nil { log.error("Live pointer scaling isn't available on this macOS") }
        apply(Self.ownScale)
        quitObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reset() }
        }
    }

    func handle(_ command: PointerCommand) {
        switch command {
        case .size(let tenths):
            requested = Float(tenths) / 10
            if finding == nil { apply(base) }
        case .find:
            find()
        }
    }

    /// The phone went away: back to the Mac's own size.
    func reset() {
        finding?.cancel()
        finding = nil
        requested = 1
        apply(Self.ownScale)
    }

    /// The size set in System Settings › Accessibility › Display › Pointer size.
    private static var ownScale: Float {
        let value = CFPreferencesCopyAppValue("mouseDriverCursorSize" as CFString, "com.apple.universalaccess" as CFString)
        return min(max((value as? NSNumber)?.floatValue ?? 1, 1), maxScale)
    }

    private var base: Float { max(Self.ownScale, requested) }

    /// Grows quickly, holds, then eases back, like shaking the mouse.
    private func find() {
        finding?.cancel()
        let base = base
        let peak = min(max(base * 2.5, 5), Self.maxScale)
        finding = Task { [weak self] in
            let frame = Duration.milliseconds(16)
            for step in Self.curve(from: base, to: peak, frames: 8, easeOut: true) {
                guard !Task.isCancelled else { return }
                self?.apply(step)
                try? await Task.sleep(for: frame)
            }
            try? await Task.sleep(for: .milliseconds(500))
            for step in Self.curve(from: peak, to: base, frames: 28, easeOut: true) {
                guard !Task.isCancelled else { return }
                self?.apply(step)
                try? await Task.sleep(for: frame)
            }
            guard !Task.isCancelled, let self else { return }
            self.finding = nil
            self.apply(self.base)
        }
    }

    private static func curve(from: Float, to: Float, frames: Int, easeOut: Bool) -> [Float] {
        (1...frames).map { frame in
            let t = Float(frame) / Float(frames)
            let eased = easeOut ? 1 - pow(1 - t, 3) : t
            return from + (to - from) * eased
        }
    }

    private func apply(_ scale: Float) {
        guard let connection, let setScale else { return }
        let error = setScale(connection, min(max(scale, 1), Self.maxScale))
        if error != 0 { log.error("Couldn't set the pointer size: \(error)") }
    }
}
