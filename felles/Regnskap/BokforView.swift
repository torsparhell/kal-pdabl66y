import SwiftUI
import CryptoKit
import Felles

/// Hvor bilaget kommer fra
enum Kilde: Hashable {
    case fiken(Bilag)
    case epost(Epost, EpostVedlegg)
    /// Fil appen alt har (Brev: fakturaen i e-posten, registrert i FilHenter). kontekst = avsender, emne, e-posttekst
    case fil(id: String, navn: String, kontekst: String)

    var navn: String {
        switch self {
        case .fiken(let b): b.tittel
        case .epost(_, let v): v.filnavn ?? "Vedlegg"
        case .fil(_, let n, _): n
        }
    }
    /// Alt vi vet om bilaget før filen er lest
    var kjentTekst: String {
        switch self {
        case .fiken(let b): [b.navn, b.beskrivelse, b.filnavn].compactMap { $0 }.joined(separator: "\n")
        case .epost(let e, let v): [e.fra_navn, e.fra, e.emne, e.utdrag, v.filnavn, v.tekst].compactMap { $0 }.joined(separator: "\n")
        case .fil(_, let n, let k): k + "\n" + n
        }
    }
    var bilagId: Int? {
        switch self {
        case .fiken(let b): return b.document_id
        case .epost, .fil: return nil
        }
    }
    var vedleggId: Int? {
        switch self {
        case .fiken, .fil: return nil
        case .epost(_, let v): return v.id
        }
    }
    var lokalId: String? {
        if case .fil(let id, _, _) = self { return id }
        return nil
    }
}

/// Regning som føres fra Brev («Betal i Fiken», Tor 7.12.2026). Samme føringsside som i Regnskap, med
/// all læringen (leverandør, konto, tittel, beløp, forfall, KID), men alltid som ubetalt regning med forfall.
struct BrevRegning {
    let messageId: String?
    let emne: String
    /// Ferdig registrert: kjøpet i Fiken og raden i regnskap_regninger. Brev åpner da Fikens side for å betale.
    /// `gjenstaar`: det som ikke gikk etter at kjøpet var registrert (nil = alt i orden). Brev viser det i banneret over Fikens side.
    var ferdig: (_ kjopId: Int?, _ regningId: String?, _ gjenstaar: BrevEtterarbeid?) -> Void
    /// «Fortsett i Regnskap»: tar med det som er fylt ut. Svarer med en feiltekst hvis det ikke gikk. nil = ikke tilbudt.
    var fortsett: ((Forhandsutfylling) async -> String?)? = nil
}

/// Noe som ikke gikk etter at regningen var registrert fra Brev: PDF-en, «Å betale» eller viderefaktureringen (feiljakt 25.12.2026:
/// meldingene ble aldri vist i Brev, så et kjøp kunne bli stående uten bilag)
struct BrevEtterarbeid {
    let melding: String
    /// «Prøv igjen» gjør bare det som feilet på nytt. nil = Tor må gjøre det selv.
    var provIgjen: (@MainActor () async -> (regningId: String?, gjenstaar: BrevEtterarbeid?))? = nil
    /// Finnes det noe appen kan prøve på nytt? Usant når alt som feilet er uvisst, eller Fiken ikke ga nummeret på kjøpet: da må
    /// Tor sjekke i Fiken selv, og banneret skal ikke ha en «Prøv igjen» som bare tar bort beskjeden (kontroll 26.12.2026)
    var kanProvesIgjen: Bool { provIgjen != nil }
}

/// Det som er fylt ut på føringssiden – sendes fra Brev til Regnskap («Fortsett i Regnskap»), regnskap://bokfor?d=…
struct Forhandsutfylling: Codable, Hashable {
    var filnavn: String
    var leverandor: Int?
    var konto: String?
    var mva: String?
    var belop: Double?
    var dato: String?
    var forfall: String?
    var kid: String?
    var fakturanr: String?
    var tekst: String?

