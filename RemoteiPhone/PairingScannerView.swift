import AVFoundation
import SwiftUI
import VisionKit

/// Scans the QR code the Mac shows, or takes the 6-digit code under it for a phone that can't
/// scan. `onCode` returns true once it accepted a valid QR payload.
struct PairingScannerView: View {
    let client: RemoteClient
    var startWithCode = false
    /// The Mac to forget once the new one works (for pairing by code; `onCode` handles its own).
    var replacing: UUID?
    let onCode: (String) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var cameraAllowed: Bool?
    @State private var rejected = false
    @State private var typing: Bool?

    /// Typing when asked to, or when this phone can't scan at all.
    private var useCode: Bool { typing ?? (startWithCode || !DataScannerViewController.isSupported) }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                content
            }
            .navigationTitle(useCode ? "Enter Mac's code" : "Scan Mac's code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if useCode, DataScannerViewController.isSupported, cameraAllowed != false {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Scan") { typing = false }
                    }
                }
            }
            .task(id: useCode) {
                // Only ask for the camera when it's actually about to be used.
                guard !useCode else { return }
                Analytics.capture(.scannerOpened)
                let firstAsk = AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined
                cameraAllowed = await AVCaptureDevice.requestAccess(for: .video)
                if firstAsk { Analytics.capture(.cameraPermissionAnswered, ["allowed": cameraAllowed == true]) }
                if cameraAllowed == false { typing = true }
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var content: some View {
        if useCode {
            CodeEntryView(client: client, cameraOff: cameraAllowed == false, replacing: replacing) { dismiss() }
        } else if !DataScannerViewController.isSupported {
            message("Scanning isn't available on this device.\nScan the code with the Camera app instead: it opens Couch Remote.")
        } else if cameraAllowed == false {
            VStack(spacing: 14) {
                message("Camera access is off.")
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(.borderedProminent)
            }
        } else if cameraAllowed == true {
            ZStack(alignment: .bottom) {
                ScannerRepresentable { code in
                    if !onCode(code) {
                        rejected = true
                        Analytics.captureOncePerLaunch(.qrRejected)
                    }
                }
                .ignoresSafeArea()
                VStack(spacing: 10) {
                    Text(rejected ? "That isn't a Couch Remote code." : "On your Mac: menu bar › Pair iPhone")
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(.black.opacity(0.7), in: Capsule())
                    Button { typing = true } label: {
                        Label("Enter code instead", systemImage: "number")
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(.white.opacity(0.16), in: Capsule())
                    }
                    .foregroundStyle(.white)
                }
                .padding(.bottom, 32)
            }
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .multilineTextAlignment(.center)
            .foregroundStyle(.white.opacity(0.7))
            .padding(32)
    }
}

private struct ScannerRepresentable: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let barcode) in addedItems {
                if let payload = barcode.payloadStringValue { onCode(payload) }
            }
        }
    }
}
