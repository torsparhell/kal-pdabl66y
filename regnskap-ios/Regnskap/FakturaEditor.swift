import SwiftUI

/// Utgangspunktet for en ny faktura – tom, for en kunde, eller kopi av en tidligere faktura
struct FakturaMal: Identifiable {
    let id = UUID()
    var kundeId: Int?
    var dagerForfall = 14
    var deresRef = ""
    var varRef = ""
    var tekst = ""
    var linjer: [LinjeUtkast] = [LinjeUtkast()]
    /// Fakturautkast i Fiken (Tor 10.12.2026): da lagres endringene i utkastet av seg selv
    var utkastId: Int?
    var utkastUuid: String?
    var dato: Date?
    /// Avtrykket av utkastet slik Fiken hadde det sist vi leste eller lagret det (fra serveren). Er det endret på en annen
    /// enhet imens, sier serveren fra i stedet for å skrive over (feiljakt 2026-12-22-ko-regnskap-13)
    var avtrykk: String?
    /// Vedleggene på utkastet i Fiken (navnelister, kvitteringer) – Tor 15.12.2026
    var vedlegg: [UtkastVedlegg] = []

    init(kundeId: Int? = nil) { self.kundeId = kundeId }

    /// Fra edge regnskap-faktura/utkast_hent
    init(utkast u: J) {
        utkastId = u["id"].i
        utkastUuid = u["uuid"].s
        avtrykk = u["avtrykk"].s
        kundeId = u["kunde_id"].i
        dato = dag(u["dato"].s)
        dagerForfall = u["dager_forfall"].i ?? 14
        deresRef = u["deres_ref"].s ?? ""
        varRef = u["var_ref"].s ?? ""
        tekst = u["tekst"].s ?? ""
        let l = u["linjer"].a.map {
            LinjeUtkast(tekst: $0["tekst"].s ?? "", antall: tallTekst($0["antall"].d), pris: belopTekst($0["enhetspris"].d),
                        mva: MVA(rawValue: $0["mva"].s ?? "") ?? .OUTSIDE, konto: $0["konto"].s, produktId: $0["produkt_id"].i,
                        fikenNr: $0["nr"].i)
        }
        linjer = l.isEmpty ? [LinjeUtkast()] : l
        vedlegg = u["vedlegg"].a.compactMap { v in v["url"].s.map { UtkastVedlegg(navn: v["navn"].s ?? "Vedlegg", url: $0) } }
    }

    init(fra f: Faktura) {
        kundeId = f.kunde_id
        if let u = dag(f.utstedt), let ff = dag(f.forfall) {
            dagerForfall = max(0, Calendar.current.dateComponents([.day], from: u, to: ff).day ?? 14)
        }
        deresRef = f.deres_ref ?? ""
        varRef = f.var_ref ?? ""
        tekst = f.tekst ?? ""
        linjer = f.linjer.isEmpty ? [LinjeUtkast()] : f.linjer.map {
            LinjeUtkast(tekst: $0.tekst ?? "", antall: tallTekst($0.antall), pris: belopTekst($0.enhetspris),
                        mva: MVA(rawValue: $0.mva ?? "") ?? .NONE, konto: $0.konto, produktId: $0.produkt_id)
        }
    }
}

/// Et vedlegg på et fakturautkast i Fiken (downloadUrl fra API-et)
struct UtkastVedlegg: Hashable {
    var navn: String
    var url: String
}

struct LinjeUtkast: Identifiable, Equatable {
    let id = UUID()
    var tekst = ""
    var antall = "1"
    var pris = ""
    var mva = MVA.NONE
    var konto: String?
    var produktId: Int?
    /// Plassen linja har i Fiken-utkastet, så autolagringen beholder rabatt og kommentar (feiljakt 2026-12-13-gk-regnserver-04)
    var fikenNr: Int? = nil

    /// Helt tom, ny linje i appen – hindrer ikke at resten av utkastet lagres
    var erTom: Bool { fikenNr == nil && tekst.trimmingCharacters(in: .whitespaces).isEmpty && pris.trimmingCharacters(in: .whitespaces).isEmpty }
    /// Kan lagres i Fiken: tekst, antall og pris er fylt ut
    var erHel: Bool { !tekst.isEmpty && tolkBelop(antall) != nil && tolkBelop(pris) != nil }

