import AVFoundation
import AppKit
import SwiftUI

/// The mirror: a live preview from the front camera, on only while it is showing (the camera light is on
/// exactly as long as you are looking at it) and never recorded or saved.
@MainActor final class MirrorService: ObservableObject {
    enum State: Equatable { case off, starting, running, denied, unavailable }
    @Published private(set) var state = State.off
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "opennotch.mirror")
    private var attempts = 0

    static var hasCamera: Bool { AVCaptureDevice.default(for: .video) != nil }

    func start() {
        guard state != .running, state != .starting else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: run()
        case .notDetermined:
            state = .starting
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor in
                    // The person may have closed the mirror while the prompt was up.
                    guard self.state == .starting else { return }
                    if granted { self.run() } else { self.state = .denied }
                }
            }
        default: state = .denied
        }
    }
    private func run() {
        state = .starting
        attempts = 0
        watchForFailures()
        launch()
    }
    /// Builds a fresh input every time (so a camera that was replugged, woken from sleep or handed back by another
    /// app is picked up), starts the session, and only reports "running" once it really is. A start that does not
    /// take is retried a few times before the view says so.
    private func launch() {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else { state = .unavailable; return }
        session.beginConfiguration()
        for existing in session.inputs { session.removeInput(existing) }
        if session.canSetSessionPreset(.medium) { session.sessionPreset = .medium }
        guard session.canAddInput(input) else { session.commitConfiguration(); state = .unavailable; return }
        session.addInput(input)
        session.commitConfiguration()
        let session = self.session
        queue.async {
            session.startRunning()
            let running = session.isRunning
            Task { @MainActor in
                guard self.state == .starting else {
                    // Closed while it was starting: make sure the camera (and its light) goes off.
                    if self.state == .off { self.queue.async { session.stopRunning() } }
                    return
                }
                if running { self.state = .running }
                else { self.retryOrGiveUp() }
            }
        }
    }
    private func retryOrGiveUp() {
        guard attempts < 3 else { state = .unavailable; return }
        attempts += 1
        state = .starting
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.state == .starting else { return }
            self.launch()
        }
    }
    private var watching = false
    /// If the camera stops under a showing mirror (another app took it, it was unplugged, the Mac woke), try again.
    private func watchForFailures() {
        guard !watching else { return }
        watching = true
        NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.state == .running || self.state == .starting else { return }
                self.retryOrGiveUp()
            }
        }
    }
    func stop() {
        state = .off
        let session = self.session
        queue.async { if session.isRunning { session.stopRunning() } }
    }
}

/// The camera picture, flipped like a mirror.
struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    func makeNSView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        if let connection = view.previewLayer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        return view
    }
    func updateNSView(_ view: PreviewView, context: Context) {}
    final class PreviewView: NSView {
        override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true }
        required init?(coder: NSCoder) { fatalError() }
        override func makeBackingLayer() -> CALayer { AVCaptureVideoPreviewLayer() }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

/// Shown in place of the dashboard while the mirror is on.
struct MirrorView: View {
    @ObservedObject var store: Store
    @ObservedObject var mirror: MirrorService
    var body: some View {
        ZStack {
            switch mirror.state {
            case .running, .starting:
                CameraPreview(session: mirror.session)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
                    .opacity(mirror.state == .running ? 1 : 0.4)
                    .aspectRatio(16.0 / 10.0, contentMode: .fit)
            case .denied:
                ConnectState(symbol: "video.slash", title: "Camera access is off", detail: "Allow OpenNotch in System Settings > Privacy & Security > Camera to use the mirror.", action: "Open Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
                }
            case .unavailable where MirrorService.hasCamera:
                ConnectState(symbol: "video.slash", title: "The camera didn't start", detail: "Another app may be using it, or it was just unplugged. Try again in a moment.", action: "Try Again") { mirror.start() }
            case .unavailable, .off:
                ConnectState(symbol: "video.slash", title: "No camera found", detail: "Connect a camera or use your iPhone as a webcam.", action: "Close") { store.mirrorOn = false }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            Button { store.mirrorOn = false } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).frame(width: 22, height: 22).background(.black.opacity(0.55), in: Circle()) }
                .buttonStyle(.pressable).help("Close the mirror").padding(4)
        }
    }
}
