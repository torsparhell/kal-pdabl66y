import SwiftUI

// Kalenderen som kontekst på banklinja (0.18, Tor 6.12.2026: «9. sept var det jo toglederkurs, det står i kalenderen.
// Dette er kontekst jeg forventer at du ser og foreslår»).
// Appen henter det som skjedde i Nettside Kalender rundt banklinjas dato, viser det på linja og foreslår
// kurskonto (6864) og tekst når et kurs passer. Utlegg betales gjerne noen dager etter kurset, så vinduet går
// en uke bakover og én dag fram. Navnet på den som la inn kurset (f.eks. noen i studieutvalget) teller
// ekstra når det står på banklinja.
// Interne møter (0.32, Tor 7.12.2026: «På denne dagen var det et forretningsutvalgsmøte, så dette var lunsj,
// servering interne møter-kontoen»): foreningens egne styre-, FU-, kasserer- og verneutvalgsmøter (Møter-appens
// mote_moter, RPC regnskap_interne_moter) tas med. Mat kjøpt samme dag eller like etter føres på 7710.

/// En hendelse i kalenderen sett fra en banklinje
struct KalenderTreff: Identifiable, Hashable, Codable {
    let h: GoogleDisk.Hendelse
    /// Dager fra hendelsen var ferdig til banklinja (0 = samme dag, negativ = før hendelsen)
    let dagerEtter: Int
    /// Den som la inn hendelsen står på banklinja
    let navnTreff: Bool
    var id: String { h.id }

    var poeng: Int {
        var p = 10 - min(abs(dagerEtter), 10)
        if dagerEtter < 0 { p -= 3 }      // kjøp før arrangementet er sjeldnere enn utlegg etterpå
        if h.erKurs { p += 3 }
        if h.erInterntMote && dagerEtter == 0 { p += 2 }
        if navnTreff { p += 8 }
        return p
    }

    var naarTekst: String {
        switch dagerEtter {
        case 0: return "samme dag"
        case 1: return "dagen før"
        case let d where d > 1: return "\(d) dager før"
        case -1: return "dagen etter"
        default: return "\(-dagerEtter) dager etter"
        }
    }

    /// Navnet Tor bruker i Fiken (f.eks. «Kurs togleder/krise» for «Kurs samhandling, krisehåndtering og beredskap»)
    var kortnavn: String { Self.kortnavn(h.tittel) }

    static func kortnavn(_ tittel: String) -> String {
        switch Kurs.type(tittel) {
        case "samhandlingskurs": return "Kurs togleder/krise"
        case "organisasjonskurs": return "Organisasjonskurs"
        case let t?: return t.prefix(1).uppercased() + t.dropFirst()
        case nil: return tittel
        }
    }

    /// Teksten som foreslås i Beskrivelse: kursnavn + hva det var (lunsj, middag …) når appen ser det
    func forslag(tekst: String, leverandor: String) -> String {
        if h.erInterntMote {
            let kat = Kurs.kategori(tekst: tekst, leverandor: leverandor)
            let hva = [.lunsj, .middag, .snacks].contains(kat) ? kat.rawValue : "Servering"
            return "\(hva) \(h.tittel)"
        }
        guard h.erKurs else { return h.tittel }
        let kat = Kurs.kategori(tekst: tekst, leverandor: leverandor)
        return kat == .annet || kat == .lokale ? kortnavn : "\(kortnavn) \(kat.rawValue.lowercased())"
    }
}

enum Kalenderkontekst {
    /// Hentet kalender per år, så hver banklinje ikke spør Google på nytt
    @MainActor private static var hurtig: [Int: [GoogleDisk.Hendelse]] = [:]
    /// Foreningens interne møter per år (fra Supabase, uavhengig av Google-innloggingen)
    @MainActor private static var moter: [Int: [GoogleDisk.Hendelse]] = [:]
    /// Når hvert år sist ble hentet. Hentes på nytt etter et kvarter, så et nytt kurs i kalenderen vises uten at
    /// appen må startes på nytt (gjennomgang 21.12.2026)
    @MainActor private static var hentetNar: [Int: Date] = [:]
    @MainActor private static var moterNar: [Int: Date] = [:]
    private static let fornyEtter: TimeInterval = 15 * 60

