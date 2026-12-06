import SwiftUI

// Kalenderen som kontekst på banklinja (0.18, Tor 6.12.2026: «9. sept var det jo toglederkurs, det står i kalenderen.
// Dette er kontekst jeg forventer at du ser og foreslår»).
// Appen henter det som skjedde i Nettside Kalender rundt banklinjas dato, viser det på linja og foreslår
// kurskonto (6864) og tekst når et kurs passer. Utlegg betales gjerne noen dager etter kurset, så vinduet går
// en uke bakover og én dag fram. Navnet på den som la inn kurset (f.eks. Jørgen Grenne i studieutvalget) teller
// ekstra når det står på banklinja.

/// En hendelse i kalenderen sett fra en banklinje
struct KalenderTreff: Identifiable, Hashable {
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
        guard h.erKurs else { return h.tittel }
        let kat = Kurs.kategori(tekst: tekst, leverandor: leverandor)
        return kat == .annet || kat == .lokale ? kortnavn : "\(kortnavn) \(kat.rawValue.lowercased())"
    }
}

enum Kalenderkontekst {
    /// Hentet kalender per år, så hver banklinje ikke spør Google på nytt
    @MainActor private static var hurtig: [Int: [GoogleDisk.Hendelse]] = [:]

    /// Hendelsene rundt banklinja, best treff først. Tom liste uten Google-innlogging.
    @MainActor
    static func treff(dato: String, tekster: [String?], disk: GoogleDisk = .delt) async -> [KalenderTreff] {
        guard disk.innlogget, let d = dag(dato) else { return [] }
        let kal = Calendar.current
        let ar = kal.component(.year, from: d)
        if hurtig[ar] == nil {
            var c = DateComponents(); c.year = ar; c.month = 1; c.day = 1
            guard let fra = kal.date(from: c).flatMap({ kal.date(byAdding: .day, value: -14, to: $0) }),
                  let til = kal.date(byAdding: .year, value: 1, to: fra).flatMap({ kal.date(byAdding: .day, value: 28, to: $0) }),
                  let alle = try? await disk.hendelser(fra: fra, til: til) else { return [] }
            hurtig[ar] = alle
        }
        let ord = navneord(tekster)
        return (hurtig[ar] ?? []).compactMap { h in
            let etterSlutt = kal.dateComponents([.day], from: kal.startOfDay(for: h.slutt), to: kal.startOfDay(for: d)).day ?? 0
            let forStart = kal.dateComponents([.day], from: kal.startOfDay(for: d), to: kal.startOfDay(for: h.start)).day ?? 0
            // Under hendelsen = 0, etter = dager siden slutt, før = negativt
            let dager = etterSlutt >= 0 ? etterSlutt : (forStart > 0 ? -forStart : 0)
            guard (-1...7).contains(dager) else { return nil }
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
                Button { bruk(t) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: t.h.erKurs ? "graduationcap" : "calendar")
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
            Text("Fra Nettside Kalender, uka før banklinja. «Bruk» setter kurskontoen og kursnavnet i føringen under.")
        }
    }

    private func kalenderDato(_ h: GoogleDisk.Hendelse) -> String {
        let f = Date.FormatStyle().day().month(.abbreviated).locale(Locale(identifier: "nb_NO"))
        return h.slutt > h.start && !Calendar.current.isDate(h.start, inSameDayAs: h.slutt)
            ? "\(Calendar.current.component(.day, from: h.start)).–\(h.slutt.formatted(f))"
            : h.start.formatted(f)
    }
}
