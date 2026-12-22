import SwiftUI

// MARK: - Forslagslista på kurssiden (Tor 12.12.2026, skissene v1–v4 + «Lag den og bruk rød»)
//
// Trykk på det oransje merket («Lunsj 1 av 2 · Finn») åpner et ark med alle kjøp og banklinjer fra dagene rundt kurset.
// Hver rad har en kalenderbrikk (datoen stort, og om det er kjøpt, faktura eller belastet), tittelen fra leverandøren
// eller Fiken-teksten (aldri «Kontantkjøp»), og grunnene til at den trolig ikke passer, hver på sin linje i sin farge:
// dato (gul), sum (rosa), type (lilla) og annet kurs (blå). Det Tor har avvist står nederst i rødt – Tor: «når det er
// jeg som velger at dette er noe jeg ikke vil se … så kan det være rødt, for da ser jeg ikke på det igjen».

struct KursForslag: Identifiable, Hashable {
    enum Kilde: Hashable {
        /// En kurskostnad (6864) – på et annet kurs, på ingen kurs, eller på dette kurset men avvist
        case kostnad(Kurskostnad)
        /// Et ført kjøp som ikke er kurskostnad
        case kjop(KandidatKjop)
        /// En banklinje som ikke er ført
        case linje(Banklinje)
    }
    enum GrunnType: Hashable { case dato, sum, type, kurs }
    struct Grunn: Hashable { let type: GrunnType; let tekst: String }
    enum Avvist: Hashable { case ikkeAktuell, osloDekker, ingenKurs, bekreftetAnnet(String) }

    let kilde: Kilde
    let tittel: String
    let under: String
    let dato: Date
    /// «kjøpt», «faktura», «belastet»
    let datoType: String
    let belop: Double
    let kategori: Kurs.Kategori
    var grunner: [Grunn] = []
    var avvist: Avvist? = nil

    /// Nøkkelen navnet Tor gir kjøpet lagres under (regnskap_vedlegg_navn «kjop:<handel>», Tor 13.12.2026)
    var navnNokkel: String? {
        switch kilde {
        case .kostnad(let k): "kjop:\(k.handel)"
        case .kjop(let k): "kjop:\(k.handel)"
        case .linje: nil
        }
    }

    var id: String {
        switch kilde {
        case .kostnad(let k): "k\(k.id)"
        case .kjop(let k): "j\(k.handel)"
        case .linje(let l): "l\(l.id)"
        }
    }

    /// Nøklene som betyr at Tor har avvist forslaget på kurset (nye «Ikke aktuell» og de gamle «Hører ikke til»)
    func avvistNokler(_ k: Kurs) -> [String] {
        var ut = ["\(k.id)|f-\(id)"]
        switch kilde {
        case .kjop(let kj): ut.append("\(k.id)|t-k\(kj.handel)")
        case .linje(let l): ut += ["\(k.id)|l-\(l.id)", "\(k.id)|t-l\(l.id)"]
        case .kostnad: break
        }
        return ut
    }

    var avvistTekst: String {
        switch avvist {
        case .osloDekker: "Du valgte: foreningen betaler selv"
        case .ingenKurs: "Du valgte: hører ikke til noe kurs"
        case .bekreftetAnnet(let t): "Bekreftet til \(t)"
        default: "Du valgte: ikke aktuell"
        }
    }
}

enum KursForslagFinner {
    private static let dagMnd = Date.FormatStyle().day().month(.abbreviated).locale(Locale(identifier: "nb_NO"))
    static func kort(_ d: Date) -> String { d.formatted(dagMnd).replacingOccurrences(of: ".", with: "") }

