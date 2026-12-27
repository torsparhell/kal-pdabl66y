import SwiftUI
import PhotosUI
import Felles
import ImageIO
import UniformTypeIdentifiers
import QuickLook
#if os(macOS)
import AppKit
#endif

// MARK: - Tellere og trinnvis hjelp (Tor 7.12.2026). Delt mellom iPhone og Mac; nettsiden har det samme.
//
// Tellere: innbokser som teller ned av seg selv, i stedet for oppgaver som «Ta 10 e-poster». Tallene kommer fra
// databasen (view tellere_vis): Edge-funksjonen teller-innboks teller kasserer-innboksen hvert andre minutt, og
// Fiken-innboksen telles når Fiken-synken går. Er innboksen stor, teller ringen ned dagens porsjon – aldri hele bunken.
// Poeng: per ting (Fiken) eller fra Brev (e-post), og en bonus når innboksen blir tom. Ingen dobbel poenggiving.
//
// Trinnvis hjelp: tasks.hjelp holder trinnene Claude kan gjøre (utkast, mottakere, tekst, bilde, send).
// Tor slår trinn av og på og velger, og «Lag utkastet» bestiller. Timesjekken lager det; e-post havner i Brev.

struct Teller: Codable, Identifiable, Hashable {
    var id: String
    var navn: String
    var enhet: String
    var enheter: String
    var kilde: String
    var knapp: String?
    var apne: String?
    var poeng_per: Int
    var poeng_tom: Int
    var igjen: Int
    var tatt: Int
    var mal: Int
    var igjen_i_dag: Int
    var hele: Bool
    var poeng_i_dag: Int
    var tom_i_dag: Bool?

    /// Tallet i ringen: hele innboksen når den er liten, ellers det som er igjen av dagens porsjon
    var tall: Int { hele ? igjen : igjen_i_dag }
    var ferdig: Bool { igjen == 0 || igjen_i_dag == 0 }
    var tekst: String {
        if igjen == 0 { return "Tom innboks" + (tatt > 0 ? " · \(tatt) tatt i dag" : "") }
        if hele { return "\(igjen) igjen" + (tatt > 0 ? " · \(tatt) tatt i dag" : "") }
        if igjen_i_dag > 0 { return "\(igjen_i_dag) igjen i dag" + (tatt > 0 ? " · \(tatt) tatt" : "") }
        return "Dagens porsjon er tatt · \(tatt) tatt"
    }
    var poengTekst: String { poeng_per > 0 ? "+\(poeng_per) per \(enhet)" : "Poeng for hver \(enhet) i Brev" }
    /// E-post: bonusen for tom innboks gis i Brev (alle kontoene), ikke av telleren
    var tomTekst: String {
        poeng_tom > 0 ? (tom_i_dag == true ? "Tom innboks +\(poeng_tom) ✓" : "Tom innboks +\(poeng_tom)") : "Tom innboks gir bonus i Brev"
    }
    /// Fiken-telleren åpner Tors egen app Regnskap (foreningens Fiken) på iPhone og Mac; Fiken på nettet bare når
    /// Regnskap ikke finnes på Mac-en (fl-gjoreliste-02).
    var appNavn: String {
        if kilde == "brev" { return "Brev" }
        #if os(macOS)
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: "no.sparhell.regnskap") != nil ? "Regnskap" : "Fiken"
        #else
        return "Regnskap"
        #endif
    }
}

struct HjelpValg: Codable, Hashable {
    var id: String
    var tittel: String
    var tekst: String?
    var bilde: String?
    var valgt: Bool?
}

struct HjelpSteg: Codable, Hashable {
    var id: String
    var tittel: String
    var tekst: String?
    var pa: Bool?
    var fast: Bool?
    var flere: Bool?
    var valg: [HjelpValg]?
    var erPa: Bool { fast == true || pa != false }
}

struct HjelpResultat: Codable, Hashable { var tekst: String?; var lenke: String? }

struct Hjelp: Codable, Hashable {
    var status: String?
    var knapp: String?
    var steg: [HjelpSteg]
    var resultat: HjelpResultat?
    var bestilt: String?
    /// «Gi til» (Tor 21.12.2026): personen utkastet skrives til, og tittelen oppgaven hadde før den ble
    /// «Send utkastet til …». Databasen krysser av når e-posten er sendt og legger saken under Venter.
    var gi_til: String? = nil
    var opprinnelig: String? = nil
}

extension Store {
    /// Henter tellerne (små tall, uten å vente på resten av lista)
    func lastTellere() async {
        guard loggedIn else { return }
        if let t: [Teller] = try? await API.shared.select("tellere_vis", [URLQueryItem(name: "order", value: "rekkefolge")]) {
            if t != tellere { tellere = t }
        }
    }

    /// Lagrer valgene i den trinnvise hjelpen (sendes via køen, som alle andre endringer)
    func lagreHjelp(_ t: TaskRow, _ h: Hjelp, angreTekst: String? = nil) async {
        guard let i = tasks.firstIndex(where: { $0.id == t.id }) else { return }
        let forrige = tasks[i].hjelp
        tasks[i].hjelp = h
        if let data = try? JSONEncoder().encode(h), let obj = try? JSONSerialization.jsonObject(with: data) {
            await iKo(.oppdater("tasks", t.id, ["hjelp": obj]))
        }
        scheduleSync()
        if let angreTekst {
            undoItem = UndoItem(text: angreTekst, prev: nil, action: { [weak self] in
                guard let self, let j = self.tasks.firstIndex(where: { $0.id == t.id }) else { return }
                self.tasks[j].hjelp = forrige
                let obj: Any = forrige.flatMap { try? JSONEncoder().encode($0) }.flatMap { try? JSONSerialization.jsonObject(with: $0) } ?? NSNull()
                await self.iKo(.oppdater("tasks", t.id, ["hjelp": obj]))
                self.scheduleSync()
            })
            let id = undoItem?.id
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                if self?.undoItem?.id == id { self?.undoItem = nil }
            }
        }
    }
}

// MARK: - Tellerne i lista

struct TellerSeksjon: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if store.settings.innbokser && !store.tellere.isEmpty {
            Section("Innbokser") {
                ForEach(store.tellere) { TellerRad(teller: $0) }
            }
        }
    }
}

struct TellerRad: View {
    let teller: Teller
    @Environment(\.openURL) private var openURL

