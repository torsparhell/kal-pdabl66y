import SwiftUI
#if os(macOS)
import AppKit
#endif

// MARK: - Tellere og trinnvis hjelp (Tor 7.12.2026). Delt mellom iPhone og Mac; nettsiden har det samme.
//
// Tellere: innbokser som teller ned av seg selv, i stedet for oppgaver som «Ta 10 e-poster». Tallene kommer fra
// databasen (view tellere_vis): Edge-funksjonen teller-innboks teller kasserer-innboksen hvert andre minutt, og
// Fiken-innboksen telles når Fiken-synken går. Er innboksen stor, teller ringen ned dagens porsjon – aldri hele bunken.
// Poeng: per ting (Fiken) eller fra Brev (e-post), og en bonus når innboksen blir tom. Ingen dobbel poenggiving.
//
// Trinnvis hjelp: tasks.hjelp holder trinnene Claude kan gjøre (utkast, mottakere, tekst, bilde, send).
// Tor slår trinn av og på og velger, og «Lag utkastet» bestiller. Timesjekken lager det; e-post havner i Brev.

struct Teller: Codable, Identifiable, Hashable {
    var id: String
    var navn: String
    var enhet: String
    var enheter: String
    var kilde: String
    var knapp: String?
    var apne: String?
    var poeng_per: Int
    var poeng_tom: Int
    var igjen: Int
    var tatt: Int
    var mal: Int
    var igjen_i_dag: Int
    var hele: Bool
    var poeng_i_dag: Int
    var tom_i_dag: Bool?

    /// Tallet i ringen: hele innboksen når den er liten, ellers det som er igjen av dagens porsjon
    var tall: Int { hele ? igjen : igjen_i_dag }
    var ferdig: Bool { igjen == 0 || igjen_i_dag == 0 }
    var tekst: String {
        if igjen == 0 { return "Tom innboks" + (tatt > 0 ? " · \(tatt) tatt i dag" : "") }
        if hele { return "\(igjen) igjen" + (tatt > 0 ? " · \(tatt) tatt i dag" : "") }
        if igjen_i_dag > 0 { return "\(igjen_i_dag) igjen i dag" + (tatt > 0 ? " · \(tatt) tatt" : "") }
        return "Dagens porsjon er tatt · \(tatt) tatt"
    }
    var poengTekst: String { poeng_per > 0 ? "+\(poeng_per) per \(enhet)" : "Poeng for hver \(enhet) i Brev" }
    /// E-post: bonusen for tom innboks gis i Brev (alle kontoene), ikke av telleren
    var tomTekst: String {
        poeng_tom > 0 ? (tom_i_dag == true ? "Tom innboks +\(poeng_tom) ✓" : "Tom innboks +\(poeng_tom)") : "Tom innboks gir bonus i Brev"
    }
    var appNavn: String { kilde == "brev" ? "Brev" : "Fiken" }
}

struct HjelpValg: Codable, Hashable {
    var id: String
    var tittel: String
    var tekst: String?
    var bilde: String?
    var valgt: Bool?
}

struct HjelpSteg: Codable, Hashable {
    var id: String
    var tittel: String
    var tekst: String?
    var pa: Bool?
    var fast: Bool?
    var flere: Bool?
    var valg: [HjelpValg]?
    var erPa: Bool { fast == true || pa != false }
}

struct HjelpResultat: Codable, Hashable { var tekst: String?; var lenke: String? }

struct Hjelp: Codable, Hashable {
    var status: String?
    var knapp: String?
    var steg: [HjelpSteg]
    var resultat: HjelpResultat?
    var bestilt: String?
}

extension Store {
    /// Henter tellerne (små tall, uten å vente på resten av lista)
    func lastTellere() async {
        guard loggedIn else { return }
        if let t: [Teller] = try? await API.shared.select("tellere_vis", [URLQueryItem(name: "order", value: "rekkefolge")]) {
            if t != tellere { tellere = t }
        }
    }

    /// Lagrer valgene i den trinnvise hjelpen (sendes via køen, som alle andre endringer)
    func lagreHjelp(_ t: TaskRow, _ h: Hjelp, angreTekst: String? = nil) async {
        guard let i = tasks.firstIndex(where: { $0.id == t.id }) else { return }
        let forrige = tasks[i].hjelp
        tasks[i].hjelp = h
        if let data = try? JSONEncoder().encode(h), let obj = try? JSONSerialization.jsonObject(with: data) {
            await iKo(.oppdater("tasks", t.id, ["hjelp": obj]))
        }
        scheduleSync()
        if let angreTekst {
            undoItem = UndoItem(text: angreTekst, prev: nil, action: { [weak self] in
                guard let self, let j = self.tasks.firstIndex(where: { $0.id == t.id }) else { return }
                self.tasks[j].hjelp = forrige
                let obj: Any = forrige.flatMap { try? JSONEncoder().encode($0) }.flatMap { try? JSONSerialization.jsonObject(with: $0) } ?? NSNull()
                await self.iKo(.oppdater("tasks", t.id, ["hjelp": obj]))
                self.scheduleSync()
            })
            let id = undoItem?.id
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                if self?.undoItem?.id == id { self?.undoItem = nil }
            }
        }
    }
}

