import Felles
import SwiftUI

// MARK: - Butikker, Haikus forslag og rekkefølgen i butikken (Tor 31.12.2026)

struct HandleSted: Codable, Equatable, Hashable {
    var navn: String
    var sok: String
}

struct HandleButikk: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var navn: String
    /// «vei_hjem», «der» (alltid) eller «aldri»
    var ring: String
    var dagligvare: Bool
    var steder: [HandleSted]
    var rekkefolge: Int

    var ringTekst: String { ring == "vei_hjem" ? "På vei hjem" : ring == "der" ? "Alltid der" : "Aldri" }
}

struct HandleSortering: Codable, Equatable {
    /// «forslag», «straks» eller «av»
    var modus = "forslag"
    var minutter = 15
    var send_listene = true
}

struct HandleSeksjon: Identifiable {
    var id: String
    var navn: String?
    var varer: [HandleVare]
}

/// Rekkefølgen han krysser av i, lært på telefonen. Lavt tall = tidlig i butikken.
enum HandleRekkefolge {
    private static let nokkel = "handle.rekkefolge", sistNokkel = "handle.rekkefolge.sist", nrNokkel = "handle.rekkefolge.nr"

    static func merk(_ tekst: String) {
        let d = UserDefaults.standard
        let naa = Date().timeIntervalSince1970
        // Mer enn tre kvarter siden sist: ny handletur
        let nr = naa - d.double(forKey: sistNokkel) < 45 * 60 ? d.integer(forKey: nrNokkel) + 1 : 0
        var alle = alt
        let n = tekst.lowercased()
        alle[n] = alle[n].map { ($0 + Double(nr)) / 2 } ?? Double(nr)
        d.set(alle, forKey: nokkel)
        d.set(naa, forKey: sistNokkel)
        d.set(nr, forKey: nrNokkel)
    }

    static var alt: [String: Double] { UserDefaults.standard.dictionary(forKey: nokkel) as? [String: Double] ?? [:] }
}

extension HandleAngre {
    @MainActor var tekst: String {
        let navn = "«\(HandleLenke.kortnavn(vare.tekst))»"
        switch art {
        case .handlet: return "\(navn) er handlet"
        case .slettet: return flere.isEmpty ? "\(navn) er slettet" : "\(alle.count) varer er fjernet"
        case .flyttet:
            if flyttet.count > 1 { return "\(flyttet.count) varer er sortert" }
            return "\(navn) er lagt i \(butikk ?? "butikken")"
        }
    }
}

extension HandleLager {
    func butikk(_ id: String?) -> HandleButikk? { id.flatMap { i in butikker.first { $0.id == i } } }

    /// Lista delt i butikker. Det uten butikk står øverst.
    var seksjoner: [HandleSeksjon] {
        guard !varer.isEmpty else { return [] }
        guard !butikker.isEmpty else { return [HandleSeksjon(id: "alle", navn: nil, varer: varer)] }
        let uten = varer.filter { butikk($0.butikk) == nil }
        var ut = uten.isEmpty ? [] : [HandleSeksjon(id: "uten", navn: nil, varer: uten)]
        let laert = HandleRekkefolge.alt
        for b in butikker.sorted(by: { $0.rekkefolge < $1.rekkefolge }) {
            let mine = varer.filter { $0.butikk == b.id }.sorted {
                let a = laert[$0.tekst.lowercased()] ?? 999, c = laert[$1.tekst.lowercased()] ?? 999
                return a == c ? $0.created_at < $1.created_at : a < c
            }
            if !mine.isEmpty { ut.append(HandleSeksjon(id: b.id, navn: b.navn, varer: mine)) }
        }
        return ut
    }

    /// Det den andre har lagt til siden sist lista ble hentet, merkes i lista.
    func merkNye() {
        let ids = Set(varer.map(\.id))
        if let sett {
            let kom = varer.filter { !sett.contains($0.id) && $0.laget_av != nil && $0.laget_av != hvem }.map(\.id)
            if !kom.isEmpty { withAnimation(.snappy) { nye.formUnion(kom) } }
        }
        nye.formIntersection(ids)
        sett = ids
    }

    /// Avkrysset på denne turen: ligger nederst i lista.
    var handletNaa: [HandleVare] {
        let grense = Date().addingTimeInterval(-4 * 3600)
        return handlet.filter { v in Self.dato(v.done_at).map { $0 > grense } ?? false }
    }

