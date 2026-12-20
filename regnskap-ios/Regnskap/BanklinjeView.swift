import SwiftUI
import Felles
import Combine

/// Én banklinje, som Superføring i Fiken: Fikens forslag øverst, og ellers ferdig utfylt kjøp med
/// det beste bilaget valgt. Feltene heter det samme som i Fiken.
struct BanklinjeView: View {
    let linje: Banklinje
    /// Satt når siden brukes i en økt: da går den videre til neste linje i stedet for å lukke
    var okt: OktKobling? = nil
    /// Én føringsside (Tor 7.12.2026: «aldri dobbelt opp av samme side»): Innboks og kurssiden åpner også denne siden
    /// når kjøpet er betalt. Da kan linja ligge på en annen bankkonto enn den Superføring viser,
    /// bilaget er valgt på forhånd, og kurskostnader føres på 6864 og viderefaktureres som standard.
    var bankkonto: Bankkontovalg? = nil
    var forvalgtBilag: Int? = nil
    var kursTekst: String? = nil
    /// Steg 1 på kurssiden (Tor 11.12.2026): føres i Fiken uten kvittering. Viderefaktureringen er steg 2,
    /// og kvitteringen følges opp på kurset til den er funnet.
    var utenKvittering = false
    /// Fra kurssiden (Tor 13.12.2026, skisse godkjent): «Bekreft til <kurset>» under «Be om kvittering» – linja står
    /// som bekreftet på kurset uten bilag. Ingenting føres i Fiken.
    var bekreftTilKurs: (tittel: String, gjor: () -> Void)? = nil
    /// Linja er alt bekreftet til kurset (grønn linje i stedet for knappen)
    var kursErBekreftet = false
    @State private var kursBekreftet = false
    /// Det appen fant i bilaget før siden ble åpnet (klare bilag på forsiden): konto, tekst og kurs med grunnen
    var forslag: KlartForslag? = nil

    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @EnvironmentObject var m: SuperforingModell
    @Environment(\.dismiss) var lukk

    // Bilag
    @State private var treff: [J] = []
    @State private var bilag: J?
    /// 0.21: flere bilag på samme linje – f.eks. alle vedleggene i en reiseregning, eller protokollutdraget for vedtaket
    @State private var ekstraBilag: [J] = []
    /// 0.21: vedtak i protokollen som hører til linja (utdraget skal være bilag)
    @State private var vedtak: [Vedtakstreff] = []
    @State private var soker = false
    /// Bilaget som ble funnet i e-posten for alle linjene på én gang (Tor 10.12.2026) og lagt i Fiken-innboksen her
    @State private var fraEpost: EpostForslag.Forslag?
    @State private var henterEpost = false
    @State private var egetSok = ""
    // Kjøpet
    @State private var beskrivelse = ""
    @State private var konto: Konto?
    @State private var kontoHvorfor: String?
    @State private var foreslattKonto: String?
    /// Beskrivelsen slik appen fylte den ut – endrer Tor den, foreslås kontoen på nytt ut fra tittelen
    @State private var tittelFraApp = ""
    @State private var viderefakturer = false
    @State private var kunde: Kontakt?
    /// Innbetaling: hvem pengene kom fra (valgfritt, som «Kunde» i Fiken)
    @State private var betaler: Kontakt?
    /// Vipps (Tor 6.12.2026): inntekten føres som Vipps-salg og overføres med internt bilag til Arrangementer,
    /// så arrangementets kostnad blir netto (f.eks. ølsalg på årsmøtet trekkes fra årsmøtets kostnad)
    @State private var vippsOverfor = true
    /// Arrangementnavn Tor skriver om for en del av Vipps-utbetalingen (Tor 10.12.2026). Lagres når han trykker Ferdig
    /// på tastaturet eller forlater siden (autolagring).
    @State private var arrEndret: [String: String] = [:]
    @State private var arrangement = ""
    /// Vipps-oppgjøret for linja (Tor 7.12.2026): arrangementene og beløpene fra oppgjørsrapporten, ett bilag per arrangement
    @State private var vippsOppgjor: VippsOppgjor?
    // Handlinger
    @State private var bekreftRegistrer = false
    @State private var bekreftLeggTil: (navn: String, handling: Klarhandling)?
    @State private var jobber = false
    @State private var feil: String?
    @State private var utfylt = false
    @State private var kvittering: KvitteringForesporsel?
    /// Slår opp mottakerens e-post før arket åpnes – knappen er av imens, så den ikke trykkes flere ganger (feiljakt gj-b32-03)
    @State private var henterKvitteringEpost = false
    /// Påbegynte utkast i Fiken med samme beløp (et feilet forsøk kan ha flyttet bilaget inn i et utkast)
    @State private var utkastListe: [JRad] = []
    @State private var bekreftUtkast: JRad?
    /// Bilaget som vises i forhåndsvisningen (trykk på et kort)
    @State private var forhandsvis: BilagKortRad?
    /// Leser bilagene på telefonen, så hvert bilag kan vise beløp, dato og ord som stemmer (BilagBevis.swift)
    /// Ikke observert direkte: vurderingene regnes ut samlet (med pause) når nye bilag er lest, ellers lagget skjermen
    private var leser: BilagLeser { BilagLeser.felles }
    @State private var vurderinger: [Int: BilagVurdering] = [:]
    @State private var lestAntall = 0
    @State private var visIngenTegn = false
    @State private var visAnnetBelop = false
    /// Det som skjedde i Nettside Kalender rundt datoen (0.18)
    @State private var kalender: [KalenderTreff] = []
    /// Bilag Brev har sendt til Fiken for denne innbetalingen (kontingentfordelingen fra forbundet, Tor 6.12.2026)
    @State private var kobling: BilagKobling?
    /// Innbetaling som er pengene tilbake for et kjøp (Tor 7.12.2026: leverandøren betalte tilbake uten kreditnota)
    @State private var tilbake: Tilbakebetalingstreff?
    /// Autolagring (Tor 7.12.2026): lagrer ikke før appen har fylt ut føringen og et eventuelt utkast er hentet inn
    @State private var autolagrer = false
    @State private var appFylte: [String: String] = [:]
    @State private var torsNokler: Set<String> = []
    /// Tor har valgt «Før som tilbakebetaling»: inntekten flyttes til kjøpets konto etter registreringen
    @State private var somTilbake = false
    /// Gjelder bare så lenge føringen står på mellomkontoen (velger Tor et annet bilag eller en annen konto, føres linja vanlig)
    private var tilbakeAktiv: Bool { somTilbake && konto?.kode == Tilbakebetaling.mellomkonto }

    private var detaljer: J? { m.detaljer[linje.id] }
    /// Bankkontoen linja ligger på
    private var bank: Bankkontovalg? { bankkonto ?? m.konto(for: linje) }
    @ObservedObject private var kortEiere = Kortbruk.delt
    private var status: Linjestatus { m.status(linje) }
    /// Kronene banken trakk. Et nytt kjøp føres i kroner mot en kronekonto: for kortkjøp i valuta («EUR 124.10 … Kurs:
    /// 10.9782») er `linje.belop` valutabeløpet, og kjøpet ble ellers ført på 124,10 kr i stedet for 1 362,40
    /// (feiljakt 13.12.2026 – tidligere slike kjøp står i Fiken i kroner). Betaling av et kjøp som alt finnes
    /// (Superføring.utfor) bruker fortsatt Fikens beløp i kjøpets valuta.
    private var belop: Double { abs(m.kroner(linje)) }
    private var mottaker: String? { detaljer?["motpartInfo"]["tekst"].s ?? linje.mottaker }
    /// Utbetaling (kjøp) eller innbetaling (inntekt)
    private var erUt: Bool { linje.belop < 0 }
    /// Fikens forslag er en betaling sendt med betalingsfil fra Fiken (regningen er registrert og betalt der)
    private var betaltMedFil: Bool {
        let e = detaljer?["aktivtForslag"]["eksisterendePosteringslinjeForslag"]
        return (e?["bkbfPosteringLinjer"].a ?? []).contains { p in
            ((p.v as? [String: Any]) ?? [:]).values.contains { ($0 as? String)?.localizedCaseInsensitiveContains("betalingsfil") == true }
        }
    }
    /// Ingen registrert handel å koble til: føres som nytt kjøp eller ny inntekt
    private var nyHandel: Bool {
        if case .kobleSjekk = status { return visNyHandel }
        return !status.erKlar && !status.erBetaling
    }
    /// Fiken foreslår en registrert betaling som avviker litt: skjemaet for nytt kjøp vises bare hvis Tor sier forslaget er feil
    /// (Tor 6.12.2026: «hvorfor står det legg til i Fiken her?» – regningen var allerede registrert og betalt fra Fiken)
    @State private var visNyHandel = false
    /// Redesign B (Tor 8.12.2026): hvilke steg som er åpne. Til appen har fylt ut, er stegene som mangler noe åpne;
    /// så låses valget, så et steg ikke klapper sammen midt i at Tor velger flere bilag.
    @State private var stegValg: [Int: Bool] = [:]
    /// «Bytt» på det valgte bilaget viser forslagene, e-posten og søket
    @State var visBilagValg = false
    @State var visValgtBilag = false
    /// Kontekst bak et trykk (Tor 8.12.2026: «la meg heller kunne klikke for å få frem kontekst»)
    @State private var visKalender = false
    @State private var visVedtak = false
    /// Utbetaling fra Vipps til foreningen: føres uten bilag, og overføres til arrangementet
    private var erVipps: Bool {
        !erUt && [mottaker, linje.tittel, linje.tekst].compactMap { $0 }.joined(separator: " ").lowercased().contains("vipps")
    }
    /// Kontoen Vipps-inntekten overføres til
    private static let arrangementKonto = "6861"
    /// Kontoen Vipps-inntekten ble ført på – det er den som skal tømmes til Arrangementer. Før sto 3908 fast, så en
    /// innbetaling ført på en annen inntektskonto fikk et internt bilag fra en konto den aldri sto på (feiljakt 13.12.2026)
    private var vippsFra: String { konto?.kode ?? "3908" }
    /// Det interne bilaget for Vipps-oppgjøret, samlet per konto
    private func vippsPostering(_ o: VippsOppgjor) -> [PosteringVisning.Linje] {
        var l: [PosteringVisning.Linje] = [
            .init(kode: vippsFra, navn: store.konto(vippsFra)?.navn ?? "Vipps-salg", debet: o.sumOverfort, kredit: nil),
            .init(kode: Self.arrangementKonto, navn: store.konto(Self.arrangementKonto)?.navn ?? "Arrangementer", debet: nil, kredit: o.sumOverfort),
        ]
        if o.sumGebyr7770 > 0 {
            l.append(.init(kode: VippsOppgjor.gebyrKonto, navn: store.konto(VippsOppgjor.gebyrKonto)?.navn ?? "Bank- og kortgebyr", debet: o.sumGebyr7770, kredit: nil))
            l.append(.init(kode: vippsFra, navn: store.konto(vippsFra)?.navn ?? "Vipps-salg", debet: nil, kredit: o.sumGebyr7770))
        }
        return l
    }
    private var omforingTekst: String {
        "Vipps \(arrangement.trimmingCharacters(in: .whitespaces)) – overført fra Vipps-salg"
    }

    var body: some View {
        skjermen
            // Et beløp Tor har sjekket i bilaget kommer fra serveren – vurder på nytt når det er hentet (18.12.2026)
            .onReceive(BilagInfoLager.delt.objectWillChange.debounce(for: .milliseconds(300), scheduler: RunLoop.main)) { _ in
                oppdaterVurderinger()
            }
    }

    @ViewBuilder private var skjermen: some View {
        #if os(macOS)
        // Mac (Tor 12.12.2026, skisse godkjent): føringen til venstre og det valgte bilaget åpent ved siden av,
        // så beløpet kan sjekkes uten å åpne og lukke bilaget
        HSplitView {
            skjema.frame(minWidth: 360, idealWidth: 460, maxHeight: .infinity)
            MacBilagRute(bilag: (bilag.map { [$0] } ?? []) + ekstraBilag)
                .frame(minWidth: 240, idealWidth: 380)
        }
        #else
        skjema
        #endif
    }

