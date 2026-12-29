import Charts
import Felles
import Security
import SwiftUI
import WebKit

/// Flisene Jobb, Sparemål, Formue og Budsjett (Tor godkjente skissen 27.12.2026).
/// Pengene tegnes bare når noe er helt nær, også under redigering.

// MARK: Budsjettdata (bare i minnet)

@MainActor
final class VeggBudsjett: ObservableObject {
    static let shared = VeggBudsjett()
    nonisolated static let standard = ["Dagligvarer", "Diverse", "Strøm"]

    struct Kategori: Decodable, Identifiable {
        let id: String; let navn: String; let spesial: String?; let kort_konto_id: String?
        let aktivitet: Double; let tilgjengelig: Double
    }
    private struct Gruppe: Decodable { let kategorier: [Kategori]? }
    private struct Oversikt: Decodable { let grupper: [Gruppe] }
    struct Netto: Decodable, Identifiable {
        let maned: String; let sum: Double
        var id: String { maned }
        var dag: Date { Dato.fraDag(String(maned.prefix(10))) ?? Date() }
    }
    private struct Historikk: Decodable { let nettoformue: [Netto] }

    @Published private(set) var kategorier: [Kategori] = []
    @Published private(set) var formue: [Netto] = []
    @Published private(set) var feil: String?
    private var hentet = Date.distantPast

    func hent(tving: Bool = false) async {
        guard tving || Date().timeIntervalSince(hentet) > 90 else { return }
        hentet = Date()
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-01"; f.locale = Locale(identifier: "en_US_POSIX")
        do {
            let o = try JSONDecoder().decode(Oversikt.self, from: await API.shared.budsjett("oversikt", ["maned": f.string(from: Date())]))
            kategorier = o.grupper.flatMap { $0.kategorier ?? [] }.filter { $0.spesial == nil && $0.kort_konto_id == nil }
            formue = try JSONDecoder().decode(Historikk.self, from: await API.shared.budsjett("historikk", ["maneder": 24])).nettoformue
            feil = nil
        } catch {
            if erAvbrutt(error) { hentet = .distantPast; return }
            // Nytt forsøk om ca. 30 s, ikke ved hver runde i løkka (hvert 5. s), og logg bare når feilen endrer seg (feiljakten 27.12.2026)
            hentet = Date().addingTimeInterval(-60)
            let tekst = "\(hjemFeiltekst(error)) (\(hjemFeilkode(error)))"
            if feil != tekst { Feillogg.logg("vegg.budsjett", "Budsjett: \(tekst)", feil: error) }
            feil = tekst
        }
    }
}

/// Viser innholdet når veggen er åpen, eller når flisa er satt til å vises alltid
private struct BareNær<Innhold: View>: View {
    /// Det som står når flisa er satt til «Vis litt»: navn, aldri tall
    var litt: [String] = []
    @ViewBuilder var innhold: Innhold
    @ObservedObject private var nærhet = Naerhet.shared
    @Environment(\.flisLåst) private var låst