    // MARK: Valg

    /// Han har valgt butikk (eller «ingen») selv.
    func velgButikk(_ vare: HandleVare, _ id: String?) {
        withAnimation(.snappy) { endreVare(vare.id) { $0.butikk = id; $0.forslag_butikk = nil; $0.forslag_tid = nil } }
        let naa = Self.iso()
        iKo(.oppdater("hjem_liste", vare.id, ["butikk": id ?? NSNull(), "forslag_butikk": NSNull(), "forslag_tid": NSNull(),
                                             "sortert_tid": naa, "updated_at": naa]))
    }

    /// Forslag som har ventet lenge nok, tas i bruk. Angre står i boblen nederst.
    func brukForfalte() {
        guard sortering.modus == "forslag", !utlogget else { return }
        let grense = Date().addingTimeInterval(-Double(sortering.minutter) * 60)
        let forfalte = varer.filter { v in
            v.butikk == nil && butikk(v.forslag_butikk) != nil && (Self.dato(v.forslag_tid).map { $0 <= grense } ?? false)
        }
        guard !forfalte.isEmpty else { return }
        for v in forfalte { velgButikk(v, v.forslag_butikk) }
        visFlyttet(forfalte.map { var v = $0; v.butikk = v.forslag_butikk; return v })
    }

    private func visFlyttet(_ flyttede: [HandleVare]) {
        guard let v = flyttede.first else { return }
        fullforAngre()
        let samme = Set(flyttede.compactMap(\.butikk)).count == 1
        withAnimation(.snappy) { angre = HandleAngre(art: .flyttet, vare: v, flyttet: flyttede, butikk: samme ? butikk(v.butikk)?.navn : nil) }
        skjulAngreOmLitt()
    }

    func angreFlytting(_ a: HandleAngre) {
        withAnimation(.snappy) { angre = nil }
        for v in a.flyttet { velgButikk(v, nil) }
    }

    // MARK: Nett

    func hentButikker() async {
        guard !utlogget else { return }
        do {
            let b: [HandleButikk] = try await hent("handle_butikk", [URLQueryItem(name: "select", value: "id,navn,ring,dagligvare,steder,rekkefolge"),
                                                                     URLQueryItem(name: "order", value: "rekkefolge")])
            let s: [HandleSortering] = try await hent("handle_oppsett", [URLQueryItem(name: "select", value: "modus,minutter,send_listene"),
                                                                         URLQueryItem(name: "id", value: "eq.tor")])
            guard ko.isEmpty, slettetButikk == nil else { return }
            var endret = false
            if b != butikker { butikker = b; endret = true }
            if let forste = s.first, forste != sortering { sortering = forste; endret = true }
            if endret { lagre() }
        } catch {
            // Lista virker uten butikkene; de hentes igjen neste gang
            Feillogg.logg("handle-butikker", "Butikkene kunne ikke hentes", feil: error)
        }
    }

    /// Ber Haiku sortere det nye. Hver vare spørres det om én gang per gang appen er åpen.
    func sorter() async {
        guard !sorterer, ko.isEmpty, !utlogget, sortering.modus != "av" else { return }
        let nye = varer.filter { $0.butikk == nil && $0.forslag_butikk == nil && !forsokt.contains($0.id) }
        guard !nye.isEmpty, let tilgang = HandleOppsett.tilgang, let token = await tilgang() else { return }
        sorterer = true
        defer { sorterer = false }
        forsokt.formUnion(nye.map(\.id))
        var r = URLRequest(url: Supabase.url.appendingPathComponent("functions/v1/handle-sorter"))
        r.httpMethod = "POST"
        r.timeoutInterval = 30
        r.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let sendt = onsker
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONEncoder().encode(["onsker": sendt])
        do {
            let (_, svar) = try await URLSession.shared.data(for: r)
            let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
            if kode == 403 { return }   // bare Tor har sortering
            guard kode == 200 else {
                Feillogg.logg("handle-sorter", "Sorteringen feilet (\(kode))")
                feil = HandleFeil(tjeneste: "Sortering", kode: "\(kode)", tekst: "Varen står på lista, men er ikke sortert.")
                return
            }
            onsker = onsker.filter { sendt[$0.key] == nil }
            if !sendt.isEmpty { await hentButikker() }
            await last()
            guard sortering.modus == "straks" else { return }
            let ids = Set(nye.map(\.id))
            visFlyttet(varer.filter { ids.contains($0.id) && $0.butikk != nil })
        } catch {
            // Uten nett: prøves igjen neste gang
            forsokt.subtract(nye.map(\.id))
        }
    }

