import SwiftUI

/// Hvor bilaget kommer fra
enum Kilde: Hashable {
    case fiken(Bilag)
    case epost(Epost, Vedlegg)

    var navn: String {
        switch self {
        case .fiken(let b): b.tittel
        case .epost(_, let v): v.filnavn ?? "Vedlegg"
        }
    }
    /// Alt vi vet om bilaget før filen er lest
    var kjentTekst: String {
        switch self {
        case .fiken(let b): [b.navn, b.beskrivelse, b.filnavn].compactMap { $0 }.joined(separator: "\n")
        case .epost(let e, let v): [e.fra_navn, e.fra, e.emne, e.utdrag, v.filnavn, v.tekst].compactMap { $0 }.joined(separator: "\n")
        }
    }
    var bilagId: Int? {
        switch self {
        case .fiken(let b): return b.document_id
        case .epost: return nil
        }
    }
    var vedleggId: Int? {
        switch self {
        case .fiken: return nil
        case .epost(_, let v): return v.id
        }
    }
}

/// Før et kjøp fra et bilag (Innboks og kurssiden). Én føringsside (Tor 7.12.2026: «aldri dobbelt opp av samme side»):
/// - «Betalt – banklinje»: appen finner banklinja med samme beløp, og trykk åpner banklinjesiden (BanklinjeView) –
///   den samme siden som i Superføring – med bilaget valgt.
/// - «Ikke betalt ennå»: regning med forfall, i samme design som banklinjesiden. Havner under «Å betale».
/// Ingenting går til Fiken før Tor trykker «Bokfør» og bekrefter.
struct BokforView: View {
    let kilde: Kilde
    /// Føres på et kurs: konto 6864 og kursnavnet i teksten
    var kursTekst: String? = nil
    /// Kurskostnader viderefaktureres som standard (Tor 7.12.2026: «de må være foreslått viderefakturering som standard»)
    var viderefakturerTil: Kontakt? = nil
    @EnvironmentObject var store: Store
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var sm: SuperforingModell
    @Environment(\.dismiss) var lukk

    @State private var forslag: Forslag?
    @State private var leser = true
    @State private var leverandor: Kontakt?
    @State private var kontant = false
    @State private var dato = Date()
    @State private var forfall = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
    @State private var fakturanr = ""
    @State private var kid = ""
    @State private var tekst = ""
    @State private var konto: Konto?
    @State private var mva = MVA.NONE
    @State private var belop = ""
    @State private var betalt = false
    @State private var betaltFra: Bankkonto?
    @State private var betaltDato = Date()
    @State private var bekreft = false
    @State private var sender = false
    @State private var feil: String?
    @State private var vfPa = false
    @State private var vfKunde: Kontakt?
    /// Betalt (føres fra banklinja) eller ikke betalt ennå (regning med forfall)
    @State private var betaltModus = true
    @State private var kandidater: [Kandidat] = []
    @State private var leterLinjer = true
    @State private var startet = false

    struct Kandidat: Identifiable, Hashable {
        let linje: Banklinje
        let konto: Bankkontovalg
        var id: Int { linje.id }
    }

