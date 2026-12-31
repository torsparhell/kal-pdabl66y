#if os(iOS)
import AVFoundation
import Felles
import PhotosUI
import SwiftUI
import UIKit
import VisionKit

// MARK: - De fem knappene under feltet i «Ny vare» (skisse godkjent 31.12.2026)
//
// Bare Handle-appen (HandleOppsett.smartRad): Hjem og Gjøreliste viser samme ark, men mangler kameratilgangen.
// Ingenting starter før han trykker.

enum HandleInn {
    case tekst(String), url(String), bilde(UIImage)
}

private struct HandleSmartArk: Identifiable {
    enum Art {
        /// nil = ta bildet først
        case les(HandleInn?)
        case skann, pakker, kjoleskap
    }
    let id = UUID()
    let art: Art
}

struct HandleSmartRad: View {
    let lagtTil: @MainActor ([String]) -> Void
    let lukkNyVare: @MainActor () -> Void
    @State private var ark: HandleSmartArk?
    @State private var visBilder = false
    @State private var valgt: PhotosPickerItem?
    @State private var melding: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Får de ikke plass på én linje (stor skrift), brytes de
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { knapper }
                HandleFlyt(avstand: 6) { knapper }
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: 10))
            .controlSize(.small)
            if let melding { Text(melding).font(.handleLes).foregroundStyle(.secondary) }
        }
        .photosPicker(isPresented: $visBilder, selection: $valgt, matching: .images)
        .onChange(of: valgt) { _, ny in
            guard let ny else { return }
            valgt = nil
            Task { await hentBilde(ny) }
        }
        .sheet(item: $ark) { a in
            switch a.art {
            case .les(let inn): HandleLesArk(inn: inn, lagtTil: lagtTil)
            case .skann: HandleSkannArk(lagtTil: lagtTil)
            case .pakker: HandlePakkerView()
            case .kjoleskap: HandleKjoleskapArk(lukkNyVare: lukkNyVare)
            }
        }
    }

    @ViewBuilder private var knapper: some View {
        // iPhone: ingen «Lim inn» (Tor 31.12.2026) – han limer rett inn i varefeltet
        if !HandleOppsett.telefon {
            Button { limInn() } label: { etikett("Lim inn", "doc.on.clipboard") }
        }
        Menu {
            Button { aapne(.les(nil)) } label: { Label("Ta bilde", systemImage: "camera") }
            Button { melding = nil; visBilder = true } label: { Label("Velg bilde", systemImage: "photo.on.rectangle") }
        } label: { etikett("Bilde", "photo") }
        Button { aapne(.skann) } label: { etikett("Strekkode", "barcode.viewfinder") }
        Button { aapne(.pakker) } label: { etikett("Pakker", "shippingbox") }
        Button { aapne(.kjoleskap) } label: { etikett("Kjøleskap", "refrigerator") }
    }

    private func etikett(_ tekst: String, _ symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.title3).frame(height: 24)
            Text(tekst).font(.caption).fixedSize()
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    private func aapne(_ art: HandleSmartArk.Art) {
        melding = nil
        ark = HandleSmartArk(art: art)
    }

    private func limInn() {
        let p = UIPasteboard.general
        if p.hasImages, let b = p.image { aapne(.les(.bilde(b))); return }
        if let t = p.string, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { aapne(.les(.tekst(t))); return }
        if let u = p.url { aapne(.les(.url(u.absoluteString))); return }
        melding = "Fant ingenting å lime inn."
    }

    private func hentBilde(_ valg: PhotosPickerItem) async {
        do {
            guard let d = try await valg.loadTransferable(type: Data.self), let b = UIImage(data: d) else {
                melding = "Fikk ikke åpnet bildet."
                Feillogg.logg("handle-bilde", "Fikk ikke åpnet bildet")
                return
            }
            aapne(.les(.bilde(b)))
        } catch {
            melding = "Fikk ikke åpnet bildet."
            Feillogg.logg("handle-bilde", "Fikk ikke åpnet bildet", feil: error)
        }
    }
}