    var url: URL? {
        guard let d = try? JSONEncoder().encode(self) else { return nil }
        let b = d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return URL(string: "regnskap://bokfor?d=" + b)
    }
    init(filnavn: String) { self.filnavn = filnavn }
    init?(url: URL) {
        guard url.scheme == "regnskap", url.host == "bokfor",
              var b = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "d" })?.value
        else { return nil }
        b = b.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b), let u = try? JSONDecoder().decode(Forhandsutfylling.self, from: d) else { return nil }
        self = u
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
    /// Fra Brev: ubetalt regning, «Registrer og legg til utbetaling» og «Fortsett i Regnskap»
    var brev: BrevRegning? = nil
    /// Fra Brev til Regnskap: det Tor alt hadde fylt ut (legges over appens eget forslag)
    var forhand: Forhandsutfylling? = nil
    @EnvironmentObject var store: Store
    @EnvironmentObject var web: FikenWeb
    #if REGNSKAP
    @EnvironmentObject var sm: SuperforingModell
    @EnvironmentObject var kb: KlareBilagModell
    @EnvironmentObject var disk: GoogleDisk
    #endif
    @Environment(\.dismiss) var lukk

    @State private var forslag: Forslag?
    /// Kontonumrene som står på fakturaen, til sjekken mot leverandøren i Fiken
    @State private var fakturaKontoer: [(nr: String, merket: Bool)] = []
    @State private var leser = true
    /// Det appen selv fylte ut da bilaget ble lest. Bare felt Tor har endret fra dette autolagres, så en ny lesing
    /// av bilaget ikke overstyres av den forrige (feiljakt 2026-12-12-gk-felles-13).
    @State private var appForslag: Forhandsutfylling?
    @State private var leverandor: Kontakt?
    @State private var dato = Date()
    @State private var forfall = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
    @State private var fakturanr = ""
    @State private var kid = ""
    @State private var tekst = ""
    @State private var konto: Konto?
    @State private var mva = MVA.NONE
    @State private var belop = ""
    @State private var bekreft = false
    @State private var sender = false
    @State private var feil: String?
    @State private var vfPa = false
    @State private var vfKunde: Kontakt?
    /// Betalt (føres fra banklinja) eller ikke betalt ennå (regning med forfall). I Brev alltid ubetalt.
    #if REGNSKAP
    @State private var betaltModus = true
    @State private var leterLinjer = true
    #else
    @State private var betaltModus = false
    @State private var leterLinjer = false
    #endif
    @State private var kandidater: [Kandidat] = []
    /// Fakturaen er i utenlandsk valuta («EUR»): beløpet er i den, og banklinja finnes på valutabeløpet i bankteksten
    @State private var valuta: String?
    /// Kreditnota: Bokfør er sperret til Tor har valgt å føre den som en regning (feiljakt 25.12.2026)
    @State private var kreditnotaSperre = false
    /// Utenlandsk konto på fakturaen, til sjekken mot leverandøren i Fiken
    @State private var fakturaIBAN: String?
    /// Beløpet slik det vises: i kroner, eller i fakturaens valuta («124,10 EUR»)
    private var belopVis: String {
        guard let v = valuta, let b = tolkBelop(belop) else { return kr(tolkBelop(belop)) }
        return "\(belopTekst(b)) \(v)"
    }
    @State private var fortsetter = false
    /// Fiken svarte ikke (tidsavbrudd/brutt): kjøpet kan være ført. Ingen nye forsøk før det er sjekket (feiljakt gj-b33-04)
    @State private var uvisst = false
    /// Kjøpet dobbeltsjekken stoppet på, når det bare er nummeret som er likt – og meldingen, så knappen aldri står under en annen feil
    @State private var likevelKjop: (id: Int, melding: String)?
    @State private var startet = false
    /// Bilaget er lest og feltene fylt ut
    @State private var lest = false
    #if REGNSKAP
    /// «Betalt»/«Betales fra nettbanken» er valgt – av Tor eller av det første fullførte søket. Et nytt søk bytter det ikke.
    @State private var modusValgt = false
    /// Søket etter banklinja feilet: Prøv igjen søker på nytt, og fører ingenting
    @State private var leteFeil = false
    #endif
    /// Regningen er registrert i Regnskap: Fikens side for kjøpet åpnes, så Tor kan legge den til utbetaling (som i Brev)
    @State private var betalSide: BetalKjop?

    #if REGNSKAP
    /// Beløpet i bilaget med grønn ramme og hake (samme visning som på søknaden, Tor 9.12.2026: «feil sum […] grønn boks og hake»)
    @State private var visBelop = false
    @State private var belopLesninger: [Int: BelopLesing] = [:]
    @State private var belopValg: [Int: BelopValg] = [:]
    #endif

    /// Meldingen og omlastingen venter til Fiken-siden er lukket. Satt mens arket var oppe, viste rot-varselet seg over arket,
    /// SwiftUI lukket arket (hvitt blink) og onDismiss lukket føringssiden (Tor 7.12.2026: frikjøpet til CN «lukket seg selv»)
    @State private var ventendeMelding: String?
    /// Den ventende meldingen er noe Tor må gjøre noe med (banner), ikke en kvittering (gjennomgang 21.12.2026)
    @State private var ventendeErFeil = false

    struct BetalKjop: Identifiable { let id: Int; var regning: String? }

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
        // Faktura i utenlandsk valuta føres ikke herfra: beløpet ville blitt ført som kroner (gjennomgang 12.12.2026)
        guard !betaltModus, !uvisst, valuta == nil, !kreditnotaSperre else { return false }
        return klarSkjema
    }
    private var klarSkjema: Bool {
        leverandor != nil && konto != nil && (tolkBelop(belop) ?? 0) != 0
    }

    /// Maskinlagde filnavn («receipt_7d64b2c2-…pdf») vises som leverandør og dato (Tor 11.12.2026)
    #if REGNSKAP
    @ObservedObject private var bilagInfo = BilagInfoLager.delt
    private var bilagVis: BilagVis? {
        switch kilde {
        case .fiken(let b): BilagVis.fra(b, lager: bilagInfo)
        case .epost(let e, let v): BilagVis.fra(epost: e, vedlegg: v, lager: bilagInfo)
        case .fil: nil
        }
    }
    #endif

    private var lesbartNavn: String {
        VedleggNavn.lesbart(kilde.navn, pent: nil, leverandor: leverandor?.navn ?? forslag?.leverandornavn, dato: nil)
    }

    var body: some View {
        bodyLag1
    }

    // body er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyKjerne: some View {
        Form {
            bodyDel1
            bodyDel2
            bodyDel3
            bodyDel4
        }
    }

    @ViewBuilder private var bodyDel1: some View {
        #if REGNSKAP
        // Felles bilagshode (Tor 13.12.2026): navnet, datoene som brikker, hva Claude fant og hvor det kom fra.
        // Navn og dato rettes med et trykk og gjelder overalt. Brev har ikke dette (bare Regnskap).
        if let vis = bilagVis {
            BilagHode(b: vis) { ny in dato = ny }
        }
        #endif
        Section {
            #if REGNSKAP
            // Vedlegget åpnes med grønn ramme rundt beløpet, hake og Endre – som på søknaden (Tor 9.12.2026)
            if belopFil != nil {
                Button { visBelop = true } label: { belopSjekkRad }
                    .tint(.primary)
            } else {
                NavigationLink {
                    // Samme bilagsvisning som resten av Regnskap og Brev (lesbar EHF og «Del»), 13.12.2026
                    FilVisning(bilag: kilde.bilagId, vedlegg: kilde.vedleggId, navn: lesbartNavn, lokal: kilde.lokalId)
                } label: {
                    Label(lesbartNavn, systemImage: "doc.text.magnifyingglass")
                }
            }
            #else
            NavigationLink {
                FilVisning(bilag: kilde.bilagId, vedlegg: kilde.vedleggId, navn: lesbartNavn, lokal: kilde.lokalId)
            } label: {
                Label(lesbartNavn, systemImage: "doc.text.magnifyingglass")
            }
            #endif
            if leser {
                HStack { ProgressView(); Text("Leser bilaget").foregroundStyle(.secondary) }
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
            if forslag?.kreditnota == true {
                Label("Kreditnota: penger tilbake, ikke en regning å betale", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

    }

    @ViewBuilder private var bodyDel2: some View {
        // Betaling (Tor 7.12.2026, skisse A+B): to valg som hver sier hva appen fant.
        // Linja funnet → øverste valg grønt. Ikke betalt → stegene for hva som skjer videre.
        #if REGNSKAP
        Section {
            BetalingsValg(valgt: betaltModus, tittel: "Betalt – kobles til banklinje",
                          ikon: "building.columns", farge: linjeFarge) {
                modusValgt = true
                withAnimation(.spring) { betaltModus = true }
            } status: { banklinjeStatus }
            if betaltModus {
                ForEach(kandidater) { k in
                    NavigationLink {
                        BanklinjeView(linje: k.linje, bankkonto: k.konto, forvalgtBilag: kilde.bilagId, kursTekst: kursTekst)
                    } label: {
                        KandidatRad(kandidat: k)
                    }
                }
            }
            BetalingsValg(valgt: !betaltModus, tittel: "Betales fra nettbanken",
                          ikon: "arrow.up.forward.square", farge: .blue) {
                modusValgt = true
                withAnimation(.spring) { betaltModus = false }
            } status: { nettbankStatus }
        } header: {
            Text("Hvordan betales den?")
        } footer: {
            if betaltModus && !kandidater.isEmpty {
                Text("Trykk på banklinja: den føres på banklinjesiden, som i Superføring, med dette bilaget valgt.")
            }
        }
        #else
        Section {
            BetalingsValg(valgt: true, tittel: "Betales fra nettbanken", ikon: "arrow.up.forward.square", farge: .blue) {
            } status: { nettbankStatus }
        } header: {
            Text("Betaling")
        }
        #endif

    }

    @ViewBuilder private var bodyDel3: some View {
        if !betaltModus {
        // Utfylt fra en lenke (regnskap://bokfor – Brev eller en annen app): si det tydelig, så Tor sjekker feltene før
        // han registrerer (gjennomgang 21.12.2026, gk-regnskap-1-15)
        if forhand != nil {
            Section {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Fylt ut fra en lenke").fontWeight(.semibold)
                        Text("Sjekk beløp, konto, forfall og KID.")
                    }
                } icon: { Image(systemName: "link").foregroundStyle(.orange) }
                .font(.footnote)
            }
        }
        Section("Leverandør") {
            NavigationLink {
                KontaktVelger(tittel: "Leverandør", kontakter: store.leverandorer, valgt: leverandorValg, leverandor: true)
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
            DatePicker("Forfall", selection: $forfall, displayedComponents: .date)
            TextField("Fakturanummer", text: $fakturanr)
            TextField("KID", text: $kid).tastatur(.tall)
            // Byttet kontonummer er den vanligste fakturasvindelen (fe-regnskap-12)
            if let a = Tolker.kontonummerAdvarsel(fakturaKontoer, iFiken: leverandor?.kontonr,
                                                  egne: Set(store.data.bank.compactMap { $0.kontonr?.filter(\.isNumber) }), iban: fakturaIBAN) {
                Label(a, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        // Samme mønster som Banklinje-siden (0.15): type-overskrift, merket beskrivelse, konto med kontoklasse
        Section {
            BeskrivelseFelt(tekst: $tekst)
            NavigationLink {
                KontoVelger(kontoer: store.kostnadskontoer.isEmpty ? store.data.kontoer : store.kostnadskontoer, valgt: $konto,
                            nokler: Store.laeringsnokler(orgnr: leverandor?.orgnr, navn: leverandor?.navn, tekster: [tekst]),
                            tittelord: Set(Store.ordnokler(tekst)))
            } label: {
                KontoFelt(konto: konto, hvorfor: nil)
            }
            KontoAdvarsel(konto: konto, inntekt: false)
            Picker("MVA", selection: $mva) {
                ForEach(MVA.allCases) { Text($0.navn).tag($0) }
            }
            .tint(Color.accentColor)
            LabeledContent("Beløp inkl. mva") {
                TextField("", text: $belop, prompt: Text("0,00"))
                    .tastatur(.desimal)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .foregroundStyle(.tint)
            }
        } header: {
            ForingsHode(inntekt: false)
        }

        // Posteringen (uten mva – med mva fordeler Fiken beløpet på inngående mva, så vi viser ikke en tabell som ikke stemmer)
        if let konto, let b = tolkBelop(belop), b != 0, [.NONE, .EXEMPT, .OUTSIDE].contains(mva) {
            let motKode = "2400"
            let motNavn = "Leverandørgjeld"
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

    }

    @ViewBuilder private var bodyDel4: some View {
        if let v = valuta, !betaltModus {
            Section {
                Text("Fakturaen ser ut til å være i \(v). Beløpet må stå i kroner før den kan føres.").foregroundStyle(.orange)
                Button("Beløpet over er i kroner") { valuta = nil }
            }
        }
        if kreditnotaSperre, !betaltModus {
            Section {
                Text("Bilaget er en kreditnota. Føres den her, blir den en regning du skal betale.").foregroundStyle(.orange)
                Button("Før den som en regning likevel") { kreditnotaSperre = false }
            }
        }

        if let brev {
            Section {
                Button {
                    bekreft = true
                } label: {
                    HStack {
                        if sender { ProgressView().tint(.white) }
                        Text(sender ? "Registrerer i Fiken" : "Registrer og legg til utbetaling").fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!klar || sender || fortsetter)
                if brev.fortsett != nil {
                    Button {
                        Task { await fortsettIRegnskap() }
                    } label: {
                        HStack {
                            if fortsetter { ProgressView() }
                            KnappEtikett(tekst: fortsetter ? "Åpner Regnskap" : "Fortsett i Regnskap", symbol: "arrow.up.forward.app", fyll: true)
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(sender || fortsetter)
                }
            } footer: {
                Text(!klar && !leser && !mangler.isEmpty ? "Mangler: " + mangler.joined(separator: ", ") + "."
                     : brev.fortsett != nil ? "«Fortsett i Regnskap» tar med det du har fylt ut." : "")
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
    }

    private var bodyLag1: some View {
        bodyKjerne
        .scrollDismissesKeyboard(.interactively)
        // Feltene låses mens bilaget leses, så forslaget ikke skriver over det Tor alt har rettet (feiljakt gj-b33-03)
        .disabled(leser)
        .onAppear {
            guard !startet else { return }
            startet = true
            vfPa = kursTekst != nil
            vfKunde = viderefakturerTil ?? store.kunder.first { $0.navn.localizedCaseInsensitiveContains("lokomotivførerforbund") }
        }
        .navigationTitle(brev != nil ? "Betal i Fiken" : "Kjøp")
        .tittelInline()
        // Feil som banner øverst med Prøv igjen, lagret i app_feil (Tor 13.12.2026, gjennomgang 21.12.2026).
        // Uvisst om kjøpet ble ført: Prøv igjen fører ikke på nytt før Tor har sjekket Fiken.
        .feilBanner($feil, sted: brev != nil ? "brev-betal" : "foring", ekstra: registrerLikevel) { provIgjen() }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    bekreft = true
                } label: {
                    if sender { ProgressView() } else { Label(brev != nil ? "Registrer" : "Bokfør", systemImage: "checkmark") }
                }
                .disabled(!klar || sender)
            }
        }
        .sheet(item: $betalSide, onDismiss: {
            if let m = ventendeMelding {
                if ventendeErFeil { store.feil = m } else { store.melding = m }
                ventendeMelding = nil
                ventendeErFeil = false
            }
            Task { await store.last() }
            lukk()
        }) { k in
            NavigationStack {
                FikenBetalingsside(kjopId: k.id, regningId: k.regning, registrertNa: true, app: "regnskap") {}
            }
        }
        #if REGNSKAP
        .sheet(isPresented: $visBelop, onDismiss: { brukSjekketBelop() }) {
            if let f = belopFil {
                NavigationStack {
                    BelopVisning(filer: [f], indeks: 0, tittel: { _ in "Beløpet i bilaget" },
                                 forventet: { _ in tolkBelop(belop).map { Int(($0 * 100).rounded()) } },
                                 lesninger: $belopLesninger, valg: $belopValg, fraFiken: kilde.bilagId != nil) { _, _ in }
                }
                // Mac: uten fast størrelse ble arket tomt (Tor 13.12.2026, skjermbilde)
                .arkStorrelse()
            }
        }
        .onChange(of: belopValg) { _, v in BelopFinner.lagre(v, soknad: autolagringId) }
        #endif
        .confirmationDialog(brev != nil ? "Registrere regningen i Fiken?" : "Bokføre i Fiken?", isPresented: $bekreft, titleVisibility: .visible) {
            Button("\(brev != nil ? "Registrer" : "Bokfør") \(belopVis)") { Task { await bokfor() } }
            Button("Avbryt", role: .cancel) {}
        } message: {
            Text(oppsummering)
        }
        .task {
            // Går på nytt hver gang Tor kommer tilbake fra leverandør- eller kontovelgeren. Bilaget leses og fylles inn bare
            // første gang: fra en lenke eller «Før som utlegg» ble valget hans ellers skrevet over (feiljakt 2026-12-22-ko-regnskap-33)
            if !lest {
                await les()
                if Task.isCancelled { return }   // Tor byttet fane midt i lesingen: les på nytt når han er tilbake
                lest = true
                #if REGNSKAP
                belopValg = BelopFinner.valg(soknad: autolagringId)
                if let o = sjekketOre { belop = belopTekst(Double(o) / 100) }
                #endif
            }
            #if REGNSKAP
            await finnLinjer()
            #endif
        }
        .onChange(of: utfylling) { _, u in autolagre(u) }
    }

    /// Leverandør valgt for hånd: bruk det den pleier. Bare når Tor velger i lista – før slo dette til også når appen fylte ut
    /// siden, og byttet 6864 på et kurs (og kontoen Tor alt hadde valgt) med leverandørens vanlige konto
    /// (feiljakt 2026-12-22-ko-regnskap-33)
    private var leverandorValg: Binding<Kontakt?> {
        Binding(get: { leverandor }, set: { ny in
            guard ny?.id != leverandor?.id else { return }
            leverandor = ny
            guard let ny, let m = store.data.monstre.first(where: { $0.kontakt_id == ny.id }) else { return }
            if let v = MVA(rawValue: m.mva ?? "") { mva = v }
            if tekst.isEmpty { tekst = m.siste_tekst ?? "" }
            #if REGNSKAP
            if kursTekst != nil { return }   // på et kurs er kontoen 6864, uansett leverandør
            #endif
            if let k = store.konto(m.konto) { konto = k }
        })
    }


    #if REGNSKAP
    /// Hva appen fant da den lette etter banklinja
    @ViewBuilder private var banklinjeStatus: some View {
        if leterLinjer {
            HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Leter etter banklinja") }
                .font(.footnote).foregroundStyle(.secondary)
        } else if web.innlogget != true {
            Label("Logg inn i Fiken for å lete etter banklinja", systemImage: "person.crop.circle.badge.exclamationmark")
                .font(.footnote).foregroundStyle(.orange)
        } else if kandidater.isEmpty {
            Label("Fant ingen åpen utbetaling på \(belopVis) i \(kontonavn), \(soketekst)",
                  systemImage: "magnifyingglass")
                .font(.footnote).foregroundStyle(.orange)
        } else {
            Label(kandidater.count == 1 ? "Fant linja med samme beløp" : "Fant \(kandidater.count) linjer med samme beløp",
                  systemImage: "checkmark.circle.fill")
                .font(.footnote.weight(.medium)).foregroundStyle(.green)
        }
    }

    /// Bilaget som fil for beløpsvisningen: Fiken-innboksen (document_id) eller e-postvedlegget
    private var belopFil: SoknadForslag.Fil? {
        switch kilde {
        case .fiken(let b): SoknadForslag.Fil(id: b.document_id, navn: b.tittel)
        case .epost(_, let v): SoknadForslag.Fil(id: v.id, navn: v.filnavn ?? "Vedlegg")
        case .fil: nil
        }
    }

    /// Beløpet Tor har bekreftet med haken eller rettet med Endre
    private var sjekketOre: Int? {
        guard let f = belopFil, let v = belopValg[f.id], v.sjekket else { return nil }
        return v.ore
    }

    /// Kilden til bilaget: Fikens opplysninger og den opprinnelige e-posten (innboks), eller e-posten vedlegget kom med
    /// Kilden kort (gjennomgang 21.12.2026, ingen grå tekstvegg): hvem i fet og når – e-postemnet står der bilaget åpnes
    private var kildeLinjer: [KildeKort] {
        switch kilde {
        case .fiken(let b):
            return (store.data.innboks.first { $0.document_id == b.document_id } ?? b).kilde_info?.korte ?? []
        case .epost(let e, _):
            return [KildeKort(foran: "E-post fra", hvem: e.avsender, naar: InnboksKilde.tid(e.dato))]
        case .fil: return []
        }
    }

    /// Vedleggsraden: filnavnet, beløpet som føres, og om det er sjekket mot bilaget
    @ViewBuilder private var belopSjekkRad: some View {
        let sjekket = sjekketOre != nil && sjekketOre == tolkBelop(belop).map { Int(($0 * 100).rounded()) }
        Label {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(lesbartNavn)
                    if !leser {
                        Text(sjekket ? "\(belopVis) – sjekket mot bilaget" : "\(belopVis) – trykk og sjekk beløpet")
                            .font(.footnote).monospacedDigit().foregroundStyle(sjekket ? Color.green : Color.orange)
                    }
                    // Hvor og når bilaget kom (Tor 12.12.2026: «Jeg må se kilde»)
                    ForEach(kildeLinjer, id: \.self) { k in
                        Text("\(k.foran) \(Text(k.hvem).bold().foregroundStyle(.primary))\(k.naar.isEmpty ? "" : " · " + k.naar)")
                            .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        } icon: {
            Image(systemName: sjekket ? "checkmark.circle.fill" : "doc.text.magnifyingglass")
                .foregroundStyle(sjekket ? Color.green : Color.accentColor)
        }
    }

    /// Tor har lukket bilaget etter å ha bekreftet eller rettet beløpet (Tor 9.12.2026: «da må du jo ta den ut av Innboks
    /// og putte den i rett flis»). Beløpet lagres i Supabase, så hele appen bruker det. Finnes et ført kjøp med samme beløp,
    /// havner bilaget på flisen «Fest på ført kjøp»; blir det klart mot en banklinje, på «Alt er klart». Da forsvinner det
    /// fra Innboks og siden lukkes. Ellers letes det etter banklinja på nytt her.
    private func brukSjekketBelop() {
        guard let o = sjekketOre else { return }
        let ny = Double(o) / 100
        let endret = tolkBelop(belop).map { abs($0 - ny) > 0.001 } ?? true
        belop = belopTekst(ny)
        guard case .fiken(let bilag) = kilde else {
            if endret { leterLinjer = true; modusValgt = false; Task { await finnLinjer() } }
            return
        }
        guard endret || bilag.belop.map({ abs($0 - ny) > 0.001 }) ?? true else { return }
        leterLinjer = true
        modusValgt = false   // nytt beløp: søket avgjør på nytt
        let lev = leverandor?.navn ?? forslag?.leverandornavn
        Task {
            var festet = false
            do {
                festet = try await Bilagsbelop.lagre(dokument: bilag.document_id, ore: o, leverandor: lev)
            } catch {
                feil = "Beløpet ble ikke lagret (\(norskFeil(error))). Det gjelder bare her til du prøver igjen."
            }
            await store.last()
            if festet {
                store.melding = "Fant et ført kjøp på \(kr(ny)). Bilaget ligger nå på «Fest på ført kjøp» i Superføring."
                lukk()
                return
            }
            await kb.finn(store: store, web: web, sm: sm, disk: disk)
            if kb.klare.contains(where: { $0.id == bilag.document_id }) {
                store.melding = "Fant banklinja på \(kr(ny)). Bilaget ligger nå på «Alt er klart» i Superføring."
                lukk()
                return
            }
            await finnLinjer()
        }
    }

    private var linjeFarge: Color { kandidater.isEmpty ? Color.secondary : Color.green }

    private var kontonavn: String {
        let n = sm.kontoer.map(\.navn)
        guard n.count > 1, let siste = n.last else { return n.first ?? "bankkontoene" }
        return n.dropLast().joined(separator: ", ") + " eller " + siste
    }

    /// Perioden finnLinjer leter i: 10 dager før bilagsdatoen til 4 måneder etter
    private var soketekst: String {
        let fra = Calendar.current.date(byAdding: .day, value: -10, to: dato) ?? dato
        let til = Calendar.current.date(byAdding: .month, value: 4, to: dato) ?? dato
        let t = "\(kortDag(fra))–\(kortDag(til))"
        return t.hasSuffix(".") ? t : t + "."
    }
    #endif

    /// Hva som skjer når regningen ikke er betalt ennå (skisse A)
    @ViewBuilder private var nettbankStatus: some View {
        if betaltModus && !kandidater.isEmpty {
            Text("Ikke nødvendig – den er alt betalt").font(.footnote).foregroundStyle(.secondary)
        } else {
            Label("Forfall \(kortDag(forfall))\(kid.isEmpty ? "" : " · med KID")", systemImage: "calendar.badge.clock")
                .font(.footnote.weight(.medium)).foregroundStyle(.blue)
            if !betaltModus { BetalingsSteg(steg: nettbankSteg) }
        }
    }

    private var nettbankSteg: [String] {
        let forste = "\(brev != nil ? "Registreres" : "Bokføres") som regning med forfall \(kortDag(forfall))"
        let andre = "Fikens side for kjøpet åpnes – legg den til utbetaling og godkjenn med SMS-koden"
        return [forste, andre, "Når pengene går ut, kobles banklinja i Superføring"]
    }

    private func kortDag(_ d: Date) -> String { kortDato(d) }

    private var oppsummering: String {
        var linjer = [leverandor?.navn ?? "", "\(konto?.visning ?? "") · \(mva.navn)"]
        if !tekst.isEmpty { linjer.append(tekst) }
        linjer.append("Forfall \(isoTekst(forfall))")
        if vfPa, let k = vfKunde { linjer.append("Viderefaktureres til \(k.navn).") }
        linjer.append("Bilaget legges ved\(kilde.bilagId != nil ? " og tas ut av innboksen" : "").")
        linjer.append("Etterpå åpnes Fikens side for kjøpet, så du kan legge det til utbetaling.")
        return linjer.joined(separator: "\n")
    }

    /// «Prøv igjen» i feilbanneret
    /// Dobbeltsjekken stoppet fordi samme nummer er registrert fra før (avdrag, abonnement): Tor kan registrere likevel. Banneret
    /// sier hvilket kjøp det ligner på, så trykket er godkjenningen. Serveren godtar det bare for akkurat det kjøpet.
    /// Gjelder registreringen, aldri betalingen (Tor 22.12.2026).
    private var registrerLikevel: BannerKnapp? {
        guard let k = likevelKjop, k.melding == feil, klar, !sender else { return nil }
        return BannerKnapp(tekst: "Registrer likevel", symbol: "checkmark") { Task { await bokfor(likevel: k.id) } }
    }

    private func provIgjen() {
        #if REGNSKAP
        if leteFeil { leteFeil = false; leterLinjer = true; Task { await finnLinjer() }; return }
        #endif
        if !uvisst && klar { bekreft = true }
    }

    /// Hva som mangler før regningen kan registreres (vises under knappen i Brev)
    private var mangler: [String] {
        var m: [String] = []
        if leverandor == nil { m.append("leverandør") }
        if konto == nil { m.append("konto") }
        if (tolkBelop(belop) ?? 0) == 0 { m.append("beløp") }
        return m
    }

    /// Det som er fylt ut nå, til Regnskap
    private var utfylling: Forhandsutfylling {
        var u = Forhandsutfylling(filnavn: kilde.navn)
        u.leverandor = leverandor?.id
        u.konto = konto?.kode
        u.mva = mva.rawValue
        u.belop = tolkBelop(belop)
        u.dato = isoTekst(dato)
        u.forfall = isoTekst(forfall)
        u.kid = kid.isEmpty ? nil : kid
        u.fakturanr = fakturanr.isEmpty ? nil : fakturanr
        u.tekst = tekst.isEmpty ? nil : tekst
        return u
    }

    private func fortsettIRegnskap() async {
        guard let f = brev?.fortsett else { return }
        fortsetter = true
        defer { fortsetter = false }
        feil = await f(utfylling)
    }

    private func les() async {
        defer { leser = false }
        var alt = kilde.kjentTekst
        // Lest i bakgrunnen fra appen åpnet (Tor 8.12.2026) – da er siden klar med en gang
        if kilde.lokalId == nil, let lagret = BilagTekstLager.lagret(bilag: kilde.bilagId, vedlegg: kilde.vedleggId) {
            alt += "\n" + lagret
        } else if let fil = try? await FilHenter.hent(bilag: kilde.bilagId, vedlegg: kilde.vedleggId, navn: lesbartNavn, lokal: kilde.lokalId) {
            let filtekst = await Tolker.tekst(fra: await fil.lesData(), type: fil.type)
            if kilde.lokalId == nil { BilagTekstLager.lagre(filtekst, bilag: kilde.bilagId, vedlegg: kilde.vedleggId) }
            alt += "\n" + filtekst
        }
        // Gjenkjenningen går over hele bilagsteksten: utenfor hovedtråden, så hjulet ikke stopper (yt-regnskap-08)
        let data = store.data
        let hele = alt
        let (f, kontoer) = await Task.detached(priority: .userInitiated) { (Tolker.forslag(tekst: hele, data: data), Tolker.kontonumre(hele)) }.value
        fakturaKontoer = kontoer
        fakturaIBAN = Tolker.utenlandskIBAN(hele)
        kreditnotaSperre = f.kreditnota
        forslag = f
        valuta = f.valuta
        if let id = f.kontaktId { leverandor = store.data.kontakter.first { $0.id == id } }
        if let k = store.konto(f.konto) { konto = k }
        if let v = MVA(rawValue: f.mva ?? "") { mva = v }
        tekst = f.tekst ?? ""
        if let b = f.belop { belop = belopTekst(b) }
        if case .fiken(let bilag) = kilde, let b = bilag.belop { belop = belopTekst(b) }   // sjekket med den grønne rammen
        if let d = f.dato { dato = d }
        if let d = f.forfall { forfall = d }
        kid = f.kid ?? ""
        fakturanr = f.fakturanr ?? ""
        #if REGNSKAP
        if let kt = kursTekst {
            if let k = store.konto("6864") { konto = k }
            let kat = Kurs.kategori(tekst: alt, leverandor: leverandor?.navn ?? "")
            tekst = kat == .annet || kat == .lokale ? kt : "\(kt) \(kat.rawValue.lowercased())"
        }
        #endif
        appForslag = utfylling
        // Fra Brev: det Tor alt hadde fylt ut der vinner over appens eget forslag
        if let u = forhand {
            if let id = u.leverandor, let k = store.data.kontakter.first(where: { $0.id == id }) { leverandor = k }
            if let k = store.konto(u.konto) { konto = k }
            if let v = MVA(rawValue: u.mva ?? "") { mva = v }
            if let b = u.belop { belop = belopTekst(b) }
            if let d = dag(u.dato) { dato = d }
            if let d = dag(u.forfall) { forfall = d }
            if let k = u.kid { kid = k }
            if let f = u.fakturanr { fakturanr = f }
            if let t = u.tekst { tekst = t }
            betaltModus = false
        } else if let lagret = Autolagring.hent(autolagringId), let felt = lagret["endret"],
                  let json = lagret["utfylling"]?.data(using: .utf8),
                  let u = try? JSONDecoder().decode(Forhandsutfylling.self, from: json) {
            // Autolagret (Tor 7.12.2026): det Tor skrev sist han var her, overlever Tilbake – men bare feltene han
            // selv endret. Resten kommer fra den nye lesingen. (Eldre autolagringer uten «endret» hadde hele
            // forslaget fra første åpning i seg og brukes ikke.)
            let endret = Set(felt.split(separator: ",").map(String.init))
            if endret.contains("leverandor") { leverandor = u.leverandor.flatMap { id in store.data.kontakter.first { $0.id == id } } }
            if endret.contains("konto"), let k = store.konto(u.konto) { konto = k }
            if endret.contains("mva"), let v = MVA(rawValue: u.mva ?? "") { mva = v }
            if endret.contains("belop") { belop = u.belop.map { belopTekst($0) } ?? "" }
            if endret.contains("dato"), let d = dag(u.dato) { dato = d }
            if endret.contains("forfall"), let d = dag(u.forfall) { forfall = d }
            if endret.contains("kid") { kid = u.kid ?? "" }
            if endret.contains("fakturanr") { fakturanr = u.fakturanr ?? "" }
            if endret.contains("tekst") { tekst = u.tekst ?? "" }
        }
    }

    /// Feltene Tor har endret fra det appen fylte ut
    private func endredeFelt(_ u: Forhandsutfylling, fra a: Forhandsutfylling) -> [String] {
        var f: [String] = []
        if u.leverandor != a.leverandor { f.append("leverandor") }
        if u.konto != a.konto { f.append("konto") }
        if u.mva != a.mva { f.append("mva") }
        if u.belop != a.belop { f.append("belop") }
        if u.dato != a.dato { f.append("dato") }
        if u.forfall != a.forfall { f.append("forfall") }
        if u.kid != a.kid { f.append("kid") }
        if u.fakturanr != a.fakturanr { f.append("fakturanr") }
        if u.tekst != a.tekst { f.append("tekst") }
        return f
    }

    private func autolagre(_ u: Forhandsutfylling) {
        guard !leser, let a = appForslag else { return }
        let endret = endredeFelt(u, fra: a)
        guard !endret.isEmpty else { Autolagring.slett(autolagringId); return }
        guard let d = try? JSONEncoder().encode(u), let t = String(data: d, encoding: .utf8) else { return }
        Autolagring.lagre(autolagringId, ["utfylling": t, "endret": endret.joined(separator: ",")])
    }

    /// Autolagring per bilag (Tor 7.12.2026: «Hvis jeg skriver noe nytt her eller andre steder må du autolagre»)
    private var autolagringId: String {
        "bokfor:" + (kilde.bilagId.map { "b\($0)" } ?? kilde.vedleggId.map { "v\($0)" } ?? kilde.lokalId ?? kilde.navn)
    }

    #if REGNSKAP
    /// Åpne utbetalinger på alle bankkontoene med samme beløp som bilaget, fra 10 dager før til 4 måneder etter
    private func finnLinjer() async {
        defer { leterLinjer = false }
        guard let b = tolkBelop(belop), b != 0, web.innlogget == true else {
            if !modusValgt { betaltModus = false }
            return
        }
        var sokFeil: Error?
        leteFeil = false
        if sm.kontoer.isEmpty { await sm.last() }
        let fra = Calendar.current.date(byAdding: .day, value: -10, to: dato) ?? dato
        let til = Calendar.current.date(byAdding: .month, value: 4, to: dato) ?? dato
        var funnet: [Kandidat] = []
        // Faktura i euro: kortkjøpet står i kroner, men banken skriver «EUR 124.10» i teksten (Tor 11.12.2026)
        let passer: (Banklinje) -> Bool = { l in
            guard l.belop < 0, (valuta.map { v in l.valutaBelop.map { $0.kode == v && abs($0.belop - abs(b)) < 0.01 } ?? false }
                                // Bilag i kroner mot kronene banken trakk, ikke mot valutabeløpet (feiljakt 2026-12-22-ko4-regnskap-1)
                                ?? (abs(abs(l.kroner) - abs(b)) < 0.01)) else { return false }
            guard let d = dag(l.dato) else { return false }
            return d >= fra && d <= til
        }
        // Superføring har alt hentet alle åpne linjer på alle kontoene: bruk dem når de er hele og under 10 minutter gamle,
        // i stedet for å hente alt fra Fiken en gang til hver gang et bilag åpnes (ytelse 2026-12-22-yt-regnskap-05)
        if let a = sm.linjerHentet, let c = sm.andreHentet, Date().timeIntervalSince(min(a, c)) < 10 * 60 {
            for l in sm.samlet where !l.ignorert && passer(l) {
                if let konto = sm.konto(for: l) { funnet.append(Kandidat(linje: l, konto: konto)) }
            }
        } else {
        for konto in sm.kontoer {
            var side = 0, antall = 0
            while side < 20 {
                let s: J
                do { s = try await web.get("bank/bkbf/linjer?bankkonto=\(konto.id)&inkluderBehandlet=false&inkluderIgnorert=false&nyesteForst=false&pageNumber=\(side)") }
                catch { sokFeil = error; break }
                let nye = s["data"].a.map(Banklinje.init)
                antall += nye.count
                for l in nye where passer(l) { funnet.append(Kandidat(linje: l, konto: konto)) }
                if nye.isEmpty || antall >= (s["totalResults"].i ?? .max) { break }   // ukjent antall: les til en tom side
                side += 1
            }
        }
        }
        // Avbrutt (Tor gikk videre): søket går på nytt når han kommer tilbake
        if Task.isCancelled { return }
        kandidater = funnet.sorted { abs((dag($0.linje.dato) ?? dato).timeIntervalSince(dato)) < abs((dag($1.linje.dato) ?? dato).timeIntervalSince(dato)) }
        // «Fant ingen» når Fiken ikke svarte, kunne gi en regning som alt er betalt, ført som ubetalt (feiljakt 2026-12-22-ko-regnskap-34)
        if let e = sokFeil, kandidater.isEmpty {
            leteFeil = true
            feil = "Fikk ikke lett etter banklinja: \(norskFeil(e)) Kjøpet kan alt være betalt."
            return
        }
        guard !modusValgt else { return }
        modusValgt = true
        withAnimation(.spring) { betaltModus = !kandidater.isEmpty }
    }

    #endif

    private func bokfor(likevel: Int? = nil) async {
        guard !sender else { return }
        sender = true
        defer { sender = false }
        feil = nil
        likevelKjop = nil
        #if REGNSKAP
        leteFeil = false
        #endif
        var body: [String: Any] = [
            "dato": isoTekst(dato),
            "kontant": false,
            "betalt": false,
            "linjer": [["tekst": tekst, "konto": konto?.kode ?? "", "mva": mva.rawValue, "belop": tolkBelop(belop) ?? 0]],
        ]
        if let l = leverandor { body["kontakt_id"] = l.id }
        body["forfall"] = isoTekst(forfall)
        if !fakturanr.isEmpty { body["fakturanr"] = fakturanr }
        if !kid.isEmpty { body["kid"] = kid }
        if let likevel { body["likevel_kjop"] = likevel }
        if let id = kilde.bilagId { body["document_id"] = id }
        if let id = kilde.vedleggId { body["vedlegg_id"] = id }
        // Fra Brev ligger PDF-en bare i appen: send fingeravtrykket, så serveren ser om samme fil alt er registrert
        // (feiljakt 2026-12-22-ko4-regnskap-7). Bilag fra Fiken og Supabase leser serveren selv.
        if let id = kilde.lokalId {
            body["filnavn"] = kilde.navn
            if let fil = try? await FilHenter.hent(bilag: nil, vedlegg: nil, navn: kilde.navn, lokal: id) {
                let innhold = await fil.lesData()
                if !innhold.isEmpty { body["sha256"] = SHA256.hash(data: innhold).map { String(format: "%02x", $0) }.joined() }
            }
        }
        do {
            let svar = try await API.handling("bokfor_kjop", body)
            Autolagring.slett(autolagringId)
            if let brev {
                await ferdigFraBrev(brev, kjop: svar.kjop_id.flatMap { Int($0) }, merknad: svar.merknad)
                return
            }
            var melding = svar.merknad ?? "Bokført i Fiken."
            // Noe Tor må gjøre noe med (banner), ikke en kvittering (boble). Før ble det avgjort ved å lete etter
            // «feilet» i teksten, så en merknad fra serveren med det ordet ble vist som feil (gjennomgang 21.12.2026)
            var maaGjores = false
            if vfPa, let k = vfKunde {
                if let id = svar.kjop_id.flatMap({ Int($0) }) {
                    do {
                        try await web.viderefakturer(handel: id, kunde: k.id, belop: tolkBelop(belop))
                        melding += " Lagt til viderefakturering til \(k.navn)."
                    } catch {
                        melding += " Viderefaktureringen feilet (\(norskFeil(error))) – gjør det fra kurssiden."
                        maaGjores = true
                    }
                } else {
                    melding += " Fant ikke kjøpet igjen – viderefakturer det fra kurssiden."
                    maaGjores = true
                }
            }
            // Ikke betalt ennå: åpne Fikens side for kjøpet, så den kan legges til utbetaling (Tor 7.12.2026: «samme i Regnskap som i Brev»).
            // Melding og omlasting venter til arket lukkes – ellers lukker varselet arket og føringssiden med det.
            if let id = svar.kjop_id.flatMap({ Int($0) }) {
                // Husk regningen, så Regnskap ser hva som venter på godkjenning (som regninger fra Brev)
                var regning: String?
                do {
                    let d = try await API.rpc("regnskap_regning_ny", [
                        "p_kjop_id": id, "p_message_id": "", "p_emne": tekst,
                        "p_leverandor": leverandor?.navn ?? "", "p_belop": tolkBelop(belop) ?? 0,
                        "p_forfall": isoTekst(forfall), "p_filnavn": kilde.navn])
                    regning = (try? JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed])) as? String
                } catch {
                    // Ikke stille (gjennomgang 21.12.2026): uten den mangler regningen under «Å betale»
                    melding += " Regningen kom ikke under «Å betale» (\(norskFeil(error)))."
                    maaGjores = true
                }
                ventendeMelding = melding
                ventendeErFeil = maaGjores
                betalSide = BetalKjop(id: id, regning: regning)
            } else {
                // Feilet viderefaktureringen, er det en feil Tor må gjøre noe med – ikke en kvittering
                if maaGjores { store.feil = melding } else { store.melding = melding }
                Task { await store.last() }
                lukk()
            }
        } catch {
            if FikenWeb.uklart(error) {
                uvisst = true
                feil = "Fiken svarte ikke i tide, så kjøpet kan være ført likevel. Sjekk i Fiken før du prøver igjen."
            } else {
                let melding = norskFeil(error)
                likevelKjop = (error as? API.Feil)?.likevelKjop.map { ($0, melding) }
                feil = melding
            }
        }
    }
}

extension BokforView {
    /// Kjøpet er registrert fra Brev: legg ved PDF-en fra e-posten, husk regningen (status i Brev, gjøremål før forfall),
    /// og fjern kopien som «Send til Fiken» la i Fiken-innboksen.
    fileprivate func ferdigFraBrev(_ brev: BrevRegning, kjop: Int?, merknad: String?) async {
        guard let kjop else {
            brev.ferdig(nil, nil, BrevEtterarbeid(melding: "Regningen er registrert, men Fiken ga ikke nummeret på kjøpet. Legg ved PDF-en i Fiken"
                + (vfPa ? ", viderefakturer den i Regnskap" : "") + ", og sjekk at den står under «Å betale» i Regnskap."))
            return
        }
        // Alt jobben trenger, tas med nå: «Prøv igjen» trykkes etter at denne siden er byttet ut med Fikens, og da kan ikke feltene leses
        let jobb = BrevJobb(kjop: kjop, messageId: brev.messageId ?? "", emne: brev.emne, leverandor: leverandor?.navn ?? "",
                            belop: tolkBelop(belop), forfall: isoTekst(forfall), filnavn: kilde.navn, lokalId: kilde.lokalId,
                            store: store, web: web, vedlegg: true, regning: true, kunde: vfPa ? vfKunde : nil)
        let svar = await jobb.kjor(merknad: merknad)
        brev.ferdig(kjop, svar.regningId, svar.gjenstaar)
    }
}

/// Det som skal gjøres etter at et kjøp er registrert fra Brev. Bare det som er satt (`vedlegg`, `regning`, `kunde`), gjøres.
@MainActor
private struct BrevJobb {
    let kjop: Int
    let messageId: String
    let emne: String
    let leverandor: String
    let belop: Double?
    let forfall: String
    let filnavn: String
    let lokalId: String?
    let store: Store
    let web: FikenWeb
    var vedlegg: Bool
    var regning: Bool
    var kunde: Kontakt?

    /// Svarer med det som ikke gikk – med «Prøv igjen» for det som trygt kan gjøres på nytt.
    func kjor(merknad: String? = nil) async -> (regningId: String?, gjenstaar: BrevEtterarbeid?) {
        var rest = self
        rest.vedlegg = false; rest.regning = false; rest.kunde = nil
        var feilet: [String] = merknad.map { [$0] } ?? []
        var regningId: String?
        if let k = kunde {
            do { try await web.viderefakturer(handel: kjop, kunde: k.id, belop: belop) }
            catch where FikenWeb.uklart(error) {
                // Kan være gjort likevel: et nytt forsøk kunne gitt den to ganger på fakturaen
                feilet.append("Uvisst om kostnaden ble viderefakturert til \(k.navn) (\(norskFeil(error))). Sjekk i Fiken.")
            } catch {
                feilet.append("Kostnaden ble ikke viderefakturert til \(k.navn) (\(norskFeil(error))).")
                rest.kunde = k
            }
        }
        if vedlegg, let lokalId {
            do {
                let fil = try await FilHenter.hent(bilag: nil, vedlegg: nil, navn: filnavn, lokal: lokalId)
                let innhold = await fil.lesData()
                _ = try await API.funksjon("vedlegg_kjop", ["kjop_id": kjop, "base64": innhold.base64EncodedString(),
                                                            "navn": filnavn.fikenTrygg, "type": fil.type])
                fjernKopiFraInnboksen(innhold)
            } catch where FikenWeb.uklart(error) {
                feilet.append("Uvisst om PDF-en ble lagt ved kjøpet (\(norskFeil(error))). Sjekk i Fiken.")
            } catch {
                feilet.append("PDF-en ble ikke lagt ved kjøpet (\(norskFeil(error))).")
                rest.vedlegg = true
            }
        }
        if regning {
            do {
                let d = try await API.rpc("regnskap_regning_ny", [
                    "p_kjop_id": kjop, "p_message_id": messageId, "p_emne": emne, "p_leverandor": leverandor,
                    "p_belop": belop ?? 0, "p_forfall": forfall, "p_filnavn": filnavn])
                regningId = (try? JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed])) as? String
            } catch {
                // Uten den mangler regningen under «Å betale» og status i Brev. Et nytt kall gir samme rad.
                feilet.append("Regningen kom ikke under «Å betale» i Regnskap (\(norskFeil(error))).")
                rest.regning = true
            }
        }
        guard !feilet.isEmpty else { return (regningId, nil) }
        var gjenstaar = BrevEtterarbeid(melding: "Regningen er registrert i Fiken. " + feilet.joined(separator: " "))
        if rest.vedlegg || rest.regning || rest.kunde != nil {
            let igjen = rest
            gjenstaar.provIgjen = { await igjen.kjor() }
        }
        return (regningId, gjenstaar)
    }

    /// Kopien i Fiken-innboksen fjernes bare når PDF-en sikkert ligger på kjøpet, innbokslista er fersk og
    /// nøyaktig ett dokument har filnavnet. Før ble ALLE med samme navn slettet (to ulike «Faktura.pdf»),
    /// også når vedlegget ikke kom med. Verste utfall nå: en kopi blir liggende.
    /// Filnavnet alene holder ikke: en annen leverandørs «Faktura.pdf» som ikke er ført, kunne bli slettet. Derfor hentes
    /// dokumentet, og det slettes bare når innholdet er helt likt (feiljakt 2026-12-22-slutt-fiken-8)
    private func fjernKopiFraInnboksen(_ sendt: Data) {
        guard !sendt.isEmpty else { return }
        let navn = filnavn.fikenTrygg.lowercased()
        let s = store
        Task { @MainActor in
            guard (try? await API.funksjon("oppdater")) != nil else { return }
            await s.last()
            let kopier = s.data.innboks.filter { [$0.filnavn, $0.navn].compactMap { $0?.fikenTrygg.lowercased() }.contains(navn) }
            guard kopier.count == 1, let b = kopier.first,
                  let (data, _) = try? await API.fil(bilag: b.document_id), Bilagskopi.erLik(data, sendt) else { return }
            _ = try? await API.funksjon("slett_innboks", ["document_id": b.document_id])
        }
    }
}

/// Velg leverandør eller kunde, med søk. Kan også lage en ny kontakt i Fiken.
struct KontaktVelger: View {
    let tittel: String
    let kontakter: [Kontakt]
    @Binding var valgt: Kontakt?
    var leverandor: Bool
    /// Øverst når søket er tomt (forbundet når et kurskjøp viderefaktureres). Tor 13.12.2026: ett kundevalg i hele
    /// appen – VelgKundeView på kurssiden var en egen kopi av denne lista.
    var forslag: Kontakt? = nil
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var lukk
    @State private var sok = ""
    @State private var ny = false

    private var treff: [Kontakt] {
        sok.isEmpty ? kontakter : kontakter.filter { $0.navn.localizedCaseInsensitiveContains(sok) || ($0.orgnr ?? "").contains(sok) }
    }

    var body: some View {
        List {
            if let forslag, sok.isEmpty {
                Section("Forslag") { rad(forslag) }
            }
            Section { ForEach(treff) { rad($0) } }
        }
        .sokAlltid($sok)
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
            #if os(macOS)
            .frame(minWidth: 480, minHeight: 420)
            #endif
        }
    }
}

extension KontaktVelger {
    fileprivate func rad(_ k: Kontakt) -> some View {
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
                TextField("Org.nr. (valgfritt)", text: $orgnr).tastatur(.tall)
                TextField("E-post (valgfritt)", text: $epost)
                    .tastatur(.epost)
            }
            .navigationTitle(leverandor ? "Ny leverandør" : "Ny kunde")
            .tittelInline()
            .feilBanner($feil, sted: "ny-kontakt") { Task { await lagre() } }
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
            feil = norskFeil(error)
        }
    }
}

struct KontoVelger: View {
    let kontoer: [Konto]
    @Binding var valgt: Konto?
    /// Læringsnøkler for kjøpet/linja (org.nr., mottaker, ord) – gir rekkefølgen «mest sannsynlig først»
    var nokler: [String] = []
    var tittelord: Set<String> = []
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var lukk
    @State private var sok = ""
    @State private var alle = false
    @State private var sokAktiv = false
    @State private var vekter: [String: Double] = [:]

    /// Valgt konto øverst, så kontoene appen har lært passer best, så resten i kontoplanens rekkefølge
    private var liste: [Konto] {
        let grunn = alle ? store.data.kontoer : kontoer
        let treff = sok.isEmpty ? grunn : grunn.filter { $0.visning.localizedCaseInsensitiveContains(sok) }
        let plass = Dictionary(treff.enumerated().map { ($1.kode, $0) }, uniquingKeysWith: { a, _ in a })
        return treff.sorted { a, b in
            let va: Double = a.kode == valgt?.kode ? .infinity : vekter[a.kode] ?? 0
            let vb: Double = b.kode == valgt?.kode ? .infinity : vekter[b.kode] ?? 0
            if va != vb { return va > vb }
            return (plass[a.kode] ?? 0) < (plass[b.kode] ?? 0)
        }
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
        .sokAlltid($sok, prompt: "Kontonummer eller navn", aktiv: $sokAktiv)
        .navigationTitle("Konto")
        .onAppear {
            vekter = store.kontoVekter(nokler, tittelord: tittelord)
            sokAktiv = true
        }
        .task {
            // Søkefeltet kan ikke velges før overgangen er ferdig – prøv igjen etterpå
            try? await Task.sleep(for: .milliseconds(450))
            if !sokAktiv { sokAktiv = true }
        }
    }
}


/// Ett valg under «Hvordan betales den?»: sirkel, tittel og hva appen fant (Tor 7.12.2026)
struct BetalingsValg<Status: View>: View {
    let valgt: Bool
    let tittel: String
    let ikon: String
    let farge: Color
    let velg: () -> Void
    @ViewBuilder let status: () -> Status

    var body: some View {
        Button(action: velg) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: valgt ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(valgt ? farge : Color.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Label(tittel, systemImage: ikon)
                        .fontWeight(valgt ? .semibold : .regular)
                        .foregroundStyle(valgt ? (farge == .secondary ? Color.primary : farge) : Color.secondary)
                    status()
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: valgt)
        .accessibilityAddTraits(valgt ? .isSelected : [])
    }
}

/// Nummererte steg for hva som skjer videre
struct BetalingsSteg: View {
    let steg: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(steg.enumerated()), id: \.offset) { i, t in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(i + 1)").font(.footnote.weight(.semibold)).foregroundStyle(.blue)
                    Text(t).font(.footnote)
                }
            }
        }
        .padding(.top, 2)
    }
}

#if REGNSKAP
/// Banklinja appen fant, med samme beløp
struct KandidatRad: View {
    let kandidat: BokforView.Kandidat
    var body: some View {
        #if REGNSKAP
        // Felles banklinjerad (Tor 13.12.2026) – beløpet ikke lenger rødt
        BanklinjeRad(l: kandidat.linje, konto: kandidat.konto.navn)
            .padding(.leading, 30)
        #else
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(kandidat.linje.mottaker ?? kandidat.linje.tittel)
                Spacer()
                Text(kr(kandidat.linje.kroner)).monospacedDigit()
            }
            Text("\(datoTekst(kandidat.linje.dato)) · \(kandidat.konto.navn)").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.leading, 30)
        #endif
    }
}
#endif

enum Bilagskopi {
    /// Samme fil: lik størrelse og samme kontrollsum. Et tomt svar er aldri likt.
    static func erLik(_ a: Data, _ b: Data) -> Bool {
        !a.isEmpty && a.count == b.count && SHA256.hash(data: a) == SHA256.hash(data: b)
    }
}