    private var monster: Leverandormonster? {
        guard let l = leverandor else { return forslag?.leverandor }
        return store.data.monstre.first { $0.kontakt_id == l.id } ?? store.data.monstre.first { $0.leverandor == l.navn }
    }
    private var klar: Bool {
        guard !betaltModus else { return false }
        return klarSkjema
    }
    private var klarSkjema: Bool {
        (leverandor != nil || kontant) && konto != nil && (tolkBelop(belop) ?? 0) != 0
            && (!(kontant || betalt) || betaltFra != nil)
    }

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    FilVisning(bilag: kilde.bilagId, vedlegg: kilde.vedleggId, navn: kilde.navn)
                } label: {
                    Label(kilde.navn, systemImage: "doc.text.magnifyingglass")
                }
                if leser {
                    HStack { ProgressView(); Text("Leser bilaget …").foregroundStyle(.secondary) }
                } else if let f = forslag, f.sikkerhet > 0 {
                    Label {
                        VStack(alignment: .leading) {
                            Text(f.hvorfor)
                            Text(f.sikkerhet >= 0.9 ? "Sikkert treff" : "Sjekk at leverandøren stemmer")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: f.sikkerhet >= 0.9 ? "checkmark.seal.fill" : "questionmark.circle")
                            .foregroundStyle(f.sikkerhet >= 0.9 ? .green : .orange)
                    }
                } else {
                    Label("Kjente ikke igjen leverandøren – velg selv", systemImage: "questionmark.circle")
                        .foregroundStyle(.secondary)
                }
                if let a = forslag?.avvik {
                    Label(a, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }

            Section {
                Picker("Betaling", selection: $betaltModus.animation()) {
                    Text("Betalt – banklinje").tag(true)
                    Text("Ikke betalt ennå").tag(false)
                }
                .pickerStyle(.segmented)
                if betaltModus {
                    if leterLinjer {
                        HStack { ProgressView(); Text("Leter etter banklinja …").foregroundStyle(.secondary) }
                    } else if kandidater.isEmpty {
                        Label("Fant ingen åpen banklinje på \(kr(tolkBelop(belop))). Er den ikke betalt ennå, velg det over. Er den betalt nylig, kommer linja når banken er hentet i Superføring.",
                              systemImage: "questionmark.circle")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(kandidater) { k in
                            NavigationLink {
                                BanklinjeView(linje: k.linje, bankkonto: k.konto, forvalgtBilag: kilde.bilagId, kursTekst: kursTekst)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(k.linje.mottaker ?? k.linje.tittel).lineLimit(1)
                                        Spacer()
                                        Text(kr(k.linje.belop)).monospacedDigit().foregroundStyle(.red)
                                    }
                                    Text("\(datoTekst(k.linje.dato)) · \(k.konto.navn)").font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            } header: {
                Text("Betaling")
            } footer: {
                Text(betaltModus
                     ? "Trykk på banklinja: den føres på banklinjesiden, som i Superføring, med dette bilaget valgt."
                     : "Føres som regning med forfall og havner under «Å betale».")
            }

            if !betaltModus {
            Section("Leverandør") {
                NavigationLink {
                    KontaktVelger(tittel: "Leverandør", kontakter: store.leverandorer, valgt: $leverandor, leverandor: true)
                } label: {
                    EndreFelt(etikett: "Leverandør", verdi: leverandor?.navn)
                }
                if let m = monster {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pleier: \(store.konto(m.konto)?.visning ?? m.konto ?? "–"), \(MVA.navn(m.mva))")
                        Text("\(m.antall) kjøp, vanligvis \(kr(m.typisk_belop)), sist \(datoTekst(m.siste_dato))")
                    }
                    .font(.footnote).foregroundStyle(.secondary)
                }
            }

            Section("Bilaget") {
                DatePicker("Dato", selection: $dato, displayedComponents: .date)
                if !kontant {
                    DatePicker("Forfall", selection: $forfall, displayedComponents: .date)
                    TextField("Fakturanummer", text: $fakturanr)
                    TextField("KID", text: $kid).keyboardType(.numberPad)
                }
            }

            // Samme mønster som Banklinje-siden (0.15): type-overskrift, merket beskrivelse, konto med kontoklasse
            Section {
                BeskrivelseFelt(tekst: $tekst)
                NavigationLink {
                    KontoVelger(kontoer: store.kostnadskontoer.isEmpty ? store.data.kontoer : store.kostnadskontoer, valgt: $konto)
                } label: {
                    KontoFelt(konto: konto, hvorfor: nil)
                }
                KontoAdvarsel(konto: konto, inntekt: false)
                Picker("MVA", selection: $mva) {
                    ForEach(MVA.allCases) { Text($0.navn).tag($0) }
                }
                .tint(Color.accentColor)
                LabeledContent("Beløp inkl. mva") {
                    TextField("0,00", text: $belop)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .foregroundStyle(.tint)
                }
            } header: {
                ForingsHode(inntekt: false)
            }

            // Posteringen (uten mva – med mva fordeler Fiken beløpet på inngående mva, så vi viser ikke en tabell som ikke stemmer)
            if let konto, let b = tolkBelop(belop), b != 0, [.NONE, .EXEMPT, .OUTSIDE].contains(mva) {
                let motKode = (kontant || betalt) ? (betaltFra?.kontokode ?? "1920") : "2400"
                let motNavn = (kontant || betalt) ? (betaltFra?.navn ?? "Bank") : "Leverandørgjeld"
                Section("Slik føres det i Fiken") {
                    PosteringVisning(linjer: [
                        .init(kode: konto.kode, navn: konto.navn ?? "", debet: abs(b), kredit: nil),
                        .init(kode: motKode, navn: motNavn, debet: nil, kredit: abs(b)),
                    ])
                }
            }

                Section {
                    Toggle("Viderefakturer", isOn: $vfPa.animation())
                    if vfPa {
                        NavigationLink {
                            KontaktVelger(tittel: "Viderefakturer til", kontakter: store.kunder, valgt: $vfKunde, leverandor: false)
                        } label: {
                            LabeledContent("Kunde", value: vfKunde?.navn ?? "Velg")
                        }
                    }
                } footer: {
                    Text(vfPa
                         ? "Kostnaden legges klar til neste faktura til \(vfKunde?.navn ?? "kunden") med en gang kjøpet er ført." + (kursTekst != nil ? " Deltakere fra andre foreninger: velg foreningen i stedet." : "")
                         : (kursTekst != nil ? "Kostnaden viderefaktureres ikke. Bruk bare dette når Oslo skal dekke den selv." : "Kostnaden viderefaktureres ikke."))
                }
            }

            if let feil { Section { Text(feil).foregroundStyle(.red) } }
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            guard !startet else { return }
            startet = true
            vfPa = kursTekst != nil
            vfKunde = viderefakturerTil ?? store.kunder.first { $0.navn.localizedCaseInsensitiveContains("lokomotivførerforbund") }
        }
        .navigationTitle("Kjøp")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    bekreft = true
                } label: {
                    if sender { ProgressView() } else { Label("Bokfør", systemImage: "checkmark") }
                }
                .disabled(!klar || sender)
            }
        }
        .confirmationDialog("Bokføre i Fiken?", isPresented: $bekreft, titleVisibility: .visible) {
            Button("Bokfør \(kr(tolkBelop(belop)))") { Task { await bokfor() } }
            Button("Avbryt", role: .cancel) {}
        } message: {
            Text(oppsummering)
        }
        .task {
            await les()
            await finnLinjer()
        }
        .onChange(of: leverandor) { _, ny in
            // Ny leverandør valgt for hånd: bruk det den pleier
            guard let ny, let m = store.data.monstre.first(where: { $0.kontakt_id == ny.id }) else { return }
            if let k = store.konto(m.konto) { konto = k }
            if let v = MVA(rawValue: m.mva ?? "") { mva = v }
            if tekst.isEmpty { tekst = m.siste_tekst ?? "" }
        }
    }

    private var oppsummering: String {
        var linjer = [leverandor?.navn ?? "Kontantkjøp", "\(konto?.visning ?? "") · \(mva.navn)"]
        if !tekst.isEmpty { linjer.append(tekst) }
        linjer.append(kontant || betalt ? "Betalt fra \(betaltFra?.navn ?? "")" : "Forfall \(isoTekst(forfall))")
        if vfPa, let k = vfKunde { linjer.append("Viderefaktureres til \(k.navn).") }
        linjer.append("Bilaget legges ved\(kilde.bilagId != nil ? " og tas ut av innboksen" : "").")
        return linjer.joined(separator: "\n")
    }

    private func les() async {
        defer { leser = false }
        var alt = kilde.kjentTekst
        if let fil = try? await FilHenter.hent(bilag: kilde.bilagId, vedlegg: kilde.vedleggId, navn: kilde.navn) {
            let filtekst = await Tolker.tekst(fra: fil.data, type: fil.type)
            alt += "\n" + filtekst
        }
        let f = Tolker.forslag(tekst: alt, data: store.data)
        forslag = f
        if let id = f.kontaktId { leverandor = store.data.kontakter.first { $0.id == id } }
        if let k = store.konto(f.konto) { konto = k }
        if let v = MVA(rawValue: f.mva ?? "") { mva = v }
        tekst = f.tekst ?? ""
        if let b = f.belop { belop = belopTekst(b) }
        if let d = f.dato { dato = d }
        if let d = f.forfall { forfall = d }
        kid = f.kid ?? ""
        fakturanr = f.fakturanr ?? ""
        betaltFra = store.bankkontoer.first { $0.kontokode.hasPrefix("1920") } ?? store.bankkontoer.first
        if let kt = kursTekst {
            if let k = store.konto("6864") { konto = k }
            let kat = Kurs.kategori(tekst: alt, leverandor: leverandor?.navn ?? "")
            tekst = kat == .annet || kat == .lokale ? kt : "\(kt) \(kat.rawValue.lowercased())"
        }
    }

    /// Åpne utbetalinger på alle bankkontoene med samme beløp som bilaget, fra 10 dager før til 4 måneder etter
    private func finnLinjer() async {
        defer { leterLinjer = false }
        guard let b = tolkBelop(belop), b != 0, web.innlogget == true else { betaltModus = false; return }
        if sm.kontoer.isEmpty { await sm.last() }
        let fra = Calendar.current.date(byAdding: .day, value: -10, to: dato) ?? dato
        let til = Calendar.current.date(byAdding: .month, value: 4, to: dato) ?? dato
        var funnet: [Kandidat] = []
        for konto in sm.kontoer {
            var side = 0, antall = 0
            while side < 20 {
                guard let s = try? await web.get("bank/bkbf/linjer?bankkonto=\(konto.id)&inkluderBehandlet=false&inkluderIgnorert=false&nyesteForst=false&pageNumber=\(side)") else { break }
                let nye = s["data"].a.map(Banklinje.init)
                antall += nye.count
                for l in nye where l.belop < 0 && abs(abs(l.belop) - abs(b)) < 0.01 {
                    if let d = dag(l.dato), d >= fra, d <= til { funnet.append(Kandidat(linje: l, konto: konto)) }
                }
                if nye.isEmpty || antall >= (s["totalResults"].i ?? 0) { break }
                side += 1
            }
        }
        kandidater = funnet.sorted { abs((dag($0.linje.dato) ?? dato).timeIntervalSince(dato)) < abs((dag($1.linje.dato) ?? dato).timeIntervalSince(dato)) }
        withAnimation(.spring) { betaltModus = !kandidater.isEmpty }
    }

    private func bokfor() async {
        sender = true
        defer { sender = false }
        feil = nil
        var body: [String: Any] = [
            "dato": isoTekst(dato),
            "kontant": kontant,
            "betalt": betalt,
            "linjer": [["tekst": tekst, "konto": konto?.kode ?? "", "mva": mva.rawValue, "belop": tolkBelop(belop) ?? 0]],
        ]
        if let l = leverandor { body["kontakt_id"] = l.id }
        if !kontant {
            body["forfall"] = isoTekst(forfall)
            if !fakturanr.isEmpty { body["fakturanr"] = fakturanr }
            if !kid.isEmpty { body["kid"] = kid }
        }
        if kontant || betalt, let b = betaltFra {
            body["betalt_fra"] = b.kontokode
            body["betalt_dato"] = isoTekst(betaltDato)
        }
        if let id = kilde.bilagId { body["document_id"] = id }
        if let id = kilde.vedleggId { body["vedlegg_id"] = id }
        do {
            let svar = try await API.handling("bokfor_kjop", body)
            var melding = svar.merknad ?? "Bokført i Fiken."
            if vfPa, let k = vfKunde {
                if let id = svar.kjop_id.flatMap({ Int($0) }) {
                    do {
                        try await web.viderefakturer(handel: id, kunde: k.id, belop: tolkBelop(belop))
                        melding += " Lagt til viderefakturering til \(k.navn)."
                    } catch {
                        melding += " Viderefaktureringen feilet (\(norskFeil(error))) – gjør det fra kurssiden."
                    }
                } else {
                    melding += " Fant ikke kjøpet igjen – viderefakturer det fra kurssiden."
                }
            }
            store.melding = melding
            lukk()
            Task { await store.last() }
        } catch {
            feil = norskFeil(error)
        }
    }
}

