// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Vaktene i jobbkalenderen (Tor 14.12.2026):
// - Månedsoversikten viser tittelen uten parentesen bak («Kveld (fuel)» → «Kveld»), for plassens skyld.
//   Hendelseskortet, dagslista og widgetene viser hele tittelen som før.
// - Notatene vises lesbart i hendelseskortet: turen delt på linjer, og «Fra Jobb»-delen (som JobbSynk
//   skriver) kort: det i parentesen som overskrift, strekningen og tognumrene. Oppgavelista ligger i Jobb.
import SwiftUI
import Felles

enum JobbNotat {
    static let startMerke = "––– Fra Jobb –––"
    static let sluttMerke = "––– slutt Jobb –––"

    /// Kalenderen er jobbkalenderen (samme regel som «Se i Jobb»)
    static func erJobb(_ kalendernavn: String?) -> Bool {
        (kalendernavn ?? "").range(of: "jobb", options: .caseInsensitive) != nil
    }

    /// Tittelen i månedsoversikten: vakter i jobbkalenderen uten parentesen bak.
    /// Titler som starter med parentes, eller bare er en parentes, røres ikke.
    static func kortTittel(_ tittel: String, kalendernavn: String?) -> String {
        guard erJobb(kalendernavn), tittel.hasSuffix(")"),
              let aapen = tittel.lastIndex(of: "("), aapen > tittel.startIndex else { return tittel }
        let kort = tittel[..<aapen].trimmingCharacters(in: .whitespaces)
        return kort.isEmpty ? tittel : kort
    }

    /// Notatene delt i egne notater og linjene i «Fra Jobb»-delen (uten merkelinjene)
    static func del(_ notater: String) -> (egne: String, jobb: [String]) {
        guard let s = notater.range(of: startMerke) else {
            return (notater.trimmingCharacters(in: .whitespacesAndNewlines), [])
        }
        let slutt = notater.range(of: sluttMerke, range: s.upperBound..<notater.endIndex)
        let blokk = notater[s.upperBound..<(slutt?.lowerBound ?? notater.endIndex)]
        var egne = notater
        egne.removeSubrange(s.lowerBound..<(slutt?.upperBound ?? notater.endIndex))
        let linjer = blokk.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        // Tomme linjer først og sist teller ikke
        let trimmet = Array(linjer.drop(while: \.isEmpty).reversed().drop(while: \.isEmpty).reversed())
        return (egne.trimmingCharacters(in: .whitespacesAndNewlines), trimmet)
    }

