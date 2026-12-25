import AVFoundation
import Felles
import PhotosUI
import SwiftUI
import VisionKit

/// Skriv (skissen, skjerm 2): maten deles opp mens han skriver, og er lagret hele tida.
struct SkrivArk: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) private var lukk
    var dag: Date?
    @State private var tekst = Skjermbilde.er("skriv-venter", "skriv-ferdig") ? "to brødskiver med brunost og en kaffe" : ""
    @State private var id: UUID? = Skjermbilde.er("skriv-venter") ? Skjermbilde.skrivVenter : Skjermbilde.er("skriv-ferdig") ? Skjermbilde.skriv : nil
    @State private var kamera = false
    @State private var valgtBilde: PhotosPickerItem?
    @State private var tid = Date()
    @FocusState private var fokus: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    FeilBanner()
                    TextField("Brødskive og kaffe", text: $tekst, axis: .vertical)
                        .font(.title3).focused($fokus).padding(14)
                        .background(Farge.kort, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Farge.gul, lineWidth: 1.5) }
                    if let id, lager.maltid(id) != nil {
                        DatePicker("Lagret. Spist", selection: $tid, in: ...Date()).font(.subheadline).foregroundStyle(Farge.dempet)
                        MaltidInnhold(id: id, tom: { self.id = nil })
                    } else {
                        HStack(spacing: 7) { Image(systemName: "mic").foregroundStyle(Farge.gul); Text("Du kan også si det høyt med mikrofonen på tastaturet") }
                            .font(.subheadline).foregroundStyle(Farge.dempet)
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .background(Farge.bakgrunn)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Hva spiste du?").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { ferdig() } label: { Label("Lukk", systemImage: "xmark") } }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { kamera = true } label: { Label("Ta bilde", systemImage: "camera") }
                    PhotosPicker(selection: $valgtBilde, matching: .images) { Label("Velg bilde", systemImage: "photo") }
                }
                // Høy prioritet (iOS 27): med tastaturet oppe er det bildeknappene som går bak prikkene, ikke Ferdig
                if #available(iOS 27.0, *) { ferdigKnapp.visibilityPriority(.high) } else { ferdigKnapp }
            }
            .onAppear { tid = tidspunkt(dag); fokus = true }
            .onChange(of: tid) { _, ny in if let id, var m = lager.maltid(id), m.tid != ny { m.tid = ny; lager.lagre(m) } }
            .task(id: tekst) {
                // Vent til han har sluttet å skrive et øyeblikk, så det ikke spørres for hvert ord
                guard renset.count > 2 else { return }
                do { try await Task.sleep(for: .seconds(1.4)) } catch { return }
                sendTekst()
            }
            .onChange(of: valgtBilde) { _, ny in
                guard let ny else { return }
                Task { if let d = try? await ny.loadTransferable(type: Data.self) { nyttBilde(d) } }
            }
            .fullScreenCover(isPresented: $kamera) { Kamera { d in kamera = false; if let d { nyttBilde(d) } }.ignoresSafeArea() }
            .lagreVedBortgang { sendTekst() }
        }
    }

    private var ferdigKnapp: some ToolbarContent {
        ToolbarItem(placement: .bottomBar) {
            Button { ferdig() } label: { Label("Ferdig", systemImage: "checkmark") }   // sjekk-ok: verktøylinja – systemet viser symbolet
                .buttonStyle(.borderedProminent)
        }
    }

    private var renset: String { tekst.trimmingCharacters(in: .whitespacesAndNewlines) }
    @State private var sendt = Skjermbilde.er("skriv-venter", "skriv-ferdig") ? "to brødskiver med brunost og en kaffe" : ""

    private func sendTekst() {
        guard renset.count > 1, renset != sendt else { return }
        sendt = renset
        if let id, lager.maltid(id) != nil { lager.nyTekst(id, renset) } else { id = lager.logg(tekst: renset, tid: tid) }
    }

    /// Bildet og teksten hører til samme måltid: teksten hjelper Claude med å gjette riktig.
    private func nyttBilde(_ d: Data) {
        guard let liten = Komprimering.bilde(d, maksSide: 1024, kvalitet: 0.7) else { return }
        if let id { lager.slett(id, stille: true) }
        sendt = renset
        id = lager.logg(tekst: renset, bilde: liten, tid: tid)
        fokus = false
    }

    private func ferdig() { sendTekst(); lukk() }
}