    /// Føringssiden – den samme på iPhone og Mac
    @ViewBuilder private var skjema: some View {
        Form {
            // Banklinja er fakta fra nettbanken: retning og beløp i farge, kan ikke endres
            // Redesign 11.12.2026 (Tor: «kortene tar for stor plass»): banklinja på én linje, låst; trykk viser nettbankteksten
            Section {
                BanklinjeKompakt(linje: linje, motpart: mottaker, bank: bank?.navn)
            }

            // Fra kurssiden (Tor 14.12.2026, skisse godkjent): kurset som egen del øverst med stor grønn knapp,
            // ikke gjemt i bilaglista
            if let bk = bekreftTilKurs {
                Section {
                    if !kursBekreftet && !kursErBekreftet {
                        Button {
                            bk.gjor()
                            withAnimation { kursBekreftet = true }
                        } label: {
                            KnappEtikett(tekst: "Hører til kurset", symbol: "checkmark.circle", hoyde: 40, fyll: true)
                        }
                        .buttonStyle(.borderedProminent).tint(.green)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                    } else {
                        Label("Bekreftet til \(bk.tittel)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                } header: {
                    Text(bk.tittel.prefix(1).uppercased() + bk.tittel.dropFirst())
                } footer: {
                    if !kursBekreftet && !kursErBekreftet { Text("Uten bilag – føres ikke i Fiken") }
                }
            }

            // Regningen er allerede registrert (ofte betalt fra Fiken med betalingsfil): bare koble, ikke registrere på nytt
            switch status {
            case .klar(_, .leggTil), .kobleSjekk:
                if !visNyHandel {
                    Section {
                        Label {
                            Text("Regningen er allerede registrert i Fiken\(betaltMedFil ? " og betalt derfra" : ""). Banklinja skal bare kobles til den – ikke registreres på nytt.")
                        } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                    }
                }
            default: EmptyView()
            }

            if case .henter = status {
                Section { HStack { ProgressView(); Text("Henter Fikens forslag …").foregroundStyle(.secondary) } }
            }

            // Pengene tilbake fra en leverandør (Tor 7.12.2026): sammenhengen, og én knapp som lager internt bilag
            if nyHandel && !erUt, let t = tilbake {
                TilbakebetalingSeksjon(t: t, linje: linje, valgt: tilbakeAktiv,
                                       bruk: { await brukTilbakebetaling(t) },
                                       angre: { somTilbake = false; if !t.erPar { bilag = nil }; utfylt = false; fyllUt() })
            }

            // Fiken har funnet et registrert kjøp: «Legg til»
            switch status {
            case .klar(let navn, .leggTil(let ider)), .kobleSjekk(let navn, let ider, _):
                Section {
                    eksisterende
                    Button {
                        bekreftLeggTil = (navn, .leggTil(ider: ider))
                    } label: {
                        HStack(spacing: 6) { Image(systemName: "link"); Text("Legg til – koble banklinja hit").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    if case .kobleSjekk = status, !visNyHandel {
                        Button("Forslaget er feil – før som nytt kjøp", systemImage: "plus.circle") { visNyHandel = true }
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Allerede registrert i Fiken")
                } footer: {
                    if case .kobleSjekk(_, _, let hvorfor) = status {
                        Text(hvorfor == "Annen dato"
                             ? "Samme beløp, men en annen dato enn i Fiken. Det er vanlig når regningen er betalt fra Fiken: banken bokfører den en dag eller to senere."
                             : "\(hvorfor) enn det som er registrert – sjekk at det er riktig.")
                    }
                }
            case .klar(let navn, let h), .betaling(let navn, let h, _):
                Section {
                    betalingsforslag
                    Button {
                        bekreftLeggTil = (navn, h)
                    } label: {
                        HStack(spacing: 6) { Image(systemName: "creditcard"); Text("Registrer betaling til \(navn)").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                } header: {
                    Text("Fikens forslag: betaling av registrert kjøp")
                } footer: {
                    if case .betaling(_, _, let hvorfor) = status, !hvorfor.isEmpty { Text("Fiken: \(hvorfor)") }
                }
            default:
                EmptyView()
            }

            // Et tidligere forsøk kan ha laget et utkast i Fiken – bilaget ligger da i utkastet, ikke i innboksen
            if nyHandel, !utkastListe.isEmpty {
                Section {
                    ForEach(utkastListe) { rad in
                        let u = rad.d
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Label(u["type"].s == "SALG" ? "Utkast til salg" : "Utkast til kjøp", systemImage: "doc.badge.clock")
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
                                Spacer()
                                if let k = u["konto"].s { KontoMerke(kode: k) }
                            }
                            if let t = u["tekst"].s, !t.isEmpty { Text(t).font(.subheadline) }
                            ForEach(Array(u["bilag"].a.enumerated()), id: \.offset) { _, f in
                                HStack(spacing: 10) {
                                    BilagBilde(sti: f["url"].s ?? "", navn: f["navn"].s ?? "Bilag", hoyde: 60)
                                        .frame(width: 48)
                                    Text(f["navn"].s ?? "Bilag").font(.footnote)
                                }
                            }
                        }
                        Button("Legg bilaget tilbake og slett utkastet", systemImage: "arrow.uturn.backward") { bekreftUtkast = rad }
                    }
                } header: {
                    Text("Påbegynt i Fiken")
                } footer: {
                    Text("Et tidligere forsøk på denne linja lagde et utkast i Fiken, og bilaget ligger i utkastet. Legg det tilbake, så blir det valgt her.")
                }
            }

            // Nytt kjøp eller ny inntekt (som «Registrer» i Fiken). Bilag er valgfritt for innbetalinger.
            if nyHandel {
                // Steg 1 – Bilag
                if stegApen(1) {
                    Section {
                    // Valgt bilag på én rad (Tor 11.12.2026); «Bytt» viser forslagene, e-posten og søket som før
                    if let b = bilag, !visBilagValg {
                        valgtBilagRad(b)
                        ForEach(ekstraBilag, id: \.["id"].i) { e in
                            Label(Bilagsnavn.tittel(e), systemImage: "paperclip")
                                .swipeActions { Button("Fjern", systemImage: "xmark", role: .destructive) { ekstraBilag.removeAll { $0["id"].i == e["id"].i } } }
                        }
                    } else {
                    if bilag != nil {
                        Button("Behold det valgte bilaget", systemImage: "chevron.up") { withAnimation { visBilagValg = false } }
                    }
                    // Appen leter, Tor velger: bilagene som kanskje passer som kort med miniatyr (designskissen 5.12.2026)
                    if !kort.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(kort) { k in
                                    let erValgt = erMed(k.d)
                                    // Trykk viser bilaget (der velger eller fjerner du det); hold inne for snarveier
                                    Button { forhandsvis = k } label: {
                                        BilagKort(d: k.d, hvorfor: k.hvorfor, valgt: erValgt, kilde: vurdering(k.d).kildeKort)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        if erValgt {
                                            Button("Fjern valget", systemImage: "xmark.circle") { fjernBilag(k.d) }
                                        } else if bilag == nil {
                                            Button("Velg dette bilaget", systemImage: "checkmark.circle") { velgBilag(k.d) }
                                        } else {
                                            Button("Velg dette også", systemImage: "plus.circle") { leggVed(k.d) }
                                            Button("Velg bare dette", systemImage: "checkmark.circle") { ekstraBilag = []; velgBilag(k.d) }
                                        }
                                        Button("Vis bilaget", systemImage: "doc.text.magnifyingglass") { forhandsvis = k }
                                    }
                                }
                            }
                        }
                        .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                    }
                    if let b = bilag {
                        NavigationLink {
                            bilagSkjerm(b)
                        } label: {
                            BilagBevisRad(d: b, vurdering: vurdering(b), valgt: true)
                        }
                        .swipeActions { Button("Fjern", systemImage: "xmark", role: .destructive) { bilag = nil } }
                        // Funnet i e-posten: hvor det kom fra og hvorfor det stemmer (Tor 10.12.2026, skissen)
                        if let f = fraEpost {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Fra e-posten: \(f.avsender) · \(datoTekst(f.dato))")
                                    Text("\(kr(f.belop)) står i \(f.indekser.count > 1 ? "vedleggene til sammen" : "vedlegget") · ikke brukt i Fiken")
                                        .font(.caption.weight(.semibold)).foregroundStyle(.green)
                                }
                            } icon: { Image(systemName: "envelope").foregroundStyle(.green) }
                            Button("Ikke dette bilaget", systemImage: "xmark.circle") {
                                Task {
                                    await EpostForslag.delt.avvis(f)
                                    fraEpost = nil
                                    ekstraBilag = []
                                    bilag = nil
                                }
                            }
                        }
                        ForEach(ekstraBilag, id: \.["id"].i) { e in
                            NavigationLink {
                                bilagSkjerm(e)
                            } label: {
                                Label {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(Bilagsnavn.tittel(e))
                                        Text("Legges også ved").font(.footnote).foregroundStyle(.secondary)
                                    }
                                } icon: { Image(systemName: "paperclip").foregroundStyle(.tint) }
                            }
                            .swipeActions { Button("Fjern", systemImage: "xmark", role: .destructive) { ekstraBilag.removeAll { $0["id"].i == e["id"].i } } }
                        }
                        Button(ekstraBilag.isEmpty ? "Fjern valgt bilag" : "Fjern alle \(ekstraBilag.count + 1) valgte bilag", systemImage: "xmark.circle") { ekstraBilag = []; bilag = nil }
                            .foregroundStyle(.red)
                    } else if henterEpost {
                        HStack { ProgressView(); Text("Henter bilaget fra e-posten").foregroundStyle(.secondary) }
                    } else if soker {
                        HStack { ProgressView(); Text("Leter etter bilag …").foregroundStyle(.secondary) }
                    } else if erVipps, let o = vippsOppgjor {
                        // Grønn når Vipps-rapporten er funnet og stemmer med utbetalingen (Tor 8.12.2026: «skal være grønn, ikke grå»).
                        // Trykk åpner Vipps-bilaget (PDF fra edge regnskap/vipps_bilag) i samme visning som andre bilag.
                        if o.deler.count == 1, let d = o.deler.first {
                            NavigationLink {
                                FikenBilagVisning(sti: "", navn: "Vipps-bilag \(d.arrangement)", vippsArrangement: d.arrangement)
                            } label: { vippsRad(o) }
                        } else {
                            vippsRad(o)
                            ForEach(o.deler) { d in
                                NavigationLink {
                                    FikenBilagVisning(sti: "", navn: "Vipps-bilag \(d.arrangement)", vippsArrangement: d.arrangement)
                                } label: {
                                    Label("Vipps-bilag \(d.arrangement)", systemImage: "doc.text").foregroundStyle(.primary)
                                }
                            }
                        }
                    } else if erVipps {
                        Label("Vipps-utbetalinger føres uten bilag – banklinja fra Vipps er dokumentasjonen.", systemImage: "info.circle")
                            .foregroundStyle(.secondary)
                    } else if !erUt {
                        Label("Ingen bilag valgt – velg et under. Alle linjer må ha bilag.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    } else {
                        Label("Ingen bilag valgt – velg et under. Alle linjer må ha bilag.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                        Button("Be om kvittering …", systemImage: "envelope") {
                            guard !henterKvitteringEpost else { return }
                            henterKvitteringEpost = true
                            Task {
                                let til = await m.epost(for: mottaker)
                                henterKvitteringEpost = false
                                kvittering = .lag(linje, mottaker: mottaker, epost: til)
                            }
                        }
                        .disabled(henterKvitteringEpost)
                    }
                    DisclosureGroup("Andre bilag (\(treffRader.filter { !erMed($0.d) }.count))") {
                        let ider = treffRader.map(\.id)
                        let lest = lestAntall
                        if lest < ider.count {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Leser bilagene på telefonen … \(lest) av \(ider.count)")
                                    .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                        let rader = vurderteRader.filter { !erMed($0.d) }
                        let passer = rader.filter { $0.v.harGrunn }
                        let annet = rader.filter { $0.v.annetBelop }
                        let ingen = rader.filter { !$0.v.harGrunn && !$0.v.annetBelop }
                        if passer.isEmpty && lest == ider.count {
                            Text("Ingen av bilagene har beløp, dato eller navn som passer med banklinja.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        ForEach(passer) { bevisRad($0) }
                        if !annet.isEmpty {
                            DisclosureGroup("Annet beløp i bilaget (\(annet.count))", isExpanded: $visAnnetBelop) {
                                ForEach(annet) { bevisRad($0) }
                            }
                        }
                        if !ingen.isEmpty {
                            DisclosureGroup("Uten tegn på at de passer (\(ingen.count))", isExpanded: $visIngenTegn) {
                                ForEach(ingen) { bevisRad($0) }
                            }
                        }
                        HStack {
                            TextField("Søk i innboksen", text: $egetSok).submitLabel(.search)
                                .onSubmit { Task { await sok(egetSok) } }
                        }
                    }
                    }
                    } header: {
                        Text("Bilag")
                    } footer: {
                        if bilag != nil && !visBilagValg { EmptyView() }
                        else if case .bilag(_, let h) = status, !h.isEmpty { Text("Fiken: \(h)") }
                        else if kort.isEmpty && !soker && !erVipps { Text("Ingen bilag i innboksen har samme beløp, dato eller navn. Søk under «Andre bilag».") }
                        else if !kort.isEmpty { Text("Trykk på et bilag for å se det og hvorfor appen tror det passer.") }
                    }

                    // Når bilaget mangler: det som er funnet i kasserer-e-posten og i meldingene (0.9)
                    if erUt && bilag == nil && !soker && !henterEpost {
                        FunnetSeksjon(linje: linje, mottaker: mottaker, hentet: { navn in await ventPaa(navn) },
                                      hentetFlere: { navnene in await velgFlere(navnene) })
                    }

                    // Vedtak i protokollen (0.21) – kontekst bak et trykk (Tor 8.12.2026: «la meg klikke for å få frem kontekst»)
                    if erUt && !vedtak.isEmpty {
                        Section {
                            KontekstKnapp(tittel: "Vedtak i protokollen", antall: vedtak.count, ikon: "building.columns", apen: $visVedtak)
                        }
                        if visVedtak {
                            VedtakSeksjon(treff: vedtak) { navn in await ventPaa(navn, ekstra: true) }
                        }
                    }
                }

                // Steg 2 – Føring: felt i appens farge kan endres. Dato, beløp og bankkonto står i banklinja øverst,
                // mva under «Slik føres det i Fiken».
                if stegApen(2) {
                    Section {
                    if !erUt {
                        NavigationLink {
                            KontaktVelger(tittel: "Fra", kontakter: store.data.kontakter, valgt: $betaler, leverandor: false)
                        } label: {
                            EndreFelt(etikett: "Kunde (fra)", verdi: betaler?.navn, tom: "Ingen – valgfritt")
                        }
                    }
                    // Etikett til venstre, verdien i appens farge – ingen blyant over ordet (Tor 11.12.2026)
                    // Hele teksten brytes over flere linjer – aldri kuttet (Tor 11.12.2026)
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("Beskrivelse")
                        TextField("Hva gjelder dette?", text: $beskrivelse, axis: .vertical)
                            .lineLimit(1...6)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(.tint)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    NavigationLink {
                        if erUt {
                            KontoVelger(kontoer: store.kostnadskontoer.isEmpty ? store.data.kontoer : store.kostnadskontoer, valgt: $konto,
                                        nokler: laeringsnokler, tittelord: Set(Store.ordnokler(beskrivelse)))
                        } else {
                            KontoVelger(kontoer: inntektsvalg, valgt: $konto,
                                        nokler: laeringsnokler, tittelord: Set(Store.ordnokler(beskrivelse)))
                        }
                    } label: {
                        KontoRadKompakt(konto: konto, plassTilHvorfor: konto?.kode == foreslattKonto && kontoHvorfor != nil)
                    }
                    // Hvorfor appen foreslo kontoen: bak et trykk, ikke som tekst (Tor 11.12.2026: «spar denne plassen»)
                    .overlay(alignment: .trailing) {
                        if konto?.kode == foreslattKonto, let h = kontoHvorfor { HvorforKnapp(tekst: h).padding(.trailing, 22) }
                    }
                    KontoAdvarsel(konto: konto, inntekt: !erUt)
                    // Hvem som hadde kortet (Tor 10.12.2026)
                    // Bare når bilaget mangler – da trengs den for å be om kvittering (Tor 11.12.2026)
                    if bilag == nil, let kort = Kortbruk.kort(i: linje.tekst) { KortholderFelt(kort: kort, dato: linje.dato) }
                    // Viderefakturering hører til føringen (flyttet hit fra egen seksjon i redesign B)
                    if erUt {
                        Toggle("Viderefakturer", isOn: $viderefakturer.animation())
                        if viderefakturer {
                            NavigationLink {
                                KontaktVelger(tittel: "Viderefakturer til", kontakter: store.kunder, valgt: $kunde, leverandor: false)
                            } label: {
                                EndreFelt(etikett: "Kunde", verdi: kunde?.navn, tom: "Velg")
                            }
                        }
                    }
                        // Kalenderen rundt datoen – kontekst bak et trykk (Tor 8.12.2026)
                        if erUt && !kalender.isEmpty {
                            KontekstKnapp(tittel: "I kalenderen", antall: kalender.count, ikon: "calendar", apen: $visKalender)
                        }
                    } header: {
                        ForingsHode(inntekt: !erUt)
                    } footer: {
                        // Erstatter stegkortet: sier hvorfor ✓ er grå
                        if !mangler.isEmpty {
                            Text("\(Image(systemName: "checkmark")) er grå: mangler \(listeTekst(mangler)).").foregroundStyle(.orange)
                        }
                    }
                    if visKalender && erUt && !kalender.isEmpty {
                        KalenderSeksjon(treff: kalender, valgt: beskrivelse) { brukKalender($0) }
                    }
                }

                // Steg 3 – Internt bilag (Vipps til Arrangementer, eller tilbakebetaling til kjøpets konto)
                if harInterntSteg && stegApen(3) {
                    Section {
                            if tilbakeAktiv, let t = tilbake, let k = t.konto {
                                PosteringVisning(linjer: [
                                    .init(kode: Tilbakebetaling.mellomkonto, navn: store.konto(Tilbakebetaling.mellomkonto)?.navn ?? "Annen driftsrelatert inntekt", debet: belop, kredit: nil),
                                    .init(kode: k, navn: store.konto(k)?.navn ?? "", debet: nil, kredit: belop),
                                ])
                            }
                            if erVipps { vippsInnhold }
                    } header: {
                        Text("Internt bilag")
                    } footer: {
                        if tilbakeAktiv, let t = tilbake, let k = t.konto {
                            Text("Føres rett etter inntekten, samme dato. Til sammen: \(kr(belop)) inn på banken og tilbake på \(k) – \(Tilbakebetaling.mellomkonto) går i null.")
                        } else if erVipps {
                            vippsFooter
                        }
                    }
                }


                // Posteringen før ✓: debet og kredit, som bilagsjournalen i Fiken
                if let konto, let bank {
                    // To korte rader (Tor 11.12.2026: «mye dødplass og rare linjeskift og streker»)
                    Section {
                        if erUt {
                            PosteringRad(side: "Debet", kode: konto.kode, navn: nil, belop: belop)
                            PosteringRad(side: "Kredit", kode: bank.kontokode, navn: bank.navn, belop: belop)
                        } else {
                            PosteringRad(side: "Debet", kode: bank.kontokode, navn: bank.navn, belop: belop)
                            PosteringRad(side: "Kredit", kode: konto.kode, navn: nil, belop: belop)
                        }
                    } header: {
                        Text(erUt ? "Slik føres det i Fiken · uten mva" : "Slik føres det i Fiken · utenfor mva")
                    }
                }

                // Mer (redesign B, Tor 8.12.2026): det som sjelden brukes, samlet på én rad nederst
                // Sjelden brukt: to små knapper nederst, uten å folde ut noe (Tor 11.12.2026)
                Section {
                    HStack {
                        Button("Lagre som utkast", systemImage: "doc.badge.clock") { Task { await registrer(ferdig: false) } }
                            .disabled(jobber || konto == nil)
                        Spacer()
                        ignorerKnapp
                    }
                    .buttonStyle(.borderless)
                    .font(.subheadline)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                }
            } else {
                // Ignorer som vanlig rad nederst, ikke i en «…»-meny i søylen (Tor 5.12.2026)
                Section { ignorerKnapp }
            }

            if let feil { Section { Text(feil).foregroundStyle(.red) } }
        }
        .navigationTitle(okt?.tittel ?? linje.tittel)
        .tittelInline()
        .toolbar {
            if nyHandel {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if okt?.direkte == true { Task { await registrer(ferdig: true) } } else { bekreftRegistrer = true }
                    } label: {
                        if jobber { ProgressView() } else { Label("Registrer", systemImage: "checkmark") }
                    }
                    .disabled(jobber || !mangler.isEmpty)
                    // ⌘↩ på Mac (og med tastatur på iPhone)
                    .keyboardShortcut(.return, modifiers: .command)
                }
            }
        }
        .sheet(item: $kvittering) { KvitteringArk(f: $0) }
        // Velger Tor et annet bilag under «Bytt», går raden tilbake til én linje
        .onChange(of: bilag?["id"].i) { _, _ in visBilagValg = false }
        .navigationDestination(isPresented: $visValgtBilag) {
            if let b = bilag { bilagSkjerm(b) }
        }
        .sheet(item: $forhandsvis) { k in
            let erValgt = erMed(k.d)
            NavigationStack {
                // Bevisene som innhold over bilaget, så Tor kan sjekke dem mot det han ser
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Banklinja: \(kr(belop)) · \(datoTekst(linje.dato))")
                            .font(.caption.weight(.semibold)).monospacedDigit()
                        BevisListe(bevis: vurdering(k.d).bevis)
                        // Flere bilag på samme linje (Tor 7.12.2026): «Velg også» legger til, denne bytter ut
                        if !erValgt, bilag != nil {
                            Button("Velg bare dette – ta bort \(ekstraBilag.isEmpty ? "det som er valgt" : "de \(ekstraBilag.count + 1) som er valgt")") {
                                ekstraBilag = []; velgBilag(k.d); forhandsvis = nil
                            }
                            .font(.footnote).padding(.top, 4)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(Color(.secondarySystemBackground))
                    bilagSkjerm(k.d, visLukk: false)
                }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Lukk") { forhandsvis = nil } }
                        ToolbarItem(placement: .confirmationAction) {
                            if erValgt {
                                Button("Fjern valget", role: .destructive) { fjernBilag(k.d); forhandsvis = nil }
                            } else if bilag == nil {
                                Button("Velg") { velgBilag(k.d); forhandsvis = nil }
                            } else {
                                Button("Velg også") { leggVed(k.d); forhandsvis = nil }
                            }
                        }
                    }
            }
            .arkStorrelse()
        }
        .confirmationDialog("Legge bilaget tilbake?", isPresented: Binding(get: { bekreftUtkast != nil }, set: { if !$0 { bekreftUtkast = nil } }),
                            titleVisibility: .visible, presenting: bekreftUtkast) { rad in
            Button("Legg tilbake og slett utkastet") { Task { await hentFraUtkast(rad.d) } }
            Button("Avbryt", role: .cancel) {}
        } message: { _ in
            Text("Bilaget flyttes tilbake til Fiken-innboksen og velges på denne linja. Utkastet slettes – ingenting er ført fra det.")
        }
        .confirmationDialog(erUt ? "Registrere kjøpet?" : "Registrere inntekten?", isPresented: $bekreftRegistrer, titleVisibility: .visible) {
            Button("Registrer \(kr(belop))") { Task { await registrer(ferdig: true) } }
            Button("Avbryt", role: .cancel) {}
        } message: {
            if erUt {
                Text("\(konto?.visning ?? "") · \(beskrivelse)\(bilagNavn.map { "\nBilag: \($0)" } ?? "")\(viderefakturer ? "\nViderefaktureres til \(kunde?.navn ?? "")" : "")\nBanklinjen kvitteres ut.")
            } else {
                Text("\(konto?.visning ?? "") · \(beskrivelse)\(betaler.map { "\nFra \($0.navn)" } ?? "")\(bilagNavn.map { "\nBilag: \($0)" } ?? "")\(erVipps && vippsOverfor ? "\nOverføres til Arrangementer: \(arrangement)" : "")\(tilbakeAktiv ? "\nFlyttes tilbake til \(tilbake?.konto ?? "kjøpets konto")" : "")\nBanklinjen kvitteres ut.")
            }
        }
        .confirmationDialog("Føre linjen?", isPresented: Binding(get: { bekreftLeggTil != nil }, set: { if !$0 { bekreftLeggTil = nil } }),
                            titleVisibility: .visible, presenting: bekreftLeggTil) { k in
            Button("\(k.handling.etikett): \(k.navn)") { Task { await utfor(k.handling) } }
            Button("Avbryt", role: .cancel) {}
        } message: { k in
            if case .betaling = k.handling {
                Text("Betalingen registreres på kjøpet, og banklinjen forsvinner fra Superføring.")
            } else {
                Text("Banklinjen kobles til det registrerte kjøpet og forsvinner fra Superføring.")
            }
        }
        .disabled(jobber)
        .task { await forbered() }
        .onDisappear { if !arrEndret.isEmpty { Task { await lagreArrangement() } } }
        .onChange(of: visNyHandel) { _, ny in if ny { Task { await forbered() } } }
        .onChange(of: utfylt && !soker, initial: true) { _, klar in
            if klar && stegValg.isEmpty { for n in 1...3 { stegValg[n] = !stegFerdig(n) } }
        }
        .onChange(of: autolagretFelt) { _, _ in autolagre() }
        .task(id: beskrivelse) {
            // Vent til Tor har stoppet å skrive, så kontoen ikke hopper for hver bokstav
            guard beskrivelse != tittelFraApp else { return }
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { foreslaFraTittel() }
        }
        // Les bilagene (de mest lovende først) så bevisene kan vises; huskes på telefonen
        .onReceive(BilagLeser.felles.objectWillChange.debounce(for: .milliseconds(400), scheduler: RunLoop.main)) { _ in
            oppdaterVurderinger()
        }
        .onReceive(BilagKildeLeser.felles.objectWillChange.debounce(for: .milliseconds(300), scheduler: RunLoop.main)) { _ in
            oppdaterVurderinger()
        }
        .onChange(of: treffRader.map(\.id)) { _, _ in oppdaterVurderinger() }
        .onChange(of: bilag?["id"].i) { _, _ in
            // Fjernes hovedbilaget, blir det første som legges ved det nye bilaget
            if bilag == nil, !ekstraBilag.isEmpty { bilag = ekstraBilag.removeFirst() }
            oppdaterVurderinger()
        }
        .task(id: treffRader.map(\.id)) {
            oppdaterVurderinger()
            let forst = treffRader.sorted { poeng($0.d) > poeng($1.d) }.map(\.d)
            // Hvor bilagene kom fra (e-posten), de mest lovende først – samtidig med lesingen (0.20)
            async let kilder: Void = BilagKildeLeser.felles.hent(Array(((bilag.map { [$0] } ?? []) + forst).prefix(10)), dato: linje.dato)
            await leser.les((bilag.map { [$0] } ?? []) + forst, web: web)
            await kilder
        }
    }

