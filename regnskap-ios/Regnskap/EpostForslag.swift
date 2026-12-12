import SwiftUI

/// Bilag fra e-posten, funnet for ALLE banklinjene på én gang (Tor 10.12.2026: «se gjennom alle bilagene først og så
/// grupper de korrekt med en gang. Cache resultatet, ikke søk det opp linje for linje»).
/// Edge `regnskap-epostindeks` leser hver e-post med vedlegg én gang og lagrer beløp og fil-hash; SQL-funksjonen
/// `regnskap_bilag_finn` samkjører alle linjene med alle vedleggene: bare eksakt beløp, e-post 60 dager før til 20 dager
/// etter linja, ikke vedlegg som alt ligger på et kjøp eller i innboksen i Fiken, og ikke beløp der et kjøp alt er
/// registrert. Bildevedlegg leses her på telefonen (Vision, gratis). Svaret lagres i Caches/epost-forslag-v1.json.
@MainActor
final class EpostForslag: ObservableObject {
    static let delt = EpostForslag()

    struct Forslag: Codable, Identifiable, Hashable {
        let linje_id: Int
        let uid: Int
        let indekser: [Int]
        let filnavn: [String?]?
        let fra: String?
        let fra_navn: String?
        let emne: String?
        let epost_dato: String?
        let belop: Double
        let navn_treff: Bool?
        var id: Int { linje_id }
        var navn: [String] { indekser.enumerated().map { i, x in (filnavn?[safe: i] ?? nil) ?? "vedlegg-\(x + 1)" } }
        var avsender: String { (fra_navn?.isEmpty == false ? fra_navn : fra) ?? "ukjent avsender" }
        var dato: String { String((epost_dato ?? "").prefix(10)) }
    }

    @Published private(set) var forslag: [Int: Forslag] = [:]
    @Published private(set) var jobber = false
    /// Nedtellingen (Tor 10.12.2026): e-poster lest, igjen, og bilder som venter på telefonen. Lagret i Supabase,
    /// så den fortsetter der den slapp når appen åpnes igjen (og timeskjøringen leser videre i bakgrunnen).
    /// bilder_lest: bilder telefonen alt har lest – teller med i den grønne linja, så den ikke er full mens bilder venter (Tor 10.12.2026)
    /// les_selv: filer telefonen ga opp etter 5 forsøk – vises som «Les selv» (Tor 10.12.2026)
    struct Status: Codable, Equatable { var lest: Int; var igjen: Int?; var bilder: Int; var bilder_lest: Int?; var les_selv: Int? }
    @Published private(set) var status: Status?
    /// Det som var lest da appen ble åpnet (Tor 11.12.2026): telleren viser bare det som er igjen nå, «25/100»,
    /// ikke alt som noen gang er lest («1 225/1 230»). Det som er gjennomsøkt, er ikke relevant.
    @Published private(set) var startLest: Int?
    private let fil = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("epost-forslag-v1.json")

    private init() {
        if let d = try? Data(contentsOf: fil), let f = try? JSONDecoder().decode([Int: Forslag].self, from: d) { forslag = f }
    }

    /// Leser nye e-poster (flere runder til alt er lest), så bildene på telefonen, så henter forslagene
    func oppdater() async {
        guard !jobber else { return }
        jobber = true
        defer { jobber = false }
        await hentForslag()
        await hentStatus()
        for _ in 0..<15 {
            guard let d = try? await API.epostindeks(),
                  let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { break }
            let igjen = (j["igjen"] as? Int) ?? 0
            await hentForslag()
            await hentStatus()
            if igjen <= 0 { break }
        }
        // Runde etter runde mens appen er åpen (Tor 10.12.2026: «stuck på 280»), ikke bare 25 per åpning
        var runder = 0
        while runder < 40, await lesBilder() > 0 {
            runder += 1
            if runder % 4 == 0 { _ = try? await API.rpc("regnskap_epost_bilder_ferdig"); await hentForslag() }
            await hentStatus()
        }
        if runder > 0 { _ = try? await API.rpc("regnskap_epost_bilder_ferdig") }
        await hentForslag()
        await hentStatus()
    }

