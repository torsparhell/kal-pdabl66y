#if os(macOS)
import PDFKit
import SwiftUI

// Markering i PDF på Mac (22.12.2026, likhetsregelen – iPhone har hatt det siden Tor sa ja 20.12.2026).
// iPhone bruker Apples forhåndsvisning, som har markeringsverktøyet innebygd. På Mac gir ikke Kvikkvisning en app den
// muligheten, så blyanten på dokumentraden åpner PDF-en i et ark med de samme tre tingene: marker, understrek og skriv.
// Lagres av seg selv, over originalen i dokumentlageret som på iPhone (MarkeringLager), med «Angre» når arket er lukket.

extension Dokument {
    /// PDF-er som ligger i dokumentlageret kan markeres
    var kanMarkeresPaMac: Bool { sti != nil && (mime == "application/pdf" || filnavn.lowercased().hasSuffix(".pdf")) }
}

/// Blyanten på dokumentraden
struct MarkerDokumentKnapp: View {
    @Environment(Store.self) private var store
    let dok: Dokument
    @State private var apen: ApenPDF?
    @State private var henter = false

    struct ApenPDF: Identifiable { let fil: URL; let pdf: PDFDocument; let original: Data; var id: URL { fil } }

    var body: some View {
        if dok.kanMarkeresPaMac {
            Button { apne() } label: {
                if henter { ProgressView().controlSize(.small) } else { Image(systemName: "pencil.tip.crop.circle").foregroundStyle(.secondary) }
            }
            .buttonStyle(.borderless)
            .disabled(henter)
            .accessibilityLabel("Marker i dokumentet")
            .help("Marker, understrek og skriv i dokumentet")
            .sheet(item: $apen) { a in MarkeringArk(apen: a, dok: dok, store: store).feilbanner() }
        }
    }

    private func apne() {
        guard !henter else { return }
        Task {
            henter = true
            defer { henter = false }
            do {
                guard let fil = try await store.apne(dok), fil.isFileURL else { return }
                let data = try await Task.detached(priority: .userInitiated) { try Data(contentsOf: fil) }.value
                guard let pdf = PDFDocument(data: data), !pdf.isLocked else {
                    Feilbanner.shared.vis(tjeneste: "Kunne ikke markere i «\(dok.filnavn)»", feil: nil,
                                          melding: "PDF-en er låst eller skadet.", sted: "MarkeringMac") { apne() }
                    return
                }
                apen = ApenPDF(fil: fil, pdf: pdf, original: data)
            } catch {
                Feilbanner.shared.vis(tjeneste: "Kunne ikke åpne «\(dok.filnavn)» fra dokumentlageret", feil: error, sted: "MarkeringMac") { apne() }
            }
        }
    }
}

struct MarkeringArk: View {
    let apen: MarkerDokumentKnapp.ApenPDF
    let dok: Dokument
    let store: Store
    @Environment(\.dismiss) private var lukk
    @State private var styring = PDFStyring()
    @State private var lagring: Task<Void, Never>?
    /// Noe er endret siden arket ble åpnet
    @State private var endret = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button("Marker", systemImage: "highlighter") { styring.marker(.highlight) }
                    .keyboardShortcut("h", modifiers: [.command, .control])
                    .disabled(!styring.harMerket)
                    .help("Marker den merkede teksten (⌃⌘H)")
                Button("Understrek", systemImage: "underline") { styring.marker(.underline) }
                    .keyboardShortcut("u", modifiers: [.command, .control])
                    .disabled(!styring.harMerket)
                    .help("Understrek den merkede teksten (⌃⌘U)")
                TextField("Tekst", text: $styring.tekst, prompt: Text("Skriv i dokumentet"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 140, maxWidth: 260)
                    .onSubmit { styring.plasserer = styring.harTekst }
                Toggle("Sett inn", systemImage: "character.cursor.ibeam", isOn: $styring.plasserer)
                    .toggleStyle(.button)
                    .disabled(!styring.harTekst)
                    .help("Klikk så i dokumentet der teksten skal stå")
                Button("Angre", systemImage: "arrow.uturn.backward") { styring.angre() }
                    .keyboardShortcut("z", modifiers: .command)
                    .disabled(styring.lagt.isEmpty)
                Spacer()
                Button("Ferdig") { lukk() }.keyboardShortcut(.cancelAction).buttonStyle(.borderedProminent)
            }
            .padding(12)
            if styring.plasserer {
                Text("Klikk der teksten skal stå").font(.callout).foregroundStyle(.tint).padding(.bottom, 8)
            }
            Divider()
            PDFFlate(pdf: apen.pdf, styring: styring)
        }
        .frame(minWidth: 760, idealWidth: 920, minHeight: 600, idealHeight: 820)
        .onReceive(NotificationCenter.default.publisher(for: .PDFViewSelectionChanged)) { n in
            guard let v = n.object as? PDFView, v === styring.flate else { return }
            styring.harMerket = !(v.currentSelection?.string ?? "").isEmpty
        }
        .onChange(of: styring.endringer) { endret = true; lagreSnart() }
        .onDisappear { ferdig() }
    }

    /// Lagres av seg selv ett og et halvt sekund etter siste endring (uten boble mens arket er åpent)
    private func lagreSnart() {
        lagring?.cancel()
        lagring = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            skriv(for_: nil)
        }
    }

    /// Arket er lukket: det siste lagres, og boblen i vinduet gir «Angre» for alt som ble gjort i arket
    private func ferdig() {
        lagring?.cancel()
        guard endret else { return }
        skriv(for_: styring.lagt.isEmpty ? nil : apen.original)
    }

    private func skriv(for_: Data?) {
        // Er alt angret, legges originalen tilbake uendret
        guard let data = styring.lagt.isEmpty ? apen.original : apen.pdf.dataRepresentation() else {
            Feilbanner.shared.vis(tjeneste: "Fikk ikke lagret markeringen i «\(dok.filnavn)»", feil: nil,
                                  melding: "PDF-en kunne ikke skrives.", sted: "MarkeringMac") { skriv(for_: for_) }
            return
        }
        do { try data.write(to: apen.fil, options: .atomic) } catch {
            Feilbanner.shared.vis(tjeneste: "Fikk ikke lagret markeringen i «\(dok.filnavn)» på Macen", feil: error,
                                  sted: "MarkeringMac") { skriv(for_: for_) }
            return
        }
        MarkeringLager.lagre(fil: apen.fil, dok: dok, store: store, for_: for_)
    }
}