    // MARK: Visning av forslaget om registrert kjøp

    @ViewBuilder private var eksisterende: some View {
        let e = detaljer?["aktivtForslag"]["eksisterendePosteringslinjeForslag"]
        ForEach((e?["bkbfPosteringLinjer"].a ?? []).compactMap { p in p["id"].i.map { JRad(id: $0, d: p) } }) { rad in
            let p = rad.d
            VStack(alignment: .leading, spacing: 2) {
                Text(e?["evtKontakt"]["navn"].s ?? "Registrert kjøp")
                Text("\(datoTekst(p["dato"].s)) · \(kr(p["belop"].d))").font(.subheadline).monospacedDigit()
                Text(p["posteringTekst"].s ?? "").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var betalingsforslag: some View {
        let h = detaljer?["aktivtForslag"]["handel"]
        VStack(alignment: .leading, spacing: 2) {
            Text((h?["linjer"].a.compactMap { $0["beskrivelse"].s }.joined(separator: ", ")).flatMap { $0.isEmpty ? nil : $0 } ?? "Registrert kjøp")
            Text("Kjøp \(datoTekst(h?["dato"].s)) · \(kr(h?["totalBruttoNok"].d)) · gjenstår \(kr(h?["restbelopNok"].d))")
                .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    /// Kortene øverst: det valgte bilaget først, så treffene (samme beløp først)
    private var kort: [BilagKortRad] {
        var sett = Set<Int>()
        var ut: [BilagKortRad] = []
        if let b = bilag, let id = b["id"].i, sett.insert(id).inserted {
            let v = vurdering(b)
            let hvorfor = erKoblet(b) ? koblingTekst : (v.annetBelop ? "Valgt – annet beløp" : (v.kort ?? (status.harBilag ? "Fikens forslag" : "Valgt")))
            ut.append(BilagKortRad(id: id, d: b, hvorfor: hvorfor))
        }
        // Bare bilag appen kan forklare (beløp, dato, navn). Resten ligger under «Andre bilag».
        for t in treff.sorted(by: { poeng($0["dokument"]) > poeng($1["dokument"]) }) {
            guard let id = t["dokument"]["id"].i, let grunn = grunn(t), sett.insert(id).inserted else { continue }
            ut.append(BilagKortRad(id: id, d: t["dokument"], hvorfor: grunn))
        }
        return Array(ut.prefix(8))
    }

    /// Hvorfor et bilag kan passe: samme beløp, dato nær banklinja eller samme navn. nil = ingen grunn.
    /// Bilaget kan ikke høre til linja: kjent beløp som er et annet, eller en leverandørfaktura på en innbetaling
    private func motsier(_ d: J) -> Bool {
        if let b = d["gjettetInfo"]["belop"].d, b > 0, abs(b - belop) > 1 { return true }
        if !erUt, d["faktura"].b, d["gjettetInfo"]["belop"].d == nil { return true }
        // Datoen i bilagsnavnet er langt fra banklinja (Tor 11.12.2026: «TU abonnement 50 kr 23.09.2026» ble valgt
        // for Google Cloud 50 kr 25.11 bare fordi beløpet var likt)
        if let l = dag(linje.dato) {
            let navn = [Bilagsnavn.tittel(d), d["navn"].s, d["fil"]["name"].s].compactMap { $0 }.joined(separator: " ")
            // Serverens dato for bilaget først (samme som bilagsraden, Tor kan rette den) – 13.12.2026
            let datoer = BilagInfoLager.delt.dato("innboks:\(d["id"].i ?? -1)").map { [$0] }
                ?? KursBilagFinner.datoer(i: navn).compactMap { y, mo, dg -> Date? in
                guard let y else { return nil }
                return Calendar.current.date(from: DateComponents(year: y, month: mo, day: dg))
            }
            // Fakturaer betales ofte 30–60 dager etter fakturadatoen, så de får romsligere grense (gjennomgang 12.12.2026)
            let grense: TimeInterval = (d["faktura"].b ? 75 : 20) * 86_400
            if !datoer.isEmpty, datoer.allSatisfy({ abs($0.timeIntervalSince(l)) > grense }) { return true }
        }
        return false
    }

    /// Hvor godt et bilag passer (beløp i bilaget > Fikens beløp > navn > dato); annet beløp nederst
    private func poeng(_ d: J) -> Int { vurdering(d).poeng }

    /// Kortgrunnen: bare bilag med en grunn som ikke motsies av beløpet
    private func grunn(_ t: J) -> String? {
        let d = t["dokument"]
        if motsier(d) { return nil }
        let v = vurdering(d)
        return v.harGrunn ? v.kort : nil
    }

    /// Beviset for ett bilag: beløp, dato og ord, med linja i bilaget der det står (BilagBevis.swift)
    private func vurdering(_ d: J) -> BilagVurdering {
        let id = d["id"].i ?? -1
        if let v = vurderinger[id] { return v }
        return beregn(d, fiken: false)
    }

    private func beregn(_ d: J, fiken: Bool) -> BilagVurdering {
        let id = d["id"].i ?? -1
        return Bilagsvurdering.vurder(d, innhold: leser.innhold[id], leses: leser.leser.contains(id), banklinje: linje,
                                      belop: belop, mottaker: mottaker, fikenBelopTreff: fiken,
                                      kilde: BilagKildeLeser.felles.kilde(id),
                                      serverDato: BilagInfoLager.delt.info["innboks:\(id)"]?.dato,
                                      sjekketBelop: BilagInfoLager.delt.sjekketBelop("innboks:\(id)"))
    }

    /// Regner ut alle vurderingene én gang (ikke for hver tegning av skjermen)
    private func oppdaterVurderinger() {
        var ny: [Int: BilagVurdering] = [:]
        for t in treff {
            let d = t["dokument"]
            guard let id = d["id"].i, ny[id] == nil else { continue }
            ny[id] = beregn(d, fiken: t["belopTreff"].b)
        }
        if let b = bilag, let id = b["id"].i, ny[id] == nil { ny[id] = beregn(b, fiken: false) }
        vurderinger = ny
        lestAntall = leser.lest(av: treffRader.map(\.id))
    }

    private struct VurdertRad: Identifiable {
        let id: Int
        let d: J
        let v: BilagVurdering
    }

    /// Alle treffene med bevis, best først
    private var vurderteRader: [VurdertRad] {
        treffRader.map { VurdertRad(id: $0.id, d: $0.d, v: vurdering($0.d)) }.sorted { $0.v.poeng > $1.v.poeng }
    }

    /// Trykk viser bilaget med bevisene øverst (der velger du det); sveip til høyre velger med en gang
    @ViewBuilder private func bevisRad(_ r: VurdertRad) -> some View {
        Button { forhandsvis = BilagKortRad(id: r.id, d: r.d, hvorfor: r.v.kort) } label: {
            BilagBevisRad(d: r.d, vurdering: r.v)
        }
        .foregroundStyle(.primary)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button(bilag == nil ? "Velg" : "Velg også", systemImage: bilag == nil ? "checkmark.circle" : "plus.circle") { leggVed(r.d) }.tint(.accentColor)
        }
        .contextMenu {
            if bilag == nil {
                Button("Velg dette bilaget", systemImage: "checkmark.circle") { velgBilag(r.d) }
            } else {
                Button("Velg dette også", systemImage: "plus.circle") { leggVed(r.d) }
                Button("Velg bare dette", systemImage: "checkmark.circle") { ekstraBilag = []; velgBilag(r.d) }
            }
            Button("Vis bilaget", systemImage: "doc.text.magnifyingglass") { forhandsvis = BilagKortRad(id: r.id, d: r.d, hvorfor: r.v.kort) }
        }
    }

    private func listeTekst(_ a: [String]) -> String {
        a.count <= 1 ? (a.first ?? "") : a.dropLast().joined(separator: ", ") + " og " + a.last!
    }

    /// Det som må på plass før ✓ kan trykkes
    private var mangler: [String] {
        var a: [String] = []
        if bilag == nil && !erVipps && !utenKvittering { a.append("bilag") }
        // Et forhåndsvalgt bilag uten selve fila fra Fiken (søket feilet) ble før ført uten vedlegg, selv om
        // siden viste det som valgt – bare bilag med fil sendes med
        if let b = bilag, b["fil"].v == nil, !erVipps, !utenKvittering { a.append("bilagsfila fra Fiken (velg bilaget på nytt)") }
        if erVipps && vippsOverfor && arrangement.trimmingCharacters(in: .whitespaces).isEmpty { a.append("hvilket arrangement") }
        if konto == nil { a.append("konto") }
        else if !erUt, let k = konto, !inntektsvalg.contains(where: { $0.kode == k.kode }) { a.append("en inntektskonto") }
        if beskrivelse.trimmingCharacters(in: .whitespaces).isEmpty { a.append("beskrivelse") }
        if erUt && viderefakturer && kunde == nil { a.append("kunde å viderefakturere til") }
        return a
    }

    private var bilagNavn: String? {
        guard let b = bilag else { return nil }
        return Bilagsnavn.tittel(b)
    }

    /// Bilagstreffene med dokument-id som ID, så listen ikke hopper
    private var treffRader: [JRad] {
        var sett = Set<Int>()
        return treff.compactMap { t in
            guard let id = t["dokument"]["id"].i, sett.insert(id).inserted else { return nil }
            return JRad(id: id, d: t["dokument"])
        }
    }

    // MARK: Utfylling

    private func forbered() async {
        // Det appen fylte ut, huskes som utgangspunkt: bare det Tor endrer etterpå autolagres (Tor 11.12.2026 –
        // gammel utfylling (7710, «Epost-emne: …») ble lagret som «Ditt valg» og slo ut KI-sjekkens forslag)
        // Feltene Tor selv hadde endret (hentet fra autolagringen) regnes ikke som appens – de lagres videre
        defer { appFylte = autolagretFelt.filter { !torsNokler.contains($0.key) }; autolagrer = true }
        if detaljer == nil, let d = try? await web.get("bank/bkbf/linjer/\(linje.id)") { m.detaljer[linje.id] = d }
        // Trenger ikke svaret: sendes uten å vente, så utfyllingen ikke står og venter på Fiken
        Task { try? await web.post("bank/bkbf/hentEventuellManglendeFolioMetadata/\(linje.id)", [String: Any]()) }
        guard nyHandel else { vedtak = await VedtakSeksjon.hent(linje, mottaker: linje.mottaker); return }
        // Klare bilag: bilaget og føringen er alt funnet – vis dem med en gang, ikke «Mangler bilag» mens Fiken søker
        // (Tor 11.12.2026: «Denne var jo ikke klar?» – siden sto oransje til Fikens bilagssøk kom tilbake)
        if bilag == nil, let id = forvalgtBilag, let b = store.data.innboks.first(where: { $0.document_id == id }) {
            bilag = J(["id": id, "navn": b.navn ?? b.filnavn ?? "", "beskrivelse": b.beskrivelse ?? ""] as [String: Any])
        }
        if let f = forslag, erUt { bruk(f) }
        // Hentet i bakgrunnen da lista ble lastet (Tor 10.12.2026) – ellers alle kallene samtidig nå
        let f = await BanklinjeForarbeid.delt.resultat(for: linje, mottaker: mottaker, web: web)
        // Utkast som Fiken selv sier hører til en annen banklinje, vises ikke her: de ble funnet på beløpet alene, og
        // «Legg bilaget tilbake og slett utkastet» kunne slette et utkast fra en annen linje (feiljakt 13.12.2026)
        utkastListe = f.utkast.filter { rad in
            guard let v = rad.d.v, JSONSerialization.isValidJSONObject(v),
                  let d = try? JSONSerialization.data(withJSONObject: v), let t = String(data: d, encoding: .utf8),
                  t.contains("\"kontoutskriftAnalysertLinje\"") else { return true }
            return t.range(of: "\"kontoutskriftAnalysertLinje\":\\s*\(linje.id)(?![0-9])", options: .regularExpression) != nil
        }
        // Fikens eget forslag velges bare når beløpet ikke motsier det (Tor 5.12.2026: Google-faktura på noen
        // hundrelapper foreslått til en innbetaling på 184 000 kr)
        treff = f.treff
        if !f.sokt { await sok(linje.tekst) }
        vedtak = f.vedtak
        // Bilaget Tor kom fra (Innboks eller kurssiden) velges først
        // Bytt det foreløpige bilaget (fra innboks-lista) med Fikens fulle dokument når det finnes
        if let id = forvalgtBilag, bilag == nil || (bilag?["id"].i == id && bilag?["fil"].v == nil) {
            if let t = treff.first(where: { $0["dokument"]["id"].i == id }) {
                bilag = t["dokument"]
            } else if let r = try? await web.post("ai?cmd=sokEtterBilag", ["belop": linje.belop, "dato": linje.dato, "linjetekst": ""]),
                      let t = r.a.first(where: { $0["dokument"]["id"].i == id }) {
                treff.append(t)
                bilag = t["dokument"]
            }
        }
        if case .bilag(let d, _) = status, bilag == nil, !motsier(d) { bilag = d }
        if !erUt, bilag == nil { await brukKobling(f.koblinger) }
        if bilag == nil, let beste = treff.first(where: { $0["belopTreff"].b && !motsier($0["dokument"]) }) { bilag = beste["dokument"] }
        kalender = f.kalender
        tilbake = f.tilbake
        // Paret (samme beløp ut og inn) finnes først når utbetalingen er ført – forarbeidet kan være lagret fra før
        // (Tor 11.12.2026: førte en utgift og så åpnet innbetalingen). Ett lite kall, bare for innbetalinger.
        if !erUt, tilbake == nil { tilbake = await Tilbakebetaling.hent(linje, navn: [mottaker]) }
        // Fra lageret som samle-flisen fylte for alle linjene på én gang (Tor 10.12.2026) – ikke slått opp per linje
        if erVipps, let o = f.vipps ?? VippsSamleModell.delt.oppgjor[linje.id] {
            vippsOppgjor = o
            arrangement = o.deler.map(\.arrangement).joined(separator: " + ")
        }
        fyllUt()
        // Beskrivelsen skal si hvilket arrangement salget gjaldt (Tor 8.12.2026: «ordet som beskriver arrangementet må stå»)
        // Vipps-oppgjøret er fasit: teksten lært fra en tidligere Vipps-føring (f.eks. «Vipps-salg NLF Sommerfest 6.6.2026»)
        // skal aldri stå på en utbetaling for et annet arrangement (Tor 10.12.2026: «Du skriver først årsfest og så sommerfest»)
        if erVipps, let o = vippsOppgjor {
            beskrivelse = "Vipps-salg \(o.arrangementer)"
            tittelFraApp = beskrivelse
            kontoHvorfor = "Utbetaling fra Vipps for \(o.arrangementer) (Vipps-rapporten)"
        }
        if let kt = kursTekst, erUt { brukKurs(kt) }
        if utenKvittering { viderefakturer = false }
        if let f = forslag, erUt { bruk(f) }
        hentAutolagret()
        // Hører innbetalingen sammen med en ført utbetaling (Tor 11.12.2026: «du VET at de to henger sammen»):
        // foreslå samme konto med en gang, så de nuller hverandre ut. Bilaget er alt valgt.
        // Har Tor selv valgt en annen konto (autolagret), står hans valg
        let torsValg = kontoHvorfor?.hasPrefix("Ditt valg") == true && konto?.kode != Tilbakebetaling.mellomkonto
        if !erUt, let t = tilbake, t.erPar, bilag != nil, !somTilbake, !torsValg {
            await brukTilbakebetaling(t)
        }
        // Autolagret tekst fra før rettingen kan også ha feil arrangement – behold bare Tors egen tekst
        if erVipps, let o = vippsOppgjor, beskrivelse.lowercased().hasPrefix("vipps-salg"),
           !o.deler.contains(where: { beskrivelse.localizedCaseInsensitiveContains($0.arrangement) }) {
            beskrivelse = "Vipps-salg \(o.arrangementer)"
            tittelFraApp = beskrivelse
        }
        await brukEpostForslag()
    }

    /// Bilaget fra e-posten (funnet for alle linjene på én gang): legges i Fiken-innboksen og velges, så linja er klar.
    /// Sendt én gang per vedlegg – åpnes linja igjen, hentes det bare fra innboksen.
    private func brukEpostForslag() async {
        guard erUt, bilag == nil, !henterEpost, let f = EpostForslag.delt.forslag[linje.id] else { return }
        henterEpost = true
        defer { henterEpost = false }
        do {
            for (i, indeks) in f.indekser.enumerated() {
                let nokkel = "epost-sendt-v1:\(f.uid)-\(indeks)"
                var navn = f.navn[i]
                if !UserDefaults.standard.bool(forKey: nokkel) {
                    let d: Data
                    do { d = try await API.mottak("epost-til-fiken", ["uid": f.uid, "indeks": indeks]).0 }
                    catch {
                        // Uvisst om fila kom fram (tidsavbrudd): ikke send den blindt en gang til neste gang linja åpnes
                        // (regnskap-mottak svarer 500 på alle egne feil, også «fant ikke e-posten» – de er ikke uvisse)
                        if FikenWeb.uklart(error), (error as? API.Feil)?.kode != 500 { UserDefaults.standard.set(true, forKey: nokkel) }
                        throw error
                    }
                    if let n = (try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["filnavn"] as? String { navn = n }
                    UserDefaults.standard.set(true, forKey: nokkel)
                }
                await ventPaa(navn, ekstra: i > 0)
            }
            if bilag != nil { fraEpost = f }
        } catch {
            feil = "Fikk ikke hentet bilaget fra e-posten: \(norskFeil(error))"
        }
    }

    // MARK: Autolagring (Tor 7.12.2026) – det Tor har skrevet og valgt overlever Tilbake

    private var autolagringId: String { "banklinje-v2:\(linje.id)" }
    /// Før 11.12.2026 ble også appens egen utfylling lagret – derfra tas bare bilagene og kundene med
    private var gammelAutolagringId: String { "banklinje:\(linje.id)" }

    /// Det som lagres: bare feltene Tor kan endre
    private var autolagretFelt: [String: String] {
        var f: [String: String] = ["beskrivelse": beskrivelse, "viderefakturer": viderefakturer ? "1" : "0", "arrangement": arrangement]
        if let konto { f["konto"] = konto.kode }
        if let kunde { f["kunde"] = String(kunde.id) }
        if let betaler { f["betaler"] = String(betaler.id) }
        if let id = bilag?["id"].i { f["bilag"] = String(id) }
        let ekstra = ekstraBilag.compactMap { $0["id"].i }.map(String.init)
        if !ekstra.isEmpty { f["ekstra"] = ekstra.joined(separator: ",") }
        return f
    }

    private func hentAutolagret() {
        if var gammel = Autolagring.hent(gammelAutolagringId) {
            gammel["beskrivelse"] = nil
            gammel["konto"] = nil
            Autolagring.slett(gammelAutolagringId)
            if Autolagring.hent(autolagringId) == nil, gammel.keys.contains(where: { $0 != "_tid" }) { Autolagring.lagre(autolagringId, gammel) }
        }
        guard let f = Autolagring.hent(autolagringId) else { return }
        torsNokler = Set(f.keys).subtracting(["_tid"])
        // Et gammelt autolagret e-postemne («Epost-emne: …») tas ikke tilbake (Tor 11.12.2026)
        if let b = f["beskrivelse"], !b.isEmpty, !Bilagsnavn.erEpostemne(b) { beskrivelse = b; tittelFraApp = b }
        if let k = f["konto"].flatMap({ store.konto($0) }) { konto = k; foreslattKonto = k.kode; kontoHvorfor = "Ditt valg – lagret automatisk" }
        if let v = f["viderefakturer"] { viderefakturer = v == "1" }
        if let a = f["arrangement"], !a.isEmpty { arrangement = a }
        if let id = f["kunde"].flatMap(Int.init) { kunde = store.data.kontakter.first { $0.id == id } }
        if let id = f["betaler"].flatMap(Int.init) { betaler = store.data.kontakter.first { $0.id == id } }
        let dok = treff.map { $0["dokument"] }
        if let id = f["bilag"].flatMap(Int.init), let d = dok.first(where: { $0["id"].i == id }), !motsier(d) { bilag = d }
        let ekstra = Set((f["ekstra"] ?? "").split(separator: ",").compactMap { Int($0) })
        if !ekstra.isEmpty { ekstraBilag = dok.filter { ekstra.contains($0["id"].i ?? -1) && $0["id"].i != bilag?["id"].i } }
    }

    private func autolagre() {
        guard autolagrer, nyHandel else { return }
        // Bare feltene Tor har endret fra det appen fylte ut
        let endret = autolagretFelt.filter { appFylte[$0.key] != $0.value }
        if endret.isEmpty { Autolagring.slett(autolagringId) } else { Autolagring.lagre(autolagringId, endret) }
    }

    /// Forslaget fra klare bilag: kurs gir 6864, kursnavn med kategori og viderefakturering til forbundet;
    /// ellers kontoen og teksten appen fant i bilaget, når siden ikke fant noe bedre selv
    private func bruk(_ f: KlartForslag) {
        if let kt = f.kurs {
            brukKurs(kt, kategori: f.kategori)
            kontoHvorfor = f.hvorfor
        } else if konto == nil || konto?.kode == f.konto, let kode = f.konto, let k = store.konto(kode) {
            konto = k
            foreslattKonto = k.kode
            kontoHvorfor = f.hvorfor
            if let b = f.beskrivelse, !b.isEmpty, !Bilagsnavn.erEpostemne(b), beskrivelse == (mottaker ?? linje.tittel) || beskrivelse.isEmpty {
                beskrivelse = b
                tittelFraApp = b
            }
        }
    }

    /// Kurskostnad (fra kurssiden): 6864, kursnavnet i beskrivelsen og viderefakturering til forbundet som standard
    private func brukKurs(_ kt: String, kategori: Kurs.Kategori? = nil) {
        if let k = store.konto("6864") { konto = k; foreslattKonto = k.kode; kontoHvorfor = "Kostnad for \(kt)" }
        let alt = [bilag?["beskrivelse"].s, bilag?["navn"].s, linje.tekst, mottaker].compactMap { $0 }.joined(separator: " ")
        // Kategorien fra det telefonen leste i kvitteringen vinner – filnavnet («receipt_….pdf») sier ofte ingenting
        let kat = kategori ?? Kurs.kategori(tekst: alt, leverandor: mottaker ?? "")
        beskrivelse = kat == .annet || kat == .lokale ? kt : "\(kt) \(kat.rawValue.lowercased())"
        tittelFraApp = beskrivelse
        viderefakturer = true
        if kunde == nil { kunde = store.kunder.first { $0.navn.localizedCaseInsensitiveContains("lokomotivførerforbund") } }
    }

    // MARK: Bilag sendt fra Brev

    /// Brev sendte kontingentfordelingen til Fiken og la Oslo-beløpet i regnskap_bilag_kobling:
    /// finn det dokumentet i Fiken-innboksen og velg det (også om Fiken har gjettet et annet beløp i tabellen)
    private func brukKobling(_ liste: [BilagKobling]) async {
        for k in liste where k.brukt_kal == nil || k.brukt_kal == linje.id {
            kobling = k
            if let t = treff.first(where: { passer($0["dokument"], k) }) { bilag = t["dokument"]; return }
            // Ikke blant treffene: søk etter filnavnet (Fiken trenger litt tid på å ta imot e-posten)
            if let r = try? await web.post("ai?cmd=sokEtterBilag", ["belop": linje.belop, "dato": linje.dato, "linjetekst": k.filnavn]),
               let t = r.a.first(where: { passer($0["dokument"], k) }) {
                treff.append(t)
                bilag = t["dokument"]
                return
            }
        }
        if bilag == nil { kobling = nil }
    }

    /// Samme dokument som Brev sendte: filnavnet (uten .pdf) eller emnet står i navnet i Fiken-innboksen
    private func passer(_ d: J, _ k: BilagKobling) -> Bool {
        func ren(_ s: String?) -> String {
            (s ?? "").lowercased().replacingOccurrences(of: ".pdf", with: "")
                .replacingOccurrences(of: #"^((vs|fw|fwd|sv|re):\s*)+"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }
        let navn = [d["navn"].s, d["fil"]["name"].s, d["beskrivelse"].s].map(ren).filter { $0.count >= 6 }
        let mal = [ren(k.filnavn), ren(k.emne)].filter { $0.count >= 6 }
        return navn.contains { n in mal.contains { n.contains($0) || $0.contains(n) } }
    }

    private func erKoblet(_ d: J) -> Bool { kobling.map { passer(d, $0) } ?? false }

    private var koblingTekst: String {
        guard let k = kobling else { return "Valgt" }
        let navn = k.filnavn.replacingOccurrences(of: ".pdf", with: "", options: .caseInsensitive)
        return k.belop != nil ? "Sendt fra Brev: \(navn) – \(kr(belop)) står på Oslo-linja"
                              : "Sendt fra Brev: \(navn)"
    }

    /// Er bilaget valgt – som hovedbilag eller som et av dem som legges ved?
    private func erMed(_ d: J) -> Bool {
        ([bilag].compactMap { $0 } + ekstraBilag).contains { sammeBilag($0, d) }
    }

    /// Samme dokument i Fiken? Fikens søk og forslagene kan gi samme bilag med ulik id, så filnavnet teller også
    /// (Tor 7.12.2026: protokollutdraget lå både som valgt bilag og som «Legges også ved»)
    private func sammeBilag(_ a: J, _ b: J) -> Bool {
        if let x = a["id"].i, let y = b["id"].i, x == y { return true }
        func filnavn(_ d: J) -> String? {
            let n = (d["fil"]["name"].s ?? d["navn"].s ?? "").lowercased()
            return n.isEmpty ? nil : n
        }
        if let x = filnavn(a), let y = filnavn(b) { return x == y }
        return false
    }

    /// Tar ett bilag ut av valget. Var det hovedbilaget, rykker det neste opp (onChange på bilag).
    private func fjernBilag(_ d: J) {
        if let b = bilag, sammeBilag(b, d) { bilag = nil }
        else { ekstraBilag.removeAll { sammeBilag($0, d) } }
    }

    /// «Før som tilbakebetaling»: lag det interne bilaget, legg det i Fiken-innboksen, velg det og fyll ut føringen
    private func brukTilbakebetaling(_ t: Tilbakebetalingstreff) async {
        feil = nil
        // Paret har alt sitt interne bilag (valgt på linja): bare føringen tilbake på utbetalingens konto
        if t.erPar, bilag != nil {
            konto = store.konto(Tilbakebetaling.mellomkonto)
            foreslattKonto = konto?.kode
            kontoHvorfor = "Hører sammen med utbetalingen \(kortDato(t.betalt_dato)) – flyttes til \(t.konto ?? "samme konto") rett etter, så de går i null"
            somTilbake = true
            return
        }
        let navn = Tilbakebetaling.filnavn(t, linje: linje)
        // Ligger bilaget alt i innboksen (et tidligere forsøk der det ikke dukket opp i tide), brukes det – før ble
        // det lastet opp en gang til, og innboksen fikk to like interne bilag (feiljakt 13.12.2026)
        let n = navn.fikenTrygg.lowercased()
        await sok((navn as NSString).deletingPathExtension)
        let finnes = treff.filter { ($0["dokument"]["navn"].s ?? $0["dokument"]["fil"]["name"].s ?? "").fikenTrygg.lowercased() == n }
            .max(by: { ($0["dokument"]["id"].i ?? 0) < ($1["dokument"]["id"].i ?? 0) })
        if let finnes {
            velgBilag(finnes["dokument"])
        } else {
            do {
                try await API.funksjon("last_opp", ["navn": navn, "base64": Tilbakebetaling.pdf(t, linje: linje).base64EncodedString(),
                                                    "type": "application/pdf", "beskrivelse": t.beskrivelse.fikenTrygg])
            } catch {
                feil = "Fikk ikke laget det interne bilaget: \(norskFeil(error))"
                return
            }
            await ventPaa(navn, ekstra: false)
        }
        guard bilag != nil else {
            feil = "Det interne bilaget er lagt i Fiken-innboksen, men dukket ikke opp her ennå. Dra ned for å oppdatere, eller finn det under «Andre bilag»."
            return
        }
        // Etter at bilaget er valgt (velgBilag fyller ut på nytt): konto, tekst og avsender for tilbakebetalingen
        konto = store.konto(Tilbakebetaling.mellomkonto)
        foreslattKonto = konto?.kode
        kontoHvorfor = "Tilbakebetaling – flyttes til \(t.konto ?? "kjøpets konto") rett etter"
        beskrivelse = t.beskrivelse
        tittelFraApp = beskrivelse
        if betaler == nil { betaler = store.data.kontakter.first { $0.navn.lowercased() == t.leverandor.lowercased() } }
        somTilbake = true
    }

    private func velgBilag(_ d: J) {
        bilag = d
        utfylt = false
        fyllUt()
    }

    /// Fyller ut beskrivelse og konto: først det appen har lært, så leverandørhistorikken
    private func fyllUt() {
        guard !utfylt else { return }
        utfylt = true
        let b = bilag
        // Aldri e-postemnet Fiken satte som beskrivelse (Tor 11.12.2026) – bilagets logiske navn i stedet
        beskrivelse = b.map { Bilagsnavn.tittel($0) }.flatMap { $0 == "Bilag" ? nil : $0 } ?? mottaker ?? linje.tittel
        defer { tittelFraApp = beskrivelse }
        let nokler = laeringsnokler
        // KI-sjekkens forslag først (Tor 11.12.2026: «Tror du vi spiser avispapir?»). Et sikkert kurs i kalenderen
        // vinner likevel for kjøp, fordi det gir kursnavnet og viderefaktureringen.
        if let ki = KIKonto.delt.forslag(for: linje, store: store), let k = store.konto(ki.konto),
           erUt ? erKostnad(ki.konto) : erInntekt(ki.konto),
           !(erUt && Kalenderkontekst.sikkertKurs(kalender) != nil) {
            konto = k
            foreslattKonto = k.kode
            kontoHvorfor = "KI-sjekken: " + (ki.hvorfor ?? "\(k.kode) passer for dette kjøpet")
            // KI-sjekken har lest bilaget og gir beskrivelsen (Tor 11.12.2026: «KI-gjennomgangen skal rename
            // beskrivelsesforslaget») – den vinner over bilagets navn og bankteksten
            if let t = ki.beskrivelse, !t.isEmpty, !Bilagsnavn.erEpostemne(t) {
                beskrivelse = t
            }
            if erUt, let id = UserDefaults.standard.object(forKey: "viderefaktureringKunde") as? Int {
                kunde = store.data.kontakter.first { $0.id == id }
            }
            return
        }
        if !erUt { fyllUtInntekt(nokler); return }
        let laert = store.laertKonto(nokler, tillatt: erKostnad)
        if let l = laert, !l.hvorfor.hasPrefix("«"), let k = store.konto(l.konto) {
            konto = k
            kontoHvorfor = l.hvorfor
        } else if let t = Kalenderkontekst.sikkertKurs(kalender) {
            // Et kurs i kalenderen like før slår gjetting ut fra enkeltord og leverandørhistorikk
            brukKalender(t)
            return
        } else if let t = Kalenderkontekst.sikkertMote(kalender, tekst: [b?["beskrivelse"].s, b?["navn"].s, linje.tekst, linje.tittel].compactMap { $0 }.joined(separator: " "),
                                                         leverandor: mottaker ?? "") {
            // Mat samme dag som et styre-/FU-møte = servering interne møter (Tor 7.12.2026)
            brukKalender(t)
            return
        } else if let l = laert, let k = store.konto(l.konto) {
            konto = k
            kontoHvorfor = l.hvorfor
        } else {
            let alt = [b?["beskrivelse"].s, b?["navn"].s, b?["gjettetInfo"]["orgnummer"].s, linje.tittel, linje.tekst, mottaker]
                .compactMap { $0 }.joined(separator: "\n")
            let f = Tolker.forslag(tekst: alt, data: store.data)
            konto = store.konto(f.konto)
            kontoHvorfor = f.leverandornavn.map { "Pleier å føres slik for \($0)" }
        }
        foreslattKonto = konto?.kode
        if let id = UserDefaults.standard.object(forKey: "viderefaktureringKunde") as? Int {
            kunde = store.data.kontakter.first { $0.id == id }
        }
    }

    /// Fyller ut føringen fra en hendelse i kalenderen: kurs → 6864 og kursnavnet (som Tor skriver det i Fiken)
    private func brukKalender(_ t: KalenderTreff) {
        let alt = [bilag?["beskrivelse"].s, bilag?["navn"].s, linje.tekst].compactMap { $0 }.joined(separator: " ")
        beskrivelse = t.forslag(tekst: alt, leverandor: mottaker ?? "")
        if t.h.erInterntMote, let k = store.konto(Kalenderkontekst.serveringKonto) {
            konto = k
            foreslattKonto = k.kode
            kontoHvorfor = "\(t.h.tittel) \(t.naarTekst) banklinja"
            tittelFraApp = beskrivelse
            viderefakturer = false
            return
        }
        guard t.h.erKurs, let k = store.konto("6864") else { return }
        konto = k
        foreslattKonto = k.kode
        kontoHvorfor = "\(t.h.tittel) i kalenderen \(t.naarTekst) banklinja"
        tittelFraApp = beskrivelse
        if let id = UserDefaults.standard.object(forKey: "viderefaktureringKunde") as? Int, kunde == nil {
            kunde = store.data.kontakter.first { $0.id == id }
        }
    }

    /// Inntektskontoene, de foreningen bruker mest først
    private var inntektsvalg: [Konto] {
        let forst = ["3910", "3908", "3901", "3900", "3291", "3602", "3906", "3907", "8040"]
        let alle = store.inntektskontoer + store.data.kontoer.filter { ("8000"..."8099").contains($0.kode) }
        return forst.compactMap { k in alle.first { $0.kode == k } } + alle.filter { !forst.contains($0.kode) }
    }

    /// Innbetaling: konto og avsender fra det appen har lært, ellers fra kjente avsendere.
    /// Kjente mønstre (Fiken-historikken 2026): kontingenten fra forbundet føres som salg til Norsk Lokomotivførerforbund på 3910.
    private func fyllUtInntekt(_ nokler: [String]) {
        let tekst = [mottaker, linje.tittel, linje.tekst].compactMap { $0 }.joined(separator: " ").lowercased()
        let ren = linje.tekst.replacingOccurrences(of: "OPPGAVE ", with: "").replacingOccurrences(of: "OVERFØRT ", with: "")
            .trimmingCharacters(in: .whitespaces)
        if bilag == nil || beskrivelse.lowercased() == "ukjent" { beskrivelse = ren }
        if betaler == nil, let navn = mottaker?.lowercased(), navn != "ukjent", navn.count >= 3 {
            betaler = store.data.kontakter.first { $0.navn.lowercased() == navn }
        }
        // Læringen deles med kjøp: en kostnadskonto (f.eks. 7798) fra et kjøp hos samme mottaker
        // passer ikke på en innbetaling – Fiken avviser den («Linje mangler mva-kode»). Bruk bare inntektskontoer.
        if let l = store.laertKonto(nokler, tillatt: erInntekt), let k = store.konto(l.konto) {
            konto = k
            kontoHvorfor = l.hvorfor
            if let t = l.tekst, !t.isEmpty { beskrivelse = t }
        } else if tekst.contains("lokomotivførerforbund") {
            konto = store.konto("3910")
            kontoHvorfor = "Kontingenten fra forbundet føres på 3910"
            beskrivelse = "Kontingent forbundet"
            if betaler == nil { betaler = store.data.kontakter.first { $0.navn.lowercased().contains("lokomotivførerforbund") } }
        } else if tekst.contains("vipps") {
            konto = store.konto("3908")
            kontoHvorfor = "Utbetaling fra Vipps – sjekk hva salget gjaldt"
            beskrivelse = "Vipps-salg"
        } else {
            konto = nil
            kontoHvorfor = "Velg kontoen – appen husker valget til neste gang"
        }
        foreslattKonto = konto?.kode
    }

    /// Tittelen (beskrivelsen) først, så teksten i bilaget
    private var laeringsnokler: [String] {
        Store.laeringsnokler(orgnr: bilag?["gjettetInfo"]["orgnummer"].s, navn: mottaker,
                             tekster: [beskrivelse, bilag?["beskrivelse"].s])
    }

    private func erInntekt(_ kode: String) -> Bool { inntektsvalg.contains { $0.kode == kode } }
    /// Kjøp føres aldri på en inntektskonto (3xxx) – læringen deles med innbetalinger
    private func erKostnad(_ kode: String) -> Bool { !("3000"..."3999").contains(kode) }

    /// Tor har skrevet om beskrivelsen: foreslå kontoen på nytt ut fra ordene i tittelen.
    /// Rører ikke en konto Tor selv har valgt.
    private func foreslaFraTittel() {
        guard utfylt, beskrivelse != tittelFraApp, konto == nil || konto?.kode == foreslattKonto else { return }
        let ord = Set(Store.ordnokler(beskrivelse))
        guard !ord.isEmpty,
              let l = store.laertKonto(laeringsnokler, tittelord: ord, tillatt: erUt ? erKostnad : erInntekt),
              l.konto != konto?.kode, let k = store.konto(l.konto) else { return }
        konto = k
        foreslattKonto = k.kode
        kontoHvorfor = l.hvorfor
    }

    // MARK: Fiken

    private func sok(_ tekst: String) async {
        soker = true
        defer { soker = false }
        do {
            let r = try await web.post("ai?cmd=sokEtterBilag", ["belop": linje.belop, "dato": linje.dato, "linjetekst": tekst])
            treff = r.a.sorted { ($0["poengsum"].d ?? 0) > ($1["poengsum"].d ?? 0) }
        } catch { feil = norskFeil(error) }
    }

    /// 0.21: vedlegg som alt ligger i Fiken-innboksen (e-post Tor sendte til Fiken): det første blir bilaget, resten legges ved
    private func velgFlere(_ navnene: [String]) async {
        for (i, n) in navnene.enumerated() { await ventPaa(n, ekstra: i > 0) }
    }

    /// Bilag som legges ved i tillegg (protokollutdrag, flere vedlegg). Er ingen bilag valgt, blir det bilaget.
    private func leggVed(_ d: J) {
        guard let b = bilag else { velgBilag(d); return }
        if sammeBilag(b, d) || ekstraBilag.contains(where: { sammeBilag($0, d) }) { return }
        ekstraBilag.append(d)
    }

    private func ventPaa(_ navn: String, ekstra: Bool) async {
        // Fiken får navnet med vanlige tegn (fikenTrygg), så sammenlign begge sider slik
        let n = navn.fikenTrygg.lowercased()
        func passer(_ t: J) -> Bool {
            let d = (t["dokument"]["navn"].s ?? t["dokument"]["fil"]["name"].s ?? "").fikenTrygg.lowercased()
            return !n.isEmpty && (d == n || d.hasPrefix(String(n.prefix(20))))
        }
        for forsok in 0..<6 {
            await sok((navn as NSString).deletingPathExtension)
            if treff.contains(where: passer) { break }
            if forsok < 5 { try? await Task.sleep(for: .seconds(2)) }
        }
        // Eksakt navn først, og det nyeste ved flere – før kunne et eldre bilag fra samme person bli valgt
        func navnAv(_ t: J) -> String { (t["dokument"]["navn"].s ?? t["dokument"]["fil"]["name"].s ?? "").fikenTrygg.lowercased() }
        let like = treff.filter { navnAv($0) == n }
        if let ny = (like.isEmpty ? treff.filter(passer) : like).max(by: { ($0["dokument"]["id"].i ?? 0) < ($1["dokument"]["id"].i ?? 0) }) {
            if ekstra { leggVed(ny["dokument"]) } else { velgBilag(ny["dokument"]) }
        } else { await sok("") }
    }

    /// Fiken trenger noen sekunder på å ta imot en fil i innboksen: søk til den dukker opp (maks ca. 12 s) og velg den
    private func ventPaa(_ navn: String) async {
        // Fiken får navnet med vanlige tegn (fikenTrygg), så sammenlign begge sider slik
        let n = navn.fikenTrygg.lowercased()
        func passer(_ t: J) -> Bool {
            let d = (t["dokument"]["navn"].s ?? t["dokument"]["fil"]["name"].s ?? "").fikenTrygg.lowercased()
            return !n.isEmpty && (d == n || d.hasPrefix(String(n.prefix(20))))
        }
        for _ in 0..<6 {
            try? await Task.sleep(for: .seconds(2))
            await sok(linje.tekst)
            if treff.contains(where: passer) { break }
        }
        func navnAv(_ t: J) -> String { (t["dokument"]["navn"].s ?? t["dokument"]["fil"]["name"].s ?? "").fikenTrygg.lowercased() }
        let like = treff.filter { navnAv($0) == n }
        if let ny = (like.isEmpty ? treff.filter(passer) : like).max(by: { ($0["dokument"]["id"].i ?? 0) < ($1["dokument"]["id"].i ?? 0) }) {
            velgBilag(ny["dokument"])
        }
        else { await sok("") }
    }

    /// Flytter bilaget fra et påbegynt utkast tilbake til innboksen (Fikens eget valg ved sletting) og velger det
    private func hentFraUtkast(_ u: J) async {
        guard let uuid = u["uuid"].s else { return }
        let navn = u["bilag"].a.first?["navn"].s
        jobber = true
        defer { jobber = false }
        do {
            try await web.delete("handelsutkast/\(uuid)?flyttBilagTilInnboks=true")
            utkastListe.removeAll { $0.d["uuid"].s == uuid }
            guard let navn else { return }
            for _ in 0..<6 {
                await sok(linje.tekst)
                if let t = treff.first(where: { ($0["dokument"]["fil"]["name"].s ?? $0["dokument"]["navn"].s)?.fikenTrygg == navn.fikenTrygg }) {
                    velgBilag(t["dokument"]); return
                }
                try? await Task.sleep(for: .seconds(2))
            }
            store.melding = "Bilaget «\(navn)» er lagt tilbake i innboksen. Finn det under «Andre bilag»."
        } catch { feil = norskFeil(error) }
    }

    private func utfor(_ h: Klarhandling) async {
        jobber = true
        defer { jobber = false }
        let pts = m.poengFor(linje)
        do {
            try await m.utfor(linje, h)
            Task { await store.last() }
            if let okt { okt.ferdig(pts); return }
            store.melding = "Ført. Linjen er kvittert ut. +\(pts) poeng"
            lukk()
        } catch { feil = norskFeil(error) }
    }

    private func registrer(ferdig: Bool) async {
        guard let bank, let konto else { return }
        if !erUt, !inntektsvalg.contains(where: { $0.kode == konto.kode }) {
            feil = "\(konto.visning) er ikke en inntektskonto. Velg en inntektskonto for innbetalingen."
            return
        }
        jobber = true
        defer { jobber = false }
        feil = nil
        let uuid = UUID().uuidString.lowercased()
        var utkastLaget = false
        /// Fiken svarte ikke, og appen fikk ikke sjekket om linja ble ført: utkastet skal ikke slettes
        var uvisst = false
        // Innbetaling: salg med samme mva-kode som foreningen har brukt i Fiken (kontingent fra forbundet 2026)
        var body: [String: Any] = [
            "uuid": uuid,
            "type": erUt ? "KJOP" : "SALG",
            "linjer": [["brutto": belop, "netto": belop,
                        "mvaKode": erUt ? "KJØP_INGEN_MVABEHANDLING" : "SALG_FRITATT_FOR_MVA_UTENFOR_AVGIFTSOMRÅDET",
                        "kontokode": konto.kode, "tekst": beskrivelse, "dimensjoner": [String: Any]()]],
            "bilag": ([bilag].compactMap { $0 } + ekstraBilag).compactMap { $0["fil"].v },
            "betalt": true,
            "delbetaling": [[
                "kontoutskriftAnalysertLinje": linje.id,
                "kontokode": bank.kontokode,
                "dato": linje.dato,
                "tekst": "Betaling",
                "handelValutaBelop": belop,
                "kalMiniOppsummeringInfo": ["id": linje.id, "belop": linje.belop, "dato": linje.dato, "tekst": linje.tekst,
                                            "linjetype": linje.linjetype, "valutaBelop": linje.belop],
                "dekkerHeleBelopet": false,
                "gebyrDekkerRest": false,
            ]],
            "kontant": true,
            "dato": linje.dato,
            "brukForholdsmessigMvaFradrag": false,
        ]
        if !erUt, let betaler { body["kontakt"] = ["id": betaler.id] }
        do {
            try await web.post("handelsutkast/\(uuid)", body)
            utkastLaget = true
            // Lær av valget (og av rettelsen, hvis Tor byttet konto). Ikke av tilbakebetalinger: 3900 er bare mellomkonto.
            if !tilbakeAktiv { store.laer(laeringsnokler, konto: konto.kode, tekst: beskrivelse) }
            guard ferdig else {
                Autolagring.slett(autolagringId)
                if let okt { okt.ferdig(nil); return }
                store.melding = "Lagret som utkast i Fiken."
                lukk()
                return
            }
            let pts = m.poengFor(linje)
            let b = String(format: "%.2f", belop)
            let r: J
            do {
                r = try await web.post("handelsutkast/\(uuid)?cmd=opprettPosteringer&totalbelopKontrollsumBrutto=\(b)&totalbelopKontrollsumNetto=\(b)")
            } catch {
                // Tidsavbrudd eller brutt forbindelse: Fiken kan ha ført linja likevel. Sjekk før vi sier at det
                // feilet – ellers fører et nytt forsøk den to ganger (feiljakt 6.12.2026)
                switch await m.utfallEtter(error, linje: linje.id) {
                case .fort: r = J(nil)
                case .ikkeFort: throw error
                case .uvisst: uvisst = true; throw error
                }
            }
            var melding = "Registrert. Linjen er kvittert ut."
            if tilbakeAktiv, let t = tilbake, let k = t.konto {
                do {
                    _ = try await API.handling("omfor", ["debet": Tilbakebetaling.mellomkonto, "kredit": k, "dato": linje.dato,
                                                         "belop": belop, "tekst": t.beskrivelse])
                    melding += " Ført tilbake på \(k)."
                } catch {
                    // Tidsavbrudd: Fiken kan ha ført det – aldri be om bilaget uten å se etter først (feiljakt 12.12, funn 8)
                    melding += FikenWeb.uklart(error)
                        ? " Men det er uvisst om flyttingen til \(k) ble ført. Se etter «\(t.beskrivelse)» \(datoTekst(linje.dato)) i Fiken før du lager bilaget \(Tilbakebetaling.mellomkonto) → \(k) selv."
                        : " Men flyttingen til \(k) feilet: \(norskFeil(error)) Inntekten er ført på \(Tilbakebetaling.mellomkonto) – lag det interne bilaget \(Tilbakebetaling.mellomkonto) → \(k) i Fiken."
                }
            }
            // Ført rett på Arrangementer: ingenting å overføre
            if erVipps, vippsOverfor, vippsFra != Self.arrangementKonto, let o = vippsOppgjor {
                do {
                    let svar = try await API.handling("omfor", ["dato": linje.dato, "tekst": omforingTekst,
                                                                "linjer": o.linjer(fra: vippsFra, til: Self.arrangementKonto),
                                                                "vipps_arrangement": o.deler.map(\.arrangement)])
                    if (svar.bilag_feil ?? []).isEmpty {
                        melding += " Overført til Arrangementer med Vipps-bilaget."
                    } else {
                        melding += " Overført til Arrangementer, men Vipps-bilaget feilet: \(svar.bilag_feil!.joined(separator: "; "))"
                    }
                } catch {
                    melding += FikenWeb.uklart(error)
                        ? " Men det er uvisst om overføringen til Arrangementer ble ført. Se etter «\(omforingTekst)» \(datoTekst(linje.dato)) i Fiken før du lager bilaget selv."
                        : " Men overføringen til Arrangementer feilet: \(norskFeil(error)) Inntekten er ført – lag det interne bilaget i Fiken."
                }
            } else if erVipps, vippsOverfor, vippsFra != Self.arrangementKonto {
                do {
                    _ = try await API.handling("omfor", ["debet": vippsFra, "kredit": Self.arrangementKonto, "dato": linje.dato,
                                                         "belop": belop, "tekst": omforingTekst])
                    melding += " Overført til Arrangementer."
                } catch {
                    melding += FikenWeb.uklart(error)
                        ? " Men det er uvisst om overføringen til Arrangementer ble ført. Se etter «\(omforingTekst)» \(datoTekst(linje.dato)) i Fiken før du lager bilaget selv."
                        : " Men overføringen til Arrangementer feilet: \(norskFeil(error)) Inntekten er ført – lag det interne bilaget i Fiken."
                }
            }
            if erUt, viderefakturer, let kunde, let kjop = r["handelId"].i {
                UserDefaults.standard.set(kunde.id, forKey: "viderefaktureringKunde")
                do {
                    try await web.viderefakturer(handel: kjop, kunde: kunde.id, belop: nil)
                    melding += " Klar til viderefakturering til \(kunde.navn)."
                } catch {
                    melding += " Men viderefaktureringen feilet: \(norskFeil(error)) Kjøpet er ført – legg det til viderefakturering fra kurset under Salg."
                }
            } else if erUt, viderefakturer, kunde != nil {
                // Ført, men Fiken svarte ikke i tide, så appen vet ikke hvilket kjøp det ble
                melding += " Men viderefaktureringen feilet: Fiken ga ikke kjøpet tilbake. Kjøpet er ført – legg det til viderefakturering fra kurset under Salg."
            }
            if let k = kobling, let b = bilag, erKoblet(b) {
                _ = try? await API.rpc("regnskap_bilag_kobling_brukt", ["p_id": k.id, "p_kal": linje.id])
            }
            // Det Tor fylte ut slettes først når linja er ført – før ble det slettet rett etter utkastet, og en feil
            // i selve føringen tok med seg konto, beskrivelse og kunde
            Autolagring.slett(autolagringId)
            m.gi(linje, pts: pts)
            m.fjern(linje.id)
            Task { await store.last() }
            // Var banklinja bekreftet til et kurs, følger bekreftelsen kjøpet, og Fiken hentes nå så kjøpet står på
            // kurset med en gang (Tor 18.12.2026: Banh Mi XO forsvant fra Pensjonskurset da den ble ført)
            // Uten kjøpet fra Fiken gjør flyttingen ingenting (databasen finner det selv ved neste lesing), og Fiken
            // hentes bare når en bekreftelse faktisk ble flyttet – ikke etter hver ført linje (feiljakt 20.12.2026)
            let handel = r["handelId"].i
            let linjeId = linje.id
            Task {
                guard let handel else { return }
                do {
                    let svar = try await API.rpc("regnskap_kurs_linje_til_kjop", ["p_linje": linjeId, "p_kjop": handel])
                    let flyttet = Int(String(decoding: svar, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
                    guard flyttet > 0 else { return }
                    _ = try await API.rpc("regnskap_fiken_hent_na")
                } catch {
                    API.loggFeil("Kursbekreftelsen fulgte ikke kjøpet \(handel): \(norskFeil(error))", sted: "regnskap-kurs-linje-til-kjop")
                }
            }
            // «Uvisst om … ble ført» (tidsavbrudd på flytting/Vipps-overføring) må ses, ikke bare stå i en boble
            let maaSes = melding.contains("feilet") || melding.contains("uvisst")
            if let okt {
                // Bare feil i viderefaktureringen trenger en melding midt i økta
                if maaSes { store.feil = melding }
                okt.ferdig(pts)
                return
            }
            // Feilet viderefaktureringen, er det en feil Tor må gjøre noe med – ikke en kvittering i boblen
            if maaSes { store.feil = melding } else { store.melding = melding + " +\(pts) poeng" }
            lukk()
        } catch {
            // Feilet registreringen etter at utkastet ble laget: slett utkastet (bilaget tilbake i innboksen),
            // så et nytt forsøk ikke etterlater dobbelt utkast i Fiken
            // Men ikke hvis det er uvisst om linja ble ført: da kan utkastet være blitt til et kjøp i Fiken
            if ferdig, utkastLaget, !uvisst { _ = try? await web.delete("handelsutkast/\(uuid)?flyttBilagTilInnboks=true") }
            feil = uvisst ? SuperforingModell.uvisstTekst : norskFeil(error)
        }
    }
}

private struct BilagKortRad: Identifiable {
    let id: Int
    let d: J
    let hvorfor: String?
}

/// Viser et bilag som ligger i Fiken (hentes med Fiken-innloggingen)
extension BanklinjeView {
    /// Den grønne Vipps-raden: arrangementet, og når salget skjedde (Tor 8.12.2026: «innbetalingen kom 7. april, men det var for noe i mars?»)
    @ViewBuilder func vippsRad(_ o: VippsOppgjor) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 6) {
                Text("Vipps-bilaget for \(o.arrangementer) stemmer med utbetalingen. Det legges ved overføringen til Arrangementer – banklinja trenger ikke eget bilag.")
                if let dager = o.salgsdager, !dager.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Salget i Vipps-rapporten").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        ForEach(dager) { d in
                            Text("\(d.kort): \(d.antall) betalinger, \(Int(d.belop.rounded())) kr")
                                .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
        } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
    }
}

/// Filnavnet Hurtigvisning får: bilag med logisk navn («Klassekampen kvittering 19.09.2026») har ingen filendelse,
/// og da vet ikke Hurtigvisning om det er en PDF eller et bilde og viser bare «data». Mangler navnet en kjent
/// filendelse, settes den ut fra innholdet – samme regel som FilHenter bruker (funksjonsgjennomgangen 12.12.2026).
@MainActor func hurtignavn(_ navn: String, data: Data, type: String = "") -> String {
    var n = navn.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: ".")
    if n.isEmpty { n = "Bilag" }
    let kjente: Set<String> = ["pdf", "jpg", "jpeg", "png", "heic", "heif", "gif", "tif", "tiff", "webp", "bmp", "xml", "txt",
                               "html", "htm", "csv", "doc", "docx", "xls", "xlsx", "ods", "odt", "rtf", "ppt", "pptx", "eml", "ics"]
    if !kjente.contains((n as NSString).pathExtension.lowercased()) { n += "." + FilHenter.filendelse(data, type: type) }
    return n
}

struct FikenBilagVisning: View {
    let sti: String
    let navn: String
    /// Vipps-bilaget lages av edge regnskap/vipps_bilag i stedet for å hentes fra Fiken (Tor 8.12.2026)
    var vippsArrangement: String? = nil
    /// Vist i ruta ved siden av føringen på Mac: da skal ikke bilagets navn ta over tittelen på siden
    var iRute = false
    @EnvironmentObject var web: FikenWeb
    @State private var url: URL?
    @State private var feil: String?

    var body: some View {
        Group {
            if let url { BilagFilVisning(url: url) }
            else if let feil { ContentUnavailableView("Kunne ikke åpne bilaget", systemImage: "doc.questionmark", description: Text(feil)) }
            else { Venter(vippsArrangement != nil ? "Henter Vipps-oppgjøret" : "Henter bilaget fra Fiken") }
        }
        .modifier(TittelHvis(tittel: iRute ? nil : navn))
        .task {
            do {
                let data: Data
                if let a = vippsArrangement { data = try await API.funksjon("vipps_bilag", ["arrangement": a]).0 }
                else { data = try await web.fil(sti) }
                var navn = navn
                if vippsArrangement != nil, !navn.lowercased().hasSuffix(".pdf") { navn += ".pdf" }
                let mappe = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
                let fil = mappe.appendingPathComponent(await hurtignavn(navn, data: data))
                try data.write(to: fil)
                url = fil
            } catch { feil = norskFeil(error) }
        }
    }
}

/// En JSON-rad fra Fiken med stabil ID (til ForEach)
struct JRad: Identifiable {
    let id: Int
    let d: J
}

/// Rad i regnskap_bilag_kobling (skrevet av Brev når et bilag sendes til Fiken)
struct BilagKobling: Codable {
    var id: Int
    var type: String
    var filnavn: String
    var emne: String?
    var belop: Double?
    var epost_dato: String?
    var brukt_kal: Int?
}

// MARK: Redesign 11.12.2026 – alt på én skjerm
extension BanklinjeView {
    /// Det valgte bilaget på én rad: hvor det kom fra, navnet, om beløpet stemmer, og «Bytt»
    /// Bilaget vist med beløpsrammen (den grønne boksen) – samme visning som fra Innboks og kjøpssiden (Tor 17.12.2026).
    /// Bare bilag uten innboks-id (f.eks. vedlegg på et ført kjøp) vises uten rammen.
    @ViewBuilder func bilagSkjerm(_ d: J, visLukk: Bool = true) -> some View {
        if let id = d["id"].i, id > 0 {
            InnboksBilagVisning(dokument: id, navn: Bilagsnavn.tittel(d), forventet: Int((abs(belop) * 100).rounded()),
                                leverandor: nil, visLukk: visLukk)
        } else {
            FikenBilagVisning(sti: d["fil"]["url"].s ?? "", navn: Bilagsnavn.tittel(d))
        }
    }

    @ViewBuilder func valgtBilagRad(_ b: J) -> some View {
        let v = vurdering(b)
        HStack(spacing: 10) {
            Button { visValgtBilag = true } label: {
                // Felles bilagsrad (Tor 13.12.2026); under den: om beløpet stemmer med banklinja
                BilagRad(b: BilagVis.fra(b)) {
                    // Ikke Label her: i en liste ga den beløpet null bredde, og raden ble seks linjer høy (Tor 11.12.2026)
                    if v.annetBelop {
                        HStack(spacing: 3) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text("Annet beløp enn banklinja")
                        }
                        .font(.subheadline).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    } else if v.harGrunn || fraEpost != nil {
                        HStack(spacing: 3) {
                            Image(systemName: "checkmark")
                            Text("Stemmer med banklinja")
                        }
                        .font(.subheadline).foregroundStyle(.green)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Vis bilaget")
            Button("Bytt") { withAnimation { visBilagValg = true } }
                .buttonStyle(.borderless)
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}

/// Banklinja på én linje: retning, dato, hvem, bankkonto og beløp, med lås. Trykk viser teksten fra nettbanken.
struct BanklinjeKompakt: View {
    let linje: Banklinje
    let motpart: String?
    let bank: String?
    @State private var visDetaljer = false

    private var bankTekst: String {
        var t = linje.tekst.trimmingCharacters(in: .whitespaces)
        for p in ["OPPGAVE ", "OVERFØRT ", "OVERFØRSEL "] where t.uppercased().hasPrefix(p) {
            t = String(t.dropFirst(p.count)).trimmingCharacters(in: .whitespaces)
        }
        return t
    }
    private var kjentMotpart: String? {
        guard let motpart, motpart.lowercased() != "ukjent", !motpart.isEmpty else { return nil }
        return motpart
    }
    private var hvem: String { kjentMotpart ?? BanklinjeTopp.navnIBankteksten(bankTekst) ?? linje.tittel }
    /// «9.12» – felles tallDato (13.12.2026)
    private var kortDato: String { tallDato(linje.dato, utenAar: true) }
    /// Fiken og nettbanken nevner hvert sitt navn uten et felles ord
    private var uenige: Bool {
        guard let m = kjentMotpart, let n = BanklinjeTopp.navnIBankteksten(bankTekst) else { return false }
        func ord(_ s: String) -> Set<String> {
            Set(s.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count >= 3 && !["til", "fra", "as", "asa"].contains($0) })
        }
        return ord(m).isDisjoint(with: ord(n))
    }

    var body: some View {
        let ut = linje.belop < 0
        Button { visDetaljer.toggle() } label: {
            // Felles banklinjerad (Tor 13.12.2026), med lås; trykk viser teksten fra nettbanken
            BanklinjeRad(l: linje, konto: bank, las: true) {
                if uenige, let m = kjentMotpart, let n = BanklinjeTopp.navnIBankteksten(bankTekst) {
                    Label("Fiken sier \(m), nettbanken sier \(n). Bilaget avgjør.", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote).foregroundStyle(.orange)
                }
                if visDetaljer {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Skrevet i nettbanken").font(.caption).foregroundStyle(.secondary)
                        Text(bankTekst).font(.subheadline).textSelection(.enabled)
                        if let m = kjentMotpart {
                            Text(ut ? "Fiken kjenner igjen mottakeren" : "Fiken kjenner igjen avsenderen").font(.caption).foregroundStyle(.secondary).padding(.top, 2)
                            Text(m).font(.subheadline)
                        }
                        Text(datoTekst(linje.dato)).font(.caption).foregroundStyle(.secondary).padding(.top, 2)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(visDetaljer ? "Skjul teksten fra nettbanken" : "Vis teksten fra nettbanken")
    }
}

/// Kontofeltet på én rad: «Konto» til venstre, farget kontonummer og navnet i appens farge
struct KontoRadKompakt: View {
    let konto: Konto?
    var plassTilHvorfor = false
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("Konto")
            Spacer(minLength: 12)
            if let konto {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    KontoMerke(kode: konto.kode)
                    // Høyden følger teksten, så et langt kontonavn ikke legger seg over neste rad (Tor 11.12.2026)
                    Text(konto.navn ?? "").foregroundStyle(.tint).multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Velg").foregroundStyle(.orange)
            }
            if plassTilHvorfor { Color.clear.frame(width: 26, height: 1) }
        }
    }
}

/// ✦ som knapp: trykk viser hvorfor appen foreslo noe (Tor 11.12.2026)
struct HvorforKnapp: View {
    let tekst: String
    @State private var vis = false
    var body: some View {
        Button { vis = true } label: {
            Image(systemName: "sparkles").foregroundStyle(.secondary).frame(width: 26, height: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Hvorfor appen foreslo kontoen")
        .popover(isPresented: $vis) {
            Label(tekst, systemImage: "sparkles")
                .font(.subheadline)
                .padding()
                .frame(maxWidth: 320)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// Én rad i «Slik føres det i Fiken»: side, kontonummer (og navnet når det ikke står over), beløp
struct PosteringRad: View {
    let side: String
    let kode: String
    let navn: String?
    let belop: Double
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(side).foregroundStyle(.secondary).frame(width: 52, alignment: .leading)
            KontoMerke(kode: kode)
            if let navn { Text(navn) }
            Spacer(minLength: 6)
            Text(kr(abs(belop))).monospacedDigit().fixedSize()
        }
        .font(.subheadline)
    }
}

// MARK: Redesign B – tre steg som foldes sammen når de er klare (Tor 8.12.2026: «Lag B»)
extension BanklinjeView {
    func stegFerdig(_ n: Int) -> Bool {
        switch n {
        case 1: return bilag != nil || erVipps
        case 2:
            guard let k = konto else { return false }
            if beskrivelse.trimmingCharacters(in: .whitespaces).isEmpty { return false }
            if !erUt && !inntektsvalg.contains(where: { $0.kode == k.kode }) { return false }
            if KontoAdvarsel.tekst(k, inntekt: !erUt) != nil { return false }
            if erUt && viderefakturer && kunde == nil { return false }
            return true
        default:
            return !(erVipps && vippsOverfor && vippsOppgjor == nil && arrangement.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    /// Alle seksjonene står åpne (Tor 11.12.2026: stegkortet tok for mye plass og krevde rulling)
    func stegApen(_ n: Int) -> Bool { true }

    func vekslSteg(_ n: Int) {
        let ny = !stegApen(n)
        withAnimation { stegValg[n] = ny }
    }

    var bilagOppsummering: String {
        if fraEpost != nil, bilag != nil { return "Fra e-posten – stemmer med linja" }
        if let navn = bilagNavn {
            return ekstraBilag.isEmpty ? navn : "\(navn) + \(ekstraBilag.count) til"
        }
        if erVipps {
            if let o = vippsOppgjor { return "Vipps-bilag \(o.arrangementer) – stemmer med utbetalingen" }
            return "Vipps – banklinja er dokumentasjonen"
        }
        if soker { return "Leter etter bilag …" }
        let n = kort.count
        return n > 0 ? "Ikke valgt – \(n) mulig\(n == 1 ? "" : "e")" : "Mangler bilag"
    }

    var harInterntSteg: Bool { erVipps || tilbakeAktiv }

    /// Lett å skjønne (Tor 8.12.2026): sier om det er inntekt eller kjøp, og hva som mangler med vanlige ord
    var foringOppsummering: String {
        let type = erUt ? "Kjøp" : "Inntekt"
        guard let k = konto else { return "\(type) – velg konto: hva \(erUt ? "gikk pengene til" : "er pengene")?" }
        if !erUt && !inntektsvalg.contains(where: { $0.kode == k.kode }) { return "\(type) – \(k.kode) er ikke en inntektskonto" }
        if beskrivelse.trimmingCharacters(in: .whitespaces).isEmpty { return "\(type) på \(k.kode) – skriv en beskrivelse" }
        if erUt && viderefakturer && kunde == nil { return "\(type) på \(k.kode) – velg hvem som viderefaktureres" }
        var t = "\(type): \(k.kode) \(beskrivelse)"
        if erUt && viderefakturer { t += " · viderefaktureres\(kunde.map { " til \($0.navn)" } ?? "")" }
        // Hvilken bankkonto og hvilket kort (Tor 10.12.2026: «denne er vel fra Kortkonto? Skriv det»)
        if let b = bank { t += erUt ? "\nBetalt fra \(b.navn)" : "\nTil \(b.navn)" }
        if let kort = Kortbruk.kort(i: linje.tekst) { t += " med kort *\(kort)\(kortEiere.eier(kort, dato: linje.dato).map { " (\($0))" } ?? "")" }
        return t
    }

    var interntOppsummering: String {
        if tilbakeAktiv, let k = tilbake?.konto { return "\(Tilbakebetaling.mellomkonto) → \(k) – tilbake på kjøpet" }
        if !vippsOverfor { return "Av – bare inntekten føres" }
        let hva = vippsOppgjor?.arrangementer ?? arrangement.trimmingCharacters(in: .whitespaces)
        return "\(vippsFra) → \(Self.arrangementKonto) Arrangementer\(hva.isEmpty ? "" : " · \(hva)")"
    }


    @ViewBuilder var vippsInnhold: some View {
        Toggle("Overfør til Arrangementer", isOn: $vippsOverfor.animation())
        if vippsOverfor, let o = vippsOppgjor {
            ForEach(o.deler) { d in
                LabeledContent {
                    Text(kr(d.overfort)).monospacedDigit()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        // Arrangementet kan rettes her (Tor 10.12.2026: «gjøre endringer i arrangementet de hører til»)
                        TextField("Arrangement", text: Binding(get: { arrEndret[d.arrangement] ?? d.arrangement },
                                                               set: { arrEndret[d.arrangement] = $0 }))
                            .foregroundStyle(Color.accentColor)
                            .submitLabel(.done)
                            .onSubmit { Task { await lagreArrangement() } }
                        Text(d.bruttoForing ? "Brutto – gebyret \(kr(d.gebyr)) føres på 7770" : "Netto etter Vipps-gebyret \(kr(d.gebyr))")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            PosteringVisning(linjer: vippsPostering(o))
        } else if vippsOverfor {
            LabeledContent("Arrangement") {
                TextField("F.eks. Årsmøtet mars – ølsalg", text: $arrangement)
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(Color.accentColor)
            }
            PosteringVisning(linjer: [
                .init(kode: vippsFra, navn: store.konto(vippsFra)?.navn ?? "Vipps-salg", debet: belop, kredit: nil),
                .init(kode: Self.arrangementKonto, navn: store.konto(Self.arrangementKonto)?.navn ?? "Arrangementer", debet: nil, kredit: belop),
            ])
        }
    }

    /// Lagrer omdøpte arrangementer i Vipps-oppgjøret og henter oppgjøret på nytt
    func lagreArrangement() async {
        guard let o = vippsOppgjor else { return }
        let endringer = arrEndret.filter { fra, til in
            let t = til.trimmingCharacters(in: .whitespaces)
            return !t.isEmpty && t != fra
        }
        guard !endringer.isEmpty else { return }
        do {
            for (fra, til) in endringer {
                _ = try await API.rpc("regnskap_vipps_endre_arrangement",
                                      ["p_utbetalingsnr": o.utbetalingsnr, "p_fra": fra, "p_til": til.trimmingCharacters(in: .whitespaces)])
            }
            arrEndret = [:]
            await VippsSamleModell.delt.hent([linje], paNytt: true)
            if let ny = VippsSamleModell.delt.oppgjor[linje.id] {
                vippsOppgjor = ny
                arrangement = ny.deler.map(\.arrangement).joined(separator: " + ")
                beskrivelse = "Vipps-salg \(ny.arrangementer)"
                tittelFraApp = beskrivelse
            }
        } catch {
            feil = "Fikk ikke lagret arrangementet: \(norskFeil(error))"
        }
    }

    @ViewBuilder var vippsFooter: some View {
        if vippsOverfor, let o = vippsOppgjor {
            Text("Fra Vipps-oppgjøret, utbetaling \(String(o.utbetalingsnr)). Føres rett etter inntekten, samme dato, med Vipps-bilaget lagt ved i Fiken.")
        } else {
            Text(vippsOverfor
                 ? "Føres rett etter inntekten, samme dato: «\(omforingTekst)». Da viser Arrangementer netto kostnad for arrangementet."
                 : "Bare inntekten føres. Overføringen til Arrangementer må gjøres i Fiken.")
        }
    }

    var ignorerKnapp: some View {
        Button(linje.ignorert ? "Vis igjen" : "Ignorer linjen", systemImage: linje.ignorert ? "eye" : "eye.slash") {
            Task {
                do {
                    try await m.ignorer(linje, !linje.ignorert)
                    if let okt { okt.ferdig(nil) } else { lukk() }
                } catch {
                    feil = "Fikk ikke \(linje.ignorert ? "vist linja igjen" : "ignorert linja"): \(norskFeil(error))"
                }
            }
        }
        .foregroundStyle(.secondary)
    }
}

/// Kontekst bak et trykk: én rad med antall, folder ut seksjonen under (Tor 8.12.2026)
struct KontekstKnapp: View {
    let tittel: String
    let antall: Int
    let ikon: String
    @Binding var apen: Bool

    var body: some View {
        Button {
            withAnimation { apen.toggle() }
        } label: {
            HStack {
                Label(tittel, systemImage: ikon)
                Spacer()
                Text("\(antall)").foregroundStyle(.secondary).monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(apen ? 90 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(apen ? "Skjul" : "Vis")
    }
}

/// Én stegrad: grønt hake-merke når steget er klart, oransje tall når noe mangler; trykk folder ut eller sammen
struct StegRad: View {
    let nummer: Int
    let tittel: String
    let oppsummering: String
    let ferdig: Bool
    let apen: Bool
    let veksle: () -> Void

    var body: some View {
        Button(action: veksle) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(ferdig ? Color.green : Color.orange).frame(width: 26, height: 26)
                    if ferdig {
                        Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                    } else {
                        Text("\(nummer)").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(ferdig ? "\(nummer) \(tittel)" : tittel).font(.headline)
                    Text(oppsummering).font(.subheadline)
                        .foregroundStyle(ferdig ? Color.secondary : Color.orange)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(apen ? 90 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: apen)
        .accessibilityLabel("Steg \(nummer), \(tittel): \(ferdig ? "klart" : "mangler noe"). \(oppsummering)")
        .accessibilityHint(apen ? "Fold sammen" : "Fold ut")
    }
}
