import SwiftUI

// Send faktura fra Regnskap (0.27, Tor 7.12.2026: «Kan du nå bygge så jeg kan sende dette korrekt rett fra Regnskap?»).
// Gjør det samme som Fiken: «Send faktura» → «Vil du legge til dokumentasjon?» → «Legg til» på kvitteringene fra
// kjøpene som er viderefakturert («Ja, legg til som dokumentasjon til bokføringen») → send som EHF eller e-post.
// - Fra et fakturautkast (kurssiden): fakturaen opprettes først når Tor trykker Send (eller «Bare opprett»).
// - Fra en faktura som er opprettet, men ikke sendt (Salg → «Opprettet, ikke sendt»).
// Kvitteringene finnes i kjøpene bak linjene (edge regnskap-faktura). Alt er valgt på forhånd, som Tor gjorde i Fiken.
// Standard er slik kunden fikk forrige faktura (NLF: EHF fra mai 2026, levert og betalt).
// Kan ikke angres: Send spør først. Feiler noe etter at fakturaen er opprettet, fortsetter neste trykk derfra
// (ingen ny faktura). Uvisst om sendingen gikk: sperret til Tor har sjekket i Fiken.

struct SendFakturaKilde: Identifiable, Hashable {
    enum Hva: Hashable {
        case faktura(id: Int)
        case utkast(Fakturautkast, kundeId: Int, linjer: [Viderefakturering])
    }
    let id = UUID()
    let hva: Hva
}

private struct DokLinje: Identifiable {
    let id = UUID()
    let tekst: String
    let belop: Double
    let leverandor: String?
    let kjopDato: String?
    var kjopId: Int? = nil
    let funnetKjop: Bool
    let flereMulige: Bool
    let vedlegg: [Fil]
    struct Fil: Identifiable { var id: String { url }; let url: String; let navn: String; let lagtVed: Bool; var pentNavn: String? = nil }
}

private struct Tidligere: Identifiable {
    var id: String { nr }
    let nr: String
    let dato: String
    let metode: String
    let status: String
    let betalt: Bool
}

struct SendFakturaView: View {
    let kilde: SendFakturaKilde
    var ferdig: () -> Void = {}
    /// Kalles bare når fakturaen faktisk er sendt (kurssiden går da tilbake til oversikten hvis den var den siste)
    var sendtTil: () -> Void = {}
    /// «Før du sender» fra kurset (Tor 15.12.2026): det kurset mangler, med «Ingen middag» o.l. å krysse av
    var foran: AnyView? = nil
    @EnvironmentObject var store: Store
    @EnvironmentObject var web: FikenWeb
    @Environment(\.dismiss) private var dismiss

    @State private var laster = true
    @State private var kundeNavn = ""
    @State private var orgnr: String?
    @State private var kundeEpost = ""
    /// Kontaktpersonene på kunden i Fiken (navn, e-post) – trykk for å sende til en av dem
    @State private var kontakter: [(navn: String, epost: String)] = []
    @State private var brutto: Double = 0
    @State private var fakturatekst = ""
    @State private var linjer: [DokLinje] = []
    @State private var tidligere: [Tidligere] = []
    @State private var valgt: Set<String> = []
    @State private var visFil: DokLinje.Fil?
    @State private var metode = "ehf"
    @State private var epost = ""
    @State private var melding = ""
    @State private var testTil = UserDefaults.standard.string(forKey: "testEpost") ?? ""
    @State private var testSendt = false

    @State private var fakturaId: Int?
    @State private var fakturanr: Int?
    @State private var steg: String?
    @State private var bekreft = false
    @State private var feil: String?
    @State private var uvisst = false
    @State private var sendt = false
    /// Andel av hver viderefaktureringslinje som faktureres (vf-id → prosent), og beløpet på utkastet nå
    /// (Tor 11.12.2026: Make faktureres forbundet med 50 %, resten tar foreningen selv – «A per linje, og jeg velger prosent selv»)
    @State private var prosent: [Int: String] = [:]
    @State private var utkastBelop: [Int: Double] = [:]
    @State private var andelLagres: Task<Void, Never>?
    /// Siste forsøk på å lagre andelen i utkastet feilet – da skal fakturaen ikke opprettes (ville blitt 100 %)
    @State private var andelFeilet = false
    @State private var utkastUuid: String?
    /// Tor har sett på kontrollen og vil sende likevel
    @State private var kontrollSjekket = false
    /// Dagene hvert kjøp gjelder, lest fra bilagene på serveren (regnskap_kurs_gjelder): kjøp-id → (fra, til, kilde)
    @State private var gjelder: [Int: (fra: String, til: String, kilde: String)] = [:]
    /// Linjer der Tor vil skrive en annen andel enn 100 % eller 50 % (feltet vises da på raden)
    @State private var friAndel: Set<Int> = []

    private var erUtkast: Bool { if case .utkast = kilde.hva { return fakturaId == nil }; return false }
    private var antallValgt: Int { linjer.flatMap(\.vedlegg).filter { !$0.lagtVed && valgt.contains($0.url) }.count }
    private var antallLagtVed: Int { linjer.flatMap(\.vedlegg).filter(\.lagtVed).count }
    private var kanSende: Bool {
        !laster && steg == nil && !uvisst && !sendt
            && (metode == "ehf" ? orgnr?.isEmpty == false : epost.contains("@"))
            && (kontroll.isEmpty || kontrollSjekket)
    }
    /// Kontroll før sending (Tor 12.12.2026): datoene på kjøpene og kvitteringene mot kursdagene i fakturateksten
    private var kontroll: [String] { kontrollLinjer.filter { !bekreftet.contains($0.nokkel) }.map(\.tekst) }
    /// Hvert problem med linja det gjelder, så Tor kan trykke og se vedlegget (Tor 13.12.2026: «jeg må kunne klikke
    /// på vedlegget for å se det og bekrefte og ikke trenge gå tilbake»)
    /// nokkel er unik per rad (feiljakt 2026-12-13-regnskap-kontroll-id): to linjer med lik tekst hoppet og ble bekreftet sammen
    private var kontrollLinjer: [(tekst: String, linje: Int?, nokkel: String)] {
        // Regnes bare på nytt når fakturateksten, linjene eller kursdagene er endret (ytelse 2026-12-22-yt-regnskap-18):
        // før ble hele datokontrollen kjørt fem–seks ganger for hvert tegn Tor skrev i e-postfeltene.
        var h = Hasher()
        h.combine(fakturatekst)
        for l in linjer {
            h.combine(l.tekst); h.combine(l.kjopDato); h.combine(l.kjopId)
            for f in l.vedlegg { h.combine(f.pentNavn ?? f.navn) }
            if let g = l.kjopId.flatMap({ gjelder[$0] }) { h.combine(g.fra); h.combine(g.til); h.combine(g.kilde) }
            h.combine(0)
        }
        let avtrykk = h.finalize()
        if kontrollHusk.avtrykk == avtrykk { return kontrollHusk.svar }
        let svar = regnKontrollLinjer()
        kontrollHusk.avtrykk = avtrykk
        kontrollHusk.svar = svar
        return svar
    }
    private func regnKontrollLinjer() -> [(tekst: String, linje: Int?, nokkel: String)] {
        func kort(_ l: DokLinje) -> (tekst: String, kjopDato: String?, filer: [String], gjelder: (fra: String, til: String, kilde: String)?) {
            (tekst: l.tekst, kjopDato: l.kjopDato, filer: l.vedlegg.map { f in f.pentNavn ?? f.navn }, gjelder: l.kjopId.flatMap { gjelder[$0] })
        }
        // Bare kursfakturaer sjekkes mot kursdager (Tor 16.12.2026: «Ikke foreslå kurs-tekst på profilprodukter-utsending»).
        // Uten datoer og uten «kurs» i fakturateksten er det ikke en kursfaktura – da er det ingenting å sjekke.
        let tekstHarDatoer = !FakturaKontroll.datoer(fakturatekst).isEmpty
        guard erKursfaktura else { return [] }
        if !tekstHarDatoer {
            return FakturaKontroll.problemer(tekst: fakturatekst, linjer: linjer.map(kort)).enumerated().map { j, t in (tekst: t, linje: Int?.none, nokkel: "-\(j)|\(t)") }
        }
        return linjer.enumerated().flatMap { i, l in
            FakturaKontroll.problemer(tekst: fakturatekst, linjer: [kort(l)]).enumerated().map { j, t in (tekst: t, linje: Optional(i), nokkel: "\(i).\(j)|\(t)") }
        }
    }
    /// Kursfaktura: fakturateksten har kursdager eller sier «kurs». Bare de får kvitteringer lagt ved av seg selv og
    /// kursdato-kontroll. Andre fakturaer (profilprodukter o.l.) selges til avtalt pris – kvitteringene viser hva det
    /// kostet oss og skal aldri følge med uten at Tor velger dem (Tor 16.12.2026: «driver du og legger ved kvittering
    /// på det som blir sendt nå? Når vi jacker opp prisene?»)
    private var erKursfaktura: Bool {
        !FakturaKontroll.datoer(fakturatekst).isEmpty || fakturatekst.localizedCaseInsensitiveContains("kurs")
    }
    /// Siste utregning av kontrollLinjer (se der). En vanlig klasse: å skrive til den tegner ikke skjermen på nytt.
    private final class KontrollHusk {
        var avtrykk: Int?
        var svar: [(tekst: String, linje: Int?, nokkel: String)] = []
    }
    @State private var kontrollHusk = KontrollHusk()
    /// Problemer Tor har sett på vedlegget og bekreftet hører til kurset
    @State private var bekreftet: Set<String> = []
    /// Problemet som gjelder vedlegget som er åpent nå
    @State private var sjekker: String?
    private var sendTittel: String { metode == "ehf" ? "Send som EHF til \(kundeNavn)" : "Send som e-post til \(epost)" }