    var sum: Double { (tolkBelop(antall) ?? 0) * (tolkBelop(pris) ?? 0) }
}

/// Ny faktura. «Lag faktura» lager den i Fiken (etter bekreftelse), og så kan den sendes til kunden.
struct FakturaEditor: View {
    @State var mal: FakturaMal
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var lukk
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var kunde: Kontakt?
    @State private var dato = Date()
    @State private var bekreftLag = false
    /// Send åpner den samme sendesiden som resten av appen (EHF eller e-post vises der) – Tor 16.12.2026
    @State private var sendKilde: SendFakturaKilde?
    @State private var sender = false
    @State private var feil: String?
    /// Samme nøkkel for hvert forsøk på denne fakturaen, så et nytt trykk etter et svar som ikke kom fram, aldri gir to (slutt-fiken-10)
    @State private var forsokNokkel = UUID().uuidString
    @State private var lagetId: String?
    /// Fakturautkast: autolagring i Fiken
    @State private var lagrer = false
    @State private var lagretNokkel: String?
    /// Uvisst om forrige lagring kom fram: linjenes plass i Fiken-utkastet kan ha flyttet seg (feiljakt 2026-12-22-ko-regnskap-28)
    @State private var nrUsikker = false
    @State private var lagreFeil: String?
    /// Grunnlaget for linjene (skjemasvar, leverandørfakturaer, prisen underveis) – bare for utkast som har det
    @State private var grunnlag: [GrunnlagVare] = []
    /// Utseende A (kompakte rader + linjeark) eller B (som selve fakturaen) – Tor 16.12.2026
    @AppStorage("fakturautkast.utseende") private var variant = "B"
    /// Linja som er åpen i linjearket (utseende A)
    @State private var aapenLinje: LinjeValg?
    /// Inntektskontoene sortert etter hvor ofte de er brukt (regnet ut i onAppear og etter hver henting)
    @State private var kontoerSortert: [Konto] = []
    /// Lagringsfeilen med tjenesten foran, til banneret
    private var lagreFeilTekst: Binding<String?> {
        Binding(get: { lagreFeil.map { "Utkastet ble ikke lagret i Fiken: \($0)" } }, set: { if $0 == nil { lagreFeil = nil } })
    }

    private var erUtkast: Bool { mal.utkastId != nil }
    /// Alt som skal lagres – endres den, lagres utkastet
    private var lagreNokkel: String {
        ([String(kunde?.id ?? 0), isoTekst(dato), String(mal.dagerForfall), mal.deresRef, mal.varRef, mal.tekst]
         + mal.linjer.map { "\($0.tekst)|\($0.antall)|\($0.pris)|\($0.mva.rawValue)|\($0.konto ?? "")|\($0.produktId ?? 0)" })
            .joined(separator: "¦")
    }

    init(mal: FakturaMal) {
        _mal = State(initialValue: mal)
        _dato = State(initialValue: mal.dato ?? Date())
    }

    private var sum: Double { mal.linjer.reduce(0) { $0 + $1.sum } }
    private var klar: Bool { kunde != nil && !mal.linjer.isEmpty && mal.linjer.allSatisfy { !$0.tekst.isEmpty && $0.sum != 0 && ($0.konto != nil || $0.produktId != nil) } }

    /// Forrige faktura til samme kunde – vises som hjelp
    private var forrige: Faktura? { store.data.salg.first { $0.kunde_id == kunde?.id } }