    /// Kursdagene (fra start, så mange som kurset varer)
    static func kursdager(_ k: Kurs) -> [Date] {
        let s = Calendar.current.startOfDay(for: k.start)
        return (0..<k.dager).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: s) }
    }

    /// Dagen som mangler for kategorien, når den kan sies sikkert («Lunsj dag 2 – torsdag 8. okt»)
    static func tittel(_ kat: Kurs.Kategori?, kurs k: Kurs) -> String {
        guard let kat else { return "Avvist av deg" }
        let dager = kursdager(k)
        let antall = k.forventet.first { $0.0 == kat }?.1 ?? 1
        guard antall > 1 else { return "\(kat.rawValue) til \(k.tittel.lowercased())et" }
        let cal = Calendar.current
        let harDager = Set(k.kostnader.filter { $0.kategori == kat }.compactMap { dag($0.dato) }.map { cal.startOfDay(for: $0) })
        let uten = dager.enumerated().filter { !harDager.contains($0.element) }
        if k.kostnader.filter({ $0.kategori == kat }).count == antall - 1, uten.count == 1, let (i, d) = uten.first {
            let f = Date.FormatStyle().weekday(.wide).day().month(.abbreviated).locale(Locale(identifier: "nb_NO"))
            return "\(kat.rawValue) dag \(i + 1) – \(d.formatted(f).replacingOccurrences(of: ".", with: ""))"
        }
        return "\(kat.rawValue): \(k.kostnader.filter { $0.kategori == kat }.count) av \(antall) kursdager"
    }

    /// Alle forslag for det som mangler (kat), delt i trolige, andre og avviste
    @MainActor
    static func finn(kurs k: Kurs, kat: Kurs.Kategori?, m: KursModell, sm: SuperforingModell, leggTil: Bool = false)
        -> (trolige: [KursForslag], andre: [KursForslag], avviste: [KursForslag]) {
        let cal = Calendar.current
        // «Legg til» leter bredere (Tor 14.12.2026: hotellfakturaen for pensjonskurset 12.11 kom 23.11 og ble ikke vist):
        // fakturaer kommer ofte uker etter kurset
        let fra = cal.date(byAdding: .day, value: leggTil ? -14 : -6, to: cal.startOfDay(for: k.start))!
        let til = cal.date(byAdding: .day, value: leggTil ? 46 : 8, to: cal.startOfDay(for: k.slutt))!
        func iVindu(_ d: Date) -> Bool { d >= fra && d < til }

        let her = Set(k.kostnader.map(\.id))
        var alle: [KursForslag] = []

        // Kurskostnader (6864) på andre kurs eller på ingen kurs
        for c in m.alleKostnader where !her.contains(c.id) {
            // Dagene kostnaden gjelder (fra bilaget) teller før fakturadatoen
            guard let d = c.gjelder?.fra ?? dag(c.dato), iVindu(d) || (dag(c.dato).map(iVindu) ?? false) else { continue }
            // Alt fakturert eller i et utkast på et annet kurs (Tor 13.12.2026: Olivia-middagen 8 200 kr sto på
            // faktura 10294 for listekurset 7.–8. okt, men ble foreslått på listekurset uka etter)
            switch m.tilstand(c) {
            case .fakturert, .manuelt, .iUtkast: continue
            default: break
            }
            if m.fakturerteKjop.contains(c.handel) { continue }
            // Bekreftet til et kurs av Tor (14.12.2026): tas helt ut av andre kurs sine lister
            if m.bekreftetKurs(c.handel, c.belop) != nil { continue }
            var f = lag(.kostnad(c), tekst: c.tekst, leverandor: c.leverandor, dato: d, belop: c.belop, betalt: c.betalt, forfall: c.forfall)
            if m.knyttetKurs(c.handel) == KursModell.ingenKurs { f.avvist = .ingenKurs }
            alle.append(f)
        }
        // Dette kursets kostnader som foreningen betaler selv
        for c in k.kostnader where m.tilstand(c) == .oslo {
            guard let d = dag(c.dato) else { continue }
            var f = lag(.kostnad(c), tekst: c.tekst, leverandor: c.leverandor, dato: d, belop: c.belop, betalt: c.betalt, forfall: c.forfall)
            f.avvist = .osloDekker
            alle.append(f)
        }
        // Førte kjøp som ikke er kurskostnader
        let knyttetHer = Set(k.kostnader.map(\.handel))
        for kj in m.kandidatKjop where !knyttetHer.contains(kj.handel) {
            guard let d = dag(kj.dato), iVindu(d), kj.belop > 0, !m.fakturerteKjop.contains(kj.handel),
                  m.bekreftetKurs(kj.handel, kj.belop) == nil else { continue }
            alle.append(lag(.kjop(kj), tekst: kj.tekst, leverandor: kj.leverandor, dato: d, belop: kj.belop, betalt: kj.betalt, forfall: kj.forfall))
        }
        // Banklinjer ut som ikke er ført
        for l in sm.samlet where !l.ignorert && l.belop < 0 {
            guard case .trenger = sm.status(l), let d = TroligFinner.kjopsdag(l), iVindu(d) else { continue }
            // Bekreftet til dette kurset: står alt på kurssiden (Tor 13.12.2026)
            let bekr = m.bekreftet[l.id]
            if bekr?.kurs == k.id { continue }
            let bokfort = dag(l.dato)
            let navn = l.mottaker?.isEmpty == false ? l.mottaker! : TroligFinner.kortnavn(l.tekst)
            let katL = Kurs.kategori(tekst: l.tekst + " " + l.tittel, leverandor: l.mottaker ?? "")
            alle.append(KursForslag(kilde: .linje(l), tittel: navn.isEmpty ? l.tittel : navn,
                                    under: "Banklinje · ikke ført" + (bokfort.map { cal.isDate($0, inSameDayAs: d) ? "" : " · belastet \(kort($0))" } ?? ""),
                                    dato: d, datoType: bokfort.map { cal.isDate($0, inSameDayAs: d) } == false ? "kjøpt" : "belastet",
                                    belop: abs(l.kroner), kategori: katL,
                                    avvist: bekr.map { b in KursForslag.Avvist.bekreftetAnnet(b.tittel.lowercased() + (m.kursStart(b.kurs).map { " " + kort($0) } ?? "")) }))
        }

        // Avvist med «Aldri kurs» (alle kurs), «Ikke aktuell» (dette kurset) eller de gamle «Hører ikke til»
        alle = alle.map { f in
            var f = f
            if f.avvist == nil && m.aldriKurs(f) { f.avvist = .ingenKurs }
            if f.avvist == nil && m.forslagAvvist(f, kurs: k) { f.avvist = .ikkeAktuell }
            return f
        }

        let avviste = alle.filter { $0.avvist != nil }.sorted { $0.dato < $1.dato }
        // «Legg til» (Tor 13.12.2026): alle kjøp og banklinjer rundt kurset, uansett kategori, nærmest kurset først
        guard let kat else {
            guard leggTil else { return ([], [], avviste) }
            let midt = k.start.addingTimeInterval(k.slutt.timeIntervalSince(k.start) / 2)
            return ([], alle.filter { $0.avvist == nil }.sorted { abs($0.dato.timeIntervalSince(midt)) < abs($1.dato.timeIntervalSince(midt)) }, avviste)
        }

        let medGrunner = alle.filter { $0.avvist == nil }.map { f -> KursForslag in
            var f = f
            f.grunner = grunner(f, kat: kat, kurs: k, m: m)
            return f
        }
        let midt = k.start.addingTimeInterval(k.slutt.timeIntervalSince(k.start) / 2)
        let trolige = medGrunner.filter { $0.grunner.isEmpty }.sorted { $0.dato < $1.dato }
        let andre = medGrunner.filter { !$0.grunner.isEmpty }.sorted {
            ($0.grunner.count, abs($0.dato.timeIntervalSince(midt))) < ($1.grunner.count, abs($1.dato.timeIntervalSince(midt)))
        }
        return (trolige, andre, avviste)
    }

    /// Tittel: leverandøren, ellers teksten i Fiken – aldri «Kontantkjøp» (Tor 12.12.2026: «sier så lite»)
    private static func lag(_ kilde: KursForslag.Kilde, tekst: String?, leverandor: String?, dato d: Date, belop: Double,
                            betalt: String?, forfall: String?) -> KursForslag {
        let kontant = leverandor == nil || leverandor == "cash_purchase"
        let t = (tekst ?? "").trimmingCharacters(in: .whitespaces)
        let tittel = kontant ? (t.isEmpty ? "Kjøp uten tekst" : t) : leverandor!
        var under: [String] = []
        if !kontant && !t.isEmpty { under.append("«\(t)»") } else { under.append("Kjøp i Fiken") }
        if !kontant {
            if let b = dag(betalt) { under.append("betalt \(kort(b))") }
            else if let ff = dag(forfall) { under.append("forfall \(kort(ff))") }
        }
        let kat = Kurs.kategori(tekst: t, leverandor: kontant ? "" : (leverandor ?? ""))
        return KursForslag(kilde: kilde, tittel: tittel, under: under.joined(separator: " · "), dato: d,
                           datoType: kontant ? "kjøpt" : "faktura", belop: belop, kategori: kat)
    }

    /// Hvorfor forslaget trolig ikke passer det som mangler. Tom liste = trolig denne.
    @MainActor
    private static func grunner(_ f: KursForslag, kat: Kurs.Kategori, kurs k: Kurs, m: KursModell) -> [KursForslag.Grunn] {
        var ut: [KursForslag.Grunn] = []
        let cal = Calendar.current
        let tekst: String = {
            switch f.kilde {
            case .kostnad(let c): return (c.tekst ?? "") + " " + (c.leverandor ?? "")
            case .kjop(let kj): return (kj.tekst ?? "") + " " + (kj.leverandor ?? "")
            case .linje(let l): return l.tekst + " " + l.tittel + " " + (l.mottaker ?? "")
            }
        }()

        // Annet kurs: kostnaden står på et annet kurs, eller teksten peker dit
        var annet: Kurs?
        if case .kostnad(let c) = f.kilde {
            annet = m.kurs.first { kk in kk.id != k.id && kk.kostnader.contains { $0.id == c.id } }
        }
        if annet == nil { annet = KursHenvisning.kurs(tekst: tekst, dato: f.dato, alle: m.kurs, her: k) }
        if let a = annet {
            ut.append(.init(type: .kurs, tekst: "Hører til \(a.tittel) \(kort(a.start))"))
        }

        // Type
        if TroligFinner.erAnnet(tekst) {
            ut.append(.init(type: .type, tekst: "Teksten tyder på noe annet enn kurs"))
        } else if f.kategori != .annet && f.kategori != kat {
            ut.append(.init(type: .type, tekst: "\(f.kategori.rawValue), ikke \(kat.rawValue.lowercased())"))
        }

        // Dato
        let dager = kursdager(k)
        let paaKursdag = dager.contains { cal.isDate($0, inSameDayAs: f.dato) }
        if kat == .lunsj || kat == .middag || kat == .snacks {
            if f.datoType == "faktura" {
                // Regninger kommer etter kurset: se etter dagen i teksten
                if let td = KursHenvisning.dato(i: tekst, naer: f.dato) {
                    if !dager.contains(where: { cal.isDate($0, inSameDayAs: td) }) {
                        ut.append(.init(type: .dato, tekst: "Teksten sier \(kort(td)), ikke en kursdag"))
                    }
                } else if f.dato < dager.first ?? k.start {
                    ut.append(.init(type: .dato, tekst: "Fakturert før kurset"))
                } else if !paaKursdag {
                    ut.append(.init(type: .dato, tekst: "Fakturaen sier ikke hvilken dag maten var"))
                }
            } else if !paaKursdag {
                let forst = dager.first ?? k.start, sist = dager.last ?? k.slutt
                let n = f.dato < forst
                    ? (cal.dateComponents([.day], from: cal.startOfDay(for: f.dato), to: forst).day ?? 0)
                    : (cal.dateComponents([.day], from: sist, to: cal.startOfDay(for: f.dato)).day ?? 0)
                let verb = f.datoType == "belastet" ? "Belastet" : "Kjøpt"
                ut.append(.init(type: .dato, tekst: "\(verb) \(n) \(n == 1 ? "dag" : "dager") \(f.dato < forst ? "før" : "etter") kurset"))
            } else if k.kostnader.contains(where: { $0.kategori == kat && dag($0.dato).map { cal.isDate($0, inSameDayAs: f.dato) } == true }) {
                ut.append(.init(type: .dato, tekst: "\(kat.rawValue) den dagen er alt ført"))
            }
        }

        // Sum, mot det samme på kurset ellers
        let samme = k.kostnader.filter { $0.kategori == kat && m.tilstand($0) != .oslo }.map(\.belop)
        if !samme.isEmpty {
            let snitt = samme.reduce(0, +) / Double(samme.count)
            let forhold = f.belop / max(snitt, 1)
            let navn = kat.rawValue.lowercased() + (samme.count == 1 && (k.forventet.first { $0.0 == kat }?.1 ?? 1) > 1 ? " dag 1" : " ellers")
            if forhold >= 2.5 { ut.append(.init(type: .sum, tekst: "\(Int(forhold.rounded())) ganger så mye som \(navn)")) }
            else if forhold >= 1.8 { ut.append(.init(type: .sum, tekst: "Dobbelt så mye som \(navn)")) }
            else if forhold <= 0.4 { ut.append(.init(type: .sum, tekst: "Mye mindre enn \(navn)")) }
        } else if kat == .lunsj && f.belop >= 6000 {
            ut.append(.init(type: .sum, tekst: "Middagsbeløp, ikke lunsj"))
        }
        return ut
    }
}