    private var maaler: some View {
        Gauge(value: Double(teller.ferdig ? 1 : (teller.mal > 0 ? min(teller.tatt, teller.mal) : 0)),
              in: 0...Double(teller.ferdig ? 1 : max(teller.mal, 1))) {
            EmptyView()
        } currentValueLabel: {
            if teller.igjen == 0 { Image(systemName: "checkmark") } else { Text("\(teller.tall)").monospacedDigit() }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(accent)
        .accessibilityHidden(true)
    }

    private var tekster: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(teller.navn).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
            Text(teller.tekst).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var poengMerke: some View {
        if teller.poeng_i_dag > 0 {
            Text("+\(teller.poeng_i_dag)")
                .font(.subheadline.weight(.bold)).monospacedDigit()
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(accent.opacity(0.15), in: Capsule())
                .foregroundStyle(accent)
                .fixedSize()
        }
    }

    // Synlig knapp, som på nettsiden (Tor 12.12.2026). Hele raden er knappen, så denne gjør det samme som et
    // trykk på raden – bare når noe er igjen.
    @ViewBuilder private var apneKnapp: some View {
        if teller.igjen > 0 {
            KnappEtikett(tekst: "Åpne \(teller.appNavn)", symbol: "arrow.up.forward.app", hoyde: 28)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 10)
                .background(accentFyll, in: Capsule())
                .foregroundStyle(.white)
                .accessibilityHidden(true)
        }
    }

    var body: some View {
        Button(action: apne) {
            VStack(alignment: .leading, spacing: 8) {
                // Knappen under teksten når det er trangt
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { maaler; tekster; Spacer(minLength: 8); poengMerke; apneKnapp }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) { maaler; tekster; Spacer(minLength: 8); poengMerke }
                        apneKnapp
                    }
                }
                if teller.mal > 0 && !teller.ferdig {
                    ProgressView(value: Double(min(teller.tatt, teller.mal)), total: Double(teller.mal)).tint(accent)
                }
                HStack {
                    Text(teller.poengTekst)
                    Spacer()
                    Label(teller.tomTekst, systemImage: "trophy")
                        .labelStyle(.titleAndIcon)
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(teller.navn): \(teller.tekst)")
        .accessibilityHint(teller.igjen > 0 ? "Åpner \(teller.appNavn)" : "")
    }

    private func apne() {
        guard teller.igjen > 0 else { return }
        Haptikk.valg()
        let nett = teller.apne.flatMap(URL.init(string:))
        #if os(macOS)
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: teller.kilde == "brev" ? "no.sparhell.brev" : "no.sparhell.regnskap") {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
            return
        }
        if let nett { openURL(nett) }
        #else
        // På iPhone: Brev eller Regnskap-appen (foreningens Fiken), ellers Fiken på nettet
        let app = URL(string: teller.kilde == "brev" ? "brev://" : "regnskap://")!
        openURL(app) { ok in if !ok, let nett, nett.scheme?.hasPrefix("http") == true { openURL(nett) } }
        #endif
    }
}

// MARK: - Lenker i notatet (Tor 12.12.2026). Delt mellom iPhone og Mac; nettsiden gjør lenkene i teksten klikkbare.

/// Én rad per nettlenke i notatet, rett under notatfeltet. Trykk åpner lenken; trykk i notatet redigerer som før.
struct NotatLenker: View {
    let tekst: String
    @Environment(\.openURL) private var openURL

    private static let finner = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Nettlenkene i teksten (bare http og https), i rekkefølge og uten gjentakelser
    static func lenker(_ s: String) -> [URL] {
        guard s.contains("."), let finner = Self.finner else { return [] }
        var ut: [URL] = []
        for m in finner.matches(in: s, options: [], range: NSRange(s.startIndex..., in: s)) {
            guard let u = m.url, let skjema = u.scheme?.lowercased(), skjema == "http" || skjema == "https",
                  !ut.contains(u) else { continue }
            ut.append(u)
        }
        return ut
    }

    /// Domenet og en kort sti, som «fiken.no – kjøp 123» (designvalg 12.12.2026): hele ledd så langt det er plass –
    /// aldri kuttet midt i, ingen ellipse
    static func kort(_ u: URL) -> String {
        var vert = u.host ?? u.absoluteString
        if vert.hasPrefix("www.") { vert.removeFirst(4) }
        var sti = ""
        for del in u.pathComponents where del != "/" {
            guard vert.count + sti.count + del.count + 4 <= 40 else { break }
            sti += (sti.isEmpty ? "" : " ") + del
        }
        return sti.isEmpty ? vert : vert + " – " + sti
    }

    var body: some View {
        ForEach(Self.lenker(tekst), id: \.self) { u in
            Button { openURL(u) } label: {
                HStack {
                    Label(Self.kort(u), systemImage: "link")
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            #if os(macOS)
            .buttonStyle(.plain)
            #endif
            .foregroundStyle(accent)
            .accessibilityHint("Åpner lenken")
        }
    }
}

// MARK: - Vedlegg på oppgaven (Tor 12.12.2026, designvalg punkt 7). Delt mellom iPhone og Mac; nettsiden har det samme.

/// Raden under tittelen: én liten knapp per vedlegg («kvittering» med PDF-symbol, «bilde» med bildesymbol) som åpner
/// vedlegget, og «Legg ved» (Bilder eller Filer). Filene ligger i den private Storage-bøtta «gjoreliste».
struct VedleggRad: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    @State private var velgBilde = false
    @State private var velgFil = false
    @State private var bilde: PhotosPickerItem?
    @State private var jobber = false
    @State private var feil: String?
    @State private var vis: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Under hverandre: ingenting skal ligge utenfor kanten (Tor 18.12.2026: ingen vannrett dragging)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(task.vedlegg ?? [], id: \.sti) { v in
                    Button { Task { await apne(v) } } label: {
                        // Lange filnavn brytes i stedet for å gå ut over kanten
                        HStack(spacing: 6) {
                            Image(systemName: v.erPdf ? "doc.richtext" : "photo")
                            Text(v.n).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                        }
                        .frame(minHeight: 28)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(accent)
                    .contextMenu {
                        Button(role: .destructive) { Task { await store.fjernVedlegg(task, v) } } label: {
                            Label("Fjern vedlegget fra oppgaven", systemImage: "trash")
                        }
                    }
                }
                if jobber {
                    ProgressView().controlSize(.small)
                }
                Menu {
                    Button { velgBilde = true } label: { Label("Bilder", systemImage: "photo.on.rectangle") }
                    Button { velgFil = true } label: { Label("Filer", systemImage: "folder") }
                } label: {
                    KnappEtikett(tekst: "Legg ved", symbol: "paperclip", hoyde: 28)
                }
                .menuStyle(.button)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.primary)
                .disabled(jobber)
            }
            .padding(.vertical, 4)
            if let feil {
                Text(feil).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .photosPicker(isPresented: $velgBilde, selection: $bilde, matching: .images)
        .fileImporter(isPresented: $velgFil, allowedContentTypes: [.pdf, .image]) { svar in
            if case .success(let url) = svar { Task { await leggVedFil(url) } }
        }
        .onChange(of: bilde) { _, ny in
            guard let ny else { return }
            bilde = nil
            Task { await leggVedBilde(ny) }
        }
        .quickLookPreview($vis)
    }