/// Som før: alt han har logget, hvert måltid én gang.
struct SomForArk: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) private var lukk
    var dag: Date?
    @State private var sok = ""

    var body: some View {
        NavigationStack {
            let m = Regler.unike(lager.maltider, sok: sok)
            List(m) { x in
                Button { lager.loggIgjen(x, tid: tidspunkt(dag)); lukk() } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(x.visTittel).foregroundStyle(Color.primary)
                            Text("\(Regler.tall(x.verdi(.kcal), .kcal)) kcal · \(Regler.tall(x.verdi(.protein), .protein)) g protein").font(.caption).foregroundStyle(Farge.dempet)
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill").foregroundStyle(Farge.gul)
                    }
                }
            }
            .overlay { if m.isEmpty { ContentUnavailableView(sok.isEmpty ? "Ingen måltider ennå" : "Fant ikke «\(sok)»", systemImage: "clock.arrow.circlepath", description: Text("Måltidene du logger, dukker opp her.")) } }
            .searchable(text: $sok, prompt: "Søk i det du har spist")
            .navigationTitle("Som før").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { lukk() } label: { Label("Lukk", systemImage: "xmark") } } }
        }
    }
}

/// Skann (skissen, skjerm 3): strekkoden leses på telefonen, tallene kommer fra varen.
struct SkannArk: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) private var lukk
    var dag: Date?

    private enum Steg: Equatable { case leter, henter(String), funnet(UUID), ukjent(String, String?), leser(String) }
    @State private var steg: Steg = Skjermbilde.er("skann-funnet") ? .funnet(Skjermbilde.skann) : Skjermbilde.er("skann-ukjent") ? .ukjent("7000000000000", "Havrekjeks med sjokolade, Eksempelbakeriet") : Skjermbilde.er("skann-leser") ? .leser("7000000000000") : .leter
    @State private var melding: String?
    @State private var lys = false
    @State private var kamera = false
    /// nil til vi vet om vi har lov til å bruke kameraet. Skanneren vises først da, så den får startet.
    @State private var kanSkanne: Bool?
    /// Koden oppslaget feilet på: den leses ikke om igjen før han trykker «Prøv igjen»
    @State private var feilet: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    FeilBanner()
                    innhold
                    if let melding { Text(melding).font(.subheadline).foregroundStyle(Farge.claude) }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .background(Farge.bakgrunn)
            .navigationTitle("Skann").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { lukk() } label: { Label("Lukk", systemImage: "xmark") } }
                if steg == .leter { ToolbarItem(placement: .primaryAction) { Button { lys.toggle(); settLys(lys) } label: { Label("Lys", systemImage: lys ? "flashlight.on.fill" : "flashlight.off.fill") } } }
                ToolbarItem(placement: .bottomBar) {
                    Button { lukk() } label: { Label("Ferdig", systemImage: "checkmark") }   // sjekk-ok: verktøylinja – systemet viser symbolet
                        .buttonStyle(.borderedProminent)
                }
            }
            .task {
                if Skjermbilde.paa { kanSkanne = false; return }
                if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined { _ = await AVCaptureDevice.requestAccess(for: .video) }
                kanSkanne = DataScannerViewController.isSupported && DataScannerViewController.isAvailable
            }
            .onDisappear { settLys(false) }
            .fullScreenCover(isPresented: $kamera) { Kamera { d in kamera = false; if let d { les(d) } }.ignoresSafeArea() }
            .sensoryFeedback(.success, trigger: steg) { _, ny in if case .funnet = ny { true } else { false } }
        }
    }

    @ViewBuilder private var innhold: some View {
        switch steg {
        case .leter:
            if kanSkanne == nil {
                Color.clear.frame(height: 220)
            } else if kanSkanne == true {
                Strekkodeleser { slaaOpp($0) }
                    .frame(height: 220).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Farge.gul, lineWidth: 2) }
                Text("Hold strekkoden i ruta").font(.subheadline).foregroundStyle(Farge.dempet)
                if let ean = feilet { Brikke(tekst: "Prøv igjen", symbol: "arrow.clockwise") { feilet = nil; slaaOpp(ean) } }
            } else {
                ContentUnavailableView("Kameraet er ikke tilgjengelig", systemImage: "camera", description: Text("Mat trenger kameraet for å lese strekkoden. Du kan også skrive hva du spiste."))
            }
        case .henter: Kort { HStack(spacing: 12) { ProgressView(); Text("Slår opp varen") } }
        case .leser: Kort { HStack(spacing: 12) { ClaudeRing(); Text("Claude leser næringstabellen").foregroundStyle(Farge.claude) } }
        case .funnet(let id): funnet(id)
        case .ukjent(let ean, let navn):
            Kort {
                VStack(alignment: .leading, spacing: 10) {
                    Text(navn ?? "Denne varen er ny her").font(.headline)
                    Text("Ta et bilde av næringstabellen på pakka. Neste gang holder det å skanne.").font(.subheadline).foregroundStyle(Farge.dempet)
                    Button { kamera = true } label: { Label("Ta bilde av tabellen", systemImage: "camera").multilineTextAlignment(.center).frame(minHeight: 28) }.buttonStyle(.borderedProminent).foregroundStyle(Farge.paaGul)
                    Text("Strekkode \(ean)").font(.caption).foregroundStyle(Farge.dempet)
                }
            }
            Brikke(tekst: "Skann en annen", symbol: "barcode.viewfinder") { melding = nil; steg = .leter }
        }
    }

    @ViewBuilder private func funnet(_ id: UUID) -> some View {
        if let m = lager.maltid(id), let v = m.varer.last {
            Text(v.navn).font(.title3.weight(.semibold))
            Flyt {
                ForEach(mengder(v), id: \.navn) { p in Brikke(tekst: p.navn, valgt: v.gram == p.gram) { bytt(id, Regler.endret(v, gram: p.gram)) } }
            }
            Kort {
              VStack(spacing: 0) {
                HStack { Text("Mengde").font(.subheadline); Spacer(); Text("\(Int(v.gram)) g").monospacedDigit(); Stegknapper(navn: v.navn, ned: { bytt(id, Regler.endret(v, gram: Regler.ned(v))) }, opp: { bytt(id, Regler.endret(v, gram: Regler.opp(v))) }) }
                    .padding(.bottom, 6)
                ForEach([Naering.kcal, .protein, .fiber, .sukker].filter { v.per100[$0.rawValue] != nil }) { n in
                    Strek()
                    HStack { Text(n.navn); Spacer(); Text("\(Regler.tall(v.verdi(n), n)) \(n.enhet)").monospacedDigit() }.font(.subheadline).padding(.vertical, 6)
                }
              }
            }
            HStack(spacing: 6) { Image(systemName: "checkmark.circle").foregroundStyle(Farge.gul); Text("Kilde: \(v.kildeTekst)") }.font(.caption).foregroundStyle(Farge.dempet)
            HStack(spacing: 8) {
                Brikke(tekst: "Skann en til", symbol: "barcode.viewfinder") { samme = id; steg = .leter }
                Brikke(tekst: "Fjern", symbol: "minus") { fjern(id, v) }
            }
        }
    }
    /// Måltidet neste vare legges i, når han skanner flere på rad
    @State private var samme: UUID?

    private func mengder(_ v: Vare) -> [Porsjon] {
        guard let p = v.porsjoner.first else { return [Porsjon(navn: "50 g", gram: 50), Porsjon(navn: "100 g", gram: 100), Porsjon(navn: "150 g", gram: 150)] }
        return [Porsjon(navn: "Halv", gram: (p.gram / 2).rounded()), Porsjon(navn: Regler.porsjonstekst(1, p.navn, gange: false), gram: p.gram), Porsjon(navn: Regler.porsjonstekst(2, p.navn), gram: p.gram * 2)]
    }

    private func slaaOpp(_ ean: String) {
        guard steg == .leter, ean != feilet else { return }
        feilet = nil
        steg = .henter(ean); melding = nil; settLys(false); lys = false
        Task {
            do {
                let o = try await API.ean(ean)
                if o.funnet, let v = o.vare { lagre(v) } else { steg = .ukjent(ean, o.navn) }
            } catch { stoppet(ean, error) }
        }
    }

    private func les(_ d: Data) {
        guard case .ukjent(let ean, let navn) = steg, let b = Komprimering.bilde(d, maksSide: 1600, kvalitet: 0.75) else { return }
        steg = .leser(ean); melding = nil
        Task {
            do {
                if let v = try await API.etikett(b, ean: ean, navn: navn).vare { lagre(v) }
            } catch { steg = .ukjent(ean, navn); melding = error.localizedDescription; Feillogg.logg("etikett", error.localizedDescription, feil: error) }
        }
    }

    private func stoppet(_ ean: String, _ e: Error) {
        feilet = ean
        steg = .leter
        melding = e.localizedDescription
        Feillogg.logg("skann", e.localizedDescription, feil: e)
    }

    private func lagre(_ v: Vare) {
        if let s = samme, var m = lager.maltid(s) {
            m.varer.append(v)
            m.tittel = m.varer.map(\.navn).joined(separator: ", ")
            lager.lagre(m)
            steg = .funnet(s)
        } else { steg = .funnet(lager.loggVare(v, tid: tidspunkt(dag))) }
        samme = nil
    }

    private func bytt(_ id: UUID, _ v: Vare) {
        guard var m = lager.maltid(id), let i = m.varer.firstIndex(where: { $0.id == v.id }) else { return }
        m.varer[i] = v
        lager.lagre(m)
    }

    private func fjern(_ id: UUID, _ v: Vare) {
        guard let for_ = lager.maltid(id) else { return }
        steg = .leter
        if for_.varer.count == 1 { lager.slett(id); return }
        var m = for_
        m.varer.removeAll { $0.id == v.id }
        m.tittel = m.varer.map(\.navn).joined(separator: ", ")
        lager.lagre(m)
        samme = id
        lager.visAngre("Fjernet \(v.navn)") { lager.lagre(for_) }
    }

    private func settLys(_ paa: Bool) {
        guard let k = AVCaptureDevice.default(for: .video), k.hasTorch, (try? k.lockForConfiguration()) != nil else { return }
        k.torchMode = paa ? .on : .off
        k.unlockForConfiguration()
    }
}

