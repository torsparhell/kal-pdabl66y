#if os(iOS)
import AVFoundation
import SwiftUI
import VisionKit

/// Systemets kodeskanner, brukt til QR-koden fra tjenestene på PC-en (Tor 22.12.2026, flyttet hit fra Brev 26.12.2026).
/// `mottatt` svarer om koden er godtatt; en annen kode gir en kort beskjed, og skanningen fortsetter.
public struct KodeSkanner: View {
    let app: String
    let mottatt: (String) -> Bool
    @Environment(\.openURL) private var aapne
    @Environment(\.dismiss) private var dismiss
    @State private var tilgang: Bool?
    @State private var feilKode = false
    @State private var ferdig = false

    /// `app`: navnet i «… får ikke bruke kameraet»
    public init(app: String, mottatt: @escaping (String) -> Bool) { self.app = app; self.mottatt = mottatt }

    public var body: some View {
        NavigationStack {
            Group {
                if !DataScannerViewController.isSupported {
                    ContentUnavailableView("Kan ikke skanne her", systemImage: "qrcode.viewfinder", description: Text("Skann koden med \(app) på iPhone."))
                } else if tilgang == false {
                    ContentUnavailableView {
                        Label("\(app) får ikke bruke kameraet", systemImage: "camera")
                    } actions: {
                        Button("Gi tilgang", systemImage: "gear") {
                            if let u = URL(string: UIApplication.openSettingsURLString) { aapne(u) }
                        }
                    }
                } else if tilgang == true {
                    Kamera { tekst in
                        guard !ferdig else { return }
                        if mottatt(tekst) { ferdig = true; dismiss() } else { feilKode = true }
                    }
                    .ignoresSafeArea()
                    .overlay(alignment: .bottom) {
                        Text(feilKode ? "Dette er ikke koden fra Visning." : "Pek på koden på PC-en Visning.")
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(.regularMaterial, in: Capsule())
                            .padding(.bottom, 24)
                    }
                } else {
                    Color.black.ignoresSafeArea()
                }
            }
            .navigationTitle("Skann kode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } } }
        }
        .sensoryFeedback(.success, trigger: ferdig)
        .task { tilgang = await AVCaptureDevice.requestAccess(for: .video) }
    }
}

private struct Kamera: UIViewControllerRepresentable {
    let funnet: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(funnet: funnet) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {
        context.coordinator.funnet = funnet
        if !vc.isScanning { Task { @MainActor in try? vc.startScanning() } }
    }

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) { vc.stopScanning() }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var funnet: (String) -> Void
        init(funnet: @escaping (String) -> Void) { self.funnet = funnet }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let kode) in addedItems { if let t = kode.payloadStringValue { funnet(t) } }
        }
    }
}
#endif
