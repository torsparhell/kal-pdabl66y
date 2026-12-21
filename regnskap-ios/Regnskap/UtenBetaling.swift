import SwiftUI

// Bilag uten betaling (Tor 12.12.2026, skissen – «Ja»): «Hvis alt er fylt ut, kvittering er på plass, hvor er flisen?»
// Lunsjen på listekurset var bestilt og betalt av et medlem selv – ingen betaling fra
// foreningens kontoer, så ingen banklinje å lage flis av, mens kurssiden sa «alt er fylt ut».
//
// Logikken ligger på serveren: regnskap_koble() (hver time) kjører regnskap_uten_betaling_merk(), som merker
// innboksbilag med kjent beløp, eldre enn 7 dager, uten banklinje (−10/+60 d) og uten ført postering (−30/+90 d)
// med samme beløp. Personen («Hi Ola Nordmann», «Ola bestilte») og kontakten i Fiken følger med.
// Kurssiden og flisen «Bilag uten betaling» i Superføring bruker de samme knappene under (aldri samme funksjon to ganger).

enum UtenBetalingTekst {
    static func tittel(_ u: UtenBetaling, kategori: String?) -> String {
        let hva = (kategori == nil || kategori == "Annet") ? "Bilag" : kategori!
        return u.erRegning ? "\(hva) – ikke betalt ennå" : "\(hva) – betalt med privat kort?"
    }

    /// Under bilagsraden står navn, dato og beløp alt – her bare hvem som betalte (13.12.2026)
    static func kortUnder(_ u: UtenBetaling) -> String {
        let hvem = (u.person.map { !u.erRegning ? "Betalt av \($0). " : "" } ?? "")
        return hvem + (u.erRegning ? "Ingen betaling fra foreningens kontoer ennå." : "Ingen betaling fra foreningens kontoer.")
    }

    static func under(_ u: UtenBetaling, navn: String, kilde: InnboksKilde? = nil) -> String {
        var deler = [datoTekst(u.dato), "\(navn) \(kr(u.belop))"]
        if let p = u.person, !u.erRegning { deler.append("betalt av \(p)") }
        let start = deler.joined(separator: " · ")
        let slutt = start + ". " + (u.erRegning ? "Ingen betaling fra foreningens kontoer ennå." : "Ingen betaling fra foreningens kontoer.")
        // Hvor og når bilaget kom (Tor 12.12.2026: «Få dette frem også når jeg skal lete etter hvordan fikse en løs kvittering»)
        return ([slutt] + (kilde?.linjer ?? [])).joined(separator: "\n")
    }
}

/// Knappene for et bilag uten betaling. Alle åpner den samme føringssiden (BokforView):
/// utlegg/regning = ubetalt kjøp med personen som leverandør (havner under Regninger å betale),
/// «har fått pengene» = samme side som leter etter betalingen på alle bankkontoene.
struct UtenBetalingKnapper: View {
    let bilag: Bilag
    let u: UtenBetaling
    var kursTekst: String? = nil
    var viderefakturerTil: Kontakt? = nil
    var ikkeKursetTekst: String? = nil
    var ikkeKurset: (() -> Void)? = nil
    /// «Ikke foreningens bilag – fjern» (Tor 18.12.2026: et bilag lastet opp ved en feil ble liggende uten vei ut)
    var fjern: (() -> Void)? = nil
    var apnet: () -> Void = {}
    @EnvironmentObject var store: Store
    @EnvironmentObject var web: FikenWeb

    private var forhand: Forhandsutfylling {
        var f = Forhandsutfylling(filnavn: bilag.tittel)
        f.leverandor = u.erRegning ? nil : u.kontakt_id
        f.belop = u.belop
        f.dato = u.dato
        return f
    }