    var body: some View {
        NavigationStack {
            Form {
                if laster {
                    Section { HStack { ProgressView(); Text("Henter fakturaen og kvitteringene").foregroundStyle(.secondary) } }
                } else {
                    oversikt
                    if let foran, !sendt { foran }
                    if !kontroll.isEmpty && !sendt { kontrollSeksjon }
                    sendesSom
                    dokumentasjon
                    if fakturanr != nil && !sendt { test }
                    knapper
                }
            }
            // Feil som banner øverst, lagret i app_feil (gjennomgang 21.12.2026). «Prøv igjen» henter bare fakturaen
            // og status på nytt – sendingen gjentas aldri automatisk (kunne gitt dobbel e-post/EHF)
            .feilBanner($feil, sted: "regnskap-send-faktura", provIgjen: { Task { await hent() } })
            .navigationTitle("Send faktura")
            .navigationSubtitle(fakturanr.map { "Faktura \($0) · \(kr(brutto))" } ?? "Fakturautkast · \(kr(brutto))")
            .tittelInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Lukk", systemImage: "xmark") { lukk() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send", systemImage: "paperplane") { bekreft = true }.disabled(!kanSende)
                }
            }
            .confirmationDialog(metode == "ehf" ? "Sende faktura til \(kundeNavn) som EHF?" : "Sende faktura til \(epost)?",
                                isPresented: $bekreft, titleVisibility: .visible) {
                Button(sendTittel) { Task { await sendAlt() } }
            } message: {
                Text(bekreftTekst)
            }
            .overlay {
                if let steg {
                    VStack(spacing: 12) { ProgressView().controlSize(.large); Text(steg).font(.subheadline) }
                        .padding(24).background(.regularMaterial, in: .rect(cornerRadius: 16))
                }
            }
            .interactiveDismissDisabled(steg != nil)
            .sensoryFeedback(.success, trigger: testSendt)
            .sensoryFeedback(.success, trigger: sendt)
            .task { await hent() }
            .sheet(item: $visFil) { f in
                NavigationStack {
                    FilVisning(navn: VedleggNavn.lesbart(f.navn, pent: f.pentNavn, leverandor: nil, dato: nil), fikenUrl: f.url)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Lukk", systemImage: "xmark") { visFil = nil; sjekker = nil } }
                            // Bekreft rett fra vedlegget (Tor 13.12.2026) – ingen ekstra side
                            if let p = sjekker {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button("Hører til kurset", systemImage: "checkmark") {
                                        bekreftet.insert(p); sjekker = nil; visFil = nil
                                    }
                                }
                            }
                        }
                }
                .arkStorrelse()
            }
        }
        .presentationDragIndicator(.visible)
    }

    // MARK: Seksjoner

    private var oversikt: some View {
        Section {
            LabeledContent("Kunde", value: kundeNavn)
            if let orgnr, !orgnr.isEmpty { LabeledContent("Org.nr.", value: orgnr) }
            LabeledContent("Beløp") { Text(kr(brutto)).monospacedDigit().fontWeight(.semibold) }
            LabeledContent("Faktura") {
                if let fakturanr { Text("Nr. \(fakturanr) – opprettet, ikke sendt") }
                else { Text("Utkast – opprettes når du sender").foregroundStyle(.secondary) }
            }
            if !fakturatekst.isEmpty {
                Text("«\(fakturatekst)»").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    // Tor 12.12.2026: to listekurs (7.–8. og 14.–15. oktober) gikk ut på én faktura. Rødt banner (skisse godkjent),
    // Send er låst til datoene er rettet eller Tor trykker «Send likevel».
    private var kontrollSeksjon: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Label(kontrollTittel, systemImage: "lock.fill").font(.headline)
                Text(kontrollUndertekst).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowBackground(Color.red)
            ForEach(kontrollLinjer, id: \.nokkel) { p in
                let fil = p.linje.flatMap { linjer.indices.contains($0) ? linjer[$0].vedlegg.first : nil }
                let ok = bekreftet.contains(p.nokkel)
                Button {
                    if let fil { sjekker = p.nokkel; visFil = fil }
                } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Label(p.tekst, systemImage: ok ? "checkmark.circle.fill" : "calendar.badge.exclamationmark")
                            .foregroundStyle(ok ? .green : .red)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        if fil != nil {
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(fil == nil)
                .accessibilityHint(fil == nil ? "" : "Åpner vedlegget")
            }
            if kontrollSjekket {
                Label("Send er åpnet", systemImage: "lock.open").foregroundStyle(.secondary)
            } else {
                HStack {
                    Label("Send er låst", systemImage: "lock.fill").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Button("Send likevel") { kontrollSjekket = true }.buttonStyle(.bordered)
                }
            }
        }
    }
    private var kontrollTittel: String {
        FakturaKontroll.datoer(fakturatekst).isEmpty ? "Kan ikke sendes: sjekk datoene" : "Kan ikke sendes: to kurs"
    }
    private var kontrollUndertekst: String {
        let kurs = FakturaKontroll.datoer(fakturatekst)
        return kurs.isEmpty ? "Fakturateksten sier ikke hvilke kursdager den gjelder."
            : "Teksten sier \(FakturaKontroll.vis(kurs)). \(kontroll.count) \(kontroll.count == 1 ? "linje gjelder" : "linjer gjelder") andre dager.".replacingOccurrences(of: "..", with: ".")
    }

    /// Adressene Tor kan velge mellom: kundens egen e-post først, så kontaktpersonene
    private var adresseValg: [(navn: String, epost: String)] {
        var liste: [(navn: String, epost: String)] = []
        if kundeEpost.contains("@") { liste.append((navn: kundeNavn, epost: kundeEpost)) }
        for k in kontakter where !liste.contains(where: { $0.epost.lowercased() == k.epost.lowercased() }) {
            liste.append((navn: k.navn.isEmpty ? k.epost : k.navn, epost: k.epost))
        }
        return liste
    }

    private var sendesSom: some View {
        Section {
            Picker("Sendes som", selection: $metode) {
                Text("EHF").tag("ehf")
                Text("E-post").tag("email")
            }
            .pickerStyle(.segmented)
            if metode == "email" {
                // Feltet skal se ut som et felt man skriver i (Tor 16.12.2026: «Disse feltene ser ikke ut som at de er
                // endrebare eller at listen er trykkbar»)
                TextField("E-post", text: $epost, prompt: Text("Skriv e-postadressen"))
                    .tastatur(.epost).textContentType(.emailAddress)
                    #if os(macOS)
                    .textFieldStyle(.roundedBorder)
                    #endif
                if !adresseValg.isEmpty {
                    Text("Eller velg en adresse fra Fiken:").font(.footnote).foregroundStyle(.secondary)
                }
                // Kundens egen adresse og kontaktpersonene i Fiken – trykk for å bruke en av dem (Tor 16.12.2026)
                ForEach(adresseValg, id: \.epost) { a in
                    Button {
                        epost = a.epost
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: epost == a.epost ? "checkmark.circle.fill" : "person.crop.circle")
                                .font(.title3).foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(a.navn).foregroundStyle(Color(.label))
                                Text(a.epost).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if epost != a.epost {
                                Text("Bruk").font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                TextField("Melding (valgfritt)", text: $melding, axis: .vertical).lineLimit(2...6)
            }
        } header: {
            Text("Sendes som")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if metode == "ehf" {
                    if orgnr?.isEmpty != false {
                        Text("Kunden har ikke organisasjonsnummer i Fiken, så EHF kan ikke sendes. Velg e-post.").foregroundStyle(.orange)
                    } else {
                        Text("EHF går rett inn i kundens regnskapssystem, med kvitteringene som vedlegg. EHF har ingen melding.")
                    }
                }
                if let t = tidligere.first {
                    Text("Forrige faktura til \(kundeNavn): nr. \(t.nr), \(datoTekst(t.dato)), \(t.metode == "ehf" ? "EHF" : "e-post") – \(t.status == "confirmed" ? "levert" : t.status)\(t.betalt ? " og betalt" : "").")
                }
            }
        }
    }

    // Tor 15.12.2026: «hvis jeg må lete opp tredve linjer for å sjekke at alle står på 100% er det veldig tungvindt og
    // det er jo det som er normalt» – før hadde hver linje sitt eget kort. Nå: sammendrag øverst, linjene som avviker
    // først med valgene synlige, og det som er i orden (100 % og kvittering legges ved) som tette rader (skisse godkjent).

    /// Andelen på linja (100 når den ikke kan endres eller ikke er satt)
    private func andel(_ l: DokLinje) -> Double {
        guard erUtkast, let id = vfId(l) else { return 100 }
        return tolkBelop(prosent[id] ?? "") ?? 100
    }
    private func filMed(_ f: DokLinje.Fil) -> Bool { f.lagtVed || valgt.contains(f.url) }
    /// I orden: hele beløpet, kjøpet er funnet entydig, og alle kvitteringene legges ved
    private func iOrden(_ l: DokLinje) -> Bool {
        andel(l) == 100 && l.funnetKjop && !l.flereMulige && !l.vedlegg.isEmpty && l.vedlegg.allSatisfy(filMed)
            && !(vfId(l).map { friAndel.contains($0) } ?? false)
    }

    private var dokumentasjon: some View {
        let avvik = linjer.filter { !iOrden($0) }
        let orden = linjer.filter(iOrden)
        return Group {
            Section {
                HStack(spacing: 10) {
                    Image(systemName: avvik.isEmpty ? "checkmark.circle.fill" : "list.bullet.circle")
                        .font(.title3).foregroundStyle(avvik.isEmpty ? Color.green : Color.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(orden.count) av \(medTall(linjer.count, "linje", "linjer")): 100 % og kvittering").font(.headline)
                        if !avvik.isEmpty {
                            Text(avvik.count == 1 ? "1 linje trenger et blikk – den står øverst" : "\(avvik.count) linjer trenger et blikk – de står øverst")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(avvik.isEmpty ? Color.green : Color(.label))
            }
            if !avvik.isEmpty {
                Section("Sjekk disse (\(avvik.count))") {
                    ForEach(avvik) { l in avvikRad(l) }
                }
            }
            if !orden.isEmpty {
                Section {
                    ForEach(orden) { l in ordenRad(l) }
                } header: {
                    Text("Alt i orden (\(orden.count)) · 100 % · kvittering legges ved").textCase(nil)
                } footer: {
                    Text("Trykk på en rad for å se kvitteringen. Hold inne for å endre andelen eller ta den ut av vedleggene.")
                }
            }
            Section {
            } footer: {
                Text("**\(medTall(antallValgt, "kvittering", "kvitteringer"))** legges ved\(antallLagtVed > 0 ? " (\(antallLagtVed) fra før)" : "") og følger med \(metode == "ehf" ? "EHF-en" : "e-posten").")
            }
        }
    }

    private func linjeBelop(_ l: DokLinje) -> Double { vfId(l).flatMap { utkastBelop[$0] } ?? l.belop }
    private func linjeTittel(_ l: DokLinje) -> String { l.tekst.isEmpty ? "Linje" : l.tekst }
    private func underTekst(_ l: DokLinje) -> String? {
        guard l.funnetKjop, let lev = l.leverandor else { return nil }
        return lev + (l.kjopDato.map { " · \(datoTekst($0))" } ?? "")
    }

    /// Tett rad for en linje i orden: symbol for kvitteringen, tittel og beløp. Trykk åpner kvitteringen.
    private func ordenRad(_ l: DokLinje) -> some View {
        let f = l.vedlegg.first
        return Button { if let f { visFil = f } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: f.map { $0.navn.lowercased().hasSuffix(".pdf") ? "doc.richtext" : "photo" } ?? "doc")
                    .foregroundStyle(.green).frame(width: 22)
                Text(linjeTittel(l)).foregroundStyle(Color(.label))
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(kr(linjeBelop(l))).monospacedDigit().foregroundStyle(Color(.label))
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Åpner kvitteringen")
        .contextMenu {
            if erUtkast, let id = vfId(l) {
                Button("Fakturer halvparten (50 %)", systemImage: "circle.lefthalf.filled") { prosent[id] = "50"; lagreAndel(etter: 0) }
                Button("Skriv inn en annen andel", systemImage: "percent") { friAndel.insert(id) }
            }
            if !sendt, l.vedlegg.contains(where: { !$0.lagtVed }) {
                Button("Ikke legg ved kvitteringen", systemImage: "paperclip.badge.ellipsis") {
                    for f in l.vedlegg where !f.lagtVed { valgt.remove(f.url) }
                }
            }
        }
    }

    /// Rad for en linje som avviker: tittel og beløp, kjøpet under, og andel og vedlegg som merker man trykker på
    @ViewBuilder private func avvikRad(_ l: DokLinje) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(linjeTittel(l)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(kr(linjeBelop(l))).monospacedDigit()
            }
            if let u = underTekst(l) { Text(u).font(.subheadline).foregroundStyle(.secondary) }
            MerkeFlyt(mellomrom: 6) {
                if erUtkast, let id = vfId(l) { andelMerke(id: id) }
                if !l.funnetKjop {
                    merkeTekst("Fant ikke kjøpet", farge: .orange)
                } else if l.vedlegg.isEmpty {
                    merkeTekst("Mangler kvittering", farge: .orange)
                }
                ForEach(l.vedlegg) { f in vedleggMerke(f, l: l) }
            }
            if l.vedlegg.isEmpty && l.funnetKjop && erKursfaktura && !sendt {
                // «Kvittering ettersendes» (Tor 15.12.2026, skisse A): sendes likevel, saken lages av seg selv
                Text("Sender du nå, kommer den under «Kvittering ettersendes» i Superføring.").font(.footnote).foregroundStyle(.secondary)
            }
            if l.flereMulige {
                Text("Flere kjøp har samme beløp – sjekk at det er riktig kvittering.").font(.footnote).foregroundStyle(.orange)
            }
            if erUtkast, let id = vfId(l), let netto = vfNetto(id), friAndel.contains(id) || andel(l) != 100 {
                andelRad(id: id, netto: netto)
            }
        }
        .padding(.vertical, 2)
    }

    private func merkeTekst(_ t: String, farge: Color) -> some View {
        Text(t).font(.subheadline.weight(.medium)).foregroundStyle(farge)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(farge.opacity(0.14), in: Capsule()).fixedSize()
    }

    /// «100 %» grått, annen andel oransje – trykk velger andel
    private func andelMerke(id: Int) -> some View {
        let p = tolkBelop(prosent[id] ?? "") ?? 100
        let tekst = p == p.rounded() ? "\(Int(p)) %" : String(format: "%.1f %%", locale: Locale(identifier: "nb_NO"), p)
        return Menu {
            Button("Fakturer hele beløpet (100 %)") { prosent[id] = "100"; friAndel.remove(id); lagreAndel(etter: 0) }
            Button("Fakturer halvparten (50 %)") { prosent[id] = "50"; friAndel.remove(id); lagreAndel(etter: 0) }
            Button("Skriv inn en annen andel") { friAndel.insert(id) }
        } label: {
            HStack(spacing: 3) { Text(tekst); Image(systemName: "chevron.up.chevron.down").font(.caption2) }
                .font(.subheadline.weight(.medium)).foregroundStyle(p == 100 ? Color.secondary : Color.orange)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background((p == 100 ? Color.secondary : Color.orange).opacity(0.14), in: Capsule()).fixedSize()
        }
        .accessibilityLabel("Andel \(tekst), velg andel")
        .disabled(steg != nil || sendt)
    }

    /// Kvitteringen som merke: grønt «Legges ved» / grått «Ikke med» – trykk slår av og på. Lagt ved fra før: bare grønt.
    private func vedleggMerke(_ f: DokLinje.Fil, l: DokLinje) -> some View {
        let med = filMed(f)
        let ikon = f.navn.lowercased().hasSuffix(".pdf") ? "doc.richtext" : "photo"
        return HStack(spacing: 6) {
            Button { visFil = f } label: {
                Image(systemName: ikon).foregroundStyle(med ? Color.green : Color.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Åpne kvitteringen")
            Button {
                guard !f.lagtVed else { return }
                if valgt.contains(f.url) { valgt.remove(f.url) } else { valgt.insert(f.url) }
            } label: {
                Label(f.lagtVed ? "Lagt ved" : (med ? "Legges ved" : "Ikke med"), systemImage: med ? "paperclip" : "paperclip.badge.ellipsis")
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.borderless)
            .disabled(f.lagtVed || steg != nil || sendt)
        }
        .font(.subheadline.weight(.medium)).foregroundStyle(med ? Color.green : Color.secondary)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background((med ? Color.green : Color.secondary).opacity(0.14), in: Capsule()).fixedSize()
    }

    // MARK: Andel per linje

    private var vfLinjer: [Viderefakturering] { if case .utkast(_, _, let vf) = kilde.hva { return vf }; return [] }
    /// Linjene fra edge-funksjonen kommer i samme rekkefølge som viderefaktureringslinjene
    private func vfId(_ l: DokLinje) -> Int? {
        guard let i = linjer.firstIndex(where: { $0.id == l.id }), i < vfLinjer.count else { return nil }
        return vfLinjer[i].id
    }
    private func vfNetto(_ id: Int) -> Double? { vfLinjer.first { $0.id == id }?.netto }

    @ViewBuilder
    private func andelRad(id: Int, netto: Double) -> some View {
        let p = tolkBelop(prosent[id] ?? "") ?? 100
        HStack {
            Text("Fakturer")
            Spacer()
            TextField("", text: Binding(get: { prosent[id] ?? "100" }, set: { prosent[id] = $0; lagreAndel(etter: 1.2) }), prompt: Text("100"))
                .tastatur(.desimal).multilineTextAlignment(.trailing).monospacedDigit().frame(width: 64)
                .disabled(steg != nil || sendt)
            Text("%").foregroundStyle(.secondary)
            Menu {
                Button("Fakturer hele beløpet (100 %)") { prosent[id] = "100"; lagreAndel(etter: 0) }
                Button("Fakturer halvparten (50 %)") { prosent[id] = "50"; lagreAndel(etter: 0) }
            } label: {
                Image(systemName: "chevron.up.chevron.down").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Velg andel")
            .disabled(steg != nil || sendt)
        }
        if p < 100 {
            Text("\(kr(rund(netto * p / 100))) av \(kr(netto)) – resten tar foreningen selv")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func rund(_ x: Double) -> Double { (x * 100).rounded() / 100 }

    /// Leser beløpene som står på utkastet nå (andelen kan alt være endret i Fiken)
    private func lesAndeler() async {
        guard case .utkast(let u, _, let vf) = kilde.hva, let dto = try? await web.get("fakturautkast/\(utkastUuid ?? u.uuid)").v as? [String: Any],
              let vl = dto["varelinjer"] as? [[String: Any]] else { return }
        brutto = rund(vl.reduce(0) { $0 + (($1["belop"] as? NSNumber)?.doubleValue ?? 0) * (($1["antall"] as? NSNumber)?.doubleValue ?? 1) })
        for l in vl {
            guard let id = ((l["viderefakturering"] ?? l["viderefaktureringAvKjop"]) as? NSNumber)?.intValue,
                  let v = vf.first(where: { $0.id == id }) else { continue }
            let total = ((l["belop"] as? NSNumber)?.doubleValue ?? v.netto) * ((l["antall"] as? NSNumber)?.doubleValue ?? 1)
            utkastBelop[id] = total
            if v.netto > 0 {
                let p = (total / v.netto * 1000).rounded() / 10
                prosent[id] = p == p.rounded() ? String(Int(p)) : String(format: "%.1f", locale: Locale(identifier: "nb_NO"), p)
            }
        }
    }

    /// Autolagring: skriver beløpene inn på utkastet i Fiken (koblingen til viderefaktureringen beholdes)
    private func lagreAndel(etter sek: Double) {
        andelLagres?.cancel()
        andelLagres = Task {
            andelFeilet = false
            if sek > 0 { try? await Task.sleep(for: .seconds(sek)) }
            guard !Task.isCancelled, case .utkast(let u, _, let vf) = kilde.hva else { return }
            let uuid = utkastUuid ?? u.uuid
            // En andel som ikke er et tall fra 1 til 100, ble før hoppet over stille – fakturaen ble laget med det som
            // sto i Fiken fra før. Nå stopper den (andelFeilet) og sier hvorfor (feiljakt 13.12.2026).
            if prosent.values.contains(where: { s in
                guard !s.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
                guard let p = tolkBelop(s) else { return true }
                return p <= 0 || p > 100
            }) {
                andelFeilet = true
                feil = "Andelen må være et tall fra 1 til 100."
                return
            }
            do {
                guard var dto = try await web.get("fakturautkast/\(uuid)").v as? [String: Any],
                      var vl = dto["varelinjer"] as? [[String: Any]] else { throw FikenWeb.Feil(errorDescription: "Fant ikke utkastet i Fiken.") }
                var endret = false
                for i in vl.indices {
                    guard let id = ((vl[i]["viderefakturering"] ?? vl[i]["viderefaktureringAvKjop"]) as? NSNumber)?.intValue,
                          let v = vf.first(where: { $0.id == id }), let s = prosent[id],
                          let p = tolkBelop(s.trimmingCharacters(in: .whitespaces).isEmpty ? "100" : s), p > 0, p <= 100 else { continue }
                    let antall = (vl[i]["antall"] as? NSNumber)?.doubleValue ?? 1
                    let total = rund(v.netto * p / 100)
                    // Prosenten på skjermen har én desimal. Står linja alt på den andelen, røres den ikke: ellers ble en tredel
                    // (33,33 %) skrevet om til 33,3 % når Tor endret en helt annen linje (feiljakt 2026-12-22-ko-regnskap-42)
                    let naa = ((vl[i]["belop"] as? NSNumber)?.doubleValue ?? 0) * antall
                    if v.netto > 0, abs((naa / v.netto * 1000).rounded() / 10 - p) < 0.001 { continue }
                    if abs(((vl[i]["belop"] as? NSNumber)?.doubleValue ?? 0) * antall - total) < 0.005 { continue }
                    vl[i]["belop"] = rund(total / max(antall, 1))
                    vl[i]["totalBrutto"] = total
                    endret = true
                }
                guard endret else { return }
                dto["varelinjer"] = vl
                try await web.post("fakturautkast/\(uuid)", dto)
                if let ny = (try? await web.get("fakturautkast/\(uuid)"))?["uuid"].s { utkastUuid = ny }
                await lesAndeler()
                feil = nil
            } catch {
                andelFeilet = true
                feil = "Fikk ikke lagret andelen i Fiken: \(norskFeil(error))"
            }
        }
    }

    private var test: some View {
        Section {
            TextField("Din e-post", text: $testTil)
                .tastatur(.epost)
            Button(testSendt ? "Test sendt – send igjen" : "Send test til meg", systemImage: "paperplane") {
                Task { await sendTest() }
            }
            .disabled(testTil.isEmpty || steg != nil || web.innlogget != true)
        } header: {
            Text("Test")
        } footer: {
            Text(web.innlogget == true ? "Fikens forhåndsvisning som e-post til deg, med kvitteringene. Regnes ikke som sendt til kunden."
                                       : "Testen bruker Fiken-innloggingen. Logg inn i Superføring først.")
        }
    }

    private var knapper: some View {
        Section {
            if sendt {
                Label("Sendt", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.headline)
            } else {
                ListeKnapp(tittel: sendTittel, symbol: "paperplane.fill") { bekreft = true }
                    .disabled(!kanSende)
                if erUtkast {
                    ListeKnapp(tittel: "Bare opprett fakturaen (send senere)", symbol: "doc.badge.plus", fylt: false) {
                        Task { await opprettOgLeggVed() }
                    }
                    .disabled(laster || steg != nil)
                }
            }
        } footer: {
            if erUtkast {
                Text("Opprettet faktura kan bare **krediteres** – «Bare opprett» lar deg teste først.")
            }
        }
    }

    private var bekreftTekst: String {
        var s = "\(kr(brutto))"
        s += antallValgt > 0 ? " med \(medTall(antallValgt, "kvittering", "kvitteringer")) som vedlegg." : " uten nye vedlegg."
        if erUtkast { s += " Fakturaen opprettes og føres i regnskapet." }
        s += " Kan ikke angres – bare krediteres."
        return s
    }

    // MARK: Handlinger

    private func hent() async {
        laster = true
        defer { laster = false }
        do {
            let svar: J
            // Er fakturaen alt laget av utkastet, finnes ikke utkastet lenger: «Prøv igjen» i banneret henter fakturaen
            // (feiljakt 2026-12-22-ko-regnskap-7)
            let laget = fakturaId
            switch kilde.hva {
            case .utkast where laget != nil:
                svar = try await API.faktura("dokumentasjon", ["faktura_id": laget ?? 0])
            case .faktura(let id):
                fakturaId = id
                svar = try await API.faktura("dokumentasjon", ["faktura_id": id])
            case .utkast(let u, let kundeId, let vf):
                brutto = u.sum
                fakturatekst = u.tekst
                svar = try await API.faktura("dokumentasjon", [
                    "kunde_id": kundeId,
                    "kjop": vf.map { ["id": $0.handel, "tekst": $0.beskrivelse, "belop": $0.netto] as [String: Any] },
                ])
            }
            les(svar)
            // Andelene (Fiken) og dagene kjøpene gjelder (databasen) bygger ikke på hverandre: hentes samtidig (yt-regnskap-25)
            func andelene() async { if case .utkast = kilde.hva, laget == nil { await lesAndeler() } }
            async let andeler: Void = andelene()
            await lesGjelder()
            await andeler
        } catch {
            feil = norskFeil(error)
        }
    }

    /// Dagene kjøpene gjelder (fra bilagene), til kontrollen
    private func lesGjelder() async {
        let ider = linjer.compactMap(\.kjopId)
        guard !ider.isEmpty, let d = try? await API.rpc("regnskap_kurs_gjelder_for", ["p_kjop": ider]) else { return }
        for x in J(try? JSONSerialization.jsonObject(with: d)).a {
            if let id = x["kjop"].i, let fra = x["fra"].s {
                gjelder[id] = (fra, x["til"].s ?? fra, x["kilde"].s ?? "bilaget")
            } else if let id = x["kjop"].i, let ref = x["kurs_ref"].s,
                      let d = FakturaKontroll.kursdager(ref: ref, fakturatekst: fakturatekst) {
                // Bilaget nevner kurset uten dager («Pensjonskurs høst 2026» på hotellfakturaen, Tor 18.12.2026):
                // stemmer kursnavnet med fakturateksten, gjelder kostnaden kursdagene der
                gjelder[id] = (d.fra, d.til, x["kilde"].s ?? "«\(ref)» i bilaget")
            }
        }
    }

    private func les(_ svar: J) {
        let f = svar["faktura"]
        if f.finnes {
            fakturanr = f["nr"].i
            brutto = f["brutto"].d ?? brutto
            fakturatekst = f["tekst"].s ?? fakturatekst
            if f["sendt"].b { sendt = true; feil = "Fakturaen er alt sendt." }
        }
        kundeNavn = svar["kunde"]["navn"].s ?? kundeNavn
        orgnr = svar["kunde"]["orgnr"].s
        kundeEpost = svar["kunde"]["epost"].s ?? ""
        kontakter = svar["kunde"]["kontakter"].a.compactMap { k in k["epost"].s.map { (navn: k["navn"].s ?? "", epost: $0) } }
        tidligere = svar["tidligere"].a.map {
            Tidligere(nr: $0["nr"].s ?? "", dato: $0["dato"].s ?? "", metode: $0["metode"].s ?? "", status: $0["status"].s ?? "", betalt: $0["betalt"].b)
        }
        let forrigeValgt = Set(valgt)
        // Sendemåten foreslås bare første gang. Før ble den satt tilbake til «som forrige faktura» hver gang
        // dokumentasjonen ble lest på nytt – også midt i Send, etter at Tor hadde valgt og bekreftet en annen.
        let forsteLesing = linjer.isEmpty
        linjer = svar["linjer"].a.map { l in
            DokLinje(tekst: l["tekst"].s ?? "", belop: l["belop"].d ?? 0,
                     leverandor: l["kjop"]["leverandor"].s, kjopDato: l["kjop"]["dato"].s, kjopId: l["kjop"]["id"].i,
                     funnetKjop: l["kjop"].finnes, flereMulige: l["flere_mulige"].b,
                     vedlegg: l["vedlegg"].a.compactMap { v in
                         v["url"].s.map { DokLinje.Fil(url: $0, navn: v["navn"].s ?? "vedlegg", lagtVed: v["lagt_ved"].b, pentNavn: v["pent_navn"].s) }
                     })
        }
        // Første gang: alt valgt (som Tor gjorde i Fiken). Senere: behold hans valg.
        if forrigeValgt.isEmpty && erKursfaktura { valgt = Set(linjer.flatMap(\.vedlegg).filter { !$0.lagtVed }.map(\.url)) }
        if epost.isEmpty { epost = kundeEpost }
        // Samme måte som kunden fikk forrige faktura; uten org.nr. går EHF ikke
        if forsteLesing, let m = tidligere.first?.metode, m == "email" || m == "ehf" { metode = m }
        if orgnr?.isEmpty != false { metode = "email" }
    }

    /// Oppretter fakturaen fra utkastet hvis det ikke er gjort, og legger ved de valgte kvitteringene
    @discardableResult
    private func opprettOgLeggVed() async -> Bool {
        feil = nil
        do {
            if fakturaId == nil, case .utkast(let u, _, _) = kilde.hva {
                steg = "Oppretter fakturaen"
                // Andelen må være lagret i utkastet før fakturaen lages av det
                if andelLagres != nil { lagreAndel(etter: 0); await andelLagres?.value }
                // Ble ikke andelen lagret, stopper vi her: fakturaen ville blitt laget med hele beløpet
                if andelFeilet { steg = nil; return false }
                let svar = try await API.faktura("opprett_fra_utkast", ["utkast_id": u.id, "uuid": utkastUuid ?? u.uuid])
                fakturaId = svar["faktura_id"].i
                fakturanr = svar["fakturanr"].i
            }
            guard let id = fakturaId else { throw API.Feil(errorDescription: "Fiken ga ingen faktura tilbake.") }
            let filer = linjer.flatMap(\.vedlegg).filter { !$0.lagtVed && valgt.contains($0.url) }
            if !filer.isEmpty {
                steg = "Legger ved \(medTall(filer.count, "kvittering", "kvitteringer"))"
                try await API.faktura("legg_ved", ["faktura_id": id, "vedlegg": filer.map { ["url": $0.url, "navn": $0.navn] }], timeout: 120)
                // Hent på nytt, så det som er lagt ved vises som «Lagt ved» og ikke sendes opp to ganger
                let svar = try await API.faktura("dokumentasjon", ["faktura_id": id])
                les(svar)
            }
            steg = nil
            return true
        } catch {
            steg = nil
            if fakturaId == nil && FikenWeb.uklart(error) {
                uvisst = true
                feil = "Uvisst om fakturaen ble opprettet. Sjekk i Fiken før du prøver igjen."
            } else {
                feil = norskFeil(error)
            }
            return false
        }
    }

    private func sendAlt() async {
        guard await opprettOgLeggVed(), let id = fakturaId else { return }
        steg = metode == "ehf" ? "Sender EHF" : "Sender e-post"
        defer { steg = nil }
        // Tor 15.12.2026: notert før sendingen, så Sendingsvakt sier fra om appen lukkes eller krasjer midt i
        let vfIder = vfLinjer.map(\.id)
        _ = try? await API.rpc("regnskap_fakturasending_sett", ["p_faktura_id": id, "p_status": "opprettet",
                                                               "p_fakturanr": fakturanr.map { String($0) as Any } ?? NSNull(),
                                                               "p_kunde": kundeNavn, "p_metode": metode, "p_vf_ider": vfIder])
        do {
            var body: [String: Any] = ["faktura_id": id, "metode": metode, "vf_ider": vfIder]
            // Linjer uten kvittering blir hver sin sak «Kvittering ettersendes» (Tor 15.12.2026)
            // Bare kursfakturaer, og bare linjer med funnet kjøp – ellers kan saken aldri lukkes (feiljakt 2026-12-16)
            let utenKvittering: [[String: Any]] = (erKursfaktura ? linjer.filter { $0.vedlegg.isEmpty && $0.funnetKjop } : []).map { l in
                var x: [String: Any] = ["tekst": l.tekst, "belop": l.belop]
                if let k = l.kjopId { x["kjop_id"] = k }
                if let d = l.kjopDato { x["kjop_dato"] = d }
                if let v = l.leverandor { x["leverandor"] = v }
                return x
            }
            if !utenKvittering.isEmpty { body["uten_kvittering"] = utenKvittering }
            if metode == "email" {
                body["epost"] = epost
                body["navn"] = kundeNavn
                if !melding.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { body["melding"] = melding }
            }
            try await API.faktura("send", body, timeout: 60)
            sendt = true
            sendtTil()
            store.melding = "Faktura \(fakturanr.map(String.init) ?? "") sendt \(metode == "ehf" ? "som EHF" : "på e-post") til \(metode == "ehf" ? kundeNavn : epost)"
            ferdig()
            Task { await Sendingsvakt.delt.sjekk() }
            Task { await KvitteringSaker.delt.last() }
            try? await Task.sleep(for: .seconds(0.8))
            dismiss()
        } catch {
            if FikenWeb.uklart(error) {
                uvisst = true
                feil = "Uvisst om fakturaen ble sendt. Sjekk Utsendelser på fakturaen i Fiken før du prøver igjen."
            } else {
                feil = norskFeil(error)
                // Feiljakt 16.12.2026: sikker feil (ikke uvisst) skrives som «feil», ellers står raden som «opprettet»
                // og Sendingsvakt sier at appen ble lukket under sendingen. Har serveren alt skrevet «feil», er dette det samme.
                // Rå tekst fra Fiken («Fiken svarte 400: …», ofte engelsk) vises ikke i Sendingsvakt – bare koden
                var tekst = norskFeil(error).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
                if tekst.hasPrefix("Fiken svarte ") {
                    let kode = tekst.dropFirst("Fiken svarte ".count).prefix(3)
                    tekst = "Fiken avviste sendingen (feil \(kode))"
                }
                tekst = String(tekst.prefix(300))
                _ = try? await API.rpc("regnskap_fakturasending_sett", ["p_faktura_id": id, "p_status": "feil", "p_melding": tekst])
            }
        }
    }

    private func sendTest() async {
        guard await opprettOgLeggVed(), let nr = fakturanr else { return }
        steg = "Sender test til deg"
        defer { steg = nil }
        do {
            let sendSom = await FikenSendSom.epost(web)
            try await web.post("faktura/\(nr)?cmd=sendForhandsvisningAvForretningsdokument", [
                "tilNavn": "Tor Sparhell", "tilEpost": testTil, "medVedlegg": true, "slaSammenVedlegg": false,
                "sendSom": sendSom, "beskjed": "", "hvilkeVedlegg": [Int](), "sendOgsaaSms": false,
            ])
            UserDefaults.standard.set(testTil, forKey: "testEpost")
            testSendt.toggle()
        } catch {
            feil = norskFeil(error)
        }
    }

    private func lukk() {
        // Er fakturaen opprettet (men ikke sendt), må lista der Tor kom fra oppdateres
        if fakturaId != nil, case .utkast = kilde.hva { ferdig() }
        dismiss()
    }
}

// MARK: - Salg: fakturaer som er opprettet, men ikke sendt

@MainActor
final class UsendteFakturaer: ObservableObject {
    /// Delt, så merket på Salg-fanen og Salg-siden viser det samme (Tor 11.12.2026)
    static let delt = UsendteFakturaer()
    struct Rad: Identifiable { let id: Int; let nr: Int?; let dato: String; let kunde: String; let brutto: Double; let tekst: String
        var innhold: [Fakturautkastene.Innhold] = [] }
    @Published var rader: [Rad] = []

    func last() async {
        guard let svar = try? await API.faktura("usendte", [:], timeout: 30) else { return }
        rader = svar["fakturaer"].a.compactMap { f in
            f["id"].i.map {
                Rad(id: $0, nr: f["nr"].i, dato: f["dato"].s ?? "", kunde: f["kunde"].s ?? "", brutto: f["brutto"].d ?? 0, tekst: f["tekst"].s ?? "",
                    innhold: f["innhold"].a.compactMap { l in
                        let t = (l["tekst"].s ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        return t.isEmpty ? nil : Fakturautkastene.Innhold(tekst: t, antall: l["antall"].d ?? 1)
                    })
            }
        }
    }
}

/// Fakturautkastene i Fiken (Tor 10.12.2026): vises øverst i Salg og åpnes i samme side som Ny faktura
@MainActor
final class Fakturautkastene: ObservableObject {
    /// Delt med Salg-siden og merket på Salg-fanen (Tor 11.12.2026)
    static let delt = Fakturautkastene()
    struct Innhold: Equatable, Hashable { let tekst: String; let antall: Double }
    struct Rad: Identifiable, Equatable {
        let id: Int; let uuid: String; let kunde: String; let linjer: Int; let sum: Double; let tekst: String
        /// Hva som faktureres (varelinjene), til brikkene på raden i Salg (Tor 14.12.2026)
        var innhold: [Innhold] = []
    }
    @Published var rader: [Rad] = []

    func last() async {
        guard let svar = try? await API.faktura("utkast_liste", [:], timeout: 30) else { return }
        rader = svar["utkast"].a.compactMap { u in
            guard let id = u["id"].i, let uuid = u["uuid"].s else { return nil }
            let innhold = u["innhold"].a.compactMap { l -> Innhold? in
                let t = (l["tekst"].s ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return t.isEmpty ? nil : Innhold(tekst: t, antall: l["antall"].d ?? 1)
            }
            return Rad(id: id, uuid: uuid, kunde: u["kunde"].s ?? "", linjer: u["linjer"].i ?? 0, sum: u["sum"].d ?? 0, tekst: u["tekst"].s ?? "", innhold: innhold)
        }.sorted { $0.kunde.localizedCompare($1.kunde) == .orderedAscending }
    }

    /// Kort kundenavn i lista (Tor 11.12.2026: «Lokomotivpersonalets For…» på alle radene var uleselig)
    static func kortNavn(_ navn: String) -> String {
        if navn.localizedCaseInsensitiveContains("Lokomotivførerforbund") { return "Forbundet" }
        for p in ["Lokomotivpersonalets Forening ", "Lokpers Forening "] {
            if navn.range(of: p, options: [.caseInsensitive, .anchored]) != nil {
                let rest = String(navn.dropFirst(p.count))
                if !rest.isEmpty { return rest }
            }
        }
        return navn
    }

    /// Overskrift for en gruppe utkast: første del av fakturateksten («Profilprodukter fra …» → «Profilprodukter»)
    static func gruppeTittel(_ tekst: String) -> String {
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "Andre fakturautkast" }
        if let r = t.range(of: " fra ") { return String(t[..<r.lowerBound]) }
        return t.trimmingCharacters(in: CharacterSet(charactersIn: "."))
    }

    func hent(_ r: Rad) async throws -> FakturaMal {
        FakturaMal(utkast: try await API.faktura("utkast_hent", ["utkast_id": r.id, "uuid": r.uuid]))
    }
}


// MARK: - Kontroll før sending (Tor 12.12.2026)
// Leser datoer i fakturateksten («Listekurs 14.–15. oktober 2026»), i filnavnene («Bompenger 7-8 okt», «2026-10-15 Rema …»),
// i linjetekstene («Listekurs 8okt») og kjøpsdatoene, og sier fra når noe hører til andre dager enn kurset.
// Hotell faktureres ofte uker etter kurset, så kjøpsdatoen til hotellinjer sjekkes ikke (filnavn og tekst gjør det).
enum FakturaKontroll {
    private static let mnd = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "mai": 5, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "okt": 10, "nov": 11, "des": 12]
    private static let mndNavn = ["", "jan.", "feb.", "mars", "april", "mai", "juni", "juli", "aug.", "sep.", "okt.", "nov.", "des."]
    private static let iso = try! NSRegularExpression(pattern: "(20\\d\\d)-(\\d\\d)-(\\d\\d)")
    private static let tekstDato = try! NSRegularExpression(
        pattern: "(?<![\\d-])(\\d{1,2})\\.?\\s*(?:[–-]\\s*(\\d{1,2})\\.?)?\\s*(jan(?:uar)?|feb(?:ruar)?|mars?|apr(?:il)?|mai|juni?|juli?|aug(?:ust)?|sep(?:tember)?|okt(?:ober)?|nov(?:ember)?|des(?:ember)?)\\.?(?![a-zæøå])",
        options: [.caseInsensitive])

    /// Dag som tall (måned * 100 + dag), uten år
    static func datoer(_ tekst: String) -> [Int] {
        datoLas.lock()
        if let d = datoHusk[tekst] { datoLas.unlock(); return d }
        datoLas.unlock()
        let d = finnDatoer(tekst)
        datoLas.lock()
        if datoHusk.count > 300 { datoHusk.removeAll() }
        datoHusk[tekst] = d
        datoLas.unlock()
        return d
    }
    /// Datoene i en tekst huskes (yt-regnskap-18): fakturateksten ble tolket på nytt for hver linje i hver tegning
    private static let datoLas = NSLock()
    nonisolated(unsafe) private static var datoHusk: [String: [Int]] = [:]

    private static func finnDatoer(_ tekst: String) -> [Int] {
        let ns = tekst as NSString
        var ut: [Int] = []
        for m in iso.matches(in: tekst, range: NSRange(location: 0, length: ns.length)) {
            if let mm = Int(ns.substring(with: m.range(at: 2))), let dd = Int(ns.substring(with: m.range(at: 3))),
               (1...12).contains(mm), (1...31).contains(dd) { ut.append(mm * 100 + dd) }   // «2026-45-12» krasjet oppslaget i månedsnavnene
        }
        let utenIso = iso.stringByReplacingMatches(in: tekst, range: NSRange(location: 0, length: ns.length), withTemplate: " ")
        let ns2 = utenIso as NSString
        for m in tekstDato.matches(in: utenIso, range: NSRange(location: 0, length: ns2.length)) {
            guard let fra = Int(ns2.substring(with: m.range(at: 1))),
                  let mm = mnd[String(ns2.substring(with: m.range(at: 3)).lowercased().prefix(3))] else { continue }
            let til = m.range(at: 2).location != NSNotFound ? Int(ns2.substring(with: m.range(at: 2))) ?? fra : fra
            guard (1...31).contains(fra), (fra...31).contains(til) else { continue }
            for d in fra...til { ut.append(mm * 100 + d) }
        }
        return Array(Set(ut)).sorted()
    }

    /// «Pensjonskurs høst 2026» i bilaget + «Pensjonskurs 12. november 2026» i fakturateksten → kursdagene som ISO-datoer.
    /// nil når kursnavnet ikke står i fakturateksten, eller år eller halvår ikke stemmer.
    static func kursdager(ref: String, fakturatekst: String) -> (fra: String, til: String)? {
        let r = ref.lowercased(), t = fakturatekst.lowercased()
        guard let kursord = r.split(separator: " ").first.map(String.init), kursord.hasSuffix("kurs"), t.contains(kursord) else { return nil }
        let dager = datoer(fakturatekst)
        guard let a = dager.min(), let b = dager.max() else { return nil }
        let aarITekst = t.treff(#"20\d\d"#).map { String(t[$0]) }
        let aarIRef = r.treff(#"20\d\d"#).map { String(r[$0]) }
        if let x = aarIRef, let y = aarITekst, x != y { return nil }
        if r.contains("høst"), a / 100 < 7 { return nil }
        if r.contains("vår"), a / 100 > 6 { return nil }
        guard let aar = aarITekst ?? aarIRef else { return nil }
        func iso(_ k: Int) -> String { String(format: "%@-%02d-%02d", aar, k / 100, k % 100) }
        return (iso(a), iso(b))
    }

    /// Hotellet faktureres ofte etter oppholdet (Tor 18.12.2026: «Stay og Fees» 23.11 for kurset 12.11)
    static func erHotell(_ tekst: String) -> Bool { Kurs.kategori(tekst: tekst, leverandor: "") == .hotell }

    /// «fiken-bilag-2026-12-17-1797506740419.jpg», «17.12.2026-12:25», «Skjermbilde 2026-12-15 kl. 12.55.38.png»,
    /// «IMG_20261217_…», «Resized_20261215_…»: datoen er opplastingen eller bildet, ikke kjøpet
    static func erOpplastingsnavn(_ f: String) -> Bool {
        let l = f.lowercased()
        if l.hasPrefix("fiken-bilag-") || l.hasPrefix("skjermbilde") || l.hasPrefix("screenshot") || l.hasPrefix("img_")
            || l.hasPrefix("img-") || l.hasPrefix("resized_") { return true }
        return f.treffer(#"^\d{1,2}\.\d{1,2}\.\d{4}-\d{2}:\d{2}"#)
            || f.treffer(#"^\d{8}[_-]?\d{6}"#)
    }

    private static func ordinal(_ k: Int) -> Int { (k / 100) * 31 + k % 100 }
    static func vis(_ d: [Int]) -> String {
        guard let a = d.min(), let b = d.max() else { return "" }
        if a == b { return "\(a % 100). \(mndNavn[a / 100])" }
        if a / 100 == b / 100 { return "\(a % 100).–\(b % 100). \(mndNavn[a / 100])" }
        return "\(a % 100). \(mndNavn[a / 100])–\(b % 100). \(mndNavn[b / 100])"
    }

    /// ISO-datoer → dager som tall (måned * 100 + dag)
    static func spenn(_ fra: String, _ til: String) -> [Int] {
        guard let a = datoer(fra).first, let b = datoer(til).first else { return [] }
        if a / 100 == b / 100 { return Array(a...max(a, b)) }
        return [a, b]
    }

    static func problemer(tekst: String, linjer: [(tekst: String, kjopDato: String?, filer: [String], gjelder: (fra: String, til: String, kilde: String)?)]) -> [String] {
        let kurs = datoer(tekst)
        var ut: [String] = []
        if kurs.isEmpty {
            // Uten kursdatoer i teksten: sjekk bare at kjøpene ikke spenner over mer enn ett kurs
            let alle = linjer.filter { !erHotell($0.tekst) }.compactMap { $0.kjopDato.flatMap { datoer($0).first } }
            if let a = alle.min(), let b = alle.max(), ordinal(b) - ordinal(a) > 4 {
                ut.append("Fakturateksten har ingen kursdatoer, og kjøpene er fra \(vis([a, b])). Er det mer enn ett kurs?")
            }
            return ut
        }
        let lo = ordinal(kurs.min()!), hi = ordinal(kurs.max()!), kursTekst = vis(kurs)
        // Også over nyttår: 31. desember er dagen før 1. januar (feiljakt 2026-12-22-ko-regnskap-43)
        func utenfor(_ d: [Int], slingring: Int) -> Bool {
            d.contains { k in ![-372, 0, 372].contains { ordinal(k) + $0 >= lo - slingring && ordinal(k) + $0 <= hi + slingring } }
        }
        for l in linjer {
            let navn = l.tekst.isEmpty ? "Linja" : "«\(l.tekst)»"
            let iTekst = datoer(l.tekst)
            // Dagene bilaget selv sier (hotellets opphold, «Listekurs 7-8 oktober») går foran alt annet
            if let g = l.gjelder, case let d = spenn(g.fra, g.til), !d.isEmpty {
                if !d.contains(where: { !utenfor([$0], slingring: 1) }) {
                    ut.append("\(navn) gjelder \(vis(d)) (fra \(g.kilde)).")
                }
                continue
            }
            if utenfor(iTekst, slingring: 1) {
                ut.append("\(navn) gjelder \(vis(iTekst)), ikke kursdagene \(kursTekst).")
            } else if !erHotell(l.tekst), let k = l.kjopDato, let d = datoer(k).first, utenfor([d], slingring: 3) {
                ut.append("Kjøpet bak \(navn) er fra \(vis([d])), kurset var \(kursTekst).")
            }
            // Filnavn som bare sier når bilaget ble lastet opp eller tatt bilde av, sier ingenting om når kjøpet skjedde
            // (Tor 18.12.2026: «fiken-bilag-2026-12-17-….jpg» stoppet Banh Mi-kvitteringen fra 12.11 igjen)
            for f in l.filer where !erOpplastingsnavn(f) {
                let iFil = datoer(f)
                if utenfor(iFil, slingring: 1) { ut.append("Kvitteringen «\(f)» gjelder \(vis(iFil)), ikke \(kursTekst).") }
            }
        }
        // «sep.» på slutten av en setning ga «sep..» (Tor 13.12.2026)
        return ut.map { $0.replacingOccurrences(of: "..", with: ".") }
    }
}
