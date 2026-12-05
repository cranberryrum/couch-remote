import AVFoundation
import MediaPlayer
import OSLog
import SwiftUI

/// The setting that turns it on (on by default).
enum VolumeButtonsSetting {
    static let key = "volumeButtonsControlMac"
}

/// Turns the iPhone's volume buttons into the Mac's while it's on screen: each press is reported,
/// and the iPhone's own volume is put straight back. While it's in the view tree, iOS shows no
/// volume pop-up. When it leaves, the iPhone's volume returns to where it was.
///
/// iOS has no API for the buttons themselves; this watches the audio session's volume, which is
/// what the buttons change, and resets it through a hidden system volume view.
struct VolumeButtonCatcher: UIViewRepresentable {
    /// `true` for volume up.
    let onPress: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MPVolumeView {
        // Nearly invisible, but not hidden: a hidden volume view lets the system pop-up show.
        let view = MPVolumeView(frame: CGRect(x: -100, y: -100, width: 1, height: 1))
        view.alpha = 0.01
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        context.coordinator.onPress = onPress
        context.coordinator.start(view)
        return view
    }

    func updateUIView(_ view: MPVolumeView, context: Context) {
        context.coordinator.onPress = onPress
    }

    static func dismantleUIView(_ view: MPVolumeView, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class Coordinator {
        var onPress: (Bool) -> Void = { _ in }

        private weak var volumeView: MPVolumeView?
        private var observation: NSKeyValueObservation?
        private var activeObserver: NSObjectProtocol?
        /// The iPhone's volume before we started, put back at the end.
        private var original: Float = 0.5
        /// Where we hold the volume between presses: away from the ends, so both buttons register.
        private var resting: Float = 0.5
        private let log = Logger(subsystem: "com.adityakolte.couchremote.ios", category: "volume")

        /// One step of the iPhone's 16-step volume.
        private static let step: Float = 1 / 16

        func start(_ view: MPVolumeView) {
            volumeView = view
            let session = AVAudioSession.sharedInstance()
            do {
                // Ambient mixes with anything already playing on the iPhone and doesn't stop it.
                try session.setCategory(.ambient, options: .mixWithOthers)
                try session.setActive(true)
            } catch {
                log.error("Couldn't start the audio session: \(error.localizedDescription)")
                return
            }
            original = session.outputVolume
            resting = min(max(original, Self.step * 2), 1 - Self.step * 2)
            if resting != original { setVolume(resting) }

            observation = session.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
                guard let volume = change.newValue else { return }
                Task { @MainActor in self?.changed(to: volume) }
            }
            // Coming back from the background: the session needs waking again.
            activeObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { _ in
                try? AVAudioSession.sharedInstance().setActive(true)
            }
        }

        func stop() {
            observation?.invalidate()
            observation = nil
            if let activeObserver { NotificationCenter.default.removeObserver(activeObserver) }
            activeObserver = nil
            // Put the iPhone's volume back, unless someone changed it some other way meanwhile.
            if abs(AVAudioSession.sharedInstance().outputVolume - resting) < 0.01 { setVolume(original) }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }

        private func changed(to volume: Float) {
            // Our own reset coming back.
            guard abs(volume - resting) > 0.01 else { return }
            onPress(volume > resting)
            setVolume(resting)
        }

        private func setVolume(_ value: Float) {
            guard let slider = volumeView?.subviews.compactMap({ $0 as? UISlider }).first else { return }
            // The slider ignores a change made in the same pass as the press.
            DispatchQueue.main.async { slider.setValue(value, animated: false) }
        }
    }
}