    private var hovedtekst: String {
        if u.erRegning { return "Registrer regningen – betales fra nettbanken" }
        if let n = u.fornavn { return "Før som utlegg til \(n) – \(kr(u.belop))" }
        return "Før som utlegg – velg hvem som betalte"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink {
                BokforView(kilde: .fiken(bilag), kursTekst: kursTekst, viderefakturerTil: viderefakturerTil, forhand: forhand)
                    .environmentObject(store).environmentObject(web)
                    .onAppear { apnet() }
            } label: {
                HStack(spacing: 6) { Image(systemName: u.erRegning ? "doc.badge.plus" : "person.crop.circle.badge.checkmark"); Text(hovedtekst).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                    .frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.borderedProminent)
            if !u.erRegning {
                NavigationLink {
                    BokforView(kilde: .fiken(bilag), kursTekst: kursTekst, viderefakturerTil: viderefakturerTil)
                        .environmentObject(store).environmentObject(web)
                        .onAppear { apnet() }
                } label: {
                    HStack(spacing: 6) { Image(systemName: "magnifyingglass"); Text("\(u.fornavn ?? "Personen") har fått pengene – finn betalingen").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                        .frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.bordered)
            }
            if let ikkeKurset, let t = ikkeKursetTekst {
                Button { ikkeKurset() } label: {
                    HStack(spacing: 6) { Image(systemName: "xmark.circle"); Text(t).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.bordered).tint(.secondary)
            }
            if let fjern {
                Button { fjern() } label: {
                    HStack(spacing: 6) { Image(systemName: "xmark.bin"); Text("Ikke foreningens bilag – fjern").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                        .frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.bordered).tint(.secondary)
            }
            if !u.erRegning {
                Text(kursTekst != nil
                     ? "Utlegget føres som kjøp på 6864 med kvitteringen, merket til forbundet, og havner under Regninger å betale."
                     : "Utlegget føres som kjøp med kvitteringen og havner under Regninger å betale.")
                    .font(.footnote.weight(.regular)).foregroundStyle(.secondary)
            }
        }
    }
}

/// Flisen «Bilag uten betaling» i Superføring åpner bilagene ett kort om gangen, med de samme knappene som på kurssiden
struct UtenBetalingView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var kurs = KursModell.delt
    @State private var nr = 0
    /// Fjernet med «Ikke foreningens bilag» – skjules med en gang, slettes fra Fiken-innboksen når angre-boblen går ut
    @State private var fjernet: Set<Int> = []

    /// Lista og kurset per bilag regnes ut én gang når innboksen, kursene eller fjernet endrer seg – før ble lista
    /// filtrert og sortert flere ganger per tegning, og kurset lett opp i alle kurs for hvert bilag (gk-regnskap-3-18)
    @State private var liste: [(Bilag, UtenBetaling)] = []
    @State private var kursAv: [Int: Kurs] = [:]
    /// Lista er regnet ut (ellers ville «Alle bilag har en betaling» blinket før første utregning)
    @State private var klar = false

    private func oppdater() {
        liste = store.data.innboks.filter { !fjernet.contains($0.document_id) }
            .compactMap { b in b.uten_betaling.map { (b, $0) } }.sorted { $0.1.dato < $1.1.dato }
        // Kurset bilaget hører til (kurssidens egne funn): første kurs som har bilaget, som før
        var av: [Int: Kurs] = [:]
        for k in kurs.kurs {
            for x in kurs.bilagFor(k) {
                if case .fiken(let b) = x.kilde, av[b.document_id] == nil { av[b.document_id] = k }
            }
        }
        kursAv = av
        klar = true
    }

    /// Bilaget hører ikke til foreningens regnskap (lastet opp ved en feil): ut av lista nå, angre i 6 sekunder,
    /// så slettes det fra Fiken-innboksen (havner i Fikens papirkurv) – samme vei som når et brukt bilag ryddes.
    private func fjern(_ b: Bilag) {
        let id = b.document_id
        withAnimation { _ = fjernet.insert(id) }
        store.vis(.init(tekst: "Bilaget er fjernet") {
            withAnimation { _ = fjernet.remove(id) }
        } utfor: {
            do {
                _ = try await API.funksjon("slett_innboks", ["document_id": id])
                await store.last()
            } catch {
                withAnimation { _ = fjernet.remove(id) }
                API.loggFeil(norskFeil(error), sted: "Fjern bilag fra Fiken-innboksen")
                store.feil = "Fiken: fikk ikke fjernet bilaget (\(norskFeil(error))). Prøv igjen."
            }
        })
    }
    private var forbundet: Kontakt? { store.kunder.first { $0.navn.localizedCaseInsensitiveContains("lokomotivførerforbund") } }

    /// Kurset bilaget hører til (kurssidens egne funn), så kjøpet føres på kurset som der
    private func kursFor(_ b: Bilag) -> Kurs? { kursAv[b.document_id] }

    var body: some View {
        List {
            if !klar {
                EmptyView()
            } else if liste.isEmpty {
                ContentUnavailableView("Alle bilag har en betaling", systemImage: "checkmark.circle")
                    .listRowBackground(Color.clear)
            } else {
                let i = min(nr, liste.count - 1)
                let (b, u) = liste[i]
                let k = kursFor(b)
                Section {
                    // Felles bilagsrad øverst (Tor 13.12.2026): navn, dato og beløp som overalt ellers
                    BilagRad(b: BilagVis.fra(b))
                    ManglerKort(symbol: u.erRegning ? "doc.text.fill" : "creditcard.trianglebadge.exclamationmark",
                                tittel: UtenBetalingTekst.tittel(u, kategori: k == nil ? nil : Kurs.kategori(tekst: b.tittel + " " + (b.forklaring ?? ""), leverandor: "").rawValue),
                                under: UtenBetalingTekst.kortUnder(u)) {
                        UtenBetalingKnapper(bilag: b, u: u, kursTekst: k?.tittel, viderefakturerTil: k == nil ? nil : forbundet,
                                            fjern: { fjern(b) })
                    }
                } header: {
                    Text("\(i + 1) av \(liste.count)")
                } footer: {
                    if let f = b.forklaring, !f.isEmpty { Text(f) }
                }
            }
        }
        .navigationTitle("Bilag uten betaling")
        .tittelInline()
        .onAppear { oppdater() }
        .onChange(of: store.data.innboks) { _, _ in oppdater() }
        .onChange(of: fjernet) { _, _ in oppdater() }
        // Kursmodellen (kurs, bilag, avvist) varsler før endringen: regn ut når den er på plass
        .onReceive(kurs.objectWillChange) { _ in Task { oppdater() } }
        .toolbar {
            if liste.count > 1 {
                ToolbarItem(placement: .confirmationAction) {
                    Button { withAnimation { nr = (min(nr, liste.count - 1) + 1) % liste.count } } label: {
                        Label("Hopp til neste bilag", systemImage: "chevron.forward")
                    }
                }
            }
        }
    }
}