    /// Henter vedlegget og viser det i Kikk (PDF og bilder, med Del-knappen fra systemet)
    private func apne(_ v: Vedlegg) async {
        feil = nil
        jobber = true
        defer { jobber = false }
        do {
            let data = try await API.shared.hentFil("gjoreliste", sti: v.sti)
            let navn = v.n.replacingOccurrences(of: "/", with: "-")
            let fil = FileManager.default.temporaryDirectory.appendingPathComponent(navn + (v.erPdf ? ".pdf" : ".jpg"))
            try data.write(to: fil, options: .atomic)
            vis = fil
        } catch where erAvbrutt(error) {   // siden ble lukket mens vedlegget ble hentet
        } catch {
            feil = "Fikk ikke åpnet vedlegget. \(norskFeil(error))"
        }
    }

    private func leggVedBilde(_ item: PhotosPickerItem) async {
        feil = nil
        jobber = true
        defer { jobber = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let jpg = Self.jpeg(data) else {
                feil = "Fikk ikke lest bildet."
                return
            }
            try await store.leggVed(task, data: jpg, navn: nyttNavn("bilde"), pdf: false)
        } catch {
            feil = "Fikk ikke lagt ved bildet. \(norskFeil(error))"
        }
    }

    private func leggVedFil(_ url: URL) async {
        feil = nil
        jobber = true
        defer { jobber = false }
        let tilgang = url.startAccessingSecurityScopedResource()
        defer { if tilgang { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let pdf = url.pathExtension.lowercased() == "pdf"
            if pdf {
                try await store.leggVed(task, data: data, navn: Self.lesbartNavn(url), pdf: true)
            } else if let jpg = Self.jpeg(data) {
                try await store.leggVed(task, data: jpg, navn: nyttNavn("bilde"), pdf: false)
            } else {
                feil = "Fikk ikke lest filen."
            }
        } catch {
            feil = "Fikk ikke lagt ved filen. \(norskFeil(error))"
        }
    }

    /// «bilde», «bilde 2» … så knappene kan skilles fra hverandre
    private func nyttNavn(_ grunn: String) -> String {
        let brukt = Set((task.vedlegg ?? []).map(\.n))
        if !brukt.contains(grunn) { return grunn }
        var i = 2
        while brukt.contains("\(grunn) \(i)") { i += 1 }
        return "\(grunn) \(i)"
    }

    /// Filnavnet uten endelse og uten bindestreker/understreker, så det leses som et navn
    static func lesbartNavn(_ url: URL) -> String {
        let n = url.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "dokument" : n
    }

    /// Gjør bildet om til JPEG (høyst 2400 punkter på den lengste siden), likt på iPhone og Mac
    static func jpeg(_ data: Data) -> Data? {
        guard let kilde = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let valg: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 2400,
                                     kCGImageSourceCreateThumbnailWithTransform: true]
        guard let bilde = CGImageSourceCreateThumbnailAtIndex(kilde, 0, valg as CFDictionary) else { return nil }
        let ut = NSMutableData()
        guard let mal = CGImageDestinationCreateWithData(ut as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(mal, bilde, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(mal) else { return nil }
        return ut as Data
    }
}

// MARK: - Trinnvis hjelp i oppgaven

struct HjelpSeksjoner: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let h = task.hjelp, !h.steg.isEmpty, h.status != "selv" {
            if h.status == "bestilt" || h.status == "klar" {
                Section("Claude kan hjelpe") {
                    if h.status == "bestilt", let p = h.gi_til {
                        // «Gi til» (Tor 21.12.2026): utkastet lages i det stille, Brev åpnes ikke
                        Label("Claude skriver e-posten til \(p). Utkastet legges i Brev.", systemImage: "hourglass")
                    } else if h.status == "bestilt" {
                        Label("Bestilt. Claude lager det i løpet av timen, og e-postutkast dukker opp i Brev.", systemImage: "hourglass")
                        Button("Endre valgene") { var n = h; n.status = "ny"; lagre(n) }
                    } else {
                        Label(h.resultat?.tekst ?? "Utkastet ligger i Brev. Les, rett og send selv.", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(accent)
                        if let p = h.gi_til {
                            Text("Når e-posten til \(p) er sendt, krysses denne av og saken legges under Venter.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        if let l = h.resultat?.lenke, let url = URL(string: l) {
                            Button("Åpne") { openURL(url) }
                        }
                    }
                }
            } else {
                ForEach(Array(h.steg.enumerated()), id: \.element.id) { i, s in
                    Section {
                        stegRad(h, i, s)
                        if s.erPa, let valg = s.valg, !valg.isEmpty {
                            ForEach(Array(valg.enumerated()), id: \.element.id) { j, v in
                                valgRad(h, i, s, j, v)
                            }
                        }
                    } header: {
                        if i == 0 { Text("Claude kan hjelpe") }
                    } footer: {
                        if s.erPa, let t = s.tekst, !t.isEmpty { Text(t) }
                    }
                }
                Section {
                    Button {
                        var n = h; n.status = "bestilt"; n.bestilt = Day.nowISO()
                        Haptikk.suksess()
                        lagre(n, angre: "Bestilt. Claude lager det i løpet av timen.")
                    } label: {
                        Text(h.knapp ?? "Lag utkastet").bold().frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accentFyll)
                    .listRowSeparator(.hidden)
                    Button("Jeg gjør det selv") { var n = h; n.status = "selv"; lagre(n, angre: "Greit, du tar den selv.") }
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    @ViewBuilder
    private func stegRad(_ h: Hjelp, _ i: Int, _ s: HjelpSteg) -> some View {
        let tittel = HStack(spacing: 10) {
            Text("\(i + 1)")
                .font(.footnote.weight(.bold)).monospacedDigit()
                .frame(width: 24, height: 24)
                .background(s.erPa ? accentFyll : Color.secondary.opacity(0.3), in: Circle())
                .foregroundStyle(.white)
                .accessibilityHidden(true)
            Text(s.tittel).fontWeight(.semibold)
        }
        if s.fast == true {
            tittel
        } else {
            Toggle(isOn: Binding(get: { s.erPa }, set: { på in var n = h; n.steg[i].pa = på; lagre(n) })) { tittel }
                .tint(accent)
        }
    }

    private func valgRad(_ h: Hjelp, _ i: Int, _ s: HjelpSteg, _ j: Int, _ v: HjelpValg) -> some View {
        Button {
            Haptikk.valg()
            var n = h
            guard var L = n.steg[i].valg else { return }
            if s.flere == true { L[j].valgt = !(L[j].valgt ?? false) } else { for k in L.indices { L[k].valgt = (k == j) } }
            n.steg[i].valg = L
            lagre(n)
        } label: {
            HStack(spacing: 12) {
                if let b = v.bilde, let url = URL(string: b) {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.15) }
                        .frame(width: 64, height: 44).clipShape(RoundedRectangle(cornerRadius: 6))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(v.tittel).foregroundStyle(.primary)
                    if let t = v.tekst, !t.isEmpty { Text(t).font(.footnote).foregroundStyle(.secondary) }
                }
                Spacer()
                if v.valgt == true { Image(systemName: "checkmark").foregroundStyle(accent).fontWeight(.semibold) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(v.valgt == true ? .isSelected : [])
    }

    private func lagre(_ n: Hjelp, angre: String? = nil) {
        Task { await store.lagreHjelp(task, n, angreTekst: angre) }
    }
}

// Tolerant lesing (gjennomgang 12.12.2026): mangler et felt i hjelpen på én oppgave, skal ikke hele lista slutte å
// oppdatere seg. Ligger i utvidelser, så de vanlige initialisererne beholdes.
extension HjelpValg {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString,
                  tittel: (try? c.decodeIfPresent(String.self, forKey: .tittel)) ?? "",
                  tekst: try? c.decodeIfPresent(String.self, forKey: .tekst),
                  bilde: try? c.decodeIfPresent(String.self, forKey: .bilde),
                  valgt: try? c.decodeIfPresent(Bool.self, forKey: .valgt))
    }
}

extension HjelpSteg {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString,
                  tittel: (try? c.decodeIfPresent(String.self, forKey: .tittel)) ?? "",
                  tekst: try? c.decodeIfPresent(String.self, forKey: .tekst),
                  pa: try? c.decodeIfPresent(Bool.self, forKey: .pa),
                  fast: try? c.decodeIfPresent(Bool.self, forKey: .fast),
                  flere: try? c.decodeIfPresent(Bool.self, forKey: .flere),
                  valg: try? c.decodeIfPresent([HjelpValg].self, forKey: .valg))
    }
}

extension Hjelp {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(status: try? c.decodeIfPresent(String.self, forKey: .status),
                  knapp: try? c.decodeIfPresent(String.self, forKey: .knapp),
                  steg: (try? c.decodeIfPresent([HjelpSteg].self, forKey: .steg)) ?? [],
                  resultat: try? c.decodeIfPresent(HjelpResultat.self, forKey: .resultat),
                  bestilt: try? c.decodeIfPresent(String.self, forKey: .bestilt))
        // «Gi til» må overleve ny henting, ellers glemmes personen og databasen krysser aldri av (gk-gjoreliste-1-03)
        gi_til = try? c.decodeIfPresent(String.self, forKey: .gi_til)
        opprinnelig = try? c.decodeIfPresent(String.self, forKey: .opprinnelig)
    }
}

// MARK: - Venter, Gjort og «Gi til» (Tor 13.12.2026, skisse 2026-12-12-fg-gjoreliste-07). Delt mellom iPhone og Mac.
// Samme innhold og handlinger som nettsidens Venter- og Gjort-fane; logikken ligger i Store.swift.

/// Raden «Venter» i sidepanelet: antall til høyre og «2 · purr i dag» under når noen skal purres.
struct VenterSideLabel: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let tall = store.venterTall()
        Label {
            VStack(alignment: .leading, spacing: 1) {
                Text("Venter")
                if tall.purrIDag > 0 {
                    Text("\(tall.purrIDag) · purr i dag").font(.caption).foregroundStyle(.secondary)
                }
            }
        } icon: {
            Image(systemName: "person.2.wave.2")
        }
        .badge(tall.alle)
    }
}