/// Velg leverandør eller kunde, med søk. Kan også lage en ny kontakt i Fiken.
struct KontaktVelger: View {
    let tittel: String
    let kontakter: [Kontakt]
    @Binding var valgt: Kontakt?
    var leverandor: Bool
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var lukk
    @State private var sok = ""
    @State private var ny = false

    private var treff: [Kontakt] {
        sok.isEmpty ? kontakter : kontakter.filter { $0.navn.localizedCaseInsensitiveContains(sok) || ($0.orgnr ?? "").contains(sok) }
    }

    var body: some View {
        List(treff) { k in
            Button {
                valgt = k
                lukk()
            } label: {
                HStack {
                    VStack(alignment: .leading) {
                        Text(k.navn).foregroundStyle(.primary)
                        if let o = k.orgnr, !o.isEmpty { Text("Org.nr. \(o)").font(.footnote).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    if valgt?.id == k.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                }
            }
        }
        .searchable(text: $sok, placement: .navigationBarDrawer(displayMode: .always))
        .navigationTitle(tittel)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { ny = true } label: { Label("Ny", systemImage: "plus") }
            }
        }
        .sheet(isPresented: $ny) {
            NyKontakt(navn: sok, leverandor: leverandor) { k in
                valgt = k
                lukk()
            }
            .presentationDetents([.medium])
        }
    }
}