// MARK: - Edge-funksjonen handle-les

private struct HandleLestVare: Decodable, Sendable {
    var tekst: String
    var trolig_hjemme: Bool
}

private struct HandleSettVare: Decodable, Sendable {
    var id: String
    var tekst: String
    var sikker: Bool
}

private struct HandleLesFeil: Error {
    var kode: String
    var tekst: String
}

@MainActor
private enum HandleLes {
    private struct Svar<T: Decodable>: Decodable { var varer: [T] }
    private struct Avslag: Decodable { var feil: String }

    static func kall<T: Decodable>(_ felter: [String: String]) async throws -> [T] {
        guard let hent = HandleOppsett.tilgang, let token = await hent() else {
            throw HandleLesFeil(kode: "401", tekst: "Du er logget ut.")
        }
        var r = URLRequest(url: Supabase.url.appendingPathComponent("functions/v1/handle-les"))
        r.httpMethod = "POST"
        r.timeoutInterval = 90
        r.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONEncoder().encode(felter)
        var (data, svar) = try await URLSession.shared.data(for: r)
        var kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        if kode == 401, let ny = await HandleOppsett.etterAvslag?(token) {
            r.setValue("Bearer \(ny)", forHTTPHeaderField: "Authorization")
            (data, svar) = try await URLSession.shared.data(for: r)
            kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        }
        guard kode == 200 else {
            let tekst = (try? JSONDecoder().decode(Avslag.self, from: data))?.feil ?? "Fikk ikke svar fra tjenesten."
            throw HandleLesFeil(kode: "\(kode)", tekst: tekst)
        }
        return try JSONDecoder().decode(Svar<T>.self, from: data).varer
    }

    /// Lager feilen til raden på skjermen og fører den i feilloggen.
    static func feil(_ error: Error, sted: String) -> HandleLesFeil {
        let f: HandleLesFeil
        if let h = error as? HandleLesFeil {
            f = h
        } else if let u = error as? URLError {
            f = HandleLesFeil(kode: "nett \(u.code.rawValue)", tekst: "Får ikke kontakt. Sjekk nettet.")
        } else {
            f = HandleLesFeil(kode: "svar", tekst: "Svaret kunne ikke leses.")
        }
        Feillogg.logg(sted, "Lesingen feilet (\(f.kode)): \(f.tekst)", feil: error)
        return f
    }

    /// Nedskalert JPEG som base64, alltid under grensen på 5 millioner tegn.
    static func jpeg(_ bilde: UIImage) -> String? {
        var side: CGFloat = 1600
        while side >= 400 {
            let skala = min(1, side / max(bilde.size.width, bilde.size.height, 1))
            let mal = CGSize(width: max(1, (bilde.size.width * skala).rounded()), height: max(1, (bilde.size.height * skala).rounded()))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let data = UIGraphicsImageRenderer(size: mal, format: format).jpegData(withCompressionQuality: 0.7) { _ in
                bilde.draw(in: CGRect(origin: .zero, size: mal))
            }
            let s = data.base64EncodedString()
            if s.count < 4_900_000 { return s }
            side *= 0.75
        }
        return nil
    }
}

// MARK: - Deler

private struct HandleFeilrad: View {
    let tjeneste: String
    let feil: HandleLesFeil
    var provIgjen: (() -> Void)? = nil

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(tjeneste) feilet (\(feil.kode))").font(.handleLes.weight(.semibold))
                Text(feil.tekst).font(.handleLes)
            }
        } icon: {
            Image(systemName: "exclamationmark.icloud").foregroundStyle(.orange)
        }
        if let provIgjen {
            Button { provIgjen() } label: { KnappEtikett(tekst: "Prøv igjen", symbol: "arrow.clockwise") }
                .buttonStyle(.bordered)
        }
    }
}

private struct HandleValgrad: View {
    let tekst: String
    let merknad: String?
    let valgt: Bool
    let bytt: () -> Void