/// Raden «Gjort» (iPhone, ytre skjerm): det du har gjort i dag og hele historikken på én side.
/// «Gjort i dag» og «Gjort» er slått sammen (Tor 13.12.2026). Antallet er det som er gjort i dag.
struct GjortSideLabel: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Label("Gjort", systemImage: "checkmark.circle")
            .badge(store.sideTall().gjort)
    }
}

/// Innholdet i «Venter»: én rad per person, med «purr nå»/«purr <dato>» og knappene på raden.
struct VenterSeksjon: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let liste = store.venterListe()
        Section {
            if liste.isEmpty {
                Text("Du venter ikke på noen.").foregroundStyle(.secondary)
            }
            ForEach(liste) { r in
                VenterRadView(rad: r)
            }
        } footer: {
            Text("Dette er ikke dine oppgaver. Gi en oppgave til noen med «Gi til» i oppgaven.")
        }
        .animation(.spring(duration: 0.45), value: liste.map(\.id))
    }
}

struct VenterRadView: View {
    @EnvironmentObject var store: Store
    let rad: VenterRad
    /// «Vis mer»: resten av teksten som punkter (Tor 21.12.2026: aldri en grå tekstvegg)
    @State private var apen = false
    var body: some View {
        let na = rad.purr <= store.today
        let deler = Store.venterDeler(rad.hva)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                // Hvem i fet, så det det gjelder i vanlig tekst på samme linje – kort, aldri en grå blokk
                (Text(rad.hvem).bold() + Text(deler.kort.isEmpty ? "" : " · \(deler.kort)"))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(store.purrTekst(rad))
                    .font(.subheadline.weight(na ? .semibold : .regular))
                    .foregroundStyle(na ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
                    .fixedSize()
            }
            if rad.gitt {
                Text("Gitt av deg").font(.caption).foregroundStyle(.secondary)
            }
            if !deler.punkter.isEmpty {
                if apen {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(Array(deler.punkter.enumerated()), id: \.offset) { _, p in punkt(p) }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
                Button { withAnimation(.snappy) { apen.toggle() } } label: {
                    Label(apen ? "Vis mindre" : "Vis mer", systemImage: apen ? "chevron.up" : "chevron.down")
                        .labelStyle(TettLabel())
                        .font(.subheadline)
                }
                .buttonStyle(.borderless)
                .tint(accent)
            }
            // Synlige knapper på raden (sveip og høyreklikk/langt trykk gjør det samme)
            // Stor skrift eller smal skjerm: knappene under hverandre i stedet for ut over kanten
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { hovedKnapp; andreKnapp; ikkePurrKnapp }
                VStack(alignment: .leading, spacing: 8) { hovedKnapp; HStack(spacing: 8) { andreKnapp; ikkePurrKnapp } }
                VStack(alignment: .leading, spacing: 8) { hovedKnapp; andreKnapp; ikkePurrKnapp }
            }
            .controlSize(.small)
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button { Task { await hoved() } } label: {
                Label(rad.gitt ? "Ferdig" : "Har svart", systemImage: "checkmark.circle")
            }
            .tint(accent)
            Button { Task { await store.ikkePurr(rad) } } label: {
                Label("Ikke purr", systemImage: "bell.slash")
            }
            .tint(.gray)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { Task { await andre() } } label: {
                Label(rad.gitt ? "Tilbake til meg" : "Purr senere",
                      systemImage: rad.gitt ? "arrow.uturn.backward" : "clock.arrow.circlepath")
            }
            .tint(.gray)
        }
        .contextMenu {
            Button { Task { await hoved() } } label: {
                Label(rad.gitt ? "Ferdig" : "Har svart", systemImage: "checkmark.circle")
            }
            Button { Task { await andre() } } label: {
                Label(rad.gitt ? "Tilbake til meg" : "Purr senere",
                      systemImage: rad.gitt ? "arrow.uturn.backward" : "clock.arrow.circlepath")
            }
            Button { Task { await store.ikkePurr(rad) } } label: {
                Label("Ikke purr", systemImage: "bell.slash")
            }
        }
    }
    // KnappEtikett, ikke Label: Label i knapper med ramme ble høye, tomme piller (Tor 19.12.2026, sjette gang)
    private var hovedKnapp: some View {
        Button { Task { await hoved() } } label: {
            KnappEtikett(tekst: rad.gitt ? "Ferdig" : "Har svart", symbol: "checkmark.circle", hoyde: 28)
        }
        .buttonStyle(.borderedProminent)
        .tint(accentFyll)
    }

    private var andreKnapp: some View {
        Button { Task { await andre() } } label: {
            KnappEtikett(tekst: rad.gitt ? "Tilbake til meg" : "Purr senere",
                         symbol: rad.gitt ? "arrow.uturn.backward" : "clock.arrow.circlepath", hoyde: 28)
        }
        .buttonStyle(.bordered)
        .tint(.primary)
    }

    // «Ikke purr» (Tor 21.12.2026): ut av Venter uten svar, med Angre i boblen
    private var ikkePurrKnapp: some View {
        Button { Task { await store.ikkePurr(rad) } } label: {
            KnappEtikett(tekst: "Ikke purr", symbol: "bell.slash", hoyde: 28)
        }
        .buttonStyle(.bordered)
        .tint(.primary)
    }

    /// Et punkt: en dato først («26.11:», «24.11 kl. 08:45») står i fet
    private static let datoForst = try? NSRegularExpression(pattern: #"^\d{1,2}\.\d{1,2}(\.\d{2,4})?( kl\. \d{1,2}[:.]\d{2})?:?"#)
    private func punkt(_ p: String) -> some View {
        let dato = Self.datoForst?.firstMatch(in: p, range: NSRange(p.startIndex..., in: p)).flatMap { Range($0.range, in: p) }
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("•").foregroundStyle(.secondary)
            Group {
                if let d = dato {
                    Text(String(p[d])).bold() + Text(String(p[d.upperBound...]))
                } else {
                    Text(p)
                }
            }
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
    private func hoved() async {
        if rad.gitt { await store.gittBortFerdig(rad) } else { await store.harSvart(rad) }
    }
    private func andre() async {
        if rad.gitt { await store.tilbakeTilMeg(rad) } else { await store.purrSenere(rad) }
    }
}

/// Siden «Gjort»: det du har gjort i dag øverst (det «Gjort i dag» viste, med de samme handlingene),
/// så hele historikken per dag med poeng, og «Angre» der nettsiden har det.
/// «Gjort i dag» og «Gjort» er slått sammen til denne ene siden (Tor 13.12.2026).
struct GjortSeksjoner: View {
    @EnvironmentObject var store: Store
    /// iPhone: trykk på en gjort oppgave åpner den. Mac: nil – der velges raden med `.tag` i `List(selection:)`.
    var apne: ((TaskRow) -> Void)? = nil
    /// Siste 60 dager vises, resten bak «Vis eldre» (Tor 22.12.2026). Søket finner alt uansett.
    static let steg = 60
    /// Verdien når alt vises, også det som mangler dato
    static let altVises = 100_000
    @SceneStorage("gjoreliste.gjortDager") private var dagerVist = 60
    var body: some View {
        let data = store.gjortData()   // husket i Store til lista endres (feiljakt 2026-12-13-gjoreliste-gjort-tungt)
        let dager = data.dager
        let iDag = dager.first { $0.dag == store.today }
        let tidligere = dager.filter { $0.dag != store.today }
        let vist = tidligere.filter { synes($0.dag) }
        let neste = tidligere.first { !synes($0.dag) }?.dag
        let st = data.iDag
        let uke = data.uke
        let best = data.best
        // I dag øverst
        Section {
            if let iDag {
                ForEach(iDag.rader) { r in rad(r) }
            } else {
                Text("Ingenting gjort ennå i dag. Den første gir poeng.").foregroundStyle(.secondary)
            }
        } header: {
            Text(overskrift(store.today, iDag?.poeng ?? 0))
        } footer: {
            Text("\(st.n) ting gjort i dag" + (st.p > 0 && st.p > best ? " – ny rekord!" : "")
                 + " · \(uke) poeng siste 7 dager · beste dag før i dag: \(best)")
        }
        if tidligere.isEmpty {
            Section {
                Text("Det du krysser av, og det Claude ser at du har gjort, havner her, dag for dag.")
                    .foregroundStyle(.secondary)
            }
        }
        // Så historikken, nyeste dag først
        ForEach(vist, id: \.dag) { d in
            Section {
                ForEach(d.rader) { r in rad(r) }
            } header: {
                Text(overskrift(d.dag, d.poeng))
            }
        }
        // Samme knapp som «Vis 5 til» i Gjøremål
        if let neste {
            Section {
                visKnapp("Vis eldre", "chevron.down") {
                    // Uten animasjon, som «Vis 5 til»: du blir stående der du er, og de eldre kommer rett under
                    var t = Transaction(); t.disablesAnimations = true
                    withTransaction(t) { dagerVist = Self.dagerFor(neste, store.today) }
                }
            }
        } else if dagerVist > Self.steg {
            Section { visKnapp("Vis færre", "chevron.up") { withAnimation { dagerVist = Self.steg } } }
        }
    }
    private func synes(_ dag: String) -> Bool {
        if dagerVist >= Self.altVises { return true }
        return !dag.isEmpty && dag >= Day.add(store.today, 1 - max(Self.steg, dagerVist))
    }
    /// 60 dager til, og så langt at minst én dag til kommer fram. Det uten dato kommer helt til slutt.
    static func dagerFor(_ neste: String, _ idag: String) -> Int {
        guard !neste.isEmpty else { return altVises }
        return (Day.diff(idag, neste) / steg + 1) * steg
    }
    private func visKnapp(_ tekst: String, _ symbol: String, _ gjor: @escaping () -> Void) -> some View {
        Button(action: gjor) { Label(tekst, systemImage: symbol) }
            #if os(macOS)
            .buttonStyle(.link)
            #endif
    }
    /// Gjorte og strøkne oppgaver kan åpnes (trykk på iPhone, velg på Mac); svar, gjentakelser og ekstrapoeng ikke.
    @ViewBuilder
    private func rad(_ r: GjortRad) -> some View {
        if let id = r.oppgaveId {
            GjortRadView(rad: r, apne: apne).tag(id)
        } else {
            GjortRadView(rad: r, apne: nil)
        }
    }
    private func overskrift(_ dag: String, _ poeng: Int) -> String {
        let navn = dag.isEmpty ? "Uten dato" : (dag == store.today ? "I dag" : Day.kort(dag))
        return poeng > 0 ? "\(navn) · \(poeng) poeng" : navn
    }
}

struct GjortRadView: View {
    @EnvironmentObject var store: Store
    let rad: GjortRad
    var apne: ((TaskRow) -> Void)? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let apne, let id = rad.oppgaveId, let t = store.oppgave(id) {
                Button { apne(t) } label: { innhold.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
            } else {
                innhold
            }
            if rad.angreId != nil {
                Button { Task { await store.angreGjort(rad) } } label: {
                    KnappEtikett(tekst: "Angre", symbol: "arrow.uturn.backward", hoyde: 22)
                }
                .buttonStyle(.bordered)
                .tint(.primary)
                .controlSize(.small)
                .fixedSize()
            }
        }
        .contextMenu {
            if rad.angreId != nil {
                Button { Task { await store.angreGjort(rad) } } label: { Label("Angre", systemImage: "arrow.uturn.backward") }
            }
        }
    }
    /// Teksten og poengene (det du trykker på for å åpne oppgaven)
    private var innhold: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(rad.tekst)
                    .strikethrough(rad.stroket)
                    .foregroundStyle(rad.stroket ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)
                if let e = rad.ekstra {
                    Text(e).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if rad.poeng > 0 {
                Text("+\(rad.poeng)")
                    .font(.footnote.weight(.bold).monospacedDigit())
                    .foregroundStyle(accent)
                    .fixedSize()
            }
        }
    }
}