struct NyKontakt: View {
    @State var navn: String
    var leverandor: Bool
    var ferdig: (Kontakt) -> Void
    @State private var orgnr = ""
    @State private var epost = ""
    @State private var sender = false
    @State private var feil: String?
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var lukk

    var body: some View {
        NavigationStack {
            Form {
                TextField("Navn", text: $navn)
                TextField("Org.nr. (valgfritt)", text: $orgnr).keyboardType(.numberPad)
                TextField("E-post (valgfritt)", text: $epost)
                    .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                if let feil { Text(feil).foregroundStyle(.red) }
            }
            .navigationTitle(leverandor ? "Ny leverandør" : "Ny kunde")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") { Task { await lagre() } }.disabled(navn.isEmpty || sender)
                }
            }
        }
    }

    private func lagre() async {
        sender = true
        defer { sender = false }
        do {
            let (data, _) = try await API.funksjon("ny_kontakt", ["navn": navn, "orgnr": orgnr, "epost": epost,
                                                                  "leverandor": leverandor, "kunde": !leverandor])
            struct Svar: Decodable { let id: Int }
            let id = try JSONDecoder().decode(Svar.self, from: data).id
            let k = Kontakt(id: id, navn: navn, orgnr: orgnr.isEmpty ? nil : orgnr, epost: epost.isEmpty ? nil : epost,
                            kunde: !leverandor, leverandor: leverandor)
            store.data.kontakter.append(k)
            ferdig(k)
            lukk()
        } catch {
            feil = error.localizedDescription
        }
    }
}

struct KontoVelger: View {
    let kontoer: [Konto]
    @Binding var valgt: Konto?
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var lukk
    @State private var sok = ""
    @State private var alle = false

    private var liste: [Konto] {
        let grunn = alle ? store.data.kontoer : kontoer
        return sok.isEmpty ? grunn : grunn.filter { $0.visning.localizedCaseInsensitiveContains(sok) }
    }

    var body: some View {
        List {
            ForEach(liste) { k in
                Button {
                    valgt = k
                    lukk()
                } label: {
                    HStack {
                        Text(k.kode).monospacedDigit().foregroundStyle(.secondary)
                        Text(k.navn ?? "").foregroundStyle(.primary)
                        Spacer()
                        if valgt?.kode == k.kode { Image(systemName: "checkmark").foregroundStyle(.tint) }
                    }
                }
            }
            Toggle("Vis alle kontoer", isOn: $alle)
        }
        .searchable(text: $sok, placement: .navigationBarDrawer(displayMode: .always), prompt: "Kontonummer eller navn")
        .navigationTitle("Konto")
    }
}