    // MARK: Endre butikker og valg

    func lagreSortering(_ s: HandleSortering) {
        guard s != sortering else { return }
        sortering = s
        iKo(.oppdater("handle_oppsett", "tor", ["modus": s.modus, "minutter": s.minutter, "send_listene": s.send_listene], stempel: false))
    }

    private static func felter(_ b: HandleButikk) -> [String: Any] {
        ["navn": b.navn, "ring": b.ring, "dagligvare": b.dagligvare, "rekkefolge": b.rekkefolge,
         "steder": b.steder.map { ["navn": $0.navn, "sok": $0.sok] }]
    }

    func nyButikk() -> HandleButikk {
        let b = HandleButikk(id: UUID().uuidString.lowercased(), navn: "Ny butikk", ring: "aldri", dagligvare: false, steder: [],
                             rekkefolge: (butikker.map(\.rekkefolge).max() ?? 0) + 1)
        butikker.append(b)
        iKo(.settInn("handle_butikk", b.id, Self.felter(b).merging(["id": b.id]) { a, _ in a }))
        return b
    }

    func lagreButikk(_ b: HandleButikk) {
        guard let i = butikker.firstIndex(where: { $0.id == b.id }), butikker[i] != b else { return }
        butikker[i] = b
        iKo(.oppdater("handle_butikk", b.id, Self.felter(b)))
    }

    /// Slettingen sendes først når angre-boblen er borte, så varene beholder butikken hvis han angrer.
    func slettButikk(_ b: HandleButikk) {
        fullforButikkSletting()
        withAnimation(.snappy) { slettetButikk = b; butikker.removeAll { $0.id == b.id } }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            if self?.slettetButikk?.id == b.id { self?.fullforButikkSletting() }
        }
    }

    func angreButikkSletting() {
        guard let b = slettetButikk else { return }
        withAnimation(.snappy) { slettetButikk = nil; butikker.append(b); butikker.sort { $0.rekkefolge < $1.rekkefolge } }
    }

    func fullforButikkSletting() {
        guard let b = slettetButikk else { return }
        slettetButikk = nil
        iKo(.slett("handle_butikk", b.id))
    }
}

#if os(iOS)
// MARK: - Forslaget under raden: «Rema · 14 min» og «Annen»

struct HandleForslag: View {
    let vare: HandleVare
    let butikk: HandleButikk
    let annen: () -> Void
    @ObservedObject private var lager = HandleLager.felles

    var body: some View {
        HStack(spacing: 8) {
            TimelineView(.periodic(from: .now, by: 60)) { t in
                Button { lager.velgButikk(vare, butikk.id) } label: { Label(tekst(t.date), systemImage: "sparkles") }
                    .tint(.accentColor)
            }
            Button("Annen", action: annen)
                .tint(.secondary)
        }
        .font(.handleTillegg)
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
    }

    private func tekst(_ naa: Date) -> String {
        guard !HandleOppsett.telefon, lager.sortering.modus == "forslag", let fra = HandleLager.dato(vare.forslag_tid) else { return butikk.navn }
        let igjen = Int((fra.addingTimeInterval(Double(lager.sortering.minutter) * 60).timeIntervalSince(naa) / 60).rounded(.up))
        return igjen > 0 ? "\(butikk.navn) · \(igjen) min" : butikk.navn
    }
}

// MARK: - «Flytt» og «Annen»: velg butikk