/// «Gi til …» i oppgaven, ved «Ikke nå»: navnene fra config «gjoreliste-personer». Vises ikke uten navn.
struct GiTilMeny: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    /// Kalles før oppgaven gis bort (iPhone lukker arket)
    var etter: () -> Void = {}
    var body: some View {
        if !store.personer.isEmpty, (task.deleg ?? "").isEmpty, task.hjelp?.gi_til == nil {
            Menu {
                ForEach(store.personer, id: \.self) { p in
                    Button(p) { etter(); Task { await store.giTil(task, p) } }
                }
            } label: {
                // KnappEtikett, ikke Label: Label i en knapp med ramme ble en høy pille uten tekst (fe-gjoreliste-17)
                KnappEtikett(tekst: "Gi til", symbol: "person.crop.circle.badge.arrow.forward", hoyde: 22, fyll: true)
            }
            .menuStyle(.button)
            .buttonStyle(.bordered)
            .tint(.primary)
            .accessibilityHint("Claude skriver en e-post til personen og legger den som utkast i Brev")
        }
    }
}


/// «Flere valg» i oppgaven (Tor 15.12.2026, skisse B): tre prikker ved «Ikke nå» / «Gi til». Apples egen meny.
struct FlereValgMeny: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    /// «Gi til» inne i menyen (iPhone, der det ikke er plass til egen knapp)
    var medGiTil = false
    /// Kalles før handlingen (iPhone lukker arket)
    var etter: () -> Void = {}
    var body: some View {
        Menu { FlereValgInnhold(task: task, medGiTil: medGiTil, etter: etter) } label: {
            #if os(iOS)
            Image(systemName: "ellipsis").frame(width: 28, height: 36)
            #else
            Image(systemName: "ellipsis")
            #endif
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .tint(.primary)
        .accessibilityLabel("Flere valg")
    }
}