// MARK: - Tellerne i lista

struct TellerSeksjon: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if store.settings.innbokser && !store.tellere.isEmpty {
            Section("Innbokser") {
                ForEach(store.tellere) { TellerRad(teller: $0) }
            }
        }
    }
}

struct TellerRad: View {
    let teller: Teller
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(action: apne) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Gauge(value: Double(teller.ferdig ? 1 : (teller.mal > 0 ? min(teller.tatt, teller.mal) : 0)),
                          in: 0...Double(teller.ferdig ? 1 : max(teller.mal, 1))) {
                        EmptyView()
                    } currentValueLabel: {
                        if teller.igjen == 0 { Image(systemName: "checkmark") } else { Text("\(teller.tall)").monospacedDigit() }
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .tint(accent)
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(teller.navn).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Text(teller.tekst).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                    }
                    Spacer(minLength: 8)
                    if teller.poeng_i_dag > 0 {
                        Text("+\(teller.poeng_i_dag)")
                            .font(.subheadline.weight(.bold)).monospacedDigit()
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(accent.opacity(0.15), in: Capsule())
                            .foregroundStyle(accent)
                    }
                    // Synlig knapp til høyre, som på nettsiden (Tor 12.12.2026). Hele raden er knappen, så denne
                    // gjør det samme som et trykk på raden – bare når noe er igjen.
                    if teller.igjen > 0 {
                        Label("Åpne \(teller.appNavn)", systemImage: "arrow.up.forward.app")
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(accent, in: Capsule())
                            .foregroundStyle(.white)
                            .fixedSize()
                            .accessibilityHidden(true)
                    }
                }
                if teller.mal > 0 && !teller.ferdig {
                    ProgressView(value: Double(min(teller.tatt, teller.mal)), total: Double(teller.mal)).tint(accent)
                }
                HStack {
                    Text(teller.poengTekst)
                    Spacer()
                    Label(teller.tomTekst, systemImage: "trophy")
                        .labelStyle(.titleAndIcon)
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(teller.navn): \(teller.tekst)")
        .accessibilityHint(teller.igjen > 0 ? "Åpner \(teller.appNavn)" : "")
    }

    private func apne() {
        guard teller.igjen > 0 else { return }
        Haptikk.valg()
        let nett = teller.apne.flatMap(URL.init(string:))
        #if os(macOS)
        if teller.kilde == "brev", let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "no.sparhell.brev") {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
            return
        }
        if let nett { openURL(nett) }
        #else
        // På iPhone: Brev eller Regnskap-appen (foreningens Fiken), ellers Fiken på nettet
        let app = URL(string: teller.kilde == "brev" ? "brev://" : "regnskap://")!
        openURL(app) { ok in if !ok, let nett, nett.scheme?.hasPrefix("http") == true { openURL(nett) } }
        #endif
    }
}

// MARK: - Lenker i notatet (Tor 12.12.2026). Delt mellom iPhone og Mac; nettsiden gjør lenkene i teksten klikkbare.

/// Én rad per nettlenke i notatet, rett under notatfeltet. Trykk åpner lenken; trykk i notatet redigerer som før.
struct NotatLenker: View {
    let tekst: String
    @Environment(\.openURL) private var openURL

    private static let finner = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Nettlenkene i teksten (bare http og https), i rekkefølge og uten gjentakelser
    static func lenker(_ s: String) -> [URL] {
        guard s.contains("."), let finner = Self.finner else { return [] }
        var ut: [URL] = []
        for m in finner.matches(in: s, options: [], range: NSRange(s.startIndex..., in: s)) {
            guard let u = m.url, let skjema = u.scheme?.lowercased(), skjema == "http" || skjema == "https",
                  !ut.contains(u) else { continue }
            ut.append(u)
        }
        return ut
    }

    /// Domenet og en kort sti: hele ledd så langt det er plass – aldri kuttet midt i, ingen ellipse
    static func kort(_ u: URL) -> String {
        var ut = u.host ?? u.absoluteString
        if ut.hasPrefix("www.") { ut.removeFirst(4) }
        for del in u.pathComponents where del != "/" {
            guard ut.count + del.count + 1 <= 40 else { break }
            ut += "/" + del
        }
        return ut
    }

