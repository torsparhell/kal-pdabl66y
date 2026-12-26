import Foundation

/// Regnereglene i Løft som ikke trenger skjerm, nett eller telefon. Egen fil så de kan prøves for seg
/// (loft-ios/tester/kjor.sh). 22.12.2026.
enum Regn {
    /// Setningen i feilbanneret. Råteksten fra serveren (ofte engelsk maskintekst) lagres bare i app_feil.
    static func bannertekst(kode: Int?) -> String {
        switch kode {
        case 401, 403: return "Innloggingen virket ikke. Logg inn på nytt."
        case 429: return "Det ble for mange forsøk. Prøv igjen om litt."
        case let k? where k >= 500: return "Tjenesten har en feil akkurat nå. Prøv igjen om litt."
        default: return "Det gikk ikke. Prøv igjen om litt."
        }
    }

    /// Om en feil ved henting fra skyen skal vises i banneret. Tas appen fram uten dekning (på senteret), hentes det av
    /// seg selv, og da er «uten nett» ikke en feil: alt ligger på telefonen og sendes senere. Ekte feil vises alltid, og
    /// uten nett vises når han selv ba om hentingen (dra for å oppdatere, «Prøv igjen», første start).
    /// `urlKode`: koden når feilen er en URLError (nettet), ellers nil (kontroll 26.12.2026, synk2-1).
    static func visHentefeil(automatisk: Bool, urlKode: Int?) -> Bool {
        guard automatisk, let k = urlKode else { return true }
        // Ikke tilkoblet, mistet forbindelsen, tidsavbrudd, finner/når ikke tjeneren, DNS, mobildata av, roaming av
        return ![-1009, -1005, -1001, -1003, -1004, -1006, -1020, -1018].contains(k)
    }

    static func e1rm(_ s: Sett) -> Double { s.reps <= 1 ? s.kg : s.kg * (1 + Double(s.reps) / 30) }

    /// Færrest reps på denne vekta som slår den beste estimerte 1RM-en – samme regel som når settet hakes av.
    /// nil når vekta er 0 (kroppsvekt gir ingen 1RM) eller det ikke finnes noe å slå.
    static func rekordReps(kg: Double, beste: Double) -> Int? {
        guard kg > 0, beste > 0 else { return nil }
        if kg > beste { return 1 }
        var n = max(2, Int(((beste / kg - 1) * 30).rounded(.down)))
        while e1rm(Sett(kg: kg, reps: n)) <= beste { n += 1 }
        return n
    }

    /// Når økta sluttet. Trykkes «Ferdig» lenge etter siste sett (glemt, neste dag), teller tida til siste sett –
    /// ellers ville økta vart i mange timer og ligget på feil dag.
    static func slutt(_ o: Okt, naa: Date = Date()) -> Date {
        guard let siste = o.alleFerdigeSett.compactMap(\.tid).max(), naa.timeIntervalSince(siste) > 3600 else { return naa }
        return siste.addingTimeInterval(120)
    }

    /// Styrkescore: summen av beste estimerte 1RM i de fem øvelsene han gjør oftest, siste 30 dager før en dato.
    /// Like mange ganger: den tyngste først, så navnet. (Før avgjorde tilfeldig rekkefølge i ordboka hvilke fem som talte,
    /// så scoren kunne skifte fra en oppstart til den neste uten at noe var gjort.)
    static func styrkescore(_ okter: [Okt], per dato: Date) -> Int {
        let fra = dato.addingTimeInterval(-30 * 86400)
        var ofte: [String: Int] = [:]
        var beste: [String: Double] = [:]
        for o in okter where o.start <= dato && o.start >= fra {
            for ov in o.ovelser where ov.mal.kg > 0 {
                let n = ov.navn.lowercased()
                ofte[n, default: 0] += 1
                for s in ov.ferdigeSett { beste[n] = max(beste[n] ?? 0, e1rm(s)) }
            }
        }
        let topp = ofte.keys.sorted { a, b in
            if ofte[a]! != ofte[b]! { return ofte[a]! > ofte[b]! }
            let x = beste[a] ?? 0, y = beste[b] ?? 0
            return x != y ? x > y : a < b
        }.prefix(5)
        return Int(topp.map { beste[$0] ?? 0 }.reduce(0, +).rounded())
    }