    func hentStatus() async {
        guard let d = try? await API.rpc("regnskap_epost_status"),
              let s = try? JSONDecoder().decode(Status.self, from: d) else { return }
        if startLest == nil || s.lest < (startLest ?? 0) { startLest = s.lest }
        status = s
    }

    func hentForslag() async {
        guard let d = try? await API.rpc("regnskap_bilag_forslag_alle"),
              let liste = try? JSONDecoder().decode([Forslag].self, from: d) else { return }
        forslag = Dictionary(liste.map { ($0.linje_id, $0) }, uniquingKeysWith: { a, _ in a })
        if let ut = try? JSONEncoder().encode(forslag) { try? ut.write(to: fil, options: .atomic) }
    }

    /// «Ikke dette bilaget»: huskes for linja, så det ikke foreslås igjen
    func avvis(_ f: Forslag) async {
        forslag[f.linje_id] = nil
        _ = try? await API.rpc("regnskap_bilag_avvis", ["p_linje": f.linje_id, "p_uid": f.uid])
        if let ut = try? JSONEncoder().encode(forslag) { try? ut.write(to: fil, options: .atomic) }
    }

    /// Bildevedlegg (kvitteringer tatt med mobilen): leses med Apples tekstgjenkjenning og beløpene sendes tilbake
    private func lesBilder() async -> Int {
        guard let d = try? await API.rpc("regnskap_epost_bilder_ulest", ["p_antall": 25]),
              let liste = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] else { return 0 }
        var n = 0
        for b in liste {
            guard let uid = b["uid"] as? Int, let indeks = b["indeks"] as? Int else { continue }
            var belop: [Double] = []
            let hentet: Data?
            do { hentet = try await API.mottak("epost-fil", ["uid": uid, "indeks": indeks]).0 }
            catch {
                // Nettfeil: ikke merk vedlegget som lest uten beløp – prøv igjen neste gang (gjennomgang 12.12.2026)
                // (500 er regnskap-mottak sin egen feil, f.eks. slettet e-post – den merkes som lest uten beløp som før)
                if FikenWeb.uklart(error), (error as? API.Feil)?.kode != 500 { continue }
                hentet = nil
            }
            if let data = hentet {
                let navn = (b["filnavn"] as? String) ?? "bilde.jpg"
                let ext = (navn as NSString).pathExtension.lowercased()
                // Høyst 30 sekunder per fil: en fil som henger, hoppes over og prøves igjen senere (gis opp etter 5 forsøk → «Les selv»)
                let type = ext.isEmpty ? "jpg" : ext
                guard let funnet = await EpostForslag.medFrist(30, {
                    let tekst = await Tolker.tekst(fra: data, type: type, qos: .utility)
                    return Array(BilagLeser.tolk(tekst).belop.sorted(by: >).prefix(6))
                }) else { continue }
                belop = funnet
            }
            _ = try? await API.rpc("regnskap_epost_vedlegg_belop", ["p_uid": uid, "p_indeks": indeks, "p_belop": belop])
            n += 1
            if var st = status, st.bilder > 0 { st.bilder -= 1; st.bilder_lest = (st.bilder_lest ?? 0) + 1; status = st }
        }
        return n
    }

    /// Venter høyst `sekunder` på jobben; nil hvis den ikke ble ferdig (Vision kan ikke avbrytes, så den får gå ferdig i bakgrunnen)
    nonisolated static func medFrist<T: Sendable>(_ sekunder: Double, _ jobb: @escaping @Sendable () async -> T) async -> T? {
        // En oppgavegruppe venter på alle barna før den slipper, så fristen virket ikke når jobben hang
        // (gjennomgang 12.12.2026). Her svarer den som blir ferdig først, og jobben får gå ferdig for seg selv.
        let en = EnGangSvar<T>()
        return await withCheckedContinuation { (c: CheckedContinuation<T?, Never>) in
            Task.detached(priority: .utility) { let r = await jobb(); await en.svar(c, r) }
            Task.detached(priority: .utility) { try? await Task.sleep(for: .seconds(sekunder)); await en.svar(c, nil) }
        }
    }
}