    /// Kontoen mat og servering på foreningens egne møter føres på
    static let serveringKonto = "7710"

    private struct InterntMote: Decodable { let id: String; let tittel: String?; let organ: String?; let start: String; let slutt: String? }

    @MainActor
    private static func interneMoter(_ ar: Int) async -> [GoogleDisk.Hendelse] {
        if let m = moter[ar], let t = moterNar[ar], Date().timeIntervalSince(t) < fornyEtter { return m }
        guard let d = try? await API.rpc("regnskap_interne_moter", ["p_fra": "\(ar - 1)-12-15", "p_til": "\(ar + 1)-01-31"]),
              let rader = try? JSONDecoder().decode([InterntMote].self, from: d) else { return [] }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let iso2 = ISO8601DateFormatter()
        func tid(_ s: String) -> Date? { iso.date(from: s) ?? iso2.date(from: s) ?? dag(String(s.prefix(10))) }
        let liste = rader.compactMap { r -> GoogleDisk.Hendelse? in
            guard let start = tid(r.start) else { return nil }
            return GoogleDisk.Hendelse(id: "mote-" + r.id, tittel: r.tittel ?? r.organ ?? "Møte", start: start,
                                       slutt: max(start, r.slutt.flatMap(tid) ?? start), beskrivelse: "",
                                       internt: r.organ ?? "Osloforeningen")
        }
        moter[ar] = liste
        moterNar[ar] = Date()
        return liste
    }

    /// Hendelsene rundt banklinja, best treff først. Tom liste uten Google-innlogging.
    @MainActor
    static func treff(dato: String, tekster: [String?], disk: GoogleDisk = .delt) async -> [KalenderTreff] {
        guard let d = dag(dato) else { return [] }
        let kal = Calendar.current
        let ar = kal.component(.year, from: d)
        let gammel = hentetNar[ar].map { Date().timeIntervalSince($0) >= fornyEtter } ?? true
        if disk.innlogget, hurtig[ar] == nil || gammel {
            var c = DateComponents(); c.year = ar; c.month = 1; c.day = 1
            guard let fra = kal.date(from: c).flatMap({ kal.date(byAdding: .day, value: -14, to: $0) }),
                  let til = kal.date(byAdding: .year, value: 1, to: fra).flatMap({ kal.date(byAdding: .day, value: 28, to: $0) }) else { return [] }
            // Svarer ikke Google, vises de interne møtene likevel (gjennomgang 12.12.2026)
            if let alle = try? await disk.hendelser(fra: fra, til: til) { hurtig[ar] = alle; hentetNar[ar] = Date() }
            else if hurtig[ar] != nil { hentetNar[ar] = Date() }   // svarte ikke: bruk det gamle et kvarter til
        }
        let ord = navneord(tekster)
        let alle = (disk.innlogget ? (hurtig[ar] ?? []) : []) + (await interneMoter(ar))
        return alle.compactMap { h in
            let etterSlutt = kal.dateComponents([.day], from: kal.startOfDay(for: h.slutt), to: kal.startOfDay(for: d)).day ?? 0
            let forStart = kal.dateComponents([.day], from: kal.startOfDay(for: d), to: kal.startOfDay(for: h.start)).day ?? 0
            // Under hendelsen = 0, etter = dager siden slutt, før = negativt
            let dager = etterSlutt >= 0 ? etterSlutt : (forStart > 0 ? -forStart : 0)
            guard (-1...7).contains(dager) else { return nil }
            // Interne møter: bare mat kjøpt dagen før til tre dager etter er aktuelt
            if h.erInterntMote, !(-1...3).contains(dager) { return nil }
            let skaper = navneord([h.skaper])
            return KalenderTreff(h: h, dagerEtter: dager, navnTreff: !skaper.isEmpty && !skaper.isDisjoint(with: ord))
        }
        .sorted { $0.poeng != $1.poeng ? $0.poeng > $1.poeng : $0.h.start > $1.h.start }
    }

    /// Kurset som er så sikkert at appen fyller ut konto og tekst selv: nærmeste kurs til og med 3 dager før linja,
    /// eller et kurs lagt inn av personen på banklinja
    static func sikkertKurs(_ t: [KalenderTreff]) -> KalenderTreff? {
        t.first { $0.h.erKurs && ($0.navnTreff || (0...3).contains($0.dagerEtter)) }
    }