    var body: some View {
        NavigationStack {
            Form {
                if let id = lagetId {
                    Section {
                        Label("Faktura laget i Fiken", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        Button("Send", systemImage: "paperplane") {
                            if let n = Int(id) { sendKilde = SendFakturaKilde(hva: .faktura(id: n)) }
                            else { feil = "Fiken ga ikke fakturanummeret tilbake. Åpne fakturaen i Fiken og send den derfra." }
                        }
                        .disabled(sender)
                        Button("Ikke send nå") { lukk() }
                    } footer: {
                        Text("Neste side viser om den går som EHF eller e-post, og hvordan kunden fikk forrige faktura.")
                    }
                }

                if variant == "A" { variantA } else { variantB }

                GrunnlagSeksjon(kundeNavn: kunde?.navn ?? "", linjer: mal.linjer, varer: grunnlag)

                Section("Fakturatekst") {
                    TextField("Vises på fakturaen", text: $mal.tekst, axis: .vertical)
                }

                // Vedleggene som følger fakturaen (Tor 15.12.2026: «Hvor er bilaget du laget?»)
                if !mal.vedlegg.isEmpty {
                    Section("Vedlegg") {
                        ForEach(mal.vedlegg, id: \.url) { v in
                            NavigationLink {
                                FilVisning(navn: v.navn, fikenUrl: v.url)
                            } label: {
                                Label(v.navn, systemImage: "doc.text")
                            }
                        }
                    }
                }

            }
            // Feil som banner øverst med «Prøv igjen», lagret i app_feil (Tor 15.12.2026, gjennomgang 21.12.2026).
            // Lag faktura prøves ikke automatisk på nytt (kan være laget etter tidsavbrudd); lagringen av utkastet kan.
            .feilBanner($feil, sted: "fakturautkast")
            .feilBanner(lagreFeilTekst, sted: "fakturautkast-lagring", provIgjen: { Task { await lagreUtkast() } })
            #if os(macOS)
            // Arket skal ha samme grupperte skjema som resten av appen, ikke Macens to kolonner som går ut av arket
            .formStyle(.grouped)
            #endif
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(erUtkast ? "Fakturautkast" : "Ny faktura")
            .tittelInline()
            .navigationSubtitle(erUtkast
                ? "Totalt \(kr(sum)) · \(lagrer ? "lagrer" : (lagretNokkel == nil || lagretNokkel == lagreNokkel ? "lagret i Fiken" : "endret"))"
                : "Totalt \(kr(sum)) eks. mva")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Lukk") { lukk() } }
                // Utseende A/B til Tor har prøvd begge (Tor 16.12.2026)
                ToolbarItem(placement: .soyleTopp) {
                    Button {
                        withAnimation { variant = variant == "A" ? "B" : "A" }
                    } label: {
                        Label("Utseende \(variant)", systemImage: variant == "A" ? "a.square" : "b.square")
                    }
                    .accessibilityLabel("Bytt mellom utseende A og B, nå \(variant)")
                }
                if lagetId == nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { bekreftLag = true } label: {
                            if sender { ProgressView() } else { Label("Lag faktura", systemImage: "checkmark") }
                        }
                        .disabled(!klar || sender)
                    }
                }
            }
            .confirmationDialog("Lage fakturaen i Fiken?", isPresented: $bekreftLag, titleVisibility: .visible) {
                Button("Lag faktura på \(kr(sum))") { Task { await lag() } }
                Button("Avbryt", role: .cancel) {}
            } message: {
                Text("\(kunde?.navn ?? "") får fakturanummer i Fiken. Den sendes ikke før du velger det.")
            }
            .sheet(item: $sendKilde) { k in
                SendFakturaView(kilde: k) { lukk() }.arkStorrelse()
            }
        }
        .interactiveDismissDisabled(sender)
        .onAppear {
            if kunde == nil, let id = mal.kundeId { kunde = store.data.kontakter.first { $0.id == id } }
            kontoerSortert = sorterKontoer()
            fyllKonto()
        }
        // Kontolista sorteres én gang per henting, ikke for hver fakturalinje ved hver tegning (gjennomgang 21.12.2026)
        .onChange(of: store.sistHentet) { _, _ in kontoerSortert = sorterKontoer() }
        .onChange(of: kunde?.id) { _, _ in fyllKonto() }
        .onChange(of: mal.linjer.map(\.tekst)) { _, _ in fyllKonto() }
        .sheet(item: $aapenLinje) { valg in
            if let i = mal.linjer.firstIndex(where: { $0.id == valg.id }) {
                LinjeArk(linje: $mal.linjer[i], kontoer: kontoerSortert, kanFjernes: mal.linjer.count > 1) {
                    aapenLinje = nil
                    mal.linjer.removeAll { $0.id == valg.id }
                }
            }
        }
        .task(id: kunde?.id ?? mal.kundeId) {
            guard erUtkast, let id = kunde?.id ?? mal.kundeId else { grunnlag = []; return }
            grunnlag = await GrunnlagVare.last(kundeId: id)
        }
        // Autolagring av utkastet (Tor 7.12.2026: det han endrer skal aldri gå tapt)
        .task(id: lagreNokkel) {
            guard erUtkast, lagetId == nil else { return }
            // Første gang: utgangspunktet slik det kom fra Fiken (ikke lagre det på nytt)
            guard let forrige = lagretNokkel else { lagretNokkel = lagreNokkel; return }
            guard forrige != lagreNokkel else { return }
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled, lagetId == nil, !sender else { return }
            await lagreUtkast()
        }
        .onDisappear {
            guard erUtkast, lagetId == nil, lagretNokkel != nil, lagretNokkel != lagreNokkel else { return }
            Task {
                // En lagring som pågår tar med siste endring selv; vent på den
                var runder = 0
                while lagrer && runder < 450 { try? await Task.sleep(for: .milliseconds(100)); runder += 1 }
                if lagretNokkel != lagreNokkel { await lagreUtkast() }
                // Siden er lukket: det som ikke ble lagret, må ses i appens banner, ikke forsvinne (feiljakt 2026-12-22-ko-regnskap-21)
                if lagretNokkel != lagreNokkel, lagetId == nil {
                    store.feil = "Siste endring i fakturautkastet til \(kunde?.navn ?? "kunden") ble ikke lagret i Fiken: "
                        + (lagreFeil ?? "en linje mangler tekst, antall eller pris.")
                }
            }
        }
    }

    private var utkastBody: [String: Any] {
        var body: [String: Any] = [
            "utkast_id": mal.utkastId ?? 0, "uuid": mal.utkastUuid ?? "", "kunde_id": kunde?.id ?? mal.kundeId ?? 0,
            "dato": isoTekst(dato), "dager_forfall": mal.dagerForfall, "tekst": mal.tekst,
            "deres_ref": mal.deresRef, "var_ref": mal.varRef,
        ]
        if let a = mal.avtrykk { body["avtrykk"] = a }
        if nrUsikker { body["nr_usikker"] = true }
        body["linjer"] = mal.linjer.filter { !$0.erTom }.map { l -> [String: Any] in
            var x: [String: Any] = ["tekst": l.tekst, "antall": tolkBelop(l.antall) ?? 1, "enhetspris": tolkBelop(l.pris) ?? 0, "mva": l.mva.rawValue]
            if let k = l.konto { x["konto"] = k }
            if let p = l.produktId { x["produkt_id"] = p }
            x["nr"] = l.fikenNr ?? -1  // -1: ny linje i appen
            return x
        }
        return body
    }

    private var kanLagres: Bool {
        let l = mal.linjer.filter { !$0.erTom }
        return !l.isEmpty && l.allSatisfy(\.erHel)
    }

    /// Lagrer utkastet i Fiken. Halvferdige linjer (uten tekst eller beløp) venter til de er fylt ut.
    private func lagreUtkast() async {
        guard erUtkast, !lagrer else { return }
        guard kanLagres else { return }
        lagrer = true
        defer { lagrer = false }
        // Endret Tor noe mens lagringen gikk, lagres det også – før ble den endringen liggende til neste tastetrykk
        // (feiljakt 13.12.2026). Høyst tre runder, så en evig endring ikke holder lagringen i gang.
        for _ in 0..<3 {
            let nokkel = lagreNokkel
            let sendte = mal.linjer.filter { !$0.erTom }.map(\.id)
            do {
                let svar = try await API.faktura("utkast_lagre", utkastBody, timeout: 45)
                if let u = svar["uuid"].s { mal.utkastUuid = u }
                mal.avtrykk = svar["avtrykk"].s
                // Linjene har nå plassene de ble sendt i. Før beholdt de plassen fra åpningen: var en linje slettet, tok neste
                // lagring rabatt og kommentar fra feil linje (feiljakt 2026-12-22-ko-regnskap-22)
                for (nr, id) in sendte.enumerated() {
                    if let i = mal.linjer.firstIndex(where: { $0.id == id }) { mal.linjer[i].fikenNr = nr }
                }
                nrUsikker = false
                lagretNokkel = nokkel
                lagreFeil = nil
            } catch {
                // Uvisst om lagringen kom fram: da vet vi ikke hva Fiken har, og kan ikke melde konflikt med oss selv
                if FikenWeb.uklart(error) { mal.avtrykk = nil; nrUsikker = true }
                lagreFeil = norskFeil(error)
                return
            }
            guard lagreNokkel != nokkel, lagetId == nil, !sender, kanLagres else { return }
        }
    }

    private func lag() async {
        guard !sender else { return }
        if erUtkast { await lagFraUtkast(); return }
        sender = true
        defer { sender = false }
        feil = nil
        guard let kunde else { return }
        let linjer: [[String: Any]] = mal.linjer.map { l in
            var x: [String: Any] = ["tekst": l.tekst, "antall": tolkBelop(l.antall) ?? 1, "enhetspris": tolkBelop(l.pris) ?? 0,
                                    "mva": l.mva.rawValue]
            if let k = l.konto { x["konto"] = k }
            if let p = l.produktId { x["produkt_id"] = p }
            return x
        }
        var body: [String: Any] = ["kunde_id": kunde.id, "dato": isoTekst(dato), "dager_forfall": mal.dagerForfall, "linjer": linjer,
                                   "nokkel": forsokNokkel]
        if !mal.deresRef.isEmpty { body["deres_ref"] = mal.deresRef }
        if !mal.varRef.isEmpty { body["var_ref"] = mal.varRef }
        if !mal.tekst.isEmpty { body["fakturatekst"] = mal.tekst }
        do {
            let svar = try await API.handling("lag_faktura", body)
            withAnimation { lagetId = svar.faktura_id ?? "?" }
            await store.last()
        } catch {
            feil = FikenWeb.uklart(error) ? "Uvisst om fakturaen ble laget. Prøv igjen: ligger den alt i Fiken, brukes den, og det blir ikke to." : norskFeil(error)
        }
    }

    /// Utkastet lagres først, så blir det faktura (samme vei som kurssiden: opprett_fra_utkast)
    private func lagFraUtkast() async {
        // Sperren settes før ventingen, så et nytt trykk ikke starter et løp til
        guard !sender else { return }
        sender = true
        defer { sender = false }
        // Vent på en autolagring som pågår, og lagre så siste endring – ellers lages fakturaen av det gamle utkastet
        var runder = 0
        while lagrer && runder < 450 { try? await Task.sleep(for: .milliseconds(100)); runder += 1 }
        // Lagre alltid før fakturaen lages, også uten endringer: utkast laget utenfor appen kan mangle fakturadato
        // og bankkonto, og da avviste Fiken dem uten at Tor så hvorfor (Tor 15.12.2026: «bare spinner den litt»)
        // "" (aldri lik en ekte nøkkel), ikke nil: feiler lagringen, skal autolagringen fortsatt lagre neste endring (feiljakt 2026-12-16)
        lagretNokkel = ""
        await lagreUtkast()
        guard lagreFeil == nil else { return }
        guard lagretNokkel == lagreNokkel else {
            feil = "Siste endring er ikke lagret i Fiken. Fyll ut tekst, antall og pris på alle linjene, og prøv igjen."
            return
        }
        guard let id = mal.utkastId, let uuid = mal.utkastUuid else { return }
        feil = nil
        do {
            let svar = try await API.faktura("opprett_fra_utkast", ["utkast_id": id, "uuid": uuid])
            withAnimation { lagetId = svar["faktura_id"].i.map(String.init) ?? "?" }
            await store.last()
        } catch {
            feil = FikenWeb.uklart(error) ? "Uvisst om fakturaen ble laget. Sjekk i Fiken før du prøver igjen." : norskFeil(error)
        }
    }
}