/// Slipper bare det første svaret gjennom (jobben eller fristen)
private actor EnGangSvar<T: Sendable> {
    private var ferdig = false
    func svar(_ c: CheckedContinuation<T?, Never>, _ v: T?) {
        guard !ferdig else { return }
        ferdig = true
        c.resume(returning: v)
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

/// Nedtellingen øverst i Superføring (Tor 10.12.2026, valgte skissen): hvor langt gjennomgangen av e-posten har kommet.
/// Fra 1.11 (Tor 11.12.2026, skisse B): alltid synlig, sammen med bilagsletingen og KI-sjekken.
struct EpostNedtelling: View {
    @ObservedObject private var ef = EpostForslag.delt
    @ObservedObject var kb: KlareBilagModell

    /// Forsidens faste toppseksjon (skisse B, Tor 11.12.2026): én rad for e-post og bilag, én for KI-sjekken.
    /// Står alltid på samme plass og viser «ferdig» i stedet for å forsvinne – så skjermen ikke hopper.
    var body: some View {
        Section {
            HStack(spacing: 8) {
                Image(systemName: "envelope").font(.footnote).foregroundStyle(.tint).accessibilityHidden(true)
                Text(tekst).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if let a = andel {
                    ProgressView(value: a).tint(.accentColor).frame(width: 70)
                }
                if ef.jobber || kb.leter { ProgressView().controlSize(.mini) }
            }
            .frame(minHeight: 22)
            .accessibilityElement(children: .combine)
            KISjekkRad().frame(minHeight: 22)
            // Filer telefonen ikke klarte å lese (Tor 10.12.2026, valgte skissen): Tor leser dem selv
            if let n = ef.status?.les_selv, n > 0 {
                NavigationLink(value: SuperforingSide.lesSelv) {
                    HStack(spacing: 12) {
                        Image(systemName: "doc.badge.ellipsis")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(.orange, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .accessibilityHidden(true)
                        Text("Les selv")
                        Spacer()
                        Text("\(n)").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        }
    }

    /// Bare denne økta: lest siden appen ble åpnet av det som var igjen da (+ det som er funnet siden)
    private var epost: (gjort: Int, alt: Int)? {
        guard let s = ef.status else { return nil }
        let igjen = (s.igjen ?? 0) + s.bilder
        let gjort = max(0, s.lest - (ef.startLest ?? s.lest))
        return igjen > 0 ? (gjort, gjort + igjen) : nil
    }

    private var andel: Double? {
        guard let e = epost, e.alt > 0 else { return nil }
        return min(Double(e.gjort) / Double(e.alt), 0.99)
    }

    private var tekst: String {
        let e = epost.map { "E-post \($0.gjort)/\($0.alt)" } ?? (ef.status == nil ? "E-post" : "E-post lest")
        let b = kb.leter ? "bilag \(kb.lest)/\(kb.totalt)" : "bilag sjekket"
        return "\(e) · \(b)"
    }
}

// MARK: - Les selv (Tor 10.12.2026)

/// En fil telefonen ga opp å lese (5 forsøk uten å bli ferdig)
struct LesSelvFil: Codable, Identifiable, Hashable {
    let uid: Int
    let indeks: Int
    let filnavn: String?
    let mime: String?
    let fra: String?
    let fra_navn: String?
    let emne: String?
    let dato: String?
    var id: String { "\(uid)-\(indeks)" }
    /// Lesbart navn: maskinlagde filnavn («e25beb72….png», «image0.jpeg») byttes med e-postens emne (Tor 11.12.2026)
    var navn: String {
        let f = filnavn ?? ""
        let stamme = (f as NSString).deletingPathExtension
        let maskin = f.isEmpty || stamme.range(of: #"^([0-9a-fA-F]{12,}|(image|img_?|outlook-)[0-9a-z]*|[0-9]{6,})$"#, options: [.regularExpression, .caseInsensitive]) != nil
        if maskin, let e = emne?.trimmingCharacters(in: .whitespaces), !e.isEmpty { return e }
        return f.isEmpty ? "Vedlegg \(indeks + 1)" : f
    }
    var avsender: String { (fra_navn?.isEmpty == false ? fra_navn : fra) ?? "ukjent avsender" }
    var kortDato: String { String((dato ?? "").prefix(10)) }
}

/// «Les selv»: filene telefonen ikke klarte å lese. Tor åpner fila og skriver beløpet, eller sier at den ikke er et bilag.
struct LesSelvView: View {
    @EnvironmentObject var store: Store
    @State private var filer: [LesSelvFil] = []
    @State private var lastet = false

    var body: some View {
        List {
            if lastet && filer.isEmpty {
                ContentUnavailableView("Ingen filer å lese", systemImage: "checkmark.circle",
                                       description: Text("Telefonen har lest alt den fant i e-posten."))
                    .listRowBackground(Color.clear)
            }
            Section {
                ForEach(filer) { f in
                    NavigationLink(value: f) {
                        HStack(spacing: 12) {
                            Image(systemName: (f.mime ?? "").contains("pdf") || f.navn.lowercased().hasSuffix(".pdf") ? "doc.richtext" : "photo")
                                .foregroundStyle(.tint).frame(width: 28).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.navn)
                                Text([f.avsender, f.kortDato].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button { ikkeBilag(f) } label: { Label("Ikke et bilag", systemImage: "xmark.bin") }.tint(.orange)
                    }
                }
            } footer: {
                if !filer.isEmpty { Text("Telefonen klarte ikke å lese disse filene. Åpne dem og skriv beløpet, eller sveip for «Ikke et bilag».") }
            }
        }
        .navigationTitle("Les selv")
        .navigationDestination(for: LesSelvFil.self) { f in LesSelvFilView(fil: f) { last() } }
        .refreshable { await hent() }
        .task { await hent() }
    }

    private func last() { Task { await hent() } }

    private func hent() async {
        if let d = try? await API.rpc("regnskap_epost_les_selv"),
           let l = try? JSONDecoder().decode([LesSelvFil].self, from: d) { withAnimation { filer = l } }
        lastet = true
        await EpostForslag.delt.hentStatus()
    }

    private func ikkeBilag(_ f: LesSelvFil) {
        withAnimation { filer.removeAll { $0 == f } }
        LesSelvFilView.ikkeBilag(f, store: store) { last() }
    }
}

/// Én fil: vises med Hurtigvisning, med beløpsfeltet og knappene i et lite ark nederst (som i Kart)
struct LesSelvFilView: View {
    let fil: LesSelvFil
    let ferdig: () -> Void
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var url: URL?
    @State private var feil: String?
    @State private var skrivBelop = false
    @State private var tekst = ""
    @State private var lagrer = false
    @State private var melding: String?
    @FocusState private var iFeltet: Bool

    private var belop: Double? {
        let t = tekst.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: "kr", with: "").replacingOccurrences(of: ",", with: ".")
        guard let v = Double(t), v > 0 else { return nil }
        return (v * 100).rounded() / 100
    }

    var body: some View {
        Group {
            if let url { Hurtigvisning(url: url).ignoresSafeArea(edges: .bottom) }
            else if let feil { ContentUnavailableView("Kunne ikke åpne fila", systemImage: "doc.questionmark", description: Text(feil)) }
            else { ProgressView("Henter fra e-posten") }
        }
        .navigationTitle(fil.navn)
        .navigationSubtitle([fil.avsender, fil.kortDato].filter { !$0.isEmpty }.joined(separator: " · "))
        .navigationBarTitleDisplayMode(.inline)
        // Ingen ark over bilaget (Tor 11.12.2026: «her kan jeg ikke gjøre noe» – arket dekket kvitteringen og
        // kunne ikke trekkes ned). Knappene står i søylen, beløpet skrives i en liten boks.
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { iFeltet = true; skrivBelop = true } label: {
                    if lagrer { ProgressView() } else { Label("Skriv beløpet", systemImage: "pencil") }
                }
                .disabled(lagrer)
            }
            ToolbarItem(placement: .primaryAction) {
                Button(role: .destructive) {
                    LesSelvFilView.ikkeBilag(fil, store: store) { ferdig() }
                    ferdig(); dismiss()
                } label: { Label("Ikke foreningens bilag – fjern fra lista", systemImage: "xmark.bin") }
                .disabled(lagrer)
            }
        }
        .alert("Beløpet på bilaget", isPresented: $skrivBelop) {
            TextField("0,00", text: $tekst).keyboardType(.decimalPad)
            Button("Lagre beløpet og let etter banklinja") { Task { await lagre() } }
            Button("Avbryt", role: .cancel) {}
        } message: {
            Text("Skriv totalbeløpet du ser på kvitteringen.")
        }
        .task { await hentFil() }
    }

    private func hentFil() async {
        guard url == nil else { return }
        do {
            let (data, _) = try await API.mottak("epost-fil", ["uid": fil.uid, "indeks": fil.indeks])
            let mappe = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
            var navn = fil.navn.replacingOccurrences(of: "/", with: "-")
            if !navn.contains(".") { navn += (fil.mime ?? "").contains("pdf") ? ".pdf" : ".jpg" }
            let f = mappe.appendingPathComponent(navn)
            try data.write(to: f)
            url = f
        } catch { feil = norskFeil(error) }
    }

    /// Samme lagring som når telefonen leser fila selv, og så samme leting etter banklinjer
    private func lagre() async {
        guard let b = belop else { return }
        lagrer = true
        defer { lagrer = false }
        iFeltet = false
        do {
            _ = try await API.rpc("regnskap_epost_vedlegg_belop", ["p_uid": fil.uid, "p_indeks": fil.indeks, "p_belop": [b]])
            _ = try? await API.rpc("regnskap_epost_bilder_ferdig")
            await EpostForslag.delt.hentForslag()
            let treff = EpostForslag.delt.forslag.values.contains { $0.uid == fil.uid && $0.indekser.contains(fil.indeks) }
            store.melding = treff ? "Lagret. Fant en banklinje med samme beløp – den ligger under «Bilag funnet»." : "Lagret. Ingen banklinje har dette beløpet ennå."
            ferdig()
            dismiss()
        } catch {
            store.feil = "Fikk ikke lagret beløpet for «\(fil.navn)»: \(norskFeil(error))"
        }
    }

    static func ikkeBilag(_ f: LesSelvFil, store: Store, ferdig: @escaping () -> Void) {
        let lagring = Task { try await API.rpc("regnskap_epost_ikke_bilag", ["p_uid": f.uid, "p_indeks": f.indeks]) }
        Task {
            do { _ = try await lagring.value; await EpostForslag.delt.hentStatus(); ferdig() }
            catch { store.feil = "Fikk ikke fjernet «\(f.navn)»: \(norskFeil(error))"; ferdig() }
        }
        store.vis(.init(tekst: "Fjernet fra «Les selv»") {
            _ = try? await lagring.value
            _ = try? await API.rpc("regnskap_epost_ikke_bilag", ["p_uid": f.uid, "p_indeks": f.indeks, "p_angre": true])
            await EpostForslag.delt.hentStatus()
            ferdig()
        })
    }
}