    /// Et internt møte samme dag (eller betalt opptil to dager etter) når kjøpet ser ut som mat eller servering.
    /// Kurs slår møter (kurs har egen konto og viderefaktureres).
    static func sikkertMote(_ t: [KalenderTreff], tekst: String, leverandor: String) -> KalenderTreff? {
        guard erMat(tekst: tekst, leverandor: leverandor) else { return nil }
        return t.first { $0.h.erInterntMote && (0...2).contains($0.dagerEtter) }
    }

    /// Mat, drikke og servering (lunsjsteder, kafeer, catering, butikk)
    static func erMat(tekst: String, leverandor: String) -> Bool {
        if [.lunsj, .middag, .snacks].contains(Kurs.kategori(tekst: tekst, leverandor: leverandor)) { return true }
        let l = (tekst + " " + leverandor).lowercased()
        return ["mat", "servering", "catering", "kafe", "kafé", "cafe", "café", "bakeri", "bakery", "maison", "pizza",
                "sushi", "foodora", "wolt", "espresso", "kaffe", "deli", "bistro", "brasserie", "kantine", "baker"]
            .contains { l.contains($0) }
    }

    /// Ord som kan være navn (minst 4 bokstaver, ikke vanlige bankord)
    private static func navneord(_ tekster: [String?]) -> Set<String> {
        let stopp: Set<String> = ["oppgave", "ukjent", "overført", "overfort", "betaling", "lokomotivpersonalets",
                                  "forening", "oslo", "kasserer", "studieutvalg", "kontingent"]
        return Set(tekster.compactMap { $0 }.joined(separator: " ").lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { $0.count >= 4 && !stopp.contains($0) })
    }
}

/// Seksjonen «I kalenderen» på banklinja: hva som skjedde rundt datoen, med «Bruk» som fyller ut føringen
struct KalenderSeksjon: View {
    let treff: [KalenderTreff]
    let valgt: String
    let bruk: (KalenderTreff) -> Void

    var body: some View {
        Section {
            ForEach(treff.prefix(3)) { t in
                let erValgt = valgt.lowercased().hasPrefix(t.kortnavn.lowercased()) || valgt == t.h.tittel
                    || (t.h.erInterntMote && valgt.hasSuffix(t.h.tittel))
                Button { bruk(t) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: t.h.erKurs ? "graduationcap" : t.h.erInterntMote ? "person.3" : "calendar")
                            .foregroundStyle(.tint).frame(width: 22)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(t.h.tittel).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Text(kalenderDato(t.h) + " – " + t.naarTekst + " banklinja")
                                .font(.footnote).foregroundStyle(.secondary)
                            if t.navnTreff {
                                Label("Lagt inn av \(t.h.skaper.components(separatedBy: " Lokomotiv").first ?? t.h.skaper) – samme navn som på banklinja",
                                      systemImage: "person.fill.checkmark")
                                    .font(.footnote).foregroundStyle(.green)
                            }
                            if t.h.erKurs {
                                Text("Føres som «\(t.kortnavn) …» på konto 6864 (kurs)")
                                    .font(.footnote).foregroundStyle(.secondary)
                            } else if let organ = t.h.internt {
                                Text("\(organ) – mat føres på 7710 Servering interne møter")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 4)
                        if erValgt {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                .accessibilityLabel("Brukt i føringen")
                        } else {
                            Text("Bruk").font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text("I kalenderen")
        } footer: {
            Text("Fra Nettside Kalender og foreningens møter rundt banklinja. «Bruk» setter kontoen og teksten i føringen under.")
        }
    }

    private func kalenderDato(_ h: GoogleDisk.Hendelse) -> String {
        let f = Date.FormatStyle().day().month(.abbreviated).locale(Locale(identifier: "nb_NO"))
        return h.slutt > h.start && !Calendar.current.isDate(h.start, inSameDayAs: h.slutt)
            ? "\(Calendar.current.component(.day, from: h.start)).–\(h.slutt.formatted(f))"
            : h.start.formatted(f)
    }
}
