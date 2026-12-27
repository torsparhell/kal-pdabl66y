import AVFoundation
import Felles
import SwiftUI
import UIKit

/// Frontkameraet inne i galleriet, med tre sekunders nedtelling. Gir bildet tilbake, eller nil ved «Avbryt».
struct SelfieKamera: View {
    var ferdig: (Data?) -> Void
    @StateObject private var kamera = Kamera()
    @State private var nedtelling: Int?
    @State private var teller: Task<Void, Never>?

    var body: some View {
        ZStack {
            Color.black
            KameraBilde(kamera: kamera, klar: kamera.klar)
            if let n = nedtelling {
                Text("\(n)")
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                    .scaleEffect(4)
                    .foregroundStyle(.white)
                    .shadow(radius: 6)
            }
            VStack(spacing: 12) {
                Spacer()
                if let f = kamera.feil {
                    Text(f).font(.title3).foregroundStyle(.white).multilineTextAlignment(.center).padding()
                    Spacer()
                }
                HStack(spacing: 16) {
                    Button { teller?.cancel(); ferdig(nil) } label: { KnappEtikett(tekst: "Avbryt", symbol: "xmark") }
                        .buttonStyle(.bordered)
                        .tint(.white)
                    Button { taBilde() } label: { KnappEtikett(tekst: "Ta bilde", symbol: "camera.fill", hoyde: 48) }
                        .buttonStyle(.borderedProminent)
                        .disabled(!kamera.klar || nedtelling != nil)
                }
                .buttonBorderShape(.capsule)
                .padding(.bottom, 20)
            }
        }
        .task { await kamera.start() }
        .onDisappear { teller?.cancel(); kamera.stopp() }
    }

    private func taBilde() {
        teller = Task {
            for n in [3, 2, 1] {
                nedtelling = n
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            nedtelling = nil
            let foto = await kamera.taBilde()
            if Task.isCancelled { return }
            if let foto { ferdig(foto) } else { kamera.feil = "Fikk ikke tatt bildet. Prøv en gang til." }
        }
    }
}

private final class Kamera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let økt = AVCaptureSession()
    private let utgang = AVCapturePhotoOutput()
    private let kø = DispatchQueue(label: "no.sparhell.hjem.kamera")
    private(set) var enhet: AVCaptureDevice?
    /// Holder bildet rett vei når skjermen ligger
    var retning: AVCaptureDevice.RotationCoordinator?
    @Published var klar = false
    @Published var feil: String?
    private var svar: CheckedContinuation<Data?, Never>?

    @MainActor func start() async {
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            feil = "Gi Hjemme tilgang til kameraet i iPadens Innstillinger."
            return
        }
        // Lukket mens spørsmålet om tilgang sto: ikke slå på kameraet
        guard !Task.isCancelled else { return }
        guard let enhet = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .front),
              let inn = try? AVCaptureDeviceInput(device: enhet) else {
            feil = "Fant ikke frontkameraet."
            return
        }
        self.enhet = enhet
        kø.async {
            self.økt.beginConfiguration()
            self.økt.sessionPreset = .photo
            if self.økt.inputs.isEmpty, self.økt.canAddInput(inn) { self.økt.addInput(inn) }
            if self.økt.outputs.isEmpty, self.økt.canAddOutput(self.utgang) { self.økt.addOutput(self.utgang) }
            self.økt.commitConfiguration()
            self.økt.startRunning()
            let går = self.økt.isRunning
            DispatchQueue.main.async { self.klar = går }
        }
    }

    func stopp() {
        kø.async { self.økt.stopRunning() }
    }

    @MainActor func taBilde() async -> Data? {
        guard svar == nil, økt.isRunning, let kobling = utgang.connection(with: .video), kobling.isActive else { return nil }
        let vinkel = retning?.videoRotationAngleForHorizonLevelCapture ?? 0
        if kobling.isVideoRotationAngleSupported(vinkel) { kobling.videoRotationAngle = vinkel }
        return await withCheckedContinuation { c in
            svar = c
            utgang.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        if let error { Feillogg.logg("vegg.selfie.kamera", "\(error)") }
        DispatchQueue.main.async {
            self.svar?.resume(returning: data)
            self.svar = nil
        }
    }
}

private struct KameraBilde: UIViewRepresentable {
    let kamera: Kamera
    let klar: Bool

    final class Flate: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var lag: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        var følger: NSKeyValueObservation?
    }

    func makeUIView(context: Context) -> Flate {
        let v = Flate()
        v.lag.session = kamera.økt
        v.lag.videoGravity = .resizeAspect
        return v
    }

    func updateUIView(_ v: Flate, context: Context) {
        guard klar, v.følger == nil, let enhet = kamera.enhet else { return }
        let retning = AVCaptureDevice.RotationCoordinator(device: enhet, previewLayer: v.lag)
        kamera.retning = retning
        v.følger = retning.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak v] r, _ in
            let vinkel = r.videoRotationAngleForHorizonLevelPreview
            DispatchQueue.main.async {
                guard let kobling = v?.lag.connection, kobling.isVideoRotationAngleSupported(vinkel) else { return }
                kobling.videoRotationAngle = vinkel
            }
        }
    }
}