// MARK: - Visning

/// Kalenderbrikken: dagen stort, måneden i kategoriens farge over, og hva datoen gjelder under
struct KalenderBrikk: View {
    let dato: Date
    let type: String
    let farge: Color
    /// «uten bilag» i oransje med oransje ramme (Tor 13.12.2026, skisse A)
    var typeFarge: Color = .secondary
    var ramme: Color? = nil
    var body: some View {
        VStack(spacing: 0) {
            Text(dato.formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: "nb_NO"))).replacingOccurrences(of: ".", with: ""))
                .font(.caption2.weight(.semibold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 1)
                .background(farge)
            Text("\(Calendar.current.component(.day, from: dato))")
                .font(.title3.weight(.semibold)).monospacedDigit()
                .padding(.top, 1)
            Text(type).font(.caption2).foregroundStyle(typeFarge).padding(.bottom, 2)
                .minimumScaleFactor(0.8)
        }
        .frame(width: 50)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(ramme ?? Color.secondary.opacity(0.35), lineWidth: ramme == nil ? 0.5 : 1.5))
        .accessibilityElement(children: .combine)
    }
}

extension KursForslag.GrunnType {
    var farge: Color {
        switch self {
        case .dato: .orange
        case .sum: .pink
        case .type: .purple
        case .kurs: .blue
        }
    }
    var ikon: String {
        switch self {
        case .dato: "calendar"
        case .sum: "banknote"
        case .type: "tag"
        case .kurs: "graduationcap"
        }
    }
}