/// Innholdet i «Flere valg» – brukes både bak de tre prikkene og i langt trykk / høyreklikk.
struct FlereValgInnhold: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    var medGiTil = false
    var etter: () -> Void = {}
    var body: some View {
        if medGiTil, !store.personer.isEmpty, (task.deleg ?? "").isEmpty, task.hjelp?.gi_til == nil {
            Section("Gi til") {
                ForEach(store.personer, id: \.self) { p in
                    Button { etter(); Task { await store.giTil(task, p) } } label: {
                        Label(p, systemImage: "person.crop.circle.badge.arrow.forward")
                    }
                }
            }
        }
        // «Legg bort» (til en dato, noen uker, på ubestemt tid) ligger i «Ikke nå»-menyen fra 21.12.2026
        Section("Stryk fordi") {
            Button { etter(); Task { await store.complete(task) } } label: {
                Label("Var allerede gjort", systemImage: "checkmark.circle")
            }
            Button { etter(); Task { await store.drop(task, grunn: "uviktig") } } label: {
                Label("Ikke viktig", systemImage: "arrow.down.circle")
            }
            Button { etter(); Task { await store.drop(task, grunn: "feil") } } label: {
                Label("Stemmer ikke", systemImage: "exclamationmark.circle")
            }
            Button { etter(); Task { await store.drop(task, grunn: "ikke_flere") } } label: {
                Label("Ikke lag flere sånne", systemImage: "nosign")
            }
        }
    }
}