// MARK: - Utseende A og B (Tor 16.12.2026: «Alt er store bobler i store kort med mye scrolling»)
// Mva vises ikke – foreningen forholder seg aldri til mva (Tor 16.12.2026). Mva-koden på linja beholdes som den er.
// Kontoen foreslås ut fra det som er brukt på tidligere fakturaer.

/// Linja som er åpen i linjearket
struct LinjeValg: Identifiable { let id: UUID }

extension FakturaEditor {
    // MARK: Felles

    private static let forfallValg = [0, 7, 10, 14, 20, 30, 45, 60, 90]

    private var forfallDato: Date {
        Calendar.current.date(byAdding: .day, value: mal.dagerForfall, to: dato) ?? dato
    }

    private var forfallMeny: some View {
        Menu {
            ForEach(Array(Set(Self.forfallValg + [mal.dagerForfall])).sorted(), id: \.self) { d in
                Button {
                    mal.dagerForfall = d
                } label: {
                    if d == mal.dagerForfall { Label("\(d) dager", systemImage: "checkmark") } else { Text("\(d) dager") }
                }
            }
        } label: {
            Text("\(forfallDato.formatted(.dateTime.day().month(.abbreviated))) · \(mal.dagerForfall) d")
                .monospacedDigit()
                .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
        }
        .accessibilityLabel("Forfall om \(mal.dagerForfall) dager")
    }