/// Det arket og PDF-flaten deler: hva som er merket, det som er lagt til, og teksten som skal settes inn
@MainActor @Observable
final class PDFStyring {
    @ObservationIgnored weak var flate: PDFView?
    var harMerket = false
    var tekst = ""
    var harTekst: Bool { !tekst.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /// Neste klikk i dokumentet setter inn teksten
    var plasserer = false
    var endringer = 0
    /// Lagt til i dette arket, eldst først (Angre tar den siste)
    private(set) var lagt: [[Tillegg]] = []
    struct Tillegg { let side: PDFPage; let merke: PDFAnnotation }

    func marker(_ type: PDFAnnotationSubtype) {
        guard let v = flate, let valg = v.currentSelection else { return }
        var nye: [Tillegg] = []
        for linje in valg.selectionsByLine() {
            for side in linje.pages {
                let ramme = linje.bounds(for: side)
                guard ramme.width > 0.5, ramme.height > 0.5 else { continue }
                let m = PDFAnnotation(bounds: ramme, forType: type, withProperties: nil)
                m.color = type == .highlight ? NSColor.systemYellow.withAlphaComponent(0.5) : NSColor.systemIndigo
                side.addAnnotation(m)
                nye.append(Tillegg(side: side, merke: m))
            }
        }
        v.clearSelection()
        harMerket = false
        leggTil(nye)
    }

    /// Setter inn teksten med øvre venstre hjørne der det ble klikket. Svarer om klikket ble brukt.
    func klikk(_ punkt: NSPoint) -> Bool {
        guard plasserer, harTekst, let v = flate, let side = v.page(for: punkt, nearest: true) else { return false }
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = v.convert(punkt, to: side)
        let skrift = NSFont.systemFont(ofSize: 13)
        let mal = (t as NSString).boundingRect(with: CGSize(width: 260, height: 2000), options: [.usesLineFragmentOrigin],
                                               attributes: [.font: skrift])
        let b = ceil(mal.width) + 12, h = ceil(mal.height) + 8
        let m = PDFAnnotation(bounds: CGRect(x: p.x, y: p.y - h, width: b, height: h), forType: .freeText, withProperties: nil)
        m.contents = t
        m.font = skrift
        m.fontColor = .systemIndigo
        m.color = .clear
        side.addAnnotation(m)
        plasserer = false
        tekst = ""
        leggTil([Tillegg(side: side, merke: m)])
        return true
    }

    func angre() {
        guard let siste = lagt.popLast() else { return }
        for t in siste { t.side.removeAnnotation(t.merke) }
        endringer += 1
    }

    private func leggTil(_ nye: [Tillegg]) {
        guard !nye.isEmpty else { return }
        lagt.append(nye)
        endringer += 1
    }
}

private struct PDFFlate: NSViewRepresentable {
    let pdf: PDFDocument
    let styring: PDFStyring

    func makeNSView(context: Context) -> KlikkPDFView {
        let v = KlikkPDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.document = pdf
        v.styring = styring
        styring.flate = v
        return v
    }
    func updateNSView(_ v: KlikkPDFView, context: Context) {}
}

private final class KlikkPDFView: PDFView {
    weak var styring: PDFStyring?
    override func mouseDown(with event: NSEvent) {
        if styring?.klikk(convert(event.locationInWindow, from: nil)) == true { return }
        super.mouseDown(with: event)
    }
}
#endif
