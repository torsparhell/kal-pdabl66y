import Foundation

/// Smartflisa (Tor 28.12.2026): én flis som viser den øverste regelen som passer akkurat nå. Bare reglene, uten skjerm og
/// nett, så de virker frakoblet. Prøvd i tester/Tester/Hjem.
struct SmartRegel: Codable, Equatable, Identifiable {
    enum Naar: String, Codable, CaseIterable {
        case vakt, spiller, liste, tid, alltid
    }
    var id: String
    /// Navnet på flistypen («jobb», «spotify» …)
    var flis: String
    var naar: Naar
    /// vakt: så mange timer før den starter
    var timer: Int?
    /// tid: klokkeslett, «HH:mm». Går den over midnatt, gjelder den natta gjennom.
    var fra: String?, til: String?

    static let timevalg = [6, 12, 24, 48, 72]
    /// Reglene som passer for en flistype. Den første er standarden.
    static func valg(_ flis: String) -> [Naar] {
        switch flis {
        case "jobb": [.vakt, .tid, .alltid]
        case "spotify": [.spiller, .tid, .alltid]
        case "handle", "huske", "beskjed": [.liste, .tid, .alltid]
        default: [.tid, .alltid]
        }
    }
    static func ny(_ flis: String) -> SmartRegel {
        SmartRegel(id: UUID().uuidString.lowercased(), flis: flis, naar: valg(flis)[0]).medStandard()
    }
    /// Tallene regelen trenger, når de mangler
    func medStandard() -> SmartRegel {
        var r = self
        if r.naar == .vakt { r.timer = r.timer ?? 48 }
        if r.naar == .tid { r.fra = r.fra ?? "06:00"; r.til = r.til ?? "09:00" }
        return r
    }

    var tekst: String {
        switch naar {
        case .vakt: "Fra \(timer ?? 48) timer før vakt, til den starter"
        case .spiller: "Når noe spilles"
        case .liste: flis == "beskjed" ? "Når det er en ny beskjed" : "Når det står noe på den"
        case .tid: "Fra \(fra ?? "06:00") til \(til ?? "09:00")"
        case .alltid: "Alltid"
        }
    }
}

struct SmartOppsett: Codable, Equatable {
    var regler: [SmartRegel]
    /// Vises når ingen av reglene passer
    var ellers: String

    static let standard = SmartOppsett(regler: [
        SmartRegel(id: "jobb", flis: "jobb", naar: .vakt, timer: 48),
        SmartRegel(id: "spotify", flis: "spotify", naar: .spiller),
        SmartRegel(id: "handle", flis: "handle", naar: .liste),
    ], ellers: "bilder")

    /// Flisa som skal vises. `lov`: hva profilen og låsen tillater nå.
    func velg(_ t: SmartTilstand, lov: (String) -> Bool) -> String? {
        regel(t, lov: lov)?.flis ?? (lov(ellers) ? ellers : nil)
    }
    /// Regelen som gjelder nå. nil: «Ellers».
    func regel(_ t: SmartTilstand, lov: (String) -> Bool) -> SmartRegel? { regler.first { lov($0.flis) && t.passer($0) } }
}

struct SmartTilstand {
    var nå: Date
    var vakter: [(start: Date, slutt: Date)] = []
    var spiller = false
    /// Hvor mye som står på hver liste: «handle», «huske», «beskjed»
    var antall: [String: Int] = [:]
    var kalender = Calendar.current

    func passer(_ r: SmartRegel) -> Bool {
        switch r.naar {
        case .alltid: return true
        case .spiller: return spiller
        case .liste: return (antall[r.flis] ?? 0) > 0
        case .vakt:
            // Er han på jobb nå, vises noe annet, også når den neste vakta er nær
            guard !vakter.contains(where: { $0.start <= nå && nå < $0.slutt }), let neste = vakter.map(\.start).filter({ $0 > nå }).min() else { return false }
            return neste.timeIntervalSince(nå) <= Double(r.timer ?? 48) * 3600
        case .tid:
            guard let fra = Self.minutter(r.fra), let til = Self.minutter(r.til), fra != til else { return false }
            let k = kalender.dateComponents([.hour, .minute], from: nå), m = (k.hour ?? 0) * 60 + (k.minute ?? 0)
            return fra < til ? (fra..<til).contains(m) : m >= fra || m < til
        }
    }

    static func minutter(_ t: String?) -> Int? {
        let d = (t ?? "").split(separator: ":").compactMap { Int($0) }
        guard d.count == 2, (0..<24).contains(d[0]), (0..<60).contains(d[1]) else { return nil }
        return d[0] * 60 + d[1]
    }
}