    private var kundeLenke: some View {
        NavigationLink {
            KontaktVelger(tittel: "Kunde", kontakter: store.kunder, valgt: $kunde, leverandor: false)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(kunde?.navn ?? "Velg kunde")
                    .fontWeight(variant == "B" ? .semibold : .regular)
                    .foregroundStyle(kunde == nil ? .secondary : .primary)
                if variant == "A", let f = forrige {
                    Text("Sist fakturert \(datoTekst(f.utstedt)): \(belopTekst(f.belop))")
                        .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                }
            }
        }
    }

    /// Kontoer sortert etter hvor ofte de er brukt på fakturaer før
    func sorterKontoer() -> [Konto] {
        var bruk: [String: Int] = [:]
        for f in store.data.salg { for l in f.linjer { if let k = l.konto { bruk[k, default: 0] += 1 } } }
        return store.inntektskontoer.sorted { (bruk[$0.kode] ?? 0, $1.kode) > (bruk[$1.kode] ?? 0, $0.kode) }
    }

    /// Forslag til konto: samme linjetekst før → samme kunde før → mest brukt
    private func kontoForslag(tekst: String) -> String? {
        let t = tekst.trimmingCharacters(in: .whitespaces).lowercased()
        let gyldige = Set(store.inntektskontoer.map(\.kode))
        if !t.isEmpty {
            for f in store.data.salg {
                if let k = f.linjer.first(where: { ($0.tekst ?? "").lowercased() == t })?.konto, gyldige.contains(k) { return k }
            }
        }
        var bruk: [String: Int] = [:]
        for f in store.data.salg where f.kunde_id == kunde?.id { for l in f.linjer { if let k = l.konto, gyldige.contains(k) { bruk[k, default: 0] += 1 } } }
        if let k = bruk.max(by: { $0.value < $1.value })?.key { return k }
        return kontoerSortert.first.map(\.kode)
    }

    /// Fyller inn foreslått konto på linjer uten konto og uten produkt
    func fyllKonto() {
        for i in mal.linjer.indices where mal.linjer[i].konto == nil && mal.linjer[i].produktId == nil {
            if let k = kontoForslag(tekst: mal.linjer[i].tekst) { mal.linjer[i].konto = k }
        }
    }

    private func kontoNavn(_ l: LinjeUtkast) -> String {
        if let k = l.konto { return store.inntektskontoer.first { $0.kode == k }?.visning ?? k }
        return l.produktId != nil ? "Fra produktet" : "Velg konto"
    }

    private func nyLinje() -> UUID {
        // Ny linje får samme mva-kode som de andre, så ingenting endres i Fiken uten at Tor ser det
        var l = LinjeUtkast()
        if let m = mal.linjer.first?.mva { l.mva = m }
        mal.linjer.append(l)
        return l.id
    }

    private func fjern(_ id: UUID) {
        guard mal.linjer.count > 1 else { return }
        withAnimation { mal.linjer.removeAll { $0.id == id } }
    }

    // MARK: A · Kompakte rader

    @ViewBuilder var variantA: some View {
        Section {
            kundeLenke
            let datoRad = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            datoRad {
                DatePicker("Fakturadato", selection: $dato, displayedComponents: .date).labelsHidden()
                Text("forfall").foregroundStyle(.secondary)
                forfallMeny
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            NavigationLink {
                ReferanserSide(deresRef: $mal.deresRef, varRef: $mal.varRef)
            } label: {
                LabeledContent("Referanser") {
                    Text(referanseTekst).foregroundStyle(.secondary)
                }
            }
        }

        Section {
            ForEach(mal.linjer) { l in
                Button { aapenLinje = LinjeValg(id: l.id) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l.tekst.isEmpty ? "Ny linje" : l.tekst)
                                .foregroundStyle(l.tekst.isEmpty ? .secondary : .primary)
                            Text("\(l.antall.isEmpty ? "1" : l.antall) × \(l.pris.isEmpty ? "0" : l.pris) · \(kontoNavn(l))")
                                .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                        }
                        Spacer(minLength: 8)
                        Text(belopTekst(l.sum)).monospacedDigit().fixedSize()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .swipeActions {
                    if mal.linjer.count > 1 { Button("Fjern", systemImage: "trash", role: .destructive) { fjern(l.id) } }
                }
                .contextMenu {
                    Button("Endre linjen", systemImage: "pencil") { aapenLinje = LinjeValg(id: l.id) }
                    if mal.linjer.count > 1 { Button("Fjern linjen", systemImage: "trash", role: .destructive) { fjern(l.id) } }
                }
            }
            Button("Linje", systemImage: "plus") { aapenLinje = LinjeValg(id: nyLinje()) }
        } header: {
            HStack {
                Text("Linjer")
                Spacer()
                Text(belopTekst(sum)).monospacedDigit()
            }
        }
    }

    private var referanseTekst: String {
        let r = [mal.deresRef.isEmpty ? nil : "Deres: \(mal.deresRef)", mal.varRef.isEmpty ? nil : "Vår: \(mal.varRef)"].compactMap { $0 }
        return r.isEmpty ? "Ingen" : r.joined(separator: " · ")
    }

    // MARK: B · Som selve fakturaen

    /// To felt ved siden av hverandre; med størst skrift under hverandre, ellers går de ut av kanten
    private var feltpar: AnyLayout {
        dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
    }

    @ViewBuilder var variantB: some View {
        Section {
            kundeLenke
            feltpar {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Fakturadato").font(.caption).foregroundStyle(.secondary)
                    DatePicker("Fakturadato", selection: $dato, displayedComponents: .date).labelsHidden()
                }
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Forfall").font(.caption).foregroundStyle(.secondary)
                    forfallMeny
                }
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            }
            feltpar {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Deres ref.").font(.caption).foregroundStyle(.secondary)
                    BrytendeFelt(navn: "Legg til", tekst: $mal.deresRef)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Vår ref.").font(.caption).foregroundStyle(.secondary)
                    BrytendeFelt(navn: "Legg til", tekst: $mal.varRef)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } footer: {
            if let f = forrige {
                Text("Sist fakturert \(datoTekst(f.utstedt)): \(belopTekst(f.belop))\(f.deres_ref.map { ", deres ref. \($0)" } ?? "").")
            }
        }

        Section {
            if !dynamicTypeSize.isAccessibilitySize {
                HStack(spacing: 6) {
                    Text("Tekst").frame(maxWidth: .infinity, alignment: .leading)
                    tallkolonne("Antall", bredest: bredesteAntall, minst: 52) { Text("Antall").fixedSize() }
                    tallkolonne("Pris", bredest: bredestePris, minst: 64) { Text("Pris").fixedSize() }
                    tallkolonne("Sum", bredest: bredesteSum, minst: 78) { Text("Sum").fixedSize() }
                }
                .font(.caption).foregroundStyle(.secondary)
            }

            ForEach($mal.linjer) { $l in
                linjeRadB($l)
                    .swipeActions {
                        if mal.linjer.count > 1 { Button("Fjern", systemImage: "trash", role: .destructive) { fjern(l.id) } }
                    }
                    .contextMenu {
                        if mal.linjer.count > 1 { Button("Fjern linjen", systemImage: "trash", role: .destructive) { fjern(l.id) } }
                    }
            }

            HStack {
                Button("Linje", systemImage: "plus") { _ = nyLinje() }
                Spacer()
                Text("Totalt \(belopTekst(sum))").fontWeight(.semibold).monospacedDigit().fixedSize()
            }
        }
    }
    // Kolonnene er så brede som det lengste tallet i dem, også med stor skrift. Før var de låst til 52, 64 og 78 pt, og en pris
    // fra 1 000,00 og oppover fikk ikke plass (feiljakt 2026-12-25-skjerm-regnskap-utkast-pris-kuttes).
    private func bredest(_ tall: [String]) -> String { tall.max { $0.count < $1.count } ?? "" }
    private var bredesteAntall: String { bredest(mal.linjer.map(\.antall)) }
    private var bredestePris: String { bredest(mal.linjer.map(\.pris) + ["0,00"]) }
    private var bredesteSum: String { bredest(mal.linjer.map { belopTekst($0.sum) }) }
    /// Store tall eller stor skrift: beskrivelsen får egen linje over tallene, ellers blir den en smal stripe
    private var stablet: Bool { dynamicTypeSize >= .xxLarge || bredestePris.count + bredesteSum.count >= 18 }

    private func tallkolonne<Felt: View>(_ navn: String, bredest: String, minst: CGFloat, @ViewBuilder _ innhold: () -> Felt) -> some View {
        let felt = innhold()
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            // Størst skrift: ett tall per linje med navnet foran, siden overskriftene over kolonnene ikke får plass
            if dynamicTypeSize.isAccessibilitySize {
                Text(navn).font(.footnote).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            // Usynlig tekst som gir bredden (4 pt til markøren), og feltet oppå
            Text(bredest).font(.body).monospacedDigit().fixedSize().hidden()
                .padding(.leading, 4)
                .frame(minWidth: minst)
                .overlay(alignment: .trailingFirstTextBaseline) { felt }
        }
    }

    private func linjeRadB(_ l: Binding<LinjeUtkast>) -> some View {
        let ytre = stablet ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        let tall = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        return ytre {
            VStack(alignment: .leading, spacing: 2) {
                TextField("", text: l.tekst, prompt: Text("Beskrivelse"), axis: .vertical)
                    .labelsHidden()
                    .accessibilityLabel("Beskrivelse")
                Menu {
                    Picker("Konto", selection: l.konto) {
                        Text(l.wrappedValue.produktId != nil ? "Fra produktet" : "Velg konto").tag(String?.none)
                        ForEach(kontoerSortert) { Text($0.visning).tag(String?.some($0.kode)) }
                    }
                } label: {
                    Text(kontoNavn(l.wrappedValue)).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                        .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            tall {
                tallkolonne("Antall", bredest: bredesteAntall, minst: 52) {
                    TextField("", text: l.antall, prompt: Text("1"))
                        .labelsHidden()
                        .accessibilityLabel("Antall")
                        .tastatur(.desimal).multilineTextAlignment(.trailing).monospacedDigit()
                }
                tallkolonne("Pris", bredest: bredestePris, minst: 64) {
                    TextField("", text: l.pris, prompt: Text("0,00"))
                        .labelsHidden()
                        .accessibilityLabel("Pris")
                        .tastatur(.desimal).multilineTextAlignment(.trailing).monospacedDigit()
                }
                tallkolonne("Sum", bredest: bredesteSum, minst: 78) {
                    Text(belopTekst(l.wrappedValue.sum)).monospacedDigit().fixedSize()
                }
            }
            .frame(maxWidth: stablet ? .infinity : nil, alignment: .trailing)
        }
    }
}

/// Deres og vår referanse (utseende A) – lagres mens Tor skriver, som resten av utkastet
struct ReferanserSide: View {
    @Binding var deresRef: String
    @Binding var varRef: String

    var body: some View {
        Form {
            TextField("Deres referanse", text: $deresRef)
            TextField("Vår referanse", text: $varRef)
        }
        .navigationTitle("Referanser")
        .tittelInline()
    }
}

/// Én fakturalinje i et lite ark (utseende A). Endringene lagres med en gang, så «Ferdig» bare lukker.
struct LinjeArk: View {
    @Binding var linje: LinjeUtkast
    let kontoer: [Konto]
    let kanFjernes: Bool
    let fjern: () -> Void
    @Environment(\.dismiss) private var lukk

    var body: some View {
        NavigationStack {
            Form {
                TextField("Beskrivelse", text: $linje.tekst, axis: .vertical)
                LabeledContent("Antall") {
                    TextField("", text: $linje.antall, prompt: Text("1")).tastatur(.desimal).multilineTextAlignment(.trailing).monospacedDigit()
                }
                LabeledContent("Pris per stk.") {
                    TextField("", text: $linje.pris, prompt: Text("0,00")).tastatur(.desimal).multilineTextAlignment(.trailing).monospacedDigit()
                }
                Picker("Konto", selection: $linje.konto) {
                    Text(linje.produktId != nil ? "Fra produktet" : "Velg").tag(String?.none)
                    ForEach(kontoer) { Text($0.visning).tag(String?.some($0.kode)) }
                }
                LabeledContent("Sum") { Text(belopTekst(linje.sum)).monospacedDigit() }
                if kanFjernes {
                    Button("Fjern linjen", systemImage: "trash", role: .destructive) { fjern() }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(linje.tekst.isEmpty ? "Ny linje" : "Linje")
            .tittelInline()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Ferdig", systemImage: "checkmark") { lukk() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