struct HandleFlytt: View {
    let vare: HandleVare
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dismiss) private var lukk

    var body: some View {
        NavigationStack {
            List {
                ForEach(lager.butikker) { b in valg(b.navn, b.id) }
                valg("Ingen butikk", nil)
            }
            .navigationTitle(HandleLenke.kortnavn(vare.tekst))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func valg(_ navn: String, _ id: String?) -> some View {
        Button {
            lager.velgButikk(vare, id)
            lager.laer(vare.tekst, id)
            lukk()
        } label: {
            HStack {
                Text(navn).foregroundStyle(.primary)
                Spacer()
                if vare.butikk == id { Image(systemName: "checkmark") }
            }
            .contentShape(Rectangle())
        }
    }
}

// MARK: - Innstillinger: sortering og butikker

struct HandleButikkValg: View {
    @ObservedObject private var lager = HandleLager.felles
    @State private var ny: HandleButikk?

    private func valg<V>(_ felt: WritableKeyPath<HandleSortering, V>) -> Binding<V> {
        Binding(get: { lager.sortering[keyPath: felt] },
                set: { var s = lager.sortering; s[keyPath: felt] = $0; lager.lagreSortering(s) })
    }

    var body: some View {
        if !lager.butikker.isEmpty || lager.slettetButikk != nil {
            Section("Sortering i butikk") {
                Picker("Sortering", selection: valg(\.modus)) {
                    Text("Forslag").tag("forslag")
                    Text("Straks").tag("straks")
                    Text("Av").tag("av")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if lager.sortering.modus == "forslag" {
                    Picker("Tas etter", selection: valg(\.minutter)) {
                        Text("5 min").tag(5)
                        Text("15 min").tag(15)
                        Text("1 time").tag(60)
                    }
                }
                if lager.sortering.modus != "av" {
                    Toggle("Send med listene", isOn: valg(\.send_listene))
                }
            }
            Section("Butikker · ringer meg") {
                ForEach(lager.butikker) { b in
                    NavigationLink { HandleButikkSide(butikk: b) } label: {
                        LabeledContent(b.navn, value: b.ringTekst)
                    }
                }
                Button { ny = lager.nyButikk() } label: { Label("Ny butikk", systemImage: "plus") }
                if let s = lager.slettetButikk {
                    HStack {
                        Text("\(s.navn) er slettet")
                        Spacer()
                        Button("Angre") { lager.angreButikkSletting() }.buttonStyle(.borderless).bold()
                    }
                }
            }
            .navigationDestination(item: $ny) { HandleButikkSide(butikk: $0) }
        }
    }
}

struct HandleButikkSide: View {
    @State private var butikk: HandleButikk
    @State private var nyttSted = ""
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dismiss) private var lukk

    init(butikk: HandleButikk) { _butikk = State(initialValue: butikk) }

    var body: some View {
        Form {
            Section {
                LabeledContent("Navn") {
                    TextField("Navn", text: $butikk.navn).multilineTextAlignment(.trailing)
                }
                Toggle("Dagligvarebutikk", isOn: $butikk.dagligvare)
            }
            Section("Ring meg") {
                Picker("Ring meg", selection: $butikk.ring) {
                    Text("På vei hjem").tag("vei_hjem")
                    Text("Alltid der").tag("der")
                    Text("Aldri").tag("aldri")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            Section("Sted") {
                ForEach(butikk.steder, id: \.self) { s in
                    HStack {
                        Label(s.navn, systemImage: "mappin")
                        Spacer()
                        Button { butikk.steder.removeAll { $0 == s } } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.tertiary)
                            .accessibilityLabel("Slett \(s.navn)")
                    }
                }
                HStack {
                    TextField("Butikk og sted", text: $nyttSted).onSubmit(leggTilSted)
                    Button(action: leggTilSted) { Label("Legg til", systemImage: "plus") }
                        .buttonStyle(.borderless)
                        .disabled(nyttSted.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            Section {
                Button("Slett butikken", role: .destructive) {
                    lager.slettButikk(butikk)
                    lukk()
                }
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(butikk.navn)
        .navigationBarTitleDisplayMode(.inline)
        // Autolagring: hver endring lagres med en gang, så ingenting tapes om appen lukkes mens han står her
        .onChange(of: butikk) { _, ny in
            var b = ny
            if b.navn.trimmingCharacters(in: .whitespaces).isEmpty { b.navn = "Ny butikk" }
            lager.lagreButikk(b)
        }
        .onDisappear {
            leggTilSted()
            if butikk.navn.trimmingCharacters(in: .whitespaces).isEmpty { butikk.navn = "Ny butikk" }
            lager.lagreButikk(butikk)
            Task { await HandleOppsett.ringEndret?() }
        }
    }

    private func leggTilSted() {
        let n = nyttSted.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        butikk.steder.append(HandleSted(navn: n, sok: n))
        nyttSted = ""
    }
}
#endif