    var body: some View {
        Button { bytt() } label: {
            HStack(spacing: 12) {
                Image(systemName: valgt ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(valgt ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                VStack(alignment: .leading, spacing: 2) {
                    Text(HandleLenke.kortnavn(tekst)).foregroundStyle(.primary)
                    if let merknad { Text(merknad).font(.handleTillegg).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(valgt ? .isSelected : [])
    }
}

private struct HandleStorKnapp: View {
    let tekst: String
    let symbol: String
    let trykk: () -> Void

    var body: some View {
        Button { trykk() } label: { KnappEtikett(tekst: tekst, symbol: symbol, hoyde: 40, fyll: true) }
            .buttonStyle(.borderedProminent)
            .handleKnappFarge()
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
    }
}

/// Spør om kameraet først. Har han sagt nei, står veien til Innstillinger der i stedet for et svart bilde.
private struct HandleMedKamera<Innhold: View>: View {
    @ViewBuilder let innhold: () -> Innhold
    @State private var tillatt: Bool?
    @Environment(\.openURL) private var aapne
    @Environment(\.dismiss) private var lukk

    var body: some View {
        Group {
            switch tillatt {
            case true?:
                innhold()
            case false?:
                ContentUnavailableView {
                    Label("Kameraet er slått av", systemImage: "camera")
                } description: {
                    Text("Handle har ikke lov til å bruke kameraet.")
                } actions: {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { aapne(url) }
                    } label: { KnappEtikett(tekst: "Åpne Innstillinger", symbol: "gear") }
                    Button { lukk() } label: { KnappEtikett(tekst: "Lukk", symbol: "xmark") }
                }
            case nil:
                ProgressView()
            }
        }
        .task { tillatt = await AVCaptureDevice.requestAccess(for: .video) }
    }
}

private struct HandleKamera: UIViewControllerRepresentable {
    /// nil = han avbrøt
    let ferdig: @MainActor (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ p: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Koordinator { Koordinator(ferdig: ferdig) }

    @MainActor final class Koordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let ferdig: @MainActor (UIImage?) -> Void
        init(ferdig: @escaping @MainActor (UIImage?) -> Void) { self.ferdig = ferdig }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            ferdig(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { ferdig(nil) }
    }
}

// MARK: - «Lim inn» og «Bilde»: «Fant N varer»

struct HandleLesArk: View {
    let lagtTil: @MainActor ([String]) -> Void
    @State private var inn: HandleInn?
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dismiss) private var lukk
    @State private var funnet: [HandleLestVare]?
    @State private var valgt = Set<Int>()
    @State private var feil: HandleLesFeil?
    @State private var forsok = 0

    init(inn: HandleInn?, lagtTil: @escaping @MainActor ([String]) -> Void) {
        _inn = State(initialValue: inn)
        self.lagtTil = lagtTil
    }

    var body: some View {
        if inn == nil {
            HandleMedKamera {
                HandleKamera { bilde in
                    if let bilde { inn = .bilde(bilde) } else { lukk() }
                }
                .ignoresSafeArea()
            }
            .interactiveDismissDisabled()
        } else {
            resultat
        }
    }

    private var resultat: some View {
        NavigationStack {
            List {
                if let feil {
                    HandleFeilrad(tjeneste: "Lesing", feil: feil) { self.feil = nil; forsok += 1 }
                } else if let funnet {
                    if funnet.isEmpty {
                        ContentUnavailableView("Fant ingen varer", systemImage: "text.magnifyingglass")
                    } else {
                        Section {
                            ForEach(Array(funnet.enumerated()), id: \.offset) { i, v in
                                HandleValgrad(tekst: v.tekst, merknad: merknad(v), valgt: valgt.contains(i)) {
                                    if valgt.remove(i) == nil { valgt.insert(i) }
                                }
                            }
                        }
                        Section {
                            HandleStorKnapp(tekst: "Legg \(valgt.count) på lista", symbol: "plus") { leggTil() }
                                .disabled(valgt.isEmpty)
                        }
                    }
                } else {
                    HStack(spacing: 10) { ProgressView(); Text("Leser").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle(tittel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
            }
            .task(id: forsok) { await les() }
        }
    }

    private var tittel: String {
        guard let funnet, !funnet.isEmpty else { return "Varer" }
        return funnet.count == 1 ? "Fant 1 vare" : "Fant \(funnet.count) varer"
    }

    private func paaLista(_ tekst: String) -> Bool {
        lager.varer.contains { $0.tekst.lowercased() == tekst.lowercased() }
    }

    private func merknad(_ v: HandleLestVare) -> String? {
        if paaLista(v.tekst) { return "står på lista fra før" }
        return v.trolig_hjemme ? "har dere trolig" : nil
    }

    private func les() async {
        guard funnet == nil, let inn else { return }
        do {
            var felter = ["art": "liste"]
            switch inn {
            case .tekst(let t): felter["tekst"] = t
            case .url(let u): felter["url"] = u
            case .bilde(let b):
                guard let data = HandleLes.jpeg(b) else { throw HandleLesFeil(kode: "bilde", tekst: "Bildet kunne ikke gjøres klart.") }
                felter["bilde"] = data
            }
            let varer: [HandleLestVare] = try await HandleLes.kall(felter)
            valgt = Set(varer.indices.filter { !varer[$0].trolig_hjemme && !paaLista(varer[$0].tekst) })
            funnet = varer
        } catch {
            if Task.isCancelled { return }
            feil = HandleLes.feil(error, sted: "handle-les")
        }
    }

    private func leggTil() {
        var nye: [String] = []
        for (i, v) in (funnet ?? []).enumerated() where valgt.contains(i) {
            if lager.leggTil(v.tekst) == .ny { nye.append(v.tekst) }
        }
        lagtTil(nye)
        lukk()
    }
}

// MARK: - «Kjøleskap»: «Dette har du alt»

private struct HandleKjoleskapArk: View {
    let lukkNyVare: @MainActor () -> Void
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dismiss) private var lukk
    @State private var bilder: [UIImage] = []
    @State private var tarBilde = true
    @State private var leser = false
    @State private var funnet: [HandleSettVare]?
    @State private var valgt = Set<String>()
    @State private var feil: HandleLesFeil?

    var body: some View {
        if tarBilde {
            HandleMedKamera {
                HandleKamera { bilde in
                    if let bilde { bilder.append(bilde) }
                    if bilder.isEmpty { lukk() } else { tarBilde = false }
                }
                .ignoresSafeArea()
            }
            .interactiveDismissDisabled()
        } else {
            innhold
        }
    }

    private var innhold: some View {
        NavigationStack {
            List {
                if leser {
                    HStack(spacing: 10) { ProgressView(); Text("Ser etter varene på lista").foregroundStyle(.secondary) }
                } else if let funnet {
                    if let feil { HandleFeilrad(tjeneste: "Ett av bildene", feil: feil) }
                    if funnet.isEmpty {
                        ContentUnavailableView("Fant ingenting fra lista", systemImage: "refrigerator")
                    } else {
                        Section {
                            ForEach(funnet, id: \.id) { v in
                                HandleValgrad(tekst: v.tekst, merknad: v.sikker ? nil : "usikker", valgt: valgt.contains(v.id)) {
                                    if valgt.remove(v.id) == nil { valgt.insert(v.id) }
                                }
                            }
                        }
                        Section {
                            HandleStorKnapp(tekst: "Fjern \(valgt.count) fra lista", symbol: "minus.circle") { fjern() }
                                .disabled(valgt.isEmpty)
                        }
                    }
                } else {
                    if let feil { HandleFeilrad(tjeneste: "Lesing", feil: feil) { Task { await les() } } }
                    Section(bilder.count == 1 ? "1 bilde" : "\(bilder.count) bilder") {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(Array(bilder.enumerated()), id: \.offset) { _, b in
                                    Image(uiImage: b)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 80, height: 80)
                                        .clipShape(.rect(cornerRadius: 8))
                                }
                            }
                        }
                        Button { feil = nil; tarBilde = true } label: { KnappEtikett(tekst: "Ta ett til", symbol: "camera") }
                            .buttonStyle(.bordered)
                    }
                    Section {
                        HandleStorKnapp(tekst: "Se hva dere har", symbol: "magnifyingglass") { Task { await les() } }
                    }
                }
            }
            .navigationTitle(funnet == nil ? "Kjøleskap" : "Dette har du alt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
            }
        }
    }

    private func les() async {
        guard !leser else { return }
        leser = true
        feil = nil
        defer { leser = false }
        // Det han nettopp la inn, må være på serveren før den sammenligner med lista
        await lager.sendVentende()
        var samlet: [String: HandleSettVare] = [:]
        var rekkefolge: [String] = []
        var lest = 0
        var sisteFeil: HandleLesFeil?
        for bilde in bilder {
            do {
                guard let data = HandleLes.jpeg(bilde) else { throw HandleLesFeil(kode: "bilde", tekst: "Bildet kunne ikke gjøres klart.") }
                let varer: [HandleSettVare] = try await HandleLes.kall(["art": "kjoleskap", "bilde": data])
                lest += 1
                for v in varer {
                    if let gammel = samlet[v.id] {
                        if v.sikker, !gammel.sikker { samlet[v.id] = v }
                    } else {
                        samlet[v.id] = v
                        rekkefolge.append(v.id)
                    }
                }
            } catch {
                if Task.isCancelled { return }
                sisteFeil = HandleLes.feil(error, sted: "handle-kjoleskap")
            }
        }
        feil = sisteFeil
        guard lest > 0 else { return }
        let paa = Set(lager.varer.map(\.id))
        let treff = rekkefolge.compactMap { samlet[$0] }.filter { paa.contains($0.id) }
        valgt = Set(treff.filter(\.sikker).map(\.id))
        funnet = treff
    }

    private func fjern() {
        lager.fjern(lager.varer.filter { valgt.contains($0.id) })
        // Også «Ny vare» lukkes, så angre-boblen på lista synes
        lukkNyVare()
    }
}

// MARK: - «Strekkode»

private struct HandleSkannArk: View {
    let lagtTil: @MainActor ([String]) -> Void
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dismiss) private var lukk
    @State private var sett = Set<String>()
    @State private var lagt: [String] = []
    @State private var ukjent = false
    @State private var navn = ""
    @State private var slaarOpp = false
    @State private var melding: String?
    @State private var feil: HandleLesFeil?
    @FocusState private var fokus: Bool

    var body: some View {
        NavigationStack {
            HandleMedKamera {
                VStack(spacing: 0) {
                    // Skanneren tas bort mens han skriver et navn, så feltet får plass over tastaturet
                    if !ukjent {
                        if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                            HandleSkanner { kode in Task { await funnet(kode) } }
                                .frame(height: 220)
                        } else {
                            ContentUnavailableView("Kan ikke skanne her", systemImage: "barcode.viewfinder")
                        }
                    }
                    liste
                }
            }
            .navigationTitle("Strekkode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } }
            }
        }
        .sensoryFeedback(.success, trigger: lagt.count)
        // Et navn han har skrevet, går ikke tapt om arket lukkes
        .onDisappear { if ukjent { leggTil(navn) } }
    }

    private var liste: some View {
        List {
            if let feil { HandleFeilrad(tjeneste: "Vareoppslag", feil: feil) }
            if ukjent {
                Section("Ukjent strekkode") {
                    TextField("Navn på varen", text: $navn)
                        .focused($fokus)
                        .submitLabel(.done)
                        .onSubmit { ferdigUkjent(navn) }
                    HStack(spacing: 10) {
                        Button { ferdigUkjent(navn) } label: { KnappEtikett(tekst: "Legg til", symbol: "plus") }
                            .buttonStyle(.borderedProminent)
                            .handleKnappFarge()
                            .disabled(navn.trimmingCharacters(in: .whitespaces).isEmpty)
                        Button { ferdigUkjent("") } label: { KnappEtikett(tekst: "Hopp over", symbol: "xmark") }
                            .buttonStyle(.bordered)
                    }
                }
            }
            if slaarOpp {
                HStack(spacing: 10) { ProgressView(); Text("Slår opp varen").foregroundStyle(.secondary) }
            }
            if let melding { Text(melding).font(.handleLes).foregroundStyle(.secondary) }
            if lagt.isEmpty {
                if !ukjent && !slaarOpp { Text("Hold strekkoden foran kameraet.").foregroundStyle(.secondary) }
            } else {
                Section("Lagt til") {
                    ForEach(lagt, id: \.self) { Label($0, systemImage: "checkmark") }
                }
            }
        }
    }

    private func funnet(_ kode: String) async {
        // Én om gangen. En kode som ikke tas imot nå, leses igjen neste gang den kommer inn i bildet.
        guard !slaarOpp, !ukjent, !sett.contains(kode) else { return }
        sett.insert(kode)
        slaarOpp = true
        melding = nil
        feil = nil
        defer { slaarOpp = false }
        do {
            if let vare = try await Self.slaaOpp(kode) {
                leggTil(vare)
                return
            }
        } catch {
            if Task.isCancelled { return }
            feil = HandleLes.feil(error, sted: "handle-strekkode")
        }
        navn = ""
        ukjent = true
        fokus = true
    }

    private func ferdigUkjent(_ t: String) {
        leggTil(t)
        navn = ""
        ukjent = false
    }

    private func leggTil(_ t: String) {
        let vare = t.trimmingCharacters(in: .whitespacesAndNewlines)
        switch lager.leggTil(vare) {
        case .ny:
            withAnimation(.snappy) { lagt.append(vare) }
            lagtTil([vare])
        case .fantes:
            melding = "«\(vare)» står på lista fra før."
        case .tom:
            break
        }
    }

    private struct Produktsvar: Decodable {
        struct Produkt: Decodable {
            var product_name_nb: String?
            var product_name_no: String?
            var product_name: String?
        }
        var product: Produkt?
    }

    /// Open Food Facts: gratis og uten nøkkel. nil = koden er ikke kjent der.
    private static func slaaOpp(_ kode: String) async throws -> String? {
        guard !kode.isEmpty, kode.allSatisfy(\.isNumber),
              let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(kode).json?fields=product_name_nb,product_name_no,product_name")
        else { return nil }
        var r = URLRequest(url: url)
        r.timeoutInterval = 10
        r.setValue("Handle/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        let (data, svar) = try await URLSession.shared.data(for: r)
        let status = (svar as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil }
        guard status == 200 else { throw HandleLesFeil(kode: "\(status)", tekst: "Fikk ikke slått opp varen.") }
        let p = try JSONDecoder().decode(Produktsvar.self, from: data).product
        return [p?.product_name_nb, p?.product_name_no, p?.product_name]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }
}

private struct HandleSkanner: UIViewControllerRepresentable {
    let funnet: @MainActor (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let v = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])],
                                          qualityLevel: .balanced, isHighlightingEnabled: true)
        v.delegate = context.coordinator
        return v
    }

    func updateUIViewController(_ v: DataScannerViewController, context: Context) {
        context.coordinator.funnet = funnet
        guard !v.isScanning else { return }
        do { try v.startScanning() }
        catch { Feillogg.logg("handle-strekkode", "Skanneren startet ikke", feil: error) }
    }

    static func dismantleUIViewController(_ v: DataScannerViewController, coordinator: Koordinator) { v.stopScanning() }
    func makeCoordinator() -> Koordinator { Koordinator(funnet: funnet) }

    @MainActor final class Koordinator: NSObject, DataScannerViewControllerDelegate {
        var funnet: @MainActor (String) -> Void
        init(funnet: @escaping @MainActor (String) -> Void) { self.funnet = funnet }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for ting in addedItems {
                if case .barcode(let b) = ting, let kode = b.payloadStringValue { funnet(kode) }
            }
        }
    }
}
#endif