/// Apples egen strekkodeleser (VisionKit). Alt leses på telefonen.
private struct Strekkodeleser: UIViewControllerRepresentable {
    var funnet: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let v = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])], qualityLevel: .balanced, isHighlightingEnabled: true)
        v.delegate = context.coordinator
        return v
    }
    func updateUIViewController(_ v: DataScannerViewController, context: Context) {
        context.coordinator.funnet = funnet
        if !v.isScanning { try? v.startScanning() }
    }
    static func dismantleUIViewController(_ v: DataScannerViewController, coordinator: Koordinator) { v.stopScanning() }
    func makeCoordinator() -> Koordinator { Koordinator(funnet: funnet) }

    @MainActor final class Koordinator: NSObject, DataScannerViewControllerDelegate {
        var funnet: (String) -> Void
        init(funnet: @escaping (String) -> Void) { self.funnet = funnet }
        func dataScanner(_ s: DataScannerViewController, didAdd nye: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let b) in nye { if let t = b.payloadStringValue { funnet(t); return } }
        }
    }
}

/// Kameraet, eller bildebiblioteket når det ikke finnes et kamera.
struct Kamera: UIViewControllerRepresentable {
    var ferdig: (Data?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ v: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Koordinator { Koordinator(ferdig: ferdig) }

    final class Koordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let ferdig: (Data?) -> Void
        init(ferdig: @escaping (Data?) -> Void) { self.ferdig = ferdig }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            guard let bilde = info[.originalImage] as? UIImage else { ferdig(nil); return }
            let ferdig = self.ferdig
            // Pakkingen av hele bildet går utenfor hovedtråden, så kameraet ikke fryser
            DispatchQueue.global(qos: .userInitiated).async {
                let d = bilde.jpegData(compressionQuality: 0.85)
                DispatchQueue.main.async { ferdig(d) }
            }
        }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { ferdig(nil) }
    }
}