    var body: some View {
        ForEach(Self.lenker(tekst), id: \.self) { u in
            Button { openURL(u) } label: {
                Label(Self.kort(u), systemImage: "link")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            #if os(macOS)
            .buttonStyle(.plain)
            #endif
            .foregroundStyle(accent)
            .accessibilityHint("Åpner lenken")
        }
    }
}

// MARK: - Trinnvis hjelp i oppgaven

struct HjelpSeksjoner: View {
    @EnvironmentObject var store: Store
    let task: TaskRow
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let h = task.hjelp, !h.steg.isEmpty, h.status != "selv" {
            if h.status == "bestilt" || h.status == "klar" {
                Section("Claude kan hjelpe") {
                    if h.status == "bestilt" {
                        Label("Bestilt. Claude lager det i løpet av timen, og e-postutkast dukker opp i Brev.", systemImage: "hourglass")
                        Button("Endre valgene") { var n = h; n.status = "ny"; lagre(n) }
                    } else {
                        Label(h.resultat?.tekst ?? "Utkastet ligger i Brev. Les, rett og send selv.", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(accent)
                        if let l = h.resultat?.lenke, let url = URL(string: l) {
                            Button("Åpne") { openURL(url) }
                        }
                    }
                }
            } else {
                ForEach(Array(h.steg.enumerated()), id: \.element.id) { i, s in
                    Section {
                        stegRad(h, i, s)
                        if s.erPa, let valg = s.valg, !valg.isEmpty {
                            ForEach(Array(valg.enumerated()), id: \.element.id) { j, v in
                                valgRad(h, i, s, j, v)
                            }
                        }
                    } header: {
                        if i == 0 { Text("Claude kan hjelpe") }
                    } footer: {
                        if s.erPa, let t = s.tekst, !t.isEmpty { Text(t) }
                    }
                }
                Section {
                    Button {
                        var n = h; n.status = "bestilt"; n.bestilt = Day.nowISO()
                        Haptikk.suksess()
                        lagre(n, angre: "Bestilt. Claude lager det i løpet av timen.")
                    } label: {
                        Text(h.knapp ?? "Lag utkastet").bold().frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .listRowSeparator(.hidden)
                    Button("Jeg gjør det selv") { var n = h; n.status = "selv"; lagre(n, angre: "Greit, du tar den selv.") }
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    @ViewBuilder
    private func stegRad(_ h: Hjelp, _ i: Int, _ s: HjelpSteg) -> some View {
        let tittel = HStack(spacing: 10) {
            Text("\(i + 1)")
                .font(.footnote.weight(.bold)).monospacedDigit()
                .frame(width: 24, height: 24)
                .background(s.erPa ? accent : Color.secondary.opacity(0.3), in: Circle())
                .foregroundStyle(.white)
                .accessibilityHidden(true)
            Text(s.tittel).fontWeight(.semibold)
        }
        if s.fast == true {
            tittel
        } else {
            Toggle(isOn: Binding(get: { s.erPa }, set: { på in var n = h; n.steg[i].pa = på; lagre(n) })) { tittel }
                .tint(accent)
        }
    }

    private func valgRad(_ h: Hjelp, _ i: Int, _ s: HjelpSteg, _ j: Int, _ v: HjelpValg) -> some View {
        Button {
            Haptikk.valg()
            var n = h
            guard var L = n.steg[i].valg else { return }
            if s.flere == true { L[j].valgt = !(L[j].valgt ?? false) } else { for k in L.indices { L[k].valgt = (k == j) } }
            n.steg[i].valg = L
            lagre(n)
        } label: {
            HStack(spacing: 12) {
                if let b = v.bilde, let url = URL(string: b) {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.15) }
                        .frame(width: 64, height: 44).clipShape(RoundedRectangle(cornerRadius: 6))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(v.tittel).foregroundStyle(.primary)
                    if let t = v.tekst, !t.isEmpty { Text(t).font(.footnote).foregroundStyle(.secondary) }
                }
                Spacer()
                if v.valgt == true { Image(systemName: "checkmark").foregroundStyle(accent).fontWeight(.semibold) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(v.valgt == true ? .isSelected : [])
    }

    private func lagre(_ n: Hjelp, angre: String? = nil) {
        Task { await store.lagreHjelp(task, n, angreTekst: angre) }
    }
}

// Tolerant lesing (gjennomgang 12.12.2026): mangler et felt i hjelpen på én oppgave, skal ikke hele lista slutte å
// oppdatere seg. Ligger i utvidelser, så de vanlige initialisererne beholdes.
extension HjelpValg {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString,
                  tittel: (try? c.decodeIfPresent(String.self, forKey: .tittel)) ?? "",
                  tekst: try? c.decodeIfPresent(String.self, forKey: .tekst),
                  bilde: try? c.decodeIfPresent(String.self, forKey: .bilde),
                  valgt: try? c.decodeIfPresent(Bool.self, forKey: .valgt))
    }
}

extension HjelpSteg {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString,
                  tittel: (try? c.decodeIfPresent(String.self, forKey: .tittel)) ?? "",
                  tekst: try? c.decodeIfPresent(String.self, forKey: .tekst),
                  pa: try? c.decodeIfPresent(Bool.self, forKey: .pa),
                  fast: try? c.decodeIfPresent(Bool.self, forKey: .fast),
                  flere: try? c.decodeIfPresent(Bool.self, forKey: .flere),
                  valg: try? c.decodeIfPresent([HjelpValg].self, forKey: .valg))
    }
}

extension Hjelp {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(status: try? c.decodeIfPresent(String.self, forKey: .status),
                  knapp: try? c.decodeIfPresent(String.self, forKey: .knapp),
                  steg: (try? c.decodeIfPresent([HjelpSteg].self, forKey: .steg)) ?? [],
                  resultat: try? c.decodeIfPresent(HjelpResultat.self, forKey: .resultat),
                  bestilt: try? c.decodeIfPresent(String.self, forKey: .bestilt))
    }
}