    /// Fletter øktene fra skyen med dem på telefonen.
    /// - venter: rettet eller laget her og ikke sendt ennå – den lokale utgaven gjelder.
    /// - kjent: økter denne telefonen vet har ligget i skyen. Mangler en slik nå, er den slettet på en annen enhet
    ///   (eller i databasen) og tas bort her; før ble den lastet opp igjen og kom tilbake overalt.
    /// - grense: den eldste økta skyen sendte (bare de 300 siste hentes); eldre lokale økter røres ikke.
    static func flett(lokale: [Okt], sky: [Okt], venter: Set<UUID>, slettes: Set<UUID>, kjent: Set<UUID>, grense: Date)
        -> (okter: [Okt], lastOpp: [Okt]) {
        var alle = Dictionary(sky.filter { !slettes.contains($0.id) }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var opp: [Okt] = []
        for o in lokale where !slettes.contains(o.id) {
            if venter.contains(o.id) { alle[o.id] = o; opp.append(o); continue }
            guard alle[o.id] == nil else { continue }
            if o.start <= grense { alle[o.id] = o; continue }
            // Et helt tomt svar er aldri et tegn på sletting
            if kjent.contains(o.id), !sky.isEmpty { continue }
            alle[o.id] = o
            opp.append(o)
        }
        return (alle.values.sorted { $0.start > $1.start }, opp)
    }

    /// Dagen neste «Styrkeøkt med Løft» settes til: to dager etter økta, aldri før i dag (sendes den sent, uten nett).
    static func nesteTrening(etter slutt: Date, naa: Date = Date(), kalender: Calendar = .current) -> Date {
        let to = kalender.date(byAdding: .day, value: 2, to: slutt) ?? slutt.addingTimeInterval(2 * 86400)
        return max(to, naa)
    }

    /// Fra når siste natt telles: kl. 18 kvelden før. Mellom midnatt og kl. 04 gjelder natta før.
    /// (Før: 18 timer tilbake, så etter kl. 17 manglet starten på natta og søvnen så for kort ut.)
    static func nattFra(_ naa: Date, kalender: Calendar = .current) -> Date {
        let dag = kalender.startOfDay(for: naa)
        let tilbake = kalender.component(.hour, from: naa) < 4 ? -30 : -6
        return kalender.date(byAdding: .hour, value: tilbake, to: dag) ?? naa.addingTimeInterval(-18 * 3600)
    }
}

/// Det telefonen klarer selv, uten Claude.
enum Tolk {
    enum Resultat: Equatable { case sett(kg: Double?, reps: Int), neste, ferdig, stille, musikk(String), ingenting, prat }

    static func lokal(_ raa: String) -> Resultat {
        let t = raa.lowercased()
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        // Talegjenkjenningen setter tegn: «80 kilo, 8» blir «80 kilo. 8». Punktum hører bare til inne i et tall (ko-loft-06)
        let ord = t.split { !$0.isLetter && !$0.isNumber && $0 != "." }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".")) }.filter { !$0.isEmpty }
        guard !ord.isEmpty else { return .ingenting }

        // Uten tegn: «Coach, stille» skal også virke
        let setning = ord.joined(separator: " ")
        if ["ferdig med økta", "ferdig for i dag", "avslutt økta", "økta er ferdig"].contains(where: { setning.contains($0) }) { return .ferdig }
        if setning == "neste" || setning.hasPrefix("neste øvelse") || setning == "neste øvelse" { return .neste }
        if setning.contains("neste sang") || setning.contains("hopp over sangen") { return .musikk("neste") }
        if setning.contains("pause musikken") || setning.contains("stopp musikken") { return .musikk("pause") }
        if setning.contains("spill musikk") || setning.contains("start musikken") { return .musikk("spill") }
        if setning.contains("coach stille") || setning.contains("slutt å lytte") || setning.contains("stopp lytting") { return .stille }

        // Rene settlogger: bare tall og enhetsord, maks seks ord. «80 kilo 8», «8 reps», «8 til», «åtte på 60»
        let lov: Set<String> = ["kilo", "kg", "reps", "rep", "repetisjoner", "ganger", "x", "på", "med", "til", "og", "sett", "tok", "klarte"]
        let tall = ord.compactMap { Double($0) ?? tallord[$0].map { Double($0) } }
        let rest = ord.filter { Double($0) == nil && tallord[$0] == nil && !lov.contains($0) }
        // Teller han høyt («en to tre fire»), er det ikke et sett (ko-loft-07)
        if tall.count >= 3, tall.count == ord.count, zip(tall, tall.dropFirst()).allSatisfy({ $1 == $0 + 1 }) { return .ingenting }
        if !tall.isEmpty, rest.isEmpty, ord.count <= 6 {
            if tall.count == 1 { return tall[0] >= 1 && tall[0] <= 40 ? .sett(kg: nil, reps: Int(tall[0])) : .prat }
            // Hvilket tall er kilo? Det som står ved «kilo/kg», ellers det største.
            var kg: Double?
            if let i = ord.firstIndex(where: { $0 == "kilo" || $0 == "kg" }), i > 0, let v = Double(ord[i - 1]) ?? tallord[ord[i - 1]].map { Double($0) } { kg = v }
            let kandidater = tall.filter { $0 != kg }
            if kg == nil { kg = tall.max() }
            let reps = Int(kandidater.filter { $0 != kg }.first ?? tall.min()!)
            guard reps > 0, reps <= 50 else { return .prat }
            return .sett(kg: kg, reps: reps)
        }
        // Korte lyder og fyllord: ikke send til Claude
        if ord.count < 3 && !["vondt", "tungt", "lett", "sliten", "usikker", "opptatt"].contains(where: { t.contains($0) }) { return .ingenting }
        return .prat
    }

    static let tallord: [String: Int] = [
        "en": 1, "ett": 1, "én": 1, "to": 2, "tre": 3, "fire": 4, "fem": 5, "seks": 6, "sju": 7, "syv": 7, "åtte": 8,
        "ni": 9, "ti": 10, "elleve": 11, "tolv": 12, "tretten": 13, "fjorten": 14, "femten": 15, "seksten": 16,
        "sytten": 17, "atten": 18, "nitten": 19, "tjue": 20,
    ]
}