/// Valgene i «Ikke nå»-menyen (Tor 21.12.2026, skisse godkjent). Brukes i knappen og i høyreklikk/langt trykk.
struct IkkeNaaInnhold: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    var etter: () -> Void = {}
    var body: some View {
        let valg = store.ikkeNaaValg(task)
        ForEach(valg) { v in
            Button { etter(); Task { await store.leggBort(task, v) } } label: { Label(v.navn, systemImage: v.symbol) }
            if v.claude { Divider() }
        }
        Button { etter(); Task { await store.leggBortLenge(task, ubestemt: false) } } label: {
            Label("Noen uker", systemImage: "calendar.badge.clock")
        }
        Button { etter(); Task { await store.leggBortLenge(task, ubestemt: true) } } label: {
            Label("På ubestemt tid", systemImage: "archivebox")
        }
        Divider()
        // Arket lukkes ikke først: datovelgeren åpnes oppå (iPhone) eller i hovedvinduet (Mac)
        Button { store.leggBortDatoId = task.id } label: { Label("Velg dato", systemImage: "calendar") }
    }
}

/// «Ikke nå» som knapp med meny. Er oppgaven alt lagt bort, står «Hent tilbake» i stedet.
struct IkkeNaaMeny: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    var hoyde: CGFloat = 22
    var etter: () -> Void = {}
    var body: some View {
        if let z = task.snooze, z > store.today {
            Button { etter(); Task { await store.bringBack(task) } } label: {
                KnappEtikett(tekst: "Hent tilbake", symbol: "tray.and.arrow.up", hoyde: hoyde, fyll: true)
            }
            .buttonStyle(.bordered)
            .tint(.primary)
        } else {
            Menu { IkkeNaaInnhold(task: task, etter: etter) } label: {
                KnappEtikett(tekst: "Ikke nå", symbol: "tray.and.arrow.down", hoyde: hoyde, fyll: true)
            }
            .menuStyle(.button)
            .buttonStyle(.bordered)
            .tint(.primary)
            .accessibilityHint("Velg hvor lenge oppgaven skal ligge")
        }
    }
}

/// Arket med datovelgeren for «Legg bort → Til en dato» i ⋯-menyen. Henges på hovedvinduet (og oppgavearket på iPhone).
struct LeggBortDatoArk: ViewModifier {
    @EnvironmentObject var store: Store
    /// iPhone: hovedvinduet viser arket bare når oppgavearket ikke er åpent (da viser oppgavearket det selv)
    var aktiv = true
    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { aktiv && store.leggBortDatoId != nil }, set: { if !$0 { store.leggBortDatoId = nil } })) {
            if let id = store.leggBortDatoId, let t = store.tasks.first(where: { $0.id == id }) {
                LeggBortDatoVelger(task: t)
            }
        }
    }
}

struct LeggBortDatoVelger: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let task: TaskRow
    @State private var dato = Date().addingTimeInterval(86_400 * 7)
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(task.t).font(.headline).fixedSize(horizontal: false, vertical: true)
                    DatePicker("Kommer tilbake", selection: $dato, in: Date().addingTimeInterval(86_400)..., displayedComponents: .date)
                        .datePickerStyle(.graphical)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Velg dato")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Legg bort") {
                        let t = task, d = Day.iso(dato)
                        dismiss()
                        Task { await store.snooze(t, to: d) }
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 360, minHeight: 460)
        #endif
    }
}

/// «Det Claude har lært» i Innstillinger (Tor 15.12.2026): reglene Claude laget av «Ikke lag flere sånne».
struct LaertSection: View {
    @EnvironmentObject var store: Store
    var body: some View {
        // Vises bare når det står noe der (Tor 19.12.2026: «tomt felt så stryk»)
        if !store.laert.isEmpty {
        Section {
            ForEach(store.laert) { l in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l.tekst).fixedSize(horizontal: false, vertical: true)
                        if let d = l.dato { Text(store.kortDato(d)).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Button { Task { await store.glemLaert(l) } } label: { KnappEtikett(tekst: "Glem", symbol: "trash", hoyde: 22) }
                        .buttonStyle(.bordered).tint(.primary).controlSize(.small)
                }
            }
        } header: { Text("Det Claude har lært") }
        }
    }
}

// MARK: - Historikk (Tor 19.12.2026)
// Husarbeid-trykkene og valgene i «Claude foreslår» i én liste, nyeste først. I Innstillinger står de siste rett
// under Lista, og «Vis alle» åpner hele lista.

struct HistRad: Identifiable {
    var id: String
    var dato: Date
    var tekst: String
    var symbol: String
    var chore: ChoreEntry?
    var hendelse: Hendelse? = nil
    /// Husarbeid krysset av i lista: «Angre» åpner oppgaven igjen (Tor 27.12.2026)
    var oppgave: TaskRow? = nil
}

extension Store {
    func historikk() -> [HistRad] {
        let c = chores.compactMap { e -> HistRad? in
            guard let d = HistRad.les(e.at) else { return nil }
            return HistRad(id: "c-" + e.id, dato: d,
                           tekst: Store.choreInfo[e.chore]?.name ?? e.label ?? Chains.step(e.chore)?.task ?? e.chore,
                           symbol: Store.choreInfo[e.chore]?.symbol ?? Chains.step(e.chore)?.symbol ?? (e.kind == "bonus" ? "star.fill" : "checkmark"),
                           chore: e)
        }
        let h = hendelser.compactMap { e -> HistRad? in
            guard let d = HistRad.les(e.tid) else { return nil }
            return HistRad(id: "h-" + e.id, dato: d, tekst: e.tekst, symbol: e.symbol ?? "sparkles", chore: nil, hendelse: e)
        }
        // Husarbeid krysset av i lista de siste 30 dagene (Tor 27.12.2026: fant dem ikke her etter et feiltrykk).
        // Kjedestegene står alt som trykk over.
        let grense = Date().addingTimeInterval(-30 * 86400)
        let o = tasks.compactMap { t -> HistRad? in
            guard t.done == true, t.e == nil, isChore(t) || Self.fonteneOppgaver.contains(t.id),
                  Chains.stepId(fromTask: t.id) == nil,
                  let iso = t.done_at, let d = HistRad.les(iso), d > grense else { return nil }
            return HistRad(id: "o-" + t.id, dato: d, tekst: Store.todyTittel(t.t).0, symbol: "house", chore: nil, oppgave: t)
        }
        return (c + h + o).sorted { $0.dato > $1.dato }
    }
}

extension HistRad {
    private static let inn: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()
    private static let ut: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "EEE d.M. 'kl.' HH:mm"
        return f
    }()
    /// Leser «2026-12-19T09:29:49.123+00:00» og «2026-12-19 09:29:49+00» fra databasen.
    static func les(_ iso: String) -> Date? {
        // Hurtigbufferen først: Historikk tolket alle radene med regex hver gang skjermen ble tegnet (feiljakt 20.12.2026)
        if let d = ISO8601DateFormatter.flex(iso) { return d }
        var s = iso.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: " ", with: "T")
        if s.range(of: #"[+-]\d\d$"#, options: .regularExpression) != nil { s += ":00" }
        return inn.date(from: s)
    }
    var naar: String { Self.ut.string(from: dato) }
}

