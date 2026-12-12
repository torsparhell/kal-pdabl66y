import SwiftUI

// Kvitteringer som mangler, samlet per butikk (Tor 11.12.2026: «Mangler vedlegg: Rema (8 stk)» på siden før,
// og én e-post som spør om alle – med detaljer butikken faktisk kan søke på: dato, nøyaktig beløp, BankAxept/Visa
// og kortnumrene. «Rema vet da ikke hvilket kort "foreningens kort" er.»)

// MARK: Butikknavnet fra bankteksten

enum Butikk {
    /// Butikken og adressen slik de står på kortteksten: «VARER 09.05 REMA TORGGATA TORGGATA 2 OSLO»
    /// → navn «Rema Torggata», adresse «Torggata 2 Oslo». nil når teksten ikke er et kortkjøp.
    static func fraKorttekst(_ tekst: String) -> (navn: String, adresse: String?)? {
        let t = tekst.trimmingCharacters(in: .whitespaces)
        var b = t
        if let r = b.range(of: #"NOK [\d.,]+ "#, options: .regularExpression) { b = String(b[r.upperBound...]) }
        else if let r = b.range(of: #"^VARER \d{2}\.\d{2} "#, options: .regularExpression) { b = String(b[r.upperBound...]) }
        else if !t.uppercased().hasPrefix("VISA VARE") { return nil }
        if let r = b.range(of: " Kurs:") { b = String(b[..<r.lowerBound]) }
        if let r = b.range(of: "*"), b.distance(from: b.startIndex, to: r.lowerBound) <= 4 { b = String(b[r.upperBound...]) }
        b = b.trimmingCharacters(in: .whitespaces)
        let navn = kort(b)
        guard !navn.isEmpty, navn != t else { return nil }
        // Adressen er resten etter navnet, men bare når den ser ut som en gateadresse (ord, så husnummer)
        let rest = b.split(separator: " ").dropFirst(navn.split(separator: " ").count).map(String.init)
        var adresse: String?
        if let forste = rest.first, !forste.contains(where: \.isNumber), rest.dropFirst().contains(where: { $0.allSatisfy(\.isNumber) }) {
            adresse = pen(rest.joined(separator: " "))
        }
        return (pen(navn), adresse)
    }

    /// Kortteksten fra banken er kuttet og full av butikknummer og adresse («KIWI 364 BYPORT JERNB»,
    /// «REMA TORGGATA TORGG», «CLAS OHL 2820 TORGGA»). Tor 10.12.2026: ingen «…» – vis bare navnet.
    /// Kutter ved første ord med siffer og ved et ord som gjentar (eller er en avkuttet kopi av) et tidligere.
    static func kort(_ s: String) -> String {
        let ord = s.split(separator: " ").map(String.init)
        var ut: [String] = []
        for w in ord {
            let lw = w.lowercased()
            if !ut.isEmpty, w.contains(where: \.isNumber) { break }
            if ut.count >= 2, ut.contains(where: { $0.lowercased().hasPrefix(lw) || lw.hasPrefix($0.lowercased()) }) {
                break   // «Rema Torggata Torgg» → «Rema Torggata»
            }
            ut.append(w)
        }
        return ut.isEmpty ? s : ut.joined(separator: " ")
    }

    /// «KIWI 364 BYPORT» → «Kiwi 364 Byport» (bankens store bokstaver)
    static func pen(_ s: String) -> String {
        s.split(separator: " ").map { w -> String in
            w == w.uppercased() && w.count > 2 ? String(w.prefix(1)) + w.dropFirst().lowercased() : String(w)
        }.joined(separator: " ")
    }

    /// REMA-butikkene har e-post på formen <butikk>@rema.no (f.eks. sporveisgaten@rema.no)
    static func kjedeEpost(_ navn: String) -> String? {
        let ord = navn.lowercased().split(separator: " ").map(String.init)
        guard ord.count >= 2, ord[0] == "rema" else { return nil }
        let rest = ord.dropFirst().filter { $0 != "1000" }.joined()
            .replacingOccurrences(of: "æ", with: "ae").replacingOccurrences(of: "ø", with: "o").replacingOccurrences(of: "å", with: "a")
        guard !rest.isEmpty, rest.allSatisfy({ $0.isLetter || $0.isNumber }) else { return nil }
        return rest + "\u{40}rema.no"
    }
}

// MARK: Modellen

struct KvitteringKjop: Identifiable, Hashable {
    let id: String
    let dato: String
    let belop: Double
    let kurs: String
    /// Kurset kjøpet hører til (to kurs kan hete «Listekurs»)
    var kursId: String = ""
    /// Visa-kortet når bankteksten har det («VISA VARE *0443»)
    let kort: String?
    let bankAxept: Bool
    /// Ikke ført i Fiken ennå – bare en banklinje
    let linje: Banklinje?
}

struct KvitteringButikk: Identifiable, Hashable {
    let navn: String
    let adresse: String?
    let kjop: [KvitteringKjop]
    var id: String { navn }
    var sum: Double { kjop.reduce(0) { $0 + $1.belop } }
    var kurs: [String] {
        var sett: [String] = []
        for k in kjop where !sett.contains(k.kurs) { sett.append(k.kurs) }
        return sett
    }
}

extension KursModell {
    /// Alle kurskjøp uten kvittering, samlet per butikk, eldste først. Både kjøp som er ført i Fiken uten kvittering
    /// og banklinjer i kursdagene som ikke er ført (samme utvalg som «Bare en banklinje» på kurssiden).
    func manglerKvittering(sm: SuperforingModell) -> [KvitteringButikk] {
        var kjop: [(navn: String, adresse: String?, k: KvitteringKjop)] = []
        var sett: Set<String> = []

        for kurs in self.kurs {
            for k in kurs.kostnader where k.venterPaKvittering && tilstand(k) != .oslo {
                let id = "k-\(k.id)"
                guard sett.insert(id).inserted else { continue }
                let tekst = k.tekst ?? ""
                let fraKort = Butikk.fraKorttekst(tekst)
                var navn = fraKort?.navn ?? k.leverandorNavn
                for s in [" ASA", " AS"] where navn.hasSuffix(s) { navn = String(navn.dropLast(s.count)) }
                if navn.isEmpty { navn = k.tittel }
                kjop.append((navn, fraKort?.adresse, KvitteringKjop(id: id, dato: k.dato, belop: k.belop, kurs: kurs.tittel, kursId: kurs.id,
                                                                    kort: Kortbruk.kort(i: tekst), bankAxept: tekst.uppercased().hasPrefix("VARER "),
                                                                    linje: nil)))
            }
            let fra = Calendar.current.date(byAdding: .day, value: -2, to: kurs.start) ?? kurs.start
            let til = Calendar.current.date(byAdding: .day, value: 36, to: kurs.slutt) ?? kurs.slutt
            for l in sm.samlet where !l.ignorert && l.belop < 0 {
                // Datoen først: status tolker JSON og er dyr, og dette kjøres fra body for hvert kurs (gjennomgang 12.12.2026)
                guard let d = dag(l.dato), d >= fra, d <= til, case .trenger = sm.status(l) else { continue }
                let kat = Kurs.kategori(tekst: l.tekst + " " + l.tittel, leverandor: l.mottaker ?? "")
                guard kat != .annet && kat != .lokale, kurs.iKursvinduet(l, kategori: kat), !erAvvist(linje: l, kurs: kurs) else { continue }
                let id = "l-\(l.id)"
                guard sett.insert(id).inserted else { continue }
                let fraKort = Butikk.fraKorttekst(l.tekst)
                var navn = fraKort?.navn ?? l.mottaker ?? l.tittel
                for s in [" ASA", " AS"] where navn.hasSuffix(s) { navn = String(navn.dropLast(s.count)) }
                kjop.append((navn, fraKort?.adresse, KvitteringKjop(id: id, dato: l.dato, belop: abs(l.belop), kurs: kurs.tittel, kursId: kurs.id,
                                                                    kort: Kortbruk.kort(i: l.tekst), bankAxept: l.tekst.uppercased().hasPrefix("VARER "),
                                                                    linje: l)))
            }
        }

        let grupper = Dictionary(grouping: kjop) { $0.navn.lowercased() }
        return grupper.values.map { g in
            KvitteringButikk(navn: g[0].navn, adresse: g.compactMap(\.adresse).first,
                             kjop: g.map(\.k).sorted { $0.dato < $1.dato })
        }
        .sorted { ($0.kjop.first?.dato ?? "") < ($1.kjop.first?.dato ?? "") }
    }
}

// MARK: E-posten

extension KvitteringForesporsel {
    /// Én e-post for alle kjøpene i butikken, med det butikken kan søke på i kassesystemet
    @MainActor
    static func lag(_ b: KvitteringButikk, til: String?) -> KvitteringForesporsel {
        let n = b.kjop.count
        let ukedag = DateFormatter()
        ukedag.locale = Locale(identifier: "nb_NO")
        ukedag.dateFormat = "EEEE d. MMMM yyyy"
        func dato(_ s: String) -> String {
            guard let d = dag(s) else { return datoTekst(s) }
            let t = ukedag.string(from: d)
            return t.prefix(1).uppercased() + t.dropFirst()
        }
        let kjente = Array(Set(b.kjop.compactMap(\.kort))).sorted()
        let alleKort = Array(Kortbruk.delt.historikk.keys).sorted()
        let ukjent = b.kjop.contains { $0.kort == nil }

        var betaling: String
        if !ukjent {
            betaling = n == 1 ? "Kjøpet er betalt med foreningens Visa-kort som ender på \(kjente[0])."
                : kjente.count == 1 ? "Alle kjøpene er betalt med foreningens Visa-kort som ender på \(kjente[0])."
                : "Kjøpene er betalt med foreningens Visa-kort – kortnummeret står ved hvert kjøp."
        } else {
            let hvordan = b.kjop.allSatisfy(\.bankAxept) ? "med BankAxept" : "med kort"
            let liste: String = {
                guard alleKort.count > 1 else { return alleKort.first.map { "Kortnummeret ender på \($0)." } ?? "" }
                return "Kortnumrene ender på " + alleKort.dropLast().joined(separator: ", ") + " eller \(alleKort.last!)"
                    + (n == 1 ? " – vi vet ikke hvilket av dem som ble brukt." : " – vi vet ikke hvilket av dem som ble brukt de enkelte dagene.")
            }()
            betaling = (n == 1 ? "Kjøpet er betalt " : "Alle kjøpene er betalt ") + hvordan
                + ", med et av foreningens Visa-kort fra samme bankkonto. " + liste
        }

        let linjer = b.kjop.map { k in
            "• \(dato(k.dato)): \(kr(k.belop))" + (ukjent || kjente.count <= 1 ? "" : (k.kort.map { " (kort som ender på \($0))" } ?? ""))
        }.joined(separator: "\n")

        let sted = "\(b.navn)" + (b.adresse.map { ", \($0)" } ?? "")
        let emne = n == 1 ? "Kopi av kvittering – kortkjøp hos \(b.navn)" : "Kopi av kvitteringer – \(n) kortkjøp hos \(b.navn)"
        let tekst = """
        Hei,

        Jeg er kasserer i Lokomotivpersonalets Forening Oslo. Vi mangler \(n == 1 ? "kvitteringen for ett kjøp" : "kvitteringene for \(n) kjøp") hos dere, \(sted), og trenger \(n == 1 ? "den" : "dem") til regnskapet.

        \(betaling)

        \(n == 1 ? "Kjøpet" : "Kjøpene") (dato og nøyaktig beløp):

        \(linjer)

        Kan dere finne \(n == 1 ? "kvitteringen" : "kvitteringene") i kassesystemet ut fra dato og beløp, og sende en kopi som PDF eller bilde til denne e-postadressen?

        Takk for hjelpen.

        Vennlig hilsen
        Tor Sparhell
        Kasserer, Lokomotivpersonalets Forening Oslo
        """
        return KvitteringForesporsel(til: til, emne: emne, tekst: tekst)
    }
}

// MARK: Visningen

/// Raden på Kurs-oversikten: én butikk, antall kjøp og sum
struct KvitteringButikkRad: View {
    let b: KvitteringButikk
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Ikonboks(symbol: "doc.text.magnifyingglass", farge: .orange)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(b.navn).font(.headline).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Text(kr(b.sum)).font(.headline).monospacedDigit().fixedSize()
                }
                Text(b.kjop.count == 1 ? "1 kjøp uten kvittering" : "\(b.kjop.count) kjøp uten kvittering")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.orange)
                Text(b.kurs.joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// Én butikk: alle kjøpene som mangler kvittering, og én e-post som ber om alle
struct KvitteringButikkView: View {
    let navn: String
    @EnvironmentObject var m: KursModell
    @EnvironmentObject var sm: SuperforingModell
    @State private var epost: KvitteringForesporsel?
    @State private var til: String?

    private var b: KvitteringButikk? { m.manglerKvittering(sm: sm).first { $0.navn == navn } }

    var body: some View {
        List {
            if let b {
                Section {
                    ForEach(b.kjop) { k in
                        if let l = k.linje {
                            NavigationLink { BanklinjeView(linje: l, kursTekst: k.kurs, utenKvittering: true) } label: { rad(k) }
                        } else {
                            rad(k)
                        }
                    }
                } header: {
                    Text(b.adresse ?? "Kjøpene")
                } footer: {
                    Text("Trykk på et kjøp som ikke er ført for å føre det i Fiken uten kvittering.")
                }

                Section {
                    Button {
                        epost = .lag(b, til: til)
                    } label: {
                        Label(b.kjop.count == 1 ? "Be om kvitteringen på e-post" : "Be om alle \(b.kjop.count) kvitteringene på e-post",
                              systemImage: "envelope.fill")
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } footer: {
                    Text(til.map { "E-posten åpnes ferdig utfylt til \($0), med dato, beløp og kortene. Ingenting sendes før du trykker Send." }
                         ?? "E-posten åpnes ferdig utfylt med dato, beløp og kortene. Fyll inn butikkens adresse. Ingenting sendes før du trykker Send.")
                }
            } else {
                ContentUnavailableView("Alle kvitteringene er på plass", systemImage: "checkmark.circle")
                    .listRowBackground(Color.clear)
            }
        }
        .navigationTitle(navn)
        .navigationSubtitle(b.map { $0.kjop.count == 1 ? "1 kjøp uten kvittering" : "\($0.kjop.count) kjøp uten kvittering" } ?? "")
        .sheet(item: $epost) { KvitteringArk(f: $0) }
        .task {
            await Kortbruk.delt.hent()
            if let e = Butikk.kjedeEpost(navn) { til = e } else { til = await sm.epost(for: navn) }
        }
    }

    private func rad(_ k: KvitteringKjop) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(datoTekst(k.dato)) · \(k.kurs)").font(.body).fixedSize(horizontal: false, vertical: true)
                Text(k.linje == nil ? "Ført i Fiken uten kvittering" : "Ikke ført i Fiken")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(kr(k.belop)).monospacedDigit().fixedSize()
        }
    }
}