    var body: some View {
        if nærhet.nær || låst == .alltid {
            VStack(alignment: .leading, spacing: 10) { innhold }
        } else if låst == .litt, !litt.isEmpty {
            Button { nærhet.medFinger() } label: {
                VStack(alignment: .leading, spacing: 8) { ForEach(litt.prefix(6), id: \.self) { Text($0).font(.headline) } }
                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("\(nærhet.låsOppTekst) for å se tallene")
        } else {
            Button { nærhet.medFinger() } label: { Label(nærhet.regel.finger ? "Vises når du er nær, eller trykk for finger" : "Lås opp", systemImage: nærhet.ikon).font(.title3).foregroundStyle(.secondary)
                .contentShape(.rect) }
                .buttonStyle(.plain)
        }
    }
}

private struct BudsjettFeil: View {
    @ObservedObject private var data = VeggBudsjett.shared
    var body: some View {
        if let f = data.feil {
            Text("Budsjett: \(f)").font(.callout).foregroundStyle(.orange)
            Button("Prøv igjen", systemImage: "arrow.clockwise") { Task { await data.hent(tving: true) } }
                .buttonStyle(.bordered)
        }
    }
}

// MARK: Budsjett mot poster

/// Så mange rader som faktisk får plass, ellers «og N til». Aldri halve rader eller kuttet tekst.
struct SomFårPlass<Rader: View>: View {
    let antall: Int
    var maks = 14
    @ViewBuilder var rader: (Int) -> Rader
    @Environment(\.flisRader) private var valgt

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach((0...min(antall, valgt ?? maks)).reversed(), id: \.self) { n in
                VStack(alignment: .leading, spacing: 8) {
                    rader(n)
                    if n < antall { Text("og \(antall - n) til").font(.footnote).foregroundStyle(.secondary) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct VeggBudsjettInnhold: View {
    let flis: VeggFlis
    @ObservedObject private var data = VeggBudsjett.shared
    @Environment(\.flisHoyde) private var høyde
    @Environment(\.flisBredde) private var bredde

    var body: some View {
        BareNær(litt: flis.poster ?? VeggBudsjett.standard) {
            let valgt = flis.poster ?? VeggBudsjett.standard
            let alle = data.kategorier.filter { valgt.contains($0.navn) }
                .sorted { (valgt.firstIndex(of: $0.navn) ?? 0) < (valgt.firstIndex(of: $1.navn) ?? 0) }
            if alle.isEmpty, data.feil == nil {
                if data.kategorier.isEmpty { ProgressView() } else {
                    Text("Postene som er valgt, finnes ikke i budsjettet denne måneden.").font(.headline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if høyde == 1 || flis.stil == "kompakt" && bredde > 1 {
                // Lav eller kompakt bred flis: ringene ved siden av hverandre
                HStack(alignment: .top, spacing: 8) {
                    ForEach(alle.prefix(3 * bredde)) { liten($0) }
                }
            } else {
                // Brede fliser får to spalter
                let spalter = bredde > 1 ? 2 : 1
                SomFårPlass(antall: (alle.count + spalter - 1) / spalter) { n in
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: spalter), spacing: 10) {
                        ForEach(alle.prefix(n * spalter)) { rad($0) }
                    }
                }
            }
            BudsjettFeil()
        }
        .dynamicTypeSize(.large)
        .task { while !Task.isCancelled { if Naerhet.shared.nær || flis.låsValg == .alltid { await data.hent() }; try? await Task.sleep(for: .seconds(5)) } }
    }

    private func tall(_ k: VeggBudsjett.Kategori) -> (tekst: String, igjen: Double, farge: Color) {
        let brukt = max(0, -k.aktivitet)
        let budsjett = max(0, k.tilgjengelig - k.aktivitet)
        let over = k.tilgjengelig < -0.5
        let igjen = budsjett > 0 ? min(1, max(0, k.tilgjengelig / budsjett)) : 0
        let tekst: String = switch flis.visning ?? "igjen" {
        case "brukt": "\(Penger.kr(brukt)) av \(Penger.kr(budsjett))"
        case "prosent": budsjett > 0 ? "\(Int((brukt / budsjett * 100).rounded())) % brukt" : Penger.kr(brukt)
        default: over ? "\(Penger.kr(-k.tilgjengelig)) over" : Penger.kr(k.tilgjengelig)
        }
        let farger: [Color] = [.green, .blue, .purple, .teal, .pink]
        let nr = (flis.poster ?? VeggBudsjett.standard).firstIndex(of: k.navn) ?? 0
        return (tekst, igjen, over || igjen < 0.1 ? .orange : farger[nr % farger.count])
    }

    private func ring(_ k: VeggBudsjett.Kategori, _ side: CGFloat = 48) -> some View {
        let t = tall(k)
        let symbol = ["Dagligvarer": "cart.fill", "Strøm": "bolt.fill", "Diverse": "sparkles"][k.navn] ?? "creditcard.fill"
        return ZStack {
            Circle().stroke(t.farge.opacity(0.18), lineWidth: 6)
            Circle().trim(from: 0, to: t.igjen).stroke(t.farge, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
            Image(systemName: symbol).foregroundStyle(t.farge)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    private func liten(_ k: VeggBudsjett.Kategori) -> some View {
        VStack(spacing: 4) {
            ring(k, 44)
            Text(tall(k).tekst).font(.subheadline.weight(.bold)).monospacedDigit().minimumScaleFactor(0.7)
            Text(k.navn).font(.caption).foregroundStyle(.secondary).minimumScaleFactor(0.7)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private func rad(_ k: VeggBudsjett.Kategori) -> some View {
        let kompakt = flis.stil == "kompakt"
        let t = tall(k)
        return HStack(spacing: kompakt ? 8 : 12) {
            ring(k, kompakt ? 30 : 48)
            VStack(alignment: .leading, spacing: 0) {
                Text(t.tekst).font(kompakt ? .headline : .title2.weight(.heavy)).monospacedDigit().minimumScaleFactor(0.7)
                Text(k.tilgjengelig < 0.5 && k.tilgjengelig > -0.5 ? "\(k.navn) · brukt opp" : k.navn)
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}

struct BudsjettValg: View {
    @Binding var poster: [String]
    @Binding var visning: String
    @ObservedObject private var data = VeggBudsjett.shared

    var body: some View {
        Section("Vis") {
            Picker("Vis", selection: $visning) {
                Text("Igjen").tag("igjen")
                Text("Brukt av budsjett").tag("brukt")
                Text("Prosent").tag("prosent")
            }
            .pickerStyle(.segmented)
        }
        Section("Poster") {
            if data.kategorier.isEmpty { Text("Hentes fra Budsjett").foregroundStyle(.secondary) }
            ForEach(data.kategorier) { k in
                Toggle(k.navn, isOn: Binding(
                    get: { poster.contains(k.navn) },
                    set: { på in
                        if på { poster.append(k.navn) } else { poster.removeAll { $0 == k.navn } }
                    }))
            }
        }
        .task { await data.hent() }
    }
}

// MARK: Formue

struct VeggFormueInnhold: View {
    @Environment(\.flisBlekk) private var blekk
    let maneder: Int
    var kompakt = false
    @ObservedObject private var data = VeggBudsjett.shared
    @Environment(\.flisLåst) private var låst

    var body: some View {
        BareNær(litt: ["Formue"]) {
            let punkter = Array(data.formue.suffix(maneder))
            if let siste = punkter.last, let første = punkter.first {
                let endring = siste.sum - første.sum
                let tekst = "\(endring >= 0 ? "▲" : "▼") \(Penger.kr(abs(endring))) på \(punkter.count) mnd"
                Text(Penger.kr(siste.sum)).font(kompakt ? .title3.weight(.bold) : .largeTitle.weight(.heavy))
                    .monospacedDigit().minimumScaleFactor(0.6)
                if kompakt {
                    Text(tekst).font(.footnote)
                } else {
                    Text(tekst).font(.subheadline.weight(.bold))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(blekk.opacity(0.18), in: .capsule)
                }
                let bunn = punkter.map(\.sum).min() ?? 0, topp = punkter.map(\.sum).max() ?? 1
                Chart(punkter) {
                    if !kompakt {
                        AreaMark(x: .value("Måned", $0.dag), yStart: .value("Bunn", bunn), yEnd: .value("Formue", $0.sum))
                            .foregroundStyle(blekk.opacity(0.18))
                    }
                    LineMark(x: .value("Måned", $0.dag), y: .value("Formue", $0.sum))
                        .foregroundStyle(blekk)
                        .lineStyle(StrokeStyle(lineWidth: kompakt ? 2 : 3, lineJoin: .round))
                }
                .chartYScale(domain: bunn...max(topp, bunn + 1))
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(maxHeight: .infinity)
                // Stort: flaten går helt ut i kantene av flisa, som i skissen
                .padding(.horizontal, kompakt ? 0 : -16)
                .padding(.bottom, kompakt ? 0 : -16)
            } else if data.feil == nil {
                if data.kategorier.isEmpty { ProgressView() } else { Text("Ingen tall for formuen ennå.").font(.headline).foregroundStyle(.secondary) }
            }
            BudsjettFeil()
        }
        .task { while !Task.isCancelled { if Naerhet.shared.nær || låst == .alltid { await data.hent() }; try? await Task.sleep(for: .seconds(5)) } }
    }
}

// MARK: Sparemål (de samme som på Sparing-siden)

struct VeggSparemalInnhold: View {
    let flis: VeggFlis
    @ObservedObject private var data = MacData.shared
    @Environment(\.flisBredde) private var bredde
    @State private var visSparing = false
    @Environment(\.flisBlekk) private var blekk

    var body: some View {
        BareNær(litt: data.sparemal.filter { !(flis.skjulte ?? []).contains($0.id) }.map { $0.navn.isEmpty ? "Mål" : $0.navn }) {
            let mål = data.sparemal.filter { !(flis.skjulte ?? []).contains($0.id) }
            let spalter = bredde > 1 ? 2 : 1
            if mål.isEmpty, data.sparemalLest, case .klar = data.sparing {
                Text("Ingen sparemål ennå.").font(.headline)
                Button("Lag sparemål", systemImage: "plus") { visSparing = true }
                    .buttonStyle(.bordered).tint(blekk)
            }
            if case .feil(let f) = data.sparing {
                Text(f).font(.callout)
                Button { Task { await data.lastSparing(); await data.lastInnstillinger() } } label: { KnappEtikett(tekst: "Prøv igjen", symbol: "arrow.clockwise") }
                    .buttonStyle(.bordered).tint(blekk)
            }
            if case .klar = data.sparing, !mål.isEmpty {
                SomFårPlass(antall: (mål.count + spalter - 1) / spalter) { n in
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: spalter), spacing: 8) {
                        ForEach(mål.prefix(n * spalter)) { rad($0) }
                    }
                }
            }
        }
        .dynamicTypeSize(.large)
        // Samme side som «Sparing» ellers i appen
        .sheet(isPresented: $visSparing) {
            NavigationStack {
                SparingView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { visSparing = false } } }
            }
            .environmentObject(MacData.shared)
        }
        .task {
            while !Task.isCancelled {
                await data.lastSparing(); await data.lastInnstillinger()
                try? await Task.sleep(for: .seconds(300))
            }
        }
    }

    private func rad(_ m: Sparemal) -> some View {
        let nå = data.saldo(m.konto)
        let andel = m.belop > 0 ? max(0, nå / m.belop) : 0
        let tekst = flis.visning == "belop" ? "\(Penger.kort(nå)) av \(Penger.kort(m.belop))" : "\(Int((andel * 100).rounded())) %"
        let navn = m.navn.isEmpty ? "Mål" : m.navn
        let kompakt = flis.stil == "kompakt"
        let lite = navn.lowercased()
        let symbol = [("platting", "hammer.fill"), ("ferie", "airplane"), ("reise", "airplane"), ("buffer", "shield.fill"),
                      ("bil", "car.fill"), ("hus", "house.fill")].first { lite.contains($0.0) }?.1 ?? "target"
        return VStack(alignment: .leading, spacing: kompakt ? 2 : 6) {
            ViewThatFits(in: .horizontal) {
                HStack { Label(navn, systemImage: symbol).fixedSize(); Spacer(); Text(tekst).monospacedDigit().fixedSize() }
                VStack(alignment: .leading, spacing: 0) { Label(navn, systemImage: symbol); Text(tekst).monospacedDigit() }
            }
            .font(kompakt ? .footnote.weight(.semibold) : .headline)
            Capsule().fill(blekk.opacity(0.25))
                .overlay(alignment: .leading) {
                    GeometryReader { g in Capsule().fill(blekk).frame(width: g.size.width * min(1, andel)) }
                }
                .frame(height: kompakt ? 5 : 12)
                .padding(.bottom, kompakt ? 0 : 6)
        }
    }
}

struct SparemalValg: View {
    @Binding var skjulte: [String]
    @Binding var visning: String
    @ObservedObject private var data = MacData.shared

    var body: some View {
        Section("Vis") {
            Picker("Vis", selection: $visning) {
                Text("Prosent").tag("prosent")
                Text("Beløp").tag("belop")
            }
            .pickerStyle(.segmented)
        }
        Section("Sparemål") {
            ForEach(data.sparemal) { m in
                Toggle(m.navn.isEmpty ? "Mål" : m.navn, isOn: Binding(
                    get: { !skjulte.contains(m.id) },
                    set: { på in
                        if på { skjulte.removeAll { $0 == m.id } } else { skjulte.append(m.id) }
                    }))
            }
        }
    }
}

// MARK: Jobb (Dagsverk og TPO fra Jobb-appen gjennom iCloud-nøkkelringen, ellers jobbkalenderen)

struct VeggJobbInnhold: View {
    /// Flisinnstillingen «Sluttid» (Tor 27.12.2026): «nederst», «skjul» eller «linje»
    var sluttid = "nederst"
    @ObservedObject private var vegg = VeggKalender.shared
    @ObservedObject private var lager = VeggKalender.shared.lager
    @ObservedObject private var jobb = JobbFraTelefon.shared
    @Environment(\.flisHoyde) private var høyde
    @Environment(\.flisBredde) private var bredde

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            VStack(alignment: .leading, spacing: 4) {
                if let d = jobb.deling, let v = d.vakter.first(where: { $0.slutt > ctx.date }) {
                    fraJobb(v, d, ctx.date)
                } else if let e = neste(ctx.date) {
                    vakt(e, ctx.date)
                } else {
                    Text("Fant ingen vakt i jobbkalenderen.").font(.title3).foregroundStyle(.secondary)
                }
                if let f = vegg.feil ?? lager.error { Text(f).font(.callout).foregroundStyle(.orange) }
            }
            .dynamicTypeSize(.large ... .xLarge)
        }
    }

    /// Den pågående eller neste vakta i Tors egen jobbkalender
    private func neste(_ nå: Date) -> CalEvent? {
        for i in 0..<31 {
            guard let dag = Calendar.current.date(byAdding: .day, value: i, to: nå) else { continue }
            let treff = lager.events(on: dag).filter { e in
                guard let k = lager.calendar(e.calendarKey) else { return false }
                return k.eier == true && JobbNotat.erJobb(k.name) && !e.allDay && e.end > nå
            }.min { $0.start < $1.start }
            if let treff { return treff }
        }
        return nil
    }

    private func når(_ start: Date, _ nå: Date) -> String {
        let kal = Calendar.current
        let dager = kal.dateComponents([.day], from: kal.startOfDay(for: nå), to: kal.startOfDay(for: start)).day ?? 0
        let ukedag = start.formatted(.dateTime.weekday(.wide).locale(Dato.norsk))
        switch dager {
        case ..<1: return start <= nå ? "Nå" : "I dag"
        case 1: return "I morgen"
        case 2...7: return "Neste \(ukedag)"
        default: return start.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Dato.norsk))
        }
    }

    /// «I morgen 04:10» på én linje der det får plass, med sluttiden bare når «linje» er valgt (Tor 27.12.2026).
    /// Ingen boble bak og ikke dagsverknummer.
    private func topp(_ start: Date, _ nå: Date, fra: String, til: String) -> some View {
        let dag = når(start, nå)
        let klokke = sluttid == "linje" ? "\(fra) – \(til)" : fra
        return ViewThatFits(in: .horizontal) {
            Text("\(dag) \(klokke)").font(.system(.title, weight: .heavy)).monospacedDigit().fixedSize()
            Text("\(dag) \(klokke)").font(.system(.title2, weight: .heavy)).monospacedDigit().fixedSize()
            VStack(alignment: .leading, spacing: 4) {
                Text(dag).font(.system(.title, weight: .heavy)).fixedSize(horizontal: false, vertical: true)
                Text(klokke).font(storSkriftJobb).monospacedDigit()
                    .lineLimit(1) // kutt-ok: «04:10 – 11:09» krymper med minimumScaleFactor i stedet for å kuttes
                    .minimumScaleFactor(0.5)
            }
        }
    }

    @ViewBuilder private func bunn(_ til: String) -> some View {
        if sluttid == "nederst" {
            Spacer(minLength: 0)
            Text("til \(til)").font(.footnote).monospacedDigit().foregroundStyle(.secondary)
        }
    }

    private func klokkeslett(_ d: Date) -> String {
        d.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Dato.norsk))
    }

    private var storSkriftJobb: Font { .system(.largeTitle, design: .rounded, weight: .heavy) }

    @ViewBuilder private func vakt(_ e: CalEvent, _ nå: Date) -> some View {
        let (egne, jobb) = JobbNotat.del(e.notes ?? "")
        // Uten «Fra Jobb»-delen (Almanakk har ikke skrevet den ennå) vises strekning og tog fra notatet
        let linjer = (jobb.isEmpty ? JobbNotat.egneLinjer(egne).filter(JobbNotat.erStrekningEllerTog) : jobb)
            .filter { !$0.isEmpty && !$0.hasPrefix("TPO-") && !$0.hasPrefix("⚠️") }
        // Dagsverkets egne klokkeslett («04:10 ALB – 11:09 ALB») går foran tiden på kalenderhendelsen
        let tider = linjer.compactMap { linje -> [String]? in
            let ord = linje.split(separator: " ").map(String.init)
            let klokkeslett = ord.filter { $0.count == 5 && $0.dropFirst(2).first == ":" && Int($0.prefix(2)) != nil && Int($0.suffix(2)) != nil }
            return ord.first == klokkeslett.first && klokkeslett.count == 2 ? klokkeslett : nil
        }.first
        let til = tider?.last ?? klokkeslett(e.end)
        topp(e.start, nå, fra: tider?.first ?? klokkeslett(e.start), til: til)
        if (e.notes ?? "").contains("ENDRET I TPO") {
            Label("Endret i TPO", systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(.orange)
        }
        tidslinje(linjer.compactMap(Self.dagslinje).map { Punkt(tid: "", tittel: $0, under: "") })
        bunn(til)
    }

    /// Vakta slik Jobb har den: hele Dagsverk-skjermen på store fliser, ellers oppgavene fra TPO
    @ViewBuilder private func fraJobb(_ v: JobbDeling.Vakt, _ d: JobbDeling, _ nå: Date) -> some View {
        topp(v.start, nå, fra: klokkeslett(v.start), til: klokkeslett(v.slutt))
        if let html = d.skjermer[v.dato], høyde >= 3, bredde >= 2 {
            DagsverkSkjerm(html: html)
        } else {
            tidslinje(v.oppgaver.compactMap { o -> Punkt? in
                if o.tekst.isEmpty { return Self.dagslinje(o.strekning).map { Punkt(tid: "", tittel: $0, under: "") } }
                return Self.dagslinje(o.tekst).map { Punkt(tid: "", tittel: $0, under: o.strekning) }
            })
        }
        bunn(klokkeslett(v.slutt))
    }

    private struct Punkt { let tid, tittel, under: String }

    /// Dagslista (Tor 27.12.2026): ikke «Dagsverk N», ikke linja som gjentar vakttiden, ikke «Varighet»,
    /// og ingen klokkeslett. nil = linja vises ikke.
    nonisolated static func dagslinje(_ linje: String) -> String? {
        var l = linje.trimmingCharacters(in: CharacterSet(charactersIn: "• \t"))
        let vekk = [#"^dagsverk\s+\S+$"#, #"^varighet\b"#]
        if vekk.contains(where: { l.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }) { return nil }
        // «04:10 ALB – 11:09 ALB» (stasjonskodene står med store bokstaver)
        if l.range(of: #"^\d{1,2}:\d{2}(\s+[A-ZÆØÅ]+)?\s*[–-]\s*\d{1,2}:\d{2}(\s+[A-ZÆØÅ]+)?$"#, options: .regularExpression) != nil { return nil }
        l = l.replacingOccurrences(of: #"\(?(\bkl\.?\s*)?\b\d{1,2}:\d{2}(\s*[–-]\s*\d{1,2}:\d{2})?\b\)?"#, with: "",
                                   options: [.regularExpression, .caseInsensitive])
        l = l.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,·:–-"))
        return l.isEmpty ? nil : l
    }

    private func tidslinje(_ punkter: [Punkt]) -> some View {
        // Opptil fem rader, uten «og N til» for resten (Tor 27.12.2026)
        SomFårPlass(antall: min(punkter.count, 5)) { n in
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(punkter.prefix(n).enumerated()), id: \.offset) { i, p in
                    HStack(alignment: .top, spacing: 8) {
                        if !p.tid.isEmpty {
                            Text(p.tid).font(.subheadline.weight(.bold)).monospacedDigit().fixedSize()
                        }
                        VStack(spacing: 0) {
                            Circle().frame(width: 9, height: 9).padding(.top, 5)
                            Rectangle().frame(width: 2).opacity(i == n - 1 ? 0 : 0.35)
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(p.tittel).font(.footnote.weight(.semibold))
                            if !p.under.isEmpty { Text(p.under).font(.caption2).foregroundStyle(.secondary) }
                        }
                        .padding(.bottom, 4)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, 4)
    }
}

/// Det Jobb har delt gjennom iCloud-nøkkelringen. Leses hvert minutt mens noe viser det, aldri mens skjermen tegnes
/// (utpakking og JSON hver gang ga hakking, feiljakt 27.12.2026). Feiler lesingen, logges bare statuskoden (aldri
/// innhold), én gang per kode mens appen går.
@MainActor
final class JobbFraTelefon: ObservableObject {
    static let shared = JobbFraTelefon()
    @Published private(set) var deling: JobbDeling?
    @Published private(set) var status: OSStatus?
    private var lest = Date.distantPast

    /// Kalles fra .task: iCloud henter endringene av seg selv, så det holder å lese på nytt
    func hold() async {
        while !Task.isCancelled {
            if Date().timeIntervalSince(lest) > 50 { les() }
            try? await Task.sleep(for: .seconds(60))
        }
    }

    private func les() {
        lest = Date()
        let svar = JobbDeling.lesMedStatus()
        if svar.deling != deling { deling = svar.deling }
        guard svar.status != status else { return }
        status = svar.status
        if svar.status != errSecSuccess { Feillogg.logg("vegg.jobbdeling", "Ingenting fra Jobb (kode \(svar.status))") }
    }
}

struct JobbFlis: View {
    let flis: VeggFlis
    @ObservedObject private var jobb = JobbFraTelefon.shared

    var body: some View {
        // Brede, høye fliser viser Dagsverk-skjermen fra Jobb, som trenger lys bunn
        Flis(tittel: "Jobb", ikon: "tram.fill", farger: flis.b >= 2 && flis.h >= 3 && jobb.deling != nil ? nil : VeggFarge.jobb) {
            VeggJobbInnhold(sluttid: flis.sluttid ?? "nederst")
        }
        .task { await jobb.hold() }
    }
}

/// Raden i Innstillinger som sier om noe har kommet fram fra Jobb
struct JobbStatusRad: View {
    @ObservedObject private var jobb = JobbFraTelefon.shared

    var body: some View {
        Section {
            if let d = jobb.deling {
                Text(d.hentet.map { "Fra Jobb: hentet \($0.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Dato.norsk)))" }
                     ?? "Fra Jobb: mottatt uten tidspunkt")
            } else {
                Text(jobb.status.map { "Ingenting fra Jobb (kode \(String($0)))" } ?? "Ser etter noe fra Jobb")
            }
        } header: {
            Text("Jobb")
        } footer: {
            if jobb.deling == nil {
                Text("iCloud-nøkkelring må være på, med samme Apple-konto som telefonen med Jobb.")
            }
        }
        .task { await jobb.hold() }
    }
}

/// Dagsverk-skjermen fra Jobb (ferdig HTML). Ingen skript kjøres og ingen lenker åpnes.
struct DagsverkSkjerm: UIViewRepresentable {
    let html: String

    func makeCoordinator() -> Sist { Sist() }
    final class Sist: NSObject, WKNavigationDelegate {
        var html = ""
        var side = ""
        /// Systemet kan stoppe nettsidemotoren når det er lite minne. Uten dette ble flisa stående blank.
        func webViewWebContentProcessDidTerminate(_ v: WKWebView) { v.loadHTMLString(side, baseURL: nil) }
    }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        cfg.defaultWebpagePreferences.allowsContentJavaScript = false
        cfg.dataDetectorTypes = []
        let v = WKWebView(frame: .zero, configuration: cfg)
        v.navigationDelegate = context.coordinator
        v.isOpaque = false
        v.backgroundColor = .clear
        v.scrollView.backgroundColor = .clear
        return v
    }

    func updateUIView(_ v: WKWebView, context: Context) {
        guard context.coordinator.html != html else { return }
        context.coordinator.html = html
        context.coordinator.side = """
            <!doctype html><html lang="nb"><head><meta charset="utf-8">
            <meta name="viewport" content="width=device-width,initial-scale=1">
            <style>a,button{pointer-events:none}</style></head><body style="margin:0">\(html)</body></html>
            """
        v.loadHTMLString(context.coordinator.side, baseURL: nil)
    }
}