    /// Egne notater som linjer: «Tur 94 16:08–01:44 · ALB → LOE → ALB · tog 25073» blir tre linjer
    static func egneLinjer(_ egne: String) -> [String] {
        egne.components(separatedBy: "\n")
            .flatMap { $0.components(separatedBy: " · ") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            // «Gjentas hver 6. uke» og turnusnavnet («R27 Turnus 12 L4») vises ikke på kortet (Tor 14.12.2026)
            .filter { l in
                !l.lowercased().hasPrefix("gjentas") && l.range(of: "turnus", options: .caseInsensitive) == nil
            }
            // «Avvist i Almanakk 18.12.2026: 2027-01-08|dagsverk …» → «Avvist i Almanakk 18.12.2026: dagsverk …»
            .map { l in
                guard l.hasPrefix(avvistPrefiks), let r = l.range(of: "|") else { return l }
                let kolon = l.range(of: ": ")?.upperBound ?? r.lowerBound
                return String(l[..<kolon]) + String(l[r.upperBound...])
            }
    }

    /// Det i parentesen bak tittelen, med stor forbokstav («Natt (hjelpelok)» → «Hjelpelok»)
    static func parentes(_ tittel: String?) -> String? {
        guard let tittel, tittel.hasSuffix(")"), let aapen = tittel.lastIndex(of: "("), aapen > tittel.startIndex else { return nil }
        let inni = tittel[tittel.index(after: aapen)..<tittel.index(before: tittel.endIndex)].trimmingCharacters(in: .whitespaces)
        guard let forste = inni.first else { return nil }
        return forste.uppercased() + inni.dropFirst()
    }

    /// «ALB → LOE → ALB» eller «tog 21572, 5070»
    static func erStrekningEllerTog(_ l: String) -> Bool {
        l.contains("→") || l.lowercased().hasPrefix("tog ")
    }

    /// «Tur 90 01:07–07:55» fra turnusen
    static func erTurLinje(_ l: String) -> Bool {
        l.range(of: "^Tur \\d", options: .regularExpression) != nil
    }

    /// Oppgaven er et tognummer («25073», «5073H») – står fram blant Utt, Klargjøring osv.
    static func erTog(_ t: String) -> Bool {
        t.range(of: "^\\d{3,5}[A-Za-z]?$", options: .regularExpression) != nil
    }

    static func erGangtid(_ tekst: String) -> Bool {
        tekst.range(of: "gangtid|\\bgang\\b", options: [.caseInsensitive, .regularExpression]) != nil
    }

    // MARK: Godta eller avvis endringen i TPO (Tor 18.12.2026)

    static let forslagPrefiks = "TPO-forslag: "
    static let avvistPrefiks = "Avvist i Almanakk "
    /// Innholdet i det nye dagsverket fra TPO (strekning og tog), linjene rett under forslaget (Tor 20.12.2026)
    static let naaPrefiks = "TPO-nå: "

    /// Har vakta en endring i TPO som venter på Godta eller Avvis? (oransje i måneden, Tor 20.12.2026)
    static func harForslag(_ notater: String?) -> Bool {
        notater?.contains(forslagPrefiks) == true
    }

    /// Det Jobb foreslår for vakta: nye tider og navn, eller slett (fri/930 i TPO). Skrevet av JobbSynk.
    struct Forslag: Hashable {
        var navn: String?
        var start: Date?
        var slutt: Date?
        var slett: Bool
        var nokkel: String
        /// Teksten i Jobb («Fre. 8. Jan.: dagsverk 1153 er …»), linja over forslaget i notatet
        var tekst: String
        /// Det nye dagsverket: strekning og tog fra TPO (Tor 20.12.2026). Tom for eldre Jobb og for «slett».
        var innhold: [String] = []
    }

    static func forslag(_ notater: String) -> [Forslag] {
        let jobb = del(notater).jobb
        var ut: [Forslag] = []
        for (i, l) in jobb.enumerated() where l.hasPrefix(forslagPrefiks) {
            let d = l.dropFirst(forslagPrefiks.count).split(separator: "|", maxSplits: 3, omittingEmptySubsequences: false).map(String.init)
            guard d.count == 4 else { continue }
            let tid: (String) -> Date? = { Double($0).map { Date(timeIntervalSince1970: $0) } }
            let rest = d[3].split(separator: "|", maxSplits: 1).last.map(String.init) ?? d[3]
            let tekst = jobb[..<i].last { $0.hasSuffix(rest) } ?? rest
            let innhold = jobb[(i + 1)...].prefix { $0.hasPrefix(naaPrefiks) }.map { String($0.dropFirst(naaPrefiks.count)) }
            ut.append(Forslag(navn: d[0] == "SLETT" ? nil : d[0], start: tid(d[1]), slutt: tid(d[2]),
                              slett: d[0] == "SLETT", nokkel: d[3], tekst: tekst, innhold: innhold))
        }
        return ut
    }

    /// Endringene som er avvist på vakta: merkelinjer i egne notater («Avvist i Almanakk 18.12.2026: <nøkkel>»)
    static func avvist(_ notater: String) -> [(nokkel: String, tid: Date)] {
        let f = DateFormatter(); f.dateFormat = "dd.MM.yyyy"; f.timeZone = TimeZone(identifier: "Europe/Oslo")
        return notater.components(separatedBy: "\n").compactMap { l in
            guard l.hasPrefix(avvistPrefiks), let kolon = l.range(of: ": ") else { return nil }
            let dato = String(l[l.index(l.startIndex, offsetBy: avvistPrefiks.count)..<kolon.lowerBound])
            return (String(l[kolon.upperBound...]), f.date(from: dato) ?? Date())
        }
    }

    /// Notatene etter «Avvis»: merkelinja under egne notater, og varselet tatt ut av Jobb-delen
    static func notaterEtterAvvis(_ notater: String, _ f: Forslag) -> String {
        let df = DateFormatter(); df.dateFormat = "dd.MM.yyyy"; df.timeZone = TimeZone(identifier: "Europe/Oslo")
        let merke = avvistPrefiks + df.string(from: Date()) + ": " + f.nokkel
        let (egne, jobb) = del(notater)
        let nyEgne = egne.isEmpty ? merke : egne + "\n" + merke
        let nyJobb = jobbUtenVarsel(jobb, f)
        return nyJobb.isEmpty ? nyEgne : nyEgne + "\n\n" + ([startMerke] + nyJobb + [sluttMerke]).joined(separator: "\n")
    }

    /// Notatene etter «Godta»: varselet tatt ut av Jobb-delen (JobbSynk skriver dagsverket på nytt)
    static func notaterEtterGodta(_ notater: String, _ f: Forslag) -> String {
        let (egne, jobb) = del(notater)
        let nyJobb = jobbUtenVarsel(jobb, f)
        let blokk = nyJobb.isEmpty ? "" : ([startMerke] + nyJobb + [sluttMerke]).joined(separator: "\n")
        return [egne, blokk].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    /// Jobb-delen uten dette avviket og forslaget; uten overskriften når det ikke er flere avvik igjen
    private static func jobbUtenVarsel(_ jobb: [String], _ f: Forslag) -> [String] {
        // Innholdslinjene (TPO-nå) rett under forslaget går ut sammen med det
        var ut: [String] = []
        var iForslaget = false
        for l in jobb {
            if l.hasPrefix(forslagPrefiks) && l.hasSuffix(f.nokkel) { iForslaget = true; continue }
            if iForslaget && l.hasPrefix(naaPrefiks) { continue }
            iForslaget = false
            if l != f.tekst { ut.append(l) }
        }
        if let i = ut.firstIndex(where: { $0.hasPrefix("⚠️") }) {
            let neste = ut[(i + 1)...].firstIndex(where: \.isEmpty) ?? ut.endIndex
            if neste == i + 1 { ut.removeSubrange(i..<min(neste + 1, ut.endIndex)) }
        }
        return ut
    }
}

/// Notatene til en vakt i jobbkalenderen, lesbart (iPhone og Mac)
struct JobbNotatVisning: View {
    let notater: String
    /// Tittelen på vakta: det i parentesen («Natt (hjelpelok)» → «Hjelpelok») blir overskrift (Tor 14.12.2026)
    var tittel: String? = nil

    private enum Rad: Hashable {
        case tom, overskrift(String), viktig(String), egen(String), varsel(String), avvik(String), dagsverk(String), info(String), oppgave(String)
    }

    /// Bare det som sier hva vakta er (Tor 14.12.2026: «Den listen er for lang»): det i parentesen, strekningen
    /// og tognumrene én gang. Ikke turnummer, tider, varighet eller oppgavelista – den ligger bak «Se i Jobb».
    /// Endringer i TPO som ikke er kvittert, vises fortsatt (oransje). Egne notater blir stående.
    private var rader: [Rad] {
        let (egne, jobb) = JobbNotat.del(notater)
        let egneL = JobbNotat.egneLinjer(egne).filter { !$0.isEmpty }
        var ut: [Rad] = JobbNotat.parentes(tittel).map { [Rad.overskrift($0)] } ?? []
        ut += egneL.filter(JobbNotat.erStrekningEllerTog).map { Rad.viktig($0) }
        // Mangler tog-linja fra turnusen: tognumrene fra Jobb, én gang. Ikke når TPO er endret: da er togene
        // fra Jobb det nye dagsverkets og står i det oransje kortet (Tor 20.12.2026)
        if !egneL.contains(where: { $0.lowercased().hasPrefix("tog ") }), JobbNotat.forslag(notater).isEmpty {
            var sett = Set<String>()
            let tog = jobb.filter { $0.hasPrefix("• ") }.map { String($0.dropFirst(2)) }
                .filter { JobbNotat.erTog($0) && sett.insert($0).inserted }
            if !tog.isEmpty { ut.append(.viktig("tog " + tog.joined(separator: ", "))) }
        }
        ut += egneL.filter { !JobbNotat.erStrekningEllerTog($0) && !JobbNotat.erTurLinje($0) }.map { Rad.egen($0) }
        var iAvvik = false
        // Avvik med Godta/Avvis vises i TPOForslagKort over notatet, ikke to ganger (Tor 18.12.2026)
        let medForslag = Set(JobbNotat.forslag(notater).map(\.tekst))
        let igjen = jobb.filter { !$0.isEmpty && !$0.hasPrefix("⚠️") && !$0.hasPrefix(JobbNotat.forslagPrefiks) && !$0.hasPrefix(JobbNotat.naaPrefiks) && !medForslag.contains($0) }
        for l in jobb {
            if l.isEmpty { iAvvik = false; continue }
            if l.hasPrefix("⚠️") {
                iAvvik = true
                // Overskriften bare når det er avvik uten forslag igjen
                let harAndre = jobb.drop(while: { $0 != l }).dropFirst().prefix(while: { !$0.isEmpty }).contains { igjen.contains($0) }
                guard harAndre else { continue }
                ut.append(.tom)
                ut.append(.varsel(l.replacingOccurrences(of: "⚠️", with: "").trimmingCharacters(in: .whitespaces)))
            } else if l.hasPrefix(JobbNotat.forslagPrefiks) || l.hasPrefix(JobbNotat.naaPrefiks) || medForslag.contains(l) {
                continue
            } else if iAvvik {
                ut.append(.avvik(l))
            }
        }
        return ut
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(rader.enumerated()), id: \.offset) { _, rad in
                visning(rad)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func visning(_ rad: Rad) -> some View {
        switch rad {
        case .tom:
            Color.clear.frame(height: 4)
        case .overskrift(let t):
            Text(t).font(.headline)
                .fixedSize(horizontal: false, vertical: true)
        case .viktig(let t):
            Text(t).font(.subheadline.weight(.semibold).monospacedDigit())
                .fixedSize(horizontal: false, vertical: true)
        case .egen(let t):
            Text(t).font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        case .varsel(let t):
            Label(t, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        case .avvik(let t):
            Text(t).font(.footnote).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        case .dagsverk(let t):
            Text(t).font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        case .info(let t):
            Text(t).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        case .oppgave(let t):
            // Hver oppgave på sin egen linje; gangtid dempet så arbeidet står fram
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.tint)
                    .opacity(JobbNotat.erGangtid(t) ? 0.35 : 1)
                // Tognumrene står fram; Utt, Klargjøring o.l. vanlig; gangtid dempet (Tor 14.12.2026)
                Text(t)
                    .font(JobbNotat.erTog(t) ? .subheadline.weight(.semibold).monospacedDigit() : .subheadline)
                    .foregroundStyle(JobbNotat.erGangtid(t) ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 2)
        }
    }
}

/// «Endret i TPO»: før og nå, med Godta og Avvis (Tor 18.12.2026, skisse godkjent). Vises på vakter der
/// Jobb har et forslag (JobbSynk skriver det i notatet, så det virker også på Mac).
/// Godta: vakta får TPO-tidene og navnet (Tidlig/Kveld/Natt) – bare denne forekomsten i serien – eller
/// slettes når TPO sier fri/930. Avvis: vakta står som før, og endringen havner i lista i Jobb.
struct TPOForslagKort: View {
    let event: CalEvent
    /// Kalles når vakta slettes (Godta på fri/930), så kortet lukkes
    var lukk: () -> Void
    /// Ny id etter lagring (lagreIBakgrunnen kan gi hendelsen en ny id), så kortet følger med
    var nyId: (String) -> Void = { _ in }

    @EnvironmentObject var calendar: CalendarStore
    @State private var gjort: (tekst: String, forrige: EventDraft, id: String)?

    private static let tid: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.timeZone = TimeZone(identifier: "Europe/Oslo")
        f.dateFormat = "HH:mm"; return f
    }()

    var body: some View {
        let forslag = JobbNotat.forslag(event.notes ?? "")
        let skrivbar = calendar.calendar(event.calendarKey)?.writable != false
        VStack(alignment: .leading, spacing: 8) {
            if let g = gjort {
                HStack {
                    Label(g.tekst, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    Spacer()
                    Button("Angre") { angre(g) }.fontWeight(.semibold)
                }
                .font(.subheadline)
            } else if skrivbar, let f = forslag.first {
                Label("Endret i TPO", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.orange)
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 3) {
                    GridRow {
                        Text("Før").foregroundStyle(.secondary)
                        Text("\(JobbNotat.kortTittel(event.title, kalendernavn: "jobb")) \(Self.tid.string(from: event.start))–\(Self.tid.string(from: event.end))")
                            .strikethrough().foregroundStyle(.secondary)
                    }
                    GridRow {
                        Text("Nå").foregroundStyle(.secondary)
                        Text(nå(f)).fontWeight(.semibold)
                    }
                    // Det nye dagsverket: strekning og tog, som på vakta over (Tor 20.12.2026)
                    ForEach(Array(f.innhold.enumerated()), id: \.offset) { _, l in
                        GridRow {
                            Color.clear.frame(width: 1, height: 1)
                            Text(l).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .font(.subheadline.monospacedDigit())
                HStack(spacing: 8) {
                    Button { godta(f) } label: {
                        KnappEtikett(tekst: f.slett ? "Slett vakta" : "Godta", symbol: f.slett ? "trash" : "checkmark", fyll: true)
                    }
                    .buttonStyle(.borderedProminent).tint(f.slett ? .red : .green)
                    Button { avvis(f) } label: {
                        KnappEtikett(tekst: "Avvis", symbol: "xmark", fyll: true)
                    }
                    .buttonStyle(.bordered)
                }
                .buttonBorderShape(.roundedRectangle(radius: 10))
            }
        }
        .padding(gjort == nil && forslag.isEmpty ? 0 : 10)
        .background(.orange.opacity(gjort == nil && !forslag.isEmpty ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .sensoryFeedback(.success, trigger: gjort?.id)
    }

    private func nå(_ f: JobbNotat.Forslag) -> String {
        if f.slett { return "Ikke på jobb i TPO" }
        guard let s = f.start, let e = f.slutt else { return f.tekst }
        return "\(f.navn ?? "Vakt") \(Self.tid.string(from: s))–\(Self.tid.string(from: e))"
    }

    private func godta(_ f: JobbNotat.Forslag) {
        let forrige = EventDraft.editing(event)
        guard let id = TPOSvar.godta(event, f, calendar) else { lukk(); return }   // slettet (fri/930)
        withAnimation { gjort = ("Godtatt – vakta er endret", forrige, id) }
        nyId(id)
    }

    private func avvis(_ f: JobbNotat.Forslag) {
        let forrige = EventDraft.editing(event)
        guard let id = TPOSvar.avvis(event, f, calendar) else { return }
        withAnimation { gjort = (TPOSvar.vedAvvis == nil ? "Avvist – ligger i lista i Jobb" : "Avvist – gjøremål om e-post til Tjenestekontoret", forrige, id) }
        nyId(id)
    }

    private func angre(_ g: (tekst: String, forrige: EventDraft, id: String)) {
        guard let kal = calendar.calendar(event.calendarKey) else { return }
        var d = g.forrige
        if let nå = calendar.event(g.id) { d.existing = nå }
        nyId(calendar.lagreIBakgrunnen(d, in: kal, scope: .this, send: false))
        withAnimation { gjort = nil }
    }
}


/// Godta og Avvis på en vakt endret i TPO – fra kortet, og fra Jobb via meldingen i nøkkelringen (Tor 20.12.2026).
@MainActor
enum TPOSvar {
    /// Kalles etter Avvis med teksten fra Jobb: appen lager gjøremålet «Mail Tjenestekontoret og avvis vaktene»
    /// (Almanakk setter den; Brev har ingen innlogging for det og lar den stå tom)
    static var vedAvvis: ((String) -> Void)?

    /// Vaktene som venter på Godta/Avvis, tidligste først (⚠-knappen i søylen og verktøylinja, Tor 20.12.2026)
    static func endredeVakter(_ calendar: CalendarStore) -> [CalEvent] {
        // Kalles fra verktøylinja ved hver tegning: regnes ut én gang per endring i kalenderen (og minst hvert
        // femte minutt, siden «siste døgn» flytter seg) – ytelse 22.12.2026
        let naa = Date()
        if let b = calendar.tpoBuffer, b.versjon == calendar.indeksVersjon, naa.timeIntervalSince(b.tid) < 300 { return b.liste }
        let fra = naa.addingTimeInterval(-86400)
        var sett = Set<String>()
        let liste = calendar.byDay.values.joined()
            .filter { $0.end > fra && JobbNotat.harForslag($0.notes) && JobbNotat.erJobb(calendar.calendar($0.calendarKey)?.name) }
            .filter { sett.insert($0.id).inserted }
            .sorted { $0.start < $1.start }
        calendar.tpoBuffer = (calendar.indeksVersjon, naa, liste)
        return liste
    }

    /// Vakta får TPO-tidene og navnet, eller slettes (fri/930). Gir ny id, eller nil når vakta ble slettet eller ikke kunne endres.
    @discardableResult
    static func godta(_ event: CalEvent, _ f: JobbNotat.Forslag, _ calendar: CalendarStore) -> String? {
        guard let kal = calendar.calendar(event.calendarKey) else { return nil }
        if f.slett {
            calendar.slettIBakgrunnen(event, scope: .this, send: false)
            return nil
        }
        guard let s = f.start, let e = f.slutt else { return nil }
        var d = EventDraft.editing(event)
        // Bare Tidlig, Kveld eller Natt – den gamle parentesen («fuel») gjaldt det gamle dagsverket
        d.title = f.navn ?? "Vakt"
        d.start = s
        d.end = e
        d.notes = JobbNotat.notaterEtterGodta(event.notes ?? "", f)
        return calendar.lagreIBakgrunnen(d, in: kal, scope: .this, send: false)
    }

    /// Vakta står som før; merket i notatet sender endringen til lista i Jobb, og det lages et gjøremål
    @discardableResult
    static func avvis(_ event: CalEvent, _ f: JobbNotat.Forslag, _ calendar: CalendarStore) -> String? {
        guard let kal = calendar.calendar(event.calendarKey) else { return nil }
        var d = EventDraft.editing(event)
        d.notes = JobbNotat.notaterEtterAvvis(event.notes ?? "", f)
        let id = calendar.lagreIBakgrunnen(d, in: kal, scope: .this, send: false)
        vedAvvis?(f.tekst)
        return id
    }
}