struct HistRadView: View {
    @EnvironmentObject var store: Store
    let rad: HistRad
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: rad.symbol).foregroundStyle(accent).frame(width: 24)
            // Tiden under teksten, så teksten får bredden (Tor 19.12.2026)
            VStack(alignment: .leading, spacing: 2) {
                Text(rad.tekst).fixedSize(horizontal: false, vertical: true)
                Text(rad.naar).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            // Angre et valg fra «Claude foreslår»: oppgaven tilbake slik den var (Tor 19.12.2026)
            if let h = rad.hendelse, h.angre != nil {
                if h.angret == true {
                    Text("Angret").font(.caption).foregroundStyle(.secondary)
                } else {
                    Button { Task { await store.angreHendelse(h) } } label: {
                        KnappEtikett(tekst: "Angre", symbol: "arrow.uturn.backward", hoyde: 28).font(.subheadline)
                    }
                    .buttonStyle(.bordered)
                    .tint(accent)
                }
            }
            // Angre et husarbeid krysset av i lista: oppgaven blir åpen igjen (Tor 27.12.2026)
            if let t = rad.oppgave {
                Button { Task { await store.settTilbake(t) } } label: {
                    KnappEtikett(tekst: "Angre", symbol: "arrow.uturn.backward", hoyde: 28).font(.subheadline)
                }
                .buttonStyle(.bordered)
                .tint(accent)
            }
        }
    }
}

/// Hele historikken. Feiltrykk på husarbeid kan sveipes bort som før.
struct HistorikkListe: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let rader = store.historikk()
        Section {
            if rader.isEmpty { Text("Ingenting ennå.").foregroundStyle(.secondary) }
            ForEach(rader) { r in
                #if os(iOS)
                HStack(spacing: 4) {
                    HistRadView(rad: r)
                    // Synlig knapp i tillegg til sveip, som på Mac (Tor 11.12.2026: sveip er usynlig)
                    if let e = r.chore {
                        Button {
                            store.chores.removeAll { $0.id == e.id }
                            Task { await store.removeChore(e.id, entry: e) }
                        } label: {
                            Image(systemName: "minus.circle").foregroundStyle(.secondary)
                                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Fjern et feiltrykk")
                    }
                }
                    .swipeActions(edge: .trailing) {
                        if let e = r.chore {
                            Button(role: .destructive) {
                                // Raden tas ut med en gang, resten etterpå (krasj ved raske sveip, Tor 15.12.2026)
                                store.chores.removeAll { $0.id == e.id }
                                Task { await store.removeChore(e.id, entry: e) }
                            } label: { Label("Fjern", systemImage: "trash") }
                        }
                    }
                #else
                HStack {
                    HistRadView(rad: r)
                    if let e = r.chore {
                        Button { Task { await store.removeChore(e.id) } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Fjern et feiltrykk")
                            .help("Fjern et feiltrykk")
                    }
                }
                #endif
            }
        } header: {
            Text("Oppvask \(store.choreCount("oppvask")) · søppel \(store.choreCount("soppel")) · klesvask \(store.choreCount("vask"))")
        }
    }
}

#if os(iOS)
/// I Innstillinger rett under Lista: de tre siste, og «Vis alle».
struct HistorikkSeksjon: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Section {
            let rader = store.historikk()
            if rader.isEmpty { Text("Ingenting ennå.").foregroundStyle(.secondary) }
            ForEach(rader.prefix(3)) { HistRadView(rad: $0) }
            if rader.count > 3 {
                NavigationLink {
                    List { HistorikkListe() }
                        .navigationTitle("Historikk")
                        .navigationBarTitleDisplayMode(.inline)
                } label: { Text("Vis alle").foregroundStyle(accent) }
            }
        } header: { Text("Historikk") }
    }
}
#endif

/// Sveip «Stryk» spør om grunnen med de samme valgene som «Stryk fordi» i ⋯-menyen (Tor 20.12.2026).
/// Brukes av radene på iPhone og Mac.
struct StrykFordi: ViewModifier {
    @EnvironmentObject var store: Store
    let task: TaskRow
    @Binding var vis: Bool
    func body(content: Content) -> some View {
        content.confirmationDialog("Stryk fordi", isPresented: $vis, titleVisibility: .visible) {
            Button("Var allerede gjort") { Task { await store.complete(task) } }
            Button("Ikke viktig") { Task { await store.drop(task, grunn: "uviktig") } }
            Button("Stemmer ikke") { Task { await store.drop(task, grunn: "feil") } }
            Button("Ikke lag flere sånne") { Task { await store.drop(task, grunn: "ikke_flere") } }
            Button("Avbryt", role: .cancel) {}
        }
    }
}

// MARK: - Feilbanner (gk-gjoreliste-1-04 og 2-09, regelen fra Tor 13.12.2026)
// Feil står øverst med hva som feilet, tjeneste og kode, «Prøv igjen» og lukk – ikke som liten rød tekst nederst
// i lista som Tor ikke ser. Oransje, ikke rødt. Teksten er alt lagret i app_feil (norskFeil → Feillogg). Delt med Mac.
struct GjoreFeilBanner: ViewModifier {
    @ObservedObject var store: Store

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let e = store.error {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(e).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                            if let k = store.errorKode { Text(k).font(.caption).foregroundStyle(.secondary) }
                            // «Prøv igjen» prøver det som faktisk feilet, og står der bare når det finnes noe å prøve (fe-gjoreliste-15)
                            if !store.errorUtenProv {
                                Button {
                                    let prov = store.errorProv
                                    store.error = nil; store.errorKode = nil
                                    Task { if let prov { await prov() } else { await store.sendKo(); await store.load() } }
                                } label: { Label(store.errorKnapp?.tekst ?? "Prøv igjen", systemImage: store.errorKnapp?.symbol ?? "arrow.clockwise") }
                                    .font(.subheadline.weight(.semibold))
                                    .buttonStyle(.borderless)
                            }
                        }
                        Spacer(minLength: 0)
                        Button { store.error = nil; store.errorKode = nil } label: {
                            Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Lukk")
                    }
                    .padding(12)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    // Banneret ligger utenfor appens farge, ellers ble «Prøv igjen» blå
                    .tint(accent)
                    .frame(maxWidth: 560)
                    .padding(.horizontal, 12).padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: store.error)
    }
}

extension View {
    func gjoreFeilBanner(_ store: Store) -> some View { modifier(GjoreFeilBanner(store: store)) }
}