/// Én farget grunn på egen linje
struct GrunnMerke: View {
    let tekst: String
    let ikon: String
    let farge: Color
    var body: some View {
        Label(tekst, systemImage: ikon)
            .font(.footnote.weight(.medium))
            .foregroundStyle(farge)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(farge.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Arket med forslagene for det som mangler (kat), eller bare de avviste (kat = nil)
struct KursForslagView: View {
    let kurs: Kurs
    let kat: Kurs.Kategori?
    let forbundet: Kontakt?
    /// Åpnet fra «Legg til» på kurssiden: viser alle kjøp rundt kurset, også når ingenting mangler
    var leggTil = false
    @EnvironmentObject var m: KursModell
    @EnvironmentObject var sm: SuperforingModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @EnvironmentObject var disk: GoogleDisk
    @Environment(\.dismiss) private var lukk
    @State private var vis: KursForslag?
    @State private var endre: KursForslag?
    @State private var jobber = false
    @State private var feil: String?

    /// Om hotell skal være med på kurset, ut fra kurs-e-postene (studieutvalget, deltakerlister)
    @ViewBuilder private var hotellSvar: some View {
        if let e = kurs.hotellEpost {
            VStack(alignment: .leading, spacing: 4) {
                Label("Hotell skal være med", systemImage: "bed.double.fill")
                    .font(.body.weight(.semibold)).foregroundStyle(.orange)
                Text("E-posten «\(e.emne ?? "uten emne")»\(e.fra.map { " fra \($0)" } ?? "") \(datoTekst(String(e.dato.prefix(10)))) nevner hotell eller overnatting.")
                    .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 2)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Label("Trolig ikke hotell", systemImage: "bed.double")
                    .font(.body.weight(.semibold))
                Text("Ingen e-post om kurset nevner hotell eller overnatting.\nKom det et hotellkjøp likevel, står det under.")
                    .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 2)
        }
    }

    var body: some View {
        let r = KursForslagFinner.finn(kurs: kurs, kat: kat, m: m, sm: sm, leggTil: leggTil)
        NavigationStack {
            List {
                if kat == .hotell && !kurs.kostnader.contains(where: { $0.kategori == .hotell }) {
                    // Skal hotell være med? (Tor 13.12.2026) – svaret står her, ikke som et nytt element på kurssiden
                    Section { hotellSvar }
                }
                if kat != nil {
                    if !r.trolige.isEmpty {
                        Section("Trolig denne") { ForEach(r.trolige) { rad($0) } }
                    } else {
                        Section { Text("Fant ingen som passer godt.").foregroundStyle(.secondary) }
                    }
                    if !r.andre.isEmpty {
                        Section("Passer nok ikke") { ForEach(r.andre) { rad($0) } }
                    }
                }
                if leggTil {
                    if r.andre.isEmpty {
                        Section { Text("Fant ingen kjøp eller banklinjer rundt kurset.").foregroundStyle(.secondary) }
                    } else {
                        Section("Kjøp og banklinjer rundt kurset") { ForEach(r.andre) { rad($0) } }
                    }
                }
                if !r.avviste.isEmpty {
                    Section {
                        ForEach(r.avviste) { rad($0) }
                            .listRowBackground(Color.red.opacity(0.10))
                    } header: {
                        Label("Avvist av deg", systemImage: "xmark.circle.fill")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.red).textCase(nil)
                    }
                }
            }
            .listeGruppert()
            // Feilen som banner øverst (gjennomgang 21.12.2026). Prøv igjen henter kurset på nytt – gjør ikke valget en gang til.
            .feilBanner($feil, sted: "kursforslag") { Task { await m.last(web: web, disk: disk, data: store.data) } }
            .navigationTitle(leggTil ? "Legg til på kurset" : KursForslagFinner.tittel(kat, kurs: kurs))
            .tittelInline()
            .navigationSubtitle(kat == nil ? Text("") : Text("Kjøp og banklinjer \(periode)"))
            // Tor 13.12.2026: «her må det stå hvilket kurs jeg jobber i, og den bør være låst» – kurset med datoene står
            // i navigasjonslinja, som står fast mens lista ruller (ikke en egen linje: designreglene, søylen på Duo)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(kurs.tittel).font(.headline)
                            .minimumScaleFactor(0.6).multilineTextAlignment(.center)
                        Text("\(Kurs.dagerTekst(kurs.start, kurs.sisteDag)) \(String(Calendar.current.component(.year, from: kurs.sisteDag)))\(leggTil ? " · legg til" : "")")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .minimumScaleFactor(0.7)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Lukk", systemImage: "xmark") { lukk() } }
            }
            .navigationDestination(item: $vis) { detalj($0) }
            .disabled(jobber)
            .overlay { if jobber { ProgressView().controlSize(.large) } }
            .confirmationDialog("", isPresented: Binding(get: { endre != nil }, set: { if !$0 { endre = nil } }), titleVisibility: .hidden) {
                if let f = endre { endreValg(f) }
                Button("Avbryt", role: .cancel) {}
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var periode: String {
        let cal = Calendar.current
        let fra = cal.date(byAdding: .day, value: leggTil ? -14 : -6, to: kurs.start)!
        let til = cal.date(byAdding: .day, value: leggTil ? 45 : 7, to: kurs.slutt)!
        return "\(cal.component(.day, from: fra)).–\(KursForslagFinner.kort(til))"
    }

    // MARK: Rad

    /// Felles rader (Tor 13.12.2026: «samme felleskode som de andre, men med ekstra knapper»): banklinjer får
    /// banklinjeraden, kjøp får bilagsraden med navnet Tor har gitt kjøpet. Merkene står under teksten,
    /// knappene på egen linje under raden – som «Til Fiken»/«Ikke bilag» i Innboks.
    @ViewBuilder private func rad(_ f: KursForslag) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Trykk på raden: kjøpet med vedlegget, eller banklinja (Tor: «kan jeg trykke … og se vedleggene?»)
            Button { vis = f } label: {
                Group {
                    switch f.kilde {
                    case .linje(let l):
                        // Brikken sier «uten bilag» i oransje (Tor 13.12.2026, valgte skisse A)
                        BanklinjeRad(l: l, utenBilag: true) { merker(f) }
                    case .kostnad, .kjop:
                        BilagRad(b: BilagVis(nokkel: f.navnNokkel ?? f.id,
                                             tittel: f.navnNokkel.flatMap { BilagInfoLager.delt.navn[$0] } ?? f.tittel,
                                             fra: f.under, info: nil, reserveBelop: f.belop,
                                             reserveDato: isoTekst(f.dato), reserveType: f.datoType)) { merker(f) }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Åpner kjøpet med vedlegget")

            // Bryter til ny linje når knappene ikke får plass (aldri «…»). Ikke MerkeFlyt her: knappene fikk feil
            // størrelse i den og ble høye smale piller uten tekst (Tor 15.12.2026). Byttet til stabler i 1.98 var ikke nok –
            // i lista ble Label vist som bare symbol og knappen strukket på høykant. Nå: egen tekst + symbol (ikke Label),
            // hver knapp låst til sin naturlige størrelse, og stablene kan ikke strekkes i høyden.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { knapper(f) }.fixedSize()
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) { knapper(f, del: 1) }.fixedSize()
                    HStack(spacing: 10) { knapper(f, del: 2) }.fixedSize()
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .controlSize(.small)
            .padding(.leading, 60)
        }
        .padding(.vertical, 2)
    }

    /// Knappene under et forslag. del nil = alle, 1 = Bruk og Ikke aktuell, 2 = Aldri kurs
    @ViewBuilder private func knapper(_ f: KursForslag, del: Int? = nil) -> some View {
                if case .bekreftetAnnet = f.avvist {
                    EmptyView()   // trykk på raden åpner banklinja; bekreftelsen endres på det andre kurset
                } else if f.avvist != nil {
                    if del != 2 {
                        Button { endre = f } label: { knappTekst("Endre", "arrow.uturn.backward") }
                            .buttonStyle(.bordered).tint(.red).fixedSize()
                    }
                } else {
                    if del != 2 {
                        Button { bruk(f) } label: { knappTekst("Bruk", "plus").foregroundStyle(.white) }
                            .buttonStyle(.borderedProminent).tint(.teal).fixedSize()
                        Button { ikkeAktuell(f) } label: { knappTekst("Ikke aktuell", "xmark") }
                            .buttonStyle(.bordered).tint(.secondary).fixedSize()
                    }
                    if del != 1 {
                        // Tor 14.12.2026: kjøp som aldri skal på et kurs – avvist på alle kurs, kan angres
                        Button { aldriKurs(f) } label: { knappTekst("Aldri kurs", "nosign") }
                            .buttonStyle(.bordered).tint(.secondary).fixedSize()
                            .accessibilityHint("Står som avvist på alle kurs")
                    }
                }
    }

    /// Symbol og tekst side om side i naturlig størrelse – teksten kan aldri klemmes bort eller brytes per bokstav
    private func knappTekst(_ tekst: String, _ ikon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: ikon)
            Text(tekst)
        }
        .fixedSize()
    }

    /// Tor 13.12.2026: «gråfargen er ikke nok til å vise at det mangler vedlegg» – egen oransje merkelapp
    private func manglerVedlegg(_ f: KursForslag) -> Bool {
        switch f.kilde {
        case .linje: true                       // banklinjer her er ikke ført, så de har ikke bilag ennå
        case .kostnad(let k): k.venterPaKvittering
        case .kjop(let k): k.vedlegg == 0
        }
    }

    @ViewBuilder private func merker(_ f: KursForslag) -> some View {
        if manglerVedlegg(f) { BilagMerke(tekst: "Mangler vedlegg", art: "sjekk") }
        if case .bekreftetAnnet = f.avvist {
            GrunnMerke(tekst: f.avvistTekst, ikon: "checkmark.circle", farge: .green)
        } else if f.avvist != nil {
            GrunnMerke(tekst: f.avvistTekst, ikon: "xmark.circle", farge: .red)
        } else {
            ForEach(f.grunner, id: \.self) { g in GrunnMerke(tekst: g.tekst, ikon: g.type.ikon, farge: g.type.farge) }
        }
    }

    @ViewBuilder private func detalj(_ f: KursForslag) -> some View {
        switch f.kilde {
        case .kostnad(let c):
            KjopSide(v: Viderefakturering(id: 0, handel: c.handel, kundeId: 0, kundeNavn: "", dato: c.dato,
                                            beskrivelse: c.tekst ?? c.tittel, netto: c.belop))
        case .kjop(let kj):
            KjopSide(v: Viderefakturering(id: 0, handel: kj.handel, kundeId: 0, kundeNavn: "", dato: kj.dato,
                                            beskrivelse: kj.tekst ?? kj.navn, netto: kj.belop))
        case .linje(let l):
            BanklinjeView(linje: l, kursTekst: kurs.tittel)
        }
    }

    // MARK: Handlinger

    private func ikkeAktuell(_ f: KursForslag) {
        let modell = m, k = kurs
        modell.avvisForslag(f, kurs: k)
        store.vis(.init(tekst: "«\(f.tittel)» er ikke aktuell") { await MainActor.run { modell.avvisForslag(f, kurs: k, angre: true) } })
    }

    private func aldriKurs(_ f: KursForslag) {
        let modell = m
        modell.settAldriKurs(f)
        store.vis(.init(tekst: "«\(f.tittel)» står som avvist på alle kurs") { await MainActor.run { modell.settAldriKurs(f, angre: true) } })
    }

    /// «Bruk»: kjøpet knyttes til kurset (og merkes til forbundet når det ikke er merket); en banklinje åpnes for føring
    private func bruk(_ f: KursForslag) {
        let k = kurs, modell = m, w = web, dk = disk, data = store.data
        let katTekst = (kat ?? f.kategori).rawValue.lowercased()
        switch f.kilde {
        case .linje:
            vis = f
        case .kostnad(let c):
            if let a = m.annetKurs(c, her: k), a.fakturert {
                feil = "\(c.tittel) er fakturert på \(a.navn) og kan ikke flyttes herfra."
                return
            }
            Task {
                // Før sto det «brukt» og arket lukket seg også når Fiken sa nei (feiljakt 2026-12-22-ko-regnskap-38)
                guard await gjor({ try await modell.flyttHit(c, kurs: k, web: w) }) else { return }
                store.vis(.init(tekst: "«\(f.tittel)» brukt som \(katTekst)") {
                    await MainActor.run { modell.horerTil(c, kurs: nil) }
                    await modell.last(web: w, disk: dk, data: data)
                })
                lukk()
            }
        case .kjop(let kj):
            let t = Trolig(kilde: .kjop(kj), kategori: kat ?? f.kategori, sted: f.tittel, dato: f.dato, belop: f.belop, grunn: "")
            let merket = m.kandidatVf[kj.handel]?.first
            let iAnnetUtkast = merket.map { $0.utkast && !$0.fakturert } ?? false
            // «Ikke sjekket» er ikke «ikke merket»: står kjøpet alt på viderefakturering, skal det ikke merkes en gang til
            let altMerket = m.ventende.contains { $0.handel == kj.handel }
            Task {
                guard await gjor({
                    if iAnnetUtkast { try await modell.flyttHit(t, kurs: k, web: w) }
                    else { try await modell.knytt(t, til: k, merkTil: (merket == nil && !altMerket) ? forbundet?.id : nil, web: w) }
                }) else { return }
                store.vis(.init(tekst: "«\(f.tittel)» brukt som \(katTekst)") {
                    await MainActor.run { modell.fjernKnytting(kj.handel) }
                    await modell.last(web: w, disk: dk, data: data)
                })
                lukk()
            }
        }
    }

    /// Valgene for et avvist forslag – knappene sier hele handlingen
    @ViewBuilder private func endreValg(_ f: KursForslag) -> some View {
        let k = kurs, modell = m
        switch f.avvist {
        case .osloDekker:
            if case .kostnad(let c) = f.kilde {
                Button("Bruk på kurset og fakturer forbundet") {
                    Task { await gjor { try await modell.merkOslo(c, dekker: false) } }
                }
                Button("Hører ikke til noe kurs") {
                    Task {
                        guard await gjor({
                            try await modell.merkOslo(c, dekker: false)
                            modell.ikkeKurs(c)
                        }) else { return }
                        store.vis(.init(tekst: "«\(f.tittel)» hører ikke til noe kurs") {
                            await MainActor.run { modell.ikkeKurs(c, angre: true) }
                            try? await modell.merkOslo(c, dekker: true)
                        })
                    }
                }
            }
        case .ingenKurs:
            if modell.aldriKurs(f) {
                Button("Vis som forslag på alle kurs igjen") { modell.settAldriKurs(f, angre: true) }
            } else if case .kostnad(let c) = f.kilde {
                Button("Bruk på \(k.tittel.lowercased())et") {
                    modell.horerTil(c, kurs: k)
                    Task { await modell.last(web: web, disk: disk, data: store.data) }
                }
            }
        default:
            Button("Vis som forslag igjen") { modell.avvisForslag(f, kurs: k, angre: true) }
        }
    }

    /// Svarer om handlingen gikk – kvitteringen og lukkingen kommer bare da
    @discardableResult
    private func gjor(_ f: () async throws -> Void) async -> Bool {
        jobber = true
        defer { jobber = false }
        feil = nil
        var gikk = true
        do { try await f() } catch { feil = norskFeil(error); gikk = false }
        await m.last(web: web, disk: disk, data: store.data)
        return gikk
    }
}
