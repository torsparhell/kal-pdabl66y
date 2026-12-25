import SwiftUI
import Felles
import WebKit
import Security

// MARK: - Data (lagret kopi fra TPO)

struct TPOSnapshot: Codable {
    var hentet: String
    var bruker: String
    var base: String
    var mine: [TPODag]
    var dagsliste: [String: [TPORad]]
    var ledige: [TPODagsverk]
    var varsler: Int
    var varselListe: [[String: String]]?

    var hentetDato: Date? { ISO8601DateFormatter.withFraction.date(from: hentet) ?? ISO8601DateFormatter().date(from: hentet) }
}

struct TPODag: Codable, Identifiable {
    var dato: String
    var type: String
    var kode: String
    var fri: Bool
    var dagsverk: [TPODagsverk]
    var id: String { dato }
}

struct TPODagsverk: Codable, Identifiable, Hashable {
    var id: String
    var start: String
    var slutt: String
    var fra: String
    var til: String
    var varighet: String
    var oppgaver: [String]
    /// Oppgavene med klokkeslett og sted (7.12.2026). Valgfri, så eldre lagrede øyeblikksbilder kan leses.
    var oppgaveTider: [TPOOppgave]? = nil
}

struct TPOOppgave: Codable, Hashable {
    var tekst: String
    var start: String
    var slutt: String
    var til: String
    var type: String
}

struct TPORad: Codable, Identifiable, Hashable {
    var dv: String
    var navn: String
    var start: String
    var slutt: String
    var oppgaver: String
    var materiell: String
    var id: String { dv + navn + start }
    var erRamme: Bool { oppgaver.range(of: "reserv|ramme", options: [.regularExpression, .caseInsensitive]) != nil }
}

extension ISO8601DateFormatter {
    static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
}

enum TPOStore {
    private static var file: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("tpo.json")
    }
    static func load() -> TPOSnapshot? {
        guard let d = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(TPOSnapshot.self, from: d)
    }
    static func save(json: String) throws -> TPOSnapshot {
        let d = flettInnForrige(Data(json.utf8))
        let snap = try JSONDecoder().decode(TPOSnapshot.self, from: d)
        try d.write(to: file, options: [.atomic, .completeFileProtectionUnlessOpen])
        Personvern.beskytt(file)
        return snap
    }

    /// Feilet én del av hentingen (ledige tjenester, dagslista, varsler), beholdes den delen fra forrige
    /// gode kopi – ellers ville «Ingen ledige tjenester» skrevet over det som var der.
    private static func flettInnForrige(_ ny: Data) -> Data {
        guard var n = (try? JSONSerialization.jsonObject(with: ny)) as? [String: Any],
              let feilet = n["feilet"] as? [String], !feilet.isEmpty,
              let gd = try? Data(contentsOf: file),
              let g = (try? JSONSerialization.jsonObject(with: gd)) as? [String: Any] else { return ny }
        for f in feilet {
            if f.hasPrefix("dagsliste:") {
                let dato = String(f.dropFirst("dagsliste:".count))
                if var dl = n["dagsliste"] as? [String: Any], let gammel = (g["dagsliste"] as? [String: Any])?[dato] {
                    dl[dato] = gammel
                    n["dagsliste"] = dl
                }
            } else if let v = g[f] {
                n[f] = v
                if f == "varselListe", let antall = g["varsler"] { n["varsler"] = antall }
            }
        }
        return (try? JSONSerialization.data(withJSONObject: n)) ?? ny
    }

    static func clear() { try? FileManager.default.removeItem(at: file) }
    static var script: String? {
        let url = Bundle.main.url(forResource: "tpo-snapshot", withExtension: "js")
            ?? Bundle.main.url(forResource: "tpo-snapshot", withExtension: "js", subdirectory: "Scripts")
        return url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }
}

// MARK: - Hjelpere for tid/dato

enum TPOFormat {
    static func hm(_ iso: String) -> String {
        // "2026-11-28T01:02:00" → "01:02"
        guard let t = iso.split(separator: "T").last else { return iso }
        return String(t.prefix(5))
    }
    static func today(_ offset: Int = 0) -> String {
        let cal = TPOTime.cal
        let d = cal.date(byAdding: .day, value: offset, to: Date())!
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    private static let ymdFormat: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "Europe/Oslo"); return f }()
    private static let dagFormat: DateFormatter = { let o = DateFormatter(); o.locale = Locale(identifier: "nb_NO"); o.dateFormat = "EEE d. MMM"; o.timeZone = TimeZone(identifier: "Europe/Oslo"); return o }()
    private static let agoIDag: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.timeZone = TimeZone(identifier: "Europe/Oslo"); f.dateFormat = "'i dag kl.' HH:mm"; return f }()
    private static let agoAnnen: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.timeZone = TimeZone(identifier: "Europe/Oslo"); f.dateFormat = "d. MMM 'kl.' HH:mm"; return f }()
    static func dayLabel(_ ymd: String) -> String {
        if ymd == today() { return "I dag" }
        if ymd == today(1) { return "I morgen" }
        if ymd == today(-1) { return "I går" }
        guard let d = ymdFormat.date(from: ymd) else { return ymd }
        return dagFormat.string(from: d).capitalized
    }
    /// «5., 7., 12. jan. og 3. feb.» – datoene (yyyy-MM-dd) samlet per måned, uten dagnavn
    static func korteDatoer(_ ymd: [String]) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "Europe/Oslo")
        let m = DateFormatter(); m.locale = Locale(identifier: "nb_NO"); m.dateFormat = "MMM"; m.timeZone = f.timeZone
        var grupper: [(mnd: String, dager: [String])] = []
        for s in ymd.sorted() {
            guard let d = f.date(from: s) else { continue }
            let mnd = m.string(from: d).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) + "."
            let dag = "\(Int(s.suffix(2)) ?? 0)."
            if let i = grupper.indices.last, grupper[i].mnd == mnd { grupper[i].dager.append(dag) } else { grupper.append((mnd, [dag])) }
        }
        let deler = grupper.map { $0.dager.joined(separator: ", ") + " " + $0.mnd }
        guard deler.count > 1 else { return deler.first ?? "" }
        return deler.dropLast().joined(separator: ", ") + " og " + deler.last!
    }
    static func ago(_ date: Date?) -> String {
        guard let date else { return "ukjent" }
        return (Calendar.current.isDateInToday(date) ? agoIDag : agoAnnen).string(from: date)
    }
}

// MARK: - Visning

/// TPO-fanen: viser den lagrede kopien. TPO logger deg ut etter få minutter, så appen
/// henter alt den trenger med én gang du er innlogget, og viser det resten av dagen.
struct TPOPage: View {
    @ObservedObject var store: WebStore
    @State private var showLogin = false
    @State private var dag = TPOFormat.today()
    @State private var sok = ""
    /// Dagen som er åpnet (trykk på en dag, eller «Se i Jobb» i Almanakk)
    @State private var sti: [String] = []
    @State private var visKalender = false

    var body: some View {
        NavigationStack(path: $sti) {
            List {
                if let s = store.tpo {
                    if q.isEmpty {
                        // Kalenderen fra Almanakk hentes én gang og sammenlignes med TPO én gang per tegning;
                        // før spurte tre seksjoner hver for seg, og sammenligningen gikk to ganger (feiljakt 22.12.2026)
                        let privat = PrivateCalendar.load()
                        let samlet = TPOAvvik.samlet(s, privat)
                        // Bare når kopien er gammel eller TPO har logget ut (12.12.2026). Ellers står
                        // «Hentet …» i undertittelen, og «Oppdater fra TPO» i verktøylinja.
                        if isOld(s) || store.tpoTrengerInnlogging { hentSection(s) }
                        avvikSection(samlet)
                        frikjopSection(samlet.ok)
                        // Ukeslinje fra kalenderen øverst, som i Brev, og dine to dager rett under (Tor 21.12.2026)
                        Section {
                            TPOUkeslinje(snap: s, store: store, apneDag: { sti.append($0) }, apneKalender: { visKalender = true })
                                .listRowInsets(EdgeInsets())
                        }
                        mineSection(s)
                        avvistSection
                        varselSection(s)
                        rammeSection(s)
                        ledigeSection(s, privat)
                        kommendeSection(s)
                    } else {
                        // Søk: bare treffene i «På jobb»
                        dagslisteSection(s)
                    }
                } else {
                    Section {
                        Text("Ingen data fra TPO ennå. Logg inn én gang, så henter appen dagsverk, hvem som er på jobb, ledige tjenester og varsler, og husker det resten av dagen.")
                        Button("Logg inn i TPO") { showLogin = true }
                    }
                }
                if !store.tpoStatus.isEmpty {
                    Section { Text(store.tpoStatus).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            .listStyle(.insetGrouped)
            .navigationDestination(isPresented: $visKalender) { if let s = store.tpo { LedigeKalender(snap: s, store: store) } }
            .overlay(alignment: .bottom) {
                if let forrige = tomtForrige {
                    AngreBoble(angre: {
                        UserDefaults.standard.set(forrige, forKey: JobbKvittering.tomtKey)
                        withAnimation { tomtForrige = nil; avvist = JobbKvittering.avvist() }
                    }) { Text("Lista er tømt") }
                    .task { try? await Task.sleep(for: .seconds(6)); withAnimation { tomtForrige = nil } }
                }
            }
            .onAppear { avvist = JobbKvittering.avvist(); svar = JobbSvar.les() }
            .navigationDestination(for: String.self) { d in
                TPODagDetalj(dato: d, store: store) { showLogin = true }
            }
            .onAppear { apneOnsketDag() }
            #if DEBUG
            .onAppear {
                if Skjermtest.er("tpo-kalender", "tpo-kalendere") { visKalender = true }
                if Skjermtest.er("tpo-sok") { sok = "199-803" }
                if Skjermtest.er("tpo-sok-tom") { sok = "finnes ikke" }
            }
            #endif
            .onChange(of: store.tpoVisDag) { _, _ in apneOnsketDag() }
            .navigationTitle("TPO")
            .navigationSubtitle(store.tpo.map { "Hentet \(TPOFormat.ago($0.hentetDato))" } ?? "")
            .navigationBarTitleDisplayMode(.inline)
            // Systemets søkefelt i stedet for en egen rad i lista (12.12.2026)
            .searchable(text: $sok, prompt: "Søk navn, lok, tog")
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showLogin = true } label: { Label("Oppdater fra TPO", systemImage: "arrow.clockwise") }
                }
            }
            .sheet(isPresented: $showLogin) {
                NavigationStack {
                    WebViewHost(webView: store.view(for: .tpo))
                        .navigationTitle("TPO")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Lukk") { showLogin = false } }
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Hent nå") { store.refreshTPO(force: true) }
                            }
                        }
                        .safeAreaInset(edge: .bottom) {
                            if !store.tpoStatus.isEmpty {
                                Text(store.tpoStatus).font(.footnote).padding(8).frame(maxWidth: .infinity).background(.bar)
                            }
                        }
                }
                .onAppear { store.refreshTPO(force: true) }
            }
            .onChange(of: store.tpoFetchedAt) { _, _ in showLogin = false }
        }
    }

    private func apneOnsketDag() {
        guard let d = store.tpoVisDag else { return }
        store.tpoVisDag = nil
        sti = [d]
    }

    @State private var settNaa = Set<String>()
    /// Godta/Avvis som venter på Almanakk (Tor 20.12.2026)
    /// Leses når siden vises – ikke i startverdien, som regnes ut (og leste nøkkelringen) hver gang siden lages på nytt
    @State private var svar: [JobbSvar.Svar] = []
    @State private var sistSvar: JobbSvar.Svar?
    /// Endringer Tor har avvist på vakta i Almanakk – til e-posten til planavdelingen (Tor 18.12.2026)
    @State private var avvist: [JobbKvittering.Svar] = []
    @State private var tomtForrige: Double?
    @State private var kopiert = false

    @ViewBuilder private var avvistSection: some View {
        if !avvist.isEmpty {
            Section {
                ForEach(avvist, id: \.self) { a in
                    Text(JobbKvittering.tekst(a)).font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Button {
                        UIPasteboard.general.string = avvist.map(JobbKvittering.tekst).joined(separator: "\n")
                        kopiert = true
                    } label: { Label(kopiert ? "Kopiert" : "Kopier", systemImage: kopiert ? "checkmark" : "doc.on.doc") }
                    Spacer()
                    Button(role: .destructive) {
                        let gammel = UserDefaults.standard.double(forKey: JobbKvittering.tomtKey)
                        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: JobbKvittering.tomtKey)
                        withAnimation { tomtForrige = gammel; avvist = [] }
                    } label: { Label("Tøm", systemImage: "trash") }
                }
                .buttonStyle(.borderless)
                .sensoryFeedback(.success, trigger: kopiert)
            } header: {
                Text("Avvist – til planavdelingen")
            } footer: {
                Text("Endringer du har avvist på vakta i Almanakk. Kopier dem inn i e-posten, og tøm lista når den er sendt.")
            }
        }
    }
    private func merk(_ a: String) {
        TPOAvvik.markerSett(a)
        JobbEksport.skriv(store.tpo)   // Almanakk slutter å vise varselet (Tor 7.12.2026)
        store.pushTPOEndringer()
        withAnimation { _ = settNaa.insert(a) }
    }

    private func isOld(_ s: TPOSnapshot) -> Bool {
        guard let d = s.hentetDato else { return true }
        return Date().timeIntervalSince(d) > 12 * 3600
    }

    /// Søketeksten, ryddet
    private var q: String { sok.trimmingCharacters(in: .whitespaces).lowercased() }

    /// Hovedhandlingen når kopien er over 12 timer gammel eller TPO har logget deg ut
    @ViewBuilder private func hentSection(_ s: TPOSnapshot) -> some View {
        Section {
            Button { showLogin = true } label: {
                HStack(spacing: 6) { Image(systemName: "arrow.clockwise"); Text("Logg inn i TPO og hent nå").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 14))
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } footer: {
            Text(store.tpoTrengerInnlogging
                 ? "TPO har logget deg ut. Du ser kopien fra \(TPOFormat.ago(s.hentetDato))."
                 : "Kopien er over 12 timer gammel.")
        }
    }

    @ViewBuilder private func avvikSection(_ samlet: (avvik: [String], feil: Set<String>, ok: [String], forslag: [String: TPOAvvik.Forslag])) -> some View {
        let ventende = Set(svar.map(\.nokkel))
        let avvik = samlet.avvik.filter { !settNaa.contains($0) && !ventende.contains(TPOAvvik.nokkelFor($0)) }
        let rode = samlet.feil
        if !avvik.isEmpty || sistSvar != nil {
            Section {
                if let g = sistSvar {
                    HStack {
                        Label(g.handling == "godta" ? "Godtatt – kalenderen endres når Almanakk åpnes" : "Avvist – Almanakk lager gjøremål om e-post",
                              systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green).font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button("Angre") { angreSvar(g) }.fontWeight(.semibold).buttonStyle(.borderless)
                    }
                }
                ForEach(avvik, id: \.self) { a in
                    if let f = samlet.forslag[a] {
                        TPOEndringRad(tekst: a, forslag: f, rod: rode.contains(a),
                                      godta: { svarPaa(a, "godta") }, avvis: { svarPaa(a, "avvis") })
                    } else {
                        let rod = rode.contains(a)
                        HStack(alignment: .firstTextBaseline) {
                            Label(a, systemImage: rod ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(Color.orange).font(.subheadline)
                            Spacer(minLength: 4)
                            Button("Sett") { merk(a) }.buttonStyle(.bordered).controlSize(.small).fixedSize()
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button { merk(a) } label: { Label("Sett", systemImage: "checkmark") }.tint(.green)
                        }
                    }
                }
            } header: {
                Text("Endret i TPO – stemmer ikke med jobbkalenderen")
            } footer: {
                Text("Godta gir vakta TPO-tidene i kalenderen. Avvis lar vakta stå og lager et gjøremål om å sende e-post til Tjenestekontoret. Sett fjerner varselet uten å gjøre noe.")
            }
        }
    }

    /// Godta eller Avvis: Jobb kan ikke skrive i kalenderen, så svaret går til Almanakk via nøkkelringen (Tor 20.12.2026)
    private func svarPaa(_ a: String, _ handling: String) {
        let ny = JobbSvar.Svar(nokkel: TPOAvvik.nokkelFor(a), handling: handling, tid: Date())
        JobbSvar.legg(ny)
        store.pushTPOEndringer()
        withAnimation { svar = JobbSvar.les(); sistSvar = ny }
    }

    private func angreSvar(_ g: JobbSvar.Svar) {
        JobbSvar.fjern(g)
        store.pushTPOEndringer()
        withAnimation { svar = JobbSvar.les(); sistSvar = nil }
    }

    @ViewBuilder private func varselSection(_ s: TPOSnapshot) -> some View {
        let liste = (s.varselListe ?? []).map(TPOVarsel.fra)
        if !liste.isEmpty {
            Section("Varsler og henvendelser") {
                ForEach(liste.prefix(15)) { v in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            if let st = v.status {
                                Text(st).font(.caption.bold()).padding(.horizontal, 6).padding(.vertical, 1)
                                    .background((st == "Innvilget" ? Color.green : Color.orange).opacity(0.25), in: Capsule())
                            }
                            Spacer()
                            Text(v.dato).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(v.tekst).font(.subheadline)
                    }
                }
            }
        }
    }

    /// Frikjøp som stemmer: én grønn linje (Tor 18.12.2026). Kan trykkes bort, og kommer bare igjen
    /// når dagene endrer seg (Tor 21.12.2026).
    @AppStorage("tpo.frikjop.sett") private var frikjopSett = ""
    @ViewBuilder private func frikjopSection(_ okDager: [String]) -> some View {
        let nokkel = okDager.sorted().joined(separator: ",")
        if !okDager.isEmpty && nokkel != frikjopSett {
            Section {
                HStack(alignment: .firstTextBaseline) {
                    Label("Frikjøp registrert: \(TPOFormat.korteDatoer(okDager))", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button { withAnimation { frikjopSett = nokkel } } label: {
                        Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Skjul til noe endrer seg")
                }
            }
        }
    }

    /// Rammene på stasjonen. Trykk på en ramme viser dagsverket deres. Alle andre på jobb ligger bak
    /// «Alle på jobb» (Tor 21.12.2026: «vis meg bare rammene og la resten ligge bak en meny»).
    @State private var apneRammer = Set<String>()
    @ViewBuilder private func rammeSection(_ s: TPOSnapshot) -> some View {
        let dager = s.dagsliste.keys.sorted()
        let rader = (s.dagsliste[dag] ?? s.dagsliste[dager.first ?? ""] ?? [])
        let ramme = rader.filter(\.erRamme)
        Section {
            if dager.count > 1 {
                Picker("Dag", selection: $dag) {
                    ForEach(dager, id: \.self) { Text(TPOFormat.dayLabel($0)).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            if ramme.isEmpty {
                Text("Ingen ramme").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(ramme) { r in
                Button {
                    withAnimation(.snappy) { if apneRammer.contains(r.id) { apneRammer.remove(r.id) } else { apneRammer.insert(r.id) } }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(r.navn).bold().fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 6)
                            Text("\(r.start)–\(r.slutt)").monospacedDigit().fixedSize()
                            Image(systemName: "chevron.down").font(.caption.bold()).foregroundStyle(.secondary)
                                .rotationEffect(.degrees(apneRammer.contains(r.id) ? 180 : 0))
                        }
                        if apneRammer.contains(r.id) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text("Dv \(r.dv)").font(.subheadline.bold())
                                    if !r.materiell.isEmpty { Text(r.materiell).font(.subheadline.bold()).foregroundStyle(.orange) }
                                }
                                Text(r.oppgaver).font(.subheadline).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            NavigationLink {
                TPOPaaJobb(snap: s, dag: dag)
            } label: {
                HStack {
                    Label("Alle på jobb", systemImage: "person.2")
                    Spacer()
                    Text("\(rader.count)").foregroundStyle(.secondary).monospacedDigit()
                }
            }
        } header: {
            Text("Ramme – \(s.base)")
        }
    }

    @ViewBuilder private func mineSection(_ s: TPOSnapshot) -> some View {
        let dager = s.mine.filter { $0.dato == TPOFormat.today() || $0.dato == TPOFormat.today(1) }
        Section("Mine dagsverk") {
            ForEach(dager) { d in
                NavigationLink(value: d.dato) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(TPOFormat.dayLabel(d.dato)).font(.caption).foregroundStyle(.secondary)
                    if d.dagsverk.isEmpty {
                        Text(d.fri ? "Fri" + (d.kode.isEmpty ? "" : " (\(d.kode))") : (d.kode.isEmpty ? d.type : d.kode))
                    }
                    ForEach(d.dagsverk) { v in
                        HStack {
                            Text("Dagsverk \(v.id)").bold()
                            Spacer()
                            Text("\(v.fra) \(TPOFormat.hm(v.start)) – \(v.til) \(TPOFormat.hm(v.slutt))").monospacedDigit()
                        }
                        if !v.oppgaver.isEmpty {
                            Text(v.oppgaver.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                }
            }
        }
    }

    @ViewBuilder private func dagslisteSection(_ s: TPOSnapshot) -> some View {
        let dager = s.dagsliste.keys.sorted()
        let rader = (s.dagsliste[dag] ?? s.dagsliste[dager.first ?? ""] ?? [])
        let vis = q.isEmpty ? rader : rader.filter { ($0.navn + " " + $0.dv + " " + $0.oppgaver + " " + $0.materiell).lowercased().contains(q) }
        Section {
            if dager.count > 1 {
                Picker("Dag", selection: $dag) {
                    ForEach(dager, id: \.self) { Text(TPOFormat.dayLabel($0)).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            if q.isEmpty {
                let ramme = rader.filter(\.erRamme)
                if ramme.isEmpty {
                    Text("Ramme: ingen").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    ForEach(ramme) { r in
                        HStack(alignment: .firstTextBaseline) {
                            Text("Ramme:").bold().foregroundStyle(.orange)
                            Text(r.navn).bold()
                            Spacer()
                            Text("\(r.start)–\(r.slutt)").monospacedDigit()
                        }
                    }
                }
                Label("\(rader.count) på jobb", systemImage: "person.2")
                    .font(.footnote).foregroundStyle(.secondary)
            } else if vis.isEmpty {
                Text("Ingen treff på «\(sok)»").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(vis) { PaaJobbRad(r: $0) }
        } header: {
            Text("På jobb – \(s.base)")
        }
    }

    @ViewBuilder private func ledigeSection(_ s: TPOSnapshot, _ privat: PrivateCalendar?) -> some View {
        let kommende = s.ledige.filter { $0.start >= TPOFormat.today() }.sorted { $0.start < $1.start }
        Section {
            if kommende.isEmpty {
                Text("Ingen ledige tjenester nå").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(kommende.prefix(8)) { v in
                let r = LedigeKalender.vurder(v, snap: s, privat: privat)
                HStack {
                    Image(systemName: r.nivaa == .passer ? "checkmark.circle.fill" : r.nivaa == .krasj ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(r.nivaa == .passer ? Color.green : Color.orange)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(TPOFormat.dayLabel(String(v.start.prefix(10)))) · dv \(v.id)").font(.subheadline.bold())
                        Text("\(v.fra) \(TPOFormat.hm(v.start))–\(v.til) \(TPOFormat.hm(v.slutt)) · \(r.tekst)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            NavigationLink {
                LedigeKalender(snap: s, store: store)
            } label: {
                HStack {
                    Label("Ledige tjenester", systemImage: "calendar.badge.plus")
                    Spacer()
                    Text("\(s.ledige.count) neste 31 dager").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Ledige tjenester")
        } footer: {
            Text("Kalender med dine dagsverk, ledige tjenester og private avtaler fra Almanakk – og hva som krasjer. Trykk en dag for å se dagsverket.")
        }
    }

    @ViewBuilder private func kommendeSection(_ s: TPOSnapshot) -> some View {
        let fra = TPOFormat.today(2)
        Section("Kommende") {
            // Alle dagene TPO har (60 dager fram), ikke bare 30 (Tor 21.12.2026)
            ForEach(s.mine.filter { $0.dato >= fra }) { d in
                NavigationLink(value: d.dato) {
                HStack {
                    Text(TPOFormat.dayLabel(d.dato)).frame(width: 96, alignment: .leading)
                    if let v = d.dagsverk.first {
                        Text("Dv \(v.id)").bold()
                        Spacer()
                        Text("\(TPOFormat.hm(v.start))–\(TPOFormat.hm(v.slutt))").monospacedDigit().foregroundStyle(.secondary)
                    } else {
                        Text(d.fri ? (d.kode.isEmpty || d.kode.uppercased().hasPrefix("FRI") ? "Fri" : "Fri (\(d.kode))") : (d.kode.isEmpty ? d.type : d.kode)).foregroundStyle(.secondary)
                        Spacer()
                    }
                }
                .font(.subheadline)
                }
            }
        }
    }
}


// MARK: - Kalender for ledige tjenester

enum TPOTime {
    static let tz = TimeZone(identifier: "Europe/Oslo")!
    static let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = tz; c.firstWeekday = 2; c.minimumDaysInFirstWeek = 4; return c }()
    private static let hmFormat: DateFormatter = { let f = DateFormatter(); f.timeZone = tz; f.dateFormat = "HH:mm"; return f }()
    // Én formatter per format, laget én gang (før: en ny for hvert dagsverk ved hver tegning – gjennomgangen 7.12.2026)
    private static let medSekunder: DateFormatter = {
        let f = DateFormatter(); f.timeZone = tz; f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"; return f
    }()
    private static let utenSekunder: DateFormatter = {
        let f = DateFormatter(); f.timeZone = tz; f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"; return f
    }()
    static func date(_ iso: String) -> Date? {
        (iso.count > 16 ? medSekunder : utenSekunder).date(from: iso)
    }
    static func ymd(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func hm(_ d: Date) -> String {
        hmFormat.string(from: d)
    }
}

/// Én ledig tjeneste vurdert mot dagsverkene dine og private avtaler.
struct LedigVurdering {
    enum Nivaa { case passer, advarsel, krasj }
    var nivaa: Nivaa
    var tekst: String
}

struct LedigeKalender: View {
    let snap: TPOSnapshot
    @ObservedObject var store: WebStore
    @State private var privat = PrivateCalendar.load()
    /// Dagen som er trykket – åpner den samme dagssiden som lista i TPO (Tor 21.12.2026, skisse B)
    @State private var aapenDag: String?
    @State private var visKalendere = false
    /// Kalendere du har slått av (nøkkel fra Almanakk, eller «dagsverk» / «ledige»)
    @AppStorage("kal.skjult") private var skjultRaw = ""
    private var skjult: Set<String> { Self.skjult(skjultRaw) }
    static func skjult(_ raw: String) -> Set<String> { Set(raw.split(separator: "\n").map(String.init)) }
    private func sett(_ key: String, vis: Bool) {
        var s = skjult
        if vis { s.remove(key) } else { s.insert(key) }
        skjultRaw = s.sorted().joined(separator: "\n")
    }

    func vurder(_ v: TPODagsverk) -> LedigVurdering { Self.vurder(v, snap: snap, privat: privat) }

    static func vurder(_ v: TPODagsverk, snap: TPOSnapshot, privat: PrivateCalendar?) -> LedigVurdering {
        let mineDV: [(id: String, s: Date, e: Date)] = snap.mine.flatMap { d in d.dagsverk.compactMap { v in
            guard let s = TPOTime.date(v.start), let e = TPOTime.date(v.slutt) else { return nil }
            return (v.id, s, e)
        } }
        guard let s = TPOTime.date(v.start), let e = TPOTime.date(v.slutt) else { return .init(nivaa: .advarsel, tekst: "Ukjent tid") }
        for m in mineDV {
            if s < m.e && e > m.s { return .init(nivaa: .krasj, tekst: "Krasjer med dagsverk \(m.id)") }
        }
        for m in mineDV {
            let hvileFor = s.timeIntervalSince(m.e), hvileEtter = m.s.timeIntervalSince(e)
            if hvileFor >= 0 && hvileFor < 11 * 3600 { return .init(nivaa: .advarsel, tekst: String(format: "%.0f t hvile etter dagsverk %@", hvileFor / 3600, m.id)) }
            if hvileEtter >= 0 && hvileEtter < 11 * 3600 { return .init(nivaa: .advarsel, tekst: String(format: "%.0f t hvile før dagsverk %@", hvileEtter / 3600, m.id)) }
        }
        for p in privat?.visibleEvents ?? [] {
            if p.allDay {
                let pd = TPOTime.ymd(p.start)
                if pd == TPOTime.ymd(s) || pd == TPOTime.ymd(e) { return .init(nivaa: .advarsel, tekst: "Samme dag: \(p.title)") }
            } else if s < p.end && e > p.start {
                return .init(nivaa: .krasj, tekst: "Krasjer med \(p.title) \(TPOTime.hm(p.start))")
            }
        }
        return .init(nivaa: .passer, tekst: "Passer")
    }

    /// Det som står på en dag i kalenderen
    private func items(_ day: Date) -> [JKItem] { Self.items(day, snap: snap, privat: privat, skjult: skjult) }

    /// Samme innhold i hele kalenderen og i ukeslinja øverst i TPO (Tor 21.12.2026)
    static func items(_ day: Date, snap: TPOSnapshot, privat: PrivateCalendar?, skjult: Set<String>) -> [JKItem] {
        let key = TPOTime.ymd(day)
        let cal = JK.cal
        let dayStart = cal.startOfDay(for: day), dayEnd = JK.add(.day, 1, dayStart)
        var out: [JKItem] = []
        for e in privat?.visibleEvents ?? [] where e.start < dayEnd && e.end > dayStart && !skjult.contains(e.calendarKey) {
            if !e.allDay && e.end.timeIntervalSince(e.start) < 20 * 3600 && TPOTime.ymd(e.start) != key { continue }
            out.append(JKItem(id: "p-" + e.id, title: e.title, start: e.start, end: e.end, allDay: e.allDay,
                              color: privat?.color(e.calendarKey) ?? .gray, kind: .privat))
        }
        if !skjult.contains("dagsverk"), let m = snap.mine.first(where: { $0.dato == key }) {
            // Som i TPO: dagsverknummeret, og fri eller koden i grått når dagen ikke har dagsverk
            for v in m.dagsverk {
                guard let s = TPOTime.date(v.start), let e = TPOTime.date(v.slutt) else { continue }
                out.append(JKItem(id: "dv-\(v.id)-\(v.start)", title: v.id, start: s, end: e, allDay: false,
                                  color: Color(red: 0.0, green: 0.55, blue: 0.75), kind: .dagsverk))
            }
            if m.dagsverk.isEmpty {
                out.append(JKItem(id: "fri-" + key, title: Self.friTekst(m), start: dayStart, end: dayStart.addingTimeInterval(60),
                                  allDay: false, color: .gray, kind: .fri))
            }
        }
        let ledige = snap.ledige.filter { $0.start.hasPrefix(key) }
        if !ledige.isEmpty && !skjult.contains("ledige") {
            let ok = ledige.contains { vurder($0, snap: snap, privat: privat).nivaa == .passer }
            out.append(JKItem(id: "l-" + key, title: "\(ledige.count) ledig", start: dayStart.addingTimeInterval(12 * 3600), end: dayStart.addingTimeInterval(13 * 3600),
                              allDay: false, color: ok ? .green : .gray, kind: .ledig))
        }
        func rang(_ k: JKItem.Kind) -> Int { k == .dagsverk || k == .fri ? 0 : k == .ledig ? 1 : 2 }
        return out.sorted { (rang($0.kind), $0.start) < (rang($1.kind), $1.start) }
    }

    /// «Fri», «Fri T», «930» – kort, så den får plass i ruta
    static func friTekst(_ d: TPODag) -> String {
        if d.fri { return d.kode.isEmpty ? "Fri" : (d.kode.count <= 2 ? "Fri \(d.kode)" : d.kode) }
        return d.kode.isEmpty ? d.type : d.kode
    }

    var body: some View {
        JKMonthView(items: items) { d in aapenDag = TPOTime.ymd(d) }
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $aapenDag) { d in
                TPODagDetalj(dato: d, store: store, visKalender: false) { store.refreshTPO(force: true) }
            }
            .onAppear { privat = PrivateCalendar.load() }
            #if DEBUG
            .onAppear { if Skjermtest.er("tpo-kalendere") { visKalendere = true } }
            #endif
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { visKalendere = true } label: { Label("Kalendere", systemImage: "calendar") }
                }
            }
            .sheet(isPresented: $visKalendere) {
                NavigationStack {
                    List {
                        Section("Fra TPO") {
                            Toggle(isOn: Binding(get: { !skjult.contains("dagsverk") }, set: { sett("dagsverk", vis: $0) })) {
                                Label { Text("Dine dagsverk") } icon: { Circle().fill(Color(red: 0.0, green: 0.55, blue: 0.75)).frame(width: 12, height: 12) }
                            }
                            Toggle(isOn: Binding(get: { !skjult.contains("ledige") }, set: { sett("ledige", vis: $0) })) {
                                Label { Text("Ledige tjenester") } icon: { Circle().fill(Color.green).frame(width: 12, height: 12) }
                            }
                        }
                        if let p = privat {
                            Section("Fra Almanakk") {
                                ForEach(p.calendars, id: \.key) { c in
                                    Toggle(isOn: Binding(get: { !skjult.contains(c.key) }, set: { sett(c.key, vis: $0) })) {
                                        Label { Text(c.name) } icon: { Circle().fill(p.color(c.key)).frame(width: 12, height: 12) }
                                    }
                                }
                            }
                        }
                    }
                    .navigationTitle("Kalendere")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { visKalendere = false } } }
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
    }
}


// MARK: - Varsler fra TPO (henvendelser o.l.)

struct TPOVarsel: Identifiable {
    var id: String
    var tekst: String
    var dato: String
    var status: String?   // «Innvilget» / «Avslått»

    static func fra(_ felt: [String: String]) -> TPOVarsel {
        func finn(_ re: String) -> String? { felt.first { $0.key.range(of: re, options: [.regularExpression, .caseInsensitive]) != nil }?.value }
        let tekst = finn("title|subject|message|text|descr|content|body") ?? felt.values.max(by: { $0.count < $1.count }) ?? ""
        let dato = finn("date|time|created") ?? ""
        let alt = felt.values.joined(separator: " ")
        let status = alt.range(of: "avsl[aå]tt|avvist|rejected|denied", options: [.regularExpression, .caseInsensitive]) != nil ? "Avslått"
            : alt.range(of: "innvilget|godkjent|approved|granted|accepted", options: [.regularExpression, .caseInsensitive]) != nil ? "Innvilget" : nil
        return TPOVarsel(id: felt.sorted { $0.key < $1.key }.map { $0.value }.joined(separator: "|"), tekst: tekst, dato: dato, status: status)
    }
}

// MARK: - Avvik mellom TPO og jobbkalenderen

enum TPOAvvik {
    /// Slakk for tider: under dette regnes som likt (09:53 mot 10:00 er det samme for et menneske)
    static let slakk: TimeInterval = 20 * 60
    static let settKey = "tpo.avvik.sett"

    /// Avvik du har krysset av som sett, vises ikke lenger
    static var sett: Set<String> {
        // Godtatt eller avvist på vakta i Almanakk teller også som sett (Tor 18.12.2026)
        Set(UserDefaults.standard.stringArray(forKey: settKey) ?? []).union(JobbKvittering.load().map(\.nokkel))
    }
    static func markerSett(_ a: String) {
        // Lagres med fast nøkkel (dato, ikke «I dag»/«I morgen»), eldste først, høyst 500 (feiljakt 12.12)
        let n = sisteNokler[a] ?? a
        var liste = UserDefaults.standard.stringArray(forKey: settKey) ?? []
        guard !liste.contains(n) else { return }
        liste.append(n)
        UserDefaults.standard.set(Array(liste.suffix(500)), forKey: settKey)
    }

    /// Fast nøkkel for et avvik: datoen og teksten uten dagnavnet foran. «I morgen: …» blir
    /// «I dag: …» dagen etter, men nøkkelen er den samme, så avviket varsles ikke på nytt.
    static func nokkel(dato: String, tekst: String) -> String {
        let rest = tekst.range(of: ": ").map { String(tekst[$0.upperBound...]) } ?? tekst
        return dato + "|" + rest
    }
    /// Teksten som sist ble vist → nøkkelen (så «Sett» på en tekst lagrer nøkkelen)
    nonisolated(unsafe) private static var sisteNokler: [String: String] = [:]
    /// Den faste nøkkelen for en tekst som vises (Godta/Avvis sender den til Almanakk)
    static func nokkelFor(_ tekst: String) -> String { sisteNokler[tekst] ?? tekst }

    /// Sammenligner dagsverkene i TPO med jobbkalenderen (kalenderen fra Almanakk med «jobb» i navnet)
    /// for dagene Almanakk har hentet. Gir én linje per dag som ikke stemmer.
    /// Et delt dagsverk ligger i kalenderen som én lang hendelse (f.eks. «Kristiansand» fra
    /// avreise til hjemkomst) – den regnes som riktig for alle dagsverkene den dekker.
    static func finn(_ snap: TPOSnapshot, _ privat: PrivateCalendar?, medSett: Bool = false) -> [String] {
        finnMedDato(snap, privat, medSett: medSett).map(\.tekst)
    }

    /// Som finn, med datoen (yyyy-MM-dd) avviket gjelder – brukes av JobbEksport for Almanakk
    static func finnMedDato(_ snap: TPOSnapshot, _ privat: PrivateCalendar?, medSett: Bool = false) -> [(dato: String, tekst: String)] {
        finnMedNokkel(snap, privat, medSett: medSett).map { (dato: $0.dato, tekst: $0.tekst) }
    }

    /// Som finnMedDato, med fast nøkkel per avvik (se `nokkel`)
    static func finnMedNokkel(_ snap: TPOSnapshot, _ privat: PrivateCalendar?, medSett: Bool = false) -> [(dato: String, tekst: String, nokkel: String)] {
        let alle = finnAlle(snap, privat).map { (dato: $0.dato, tekst: $0.tekst, nokkel: nokkel(dato: $0.dato, tekst: $0.tekst)) }
        for a in alle { sisteNokler[a.tekst] = a.nokkel }
        if medSett { return alle }
        let sett = Self.sett
        return alle.filter { !sett.contains($0.nokkel) && !sett.contains($0.tekst) }
    }

    /// Dager med frikjøp (930) som stemmer: TPO har dagen som «Dag med tjeneste» uten dagsverk,
    /// og jobbkalenderen har ingen vakt den dagen (Tor 18.12.2026: vises som grønn linje)
    static func frikjopOK(_ snap: TPOSnapshot, _ privat: PrivateCalendar?) -> [String] {
        analyse(snap, privat).ok
    }

    /// Tekstene som er feil med frikjøpet (930) – vises med rødt merke i avvikslista (Tor 18.12.2026)
    static func frikjopFeil(_ snap: TPOSnapshot, _ privat: PrivateCalendar?) -> Set<String> {
        Set(analyse(snap, privat).feil.map(\.tekst))
    }

    /// Avvikene (som `finn`), de røde frikjøpsfeilene (som `frikjopFeil`) og dagene med frikjøp som stemmer
    /// (som `frikjopOK`) fra ÉN sammenligning – til avvikslista, som før kjørte sammenligningen tre ganger per tegning.
    static func samlet(_ snap: TPOSnapshot, _ privat: PrivateCalendar?) -> (avvik: [String], feil: Set<String>, ok: [String], forslag: [String: Forslag]) {
        let a = analyse(snap, privat)
        let alle = (a.avvik + a.feil).sorted { $0.dato < $1.dato }
            .map { (tekst: $0.tekst, nokkel: nokkel(dato: $0.dato, tekst: $0.tekst)) }
        for x in alle { sisteNokler[x.tekst] = x.nokkel }
        let sett = Self.sett
        let avvik = alle.filter { !sett.contains($0.nokkel) && !sett.contains($0.tekst) }.map(\.tekst)
        return (avvik, Set(a.feil.map(\.tekst)), a.ok, a.forslag)
    }

    private static func finnAlle(_ snap: TPOSnapshot, _ privat: PrivateCalendar?) -> [(dato: String, tekst: String)] {
        let a = analyse(snap, privat)
        return (a.avvik + a.feil).sorted { $0.dato < $1.dato }
    }

    private static func erFrikjop(_ e: PrivateCalendar.Event) -> Bool {
        e.title.range(of: "frikjøp", options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    /// Dekker hendelsen datoen? Heldagshendelser slutter ved midnatt dagen etter.
    private static func dekker(_ e: PrivateCalendar.Event, _ dato: String) -> Bool {
        let fra = TPOTime.ymd(e.start)
        if dato == fra { return true }
        guard dato > fra else { return false }
        return e.allDay ? dato < TPOTime.ymd(e.end) : dato <= TPOTime.ymd(e.end.addingTimeInterval(-1))
    }

    /// Hva Almanakk kan gjøre med vakta hvis Tor trykker «Godta» (Tor 18.12.2026): gi den TPO-tidene og
    /// navnet, eller slette den (fri/930 i TPO). kalStart/kalSlutt er vakta i kalenderen avviket gjelder.
    struct Forslag {
        var kalStart: Date
        var kalSlutt: Date
        var nyStart: Date?
        var nySlutt: Date?
        var navn: String?
        var slett: Bool
        /// Vakta i kalenderen slik den står nå («Kveld (fuel)») – Før-linja (Tor 20.12.2026)
        var kalTittel: String = ""
        /// Det nye dagsverket: strekning og tog («ALB → LOE → ALB», «tog 25073, 5073») (Tor 20.12.2026)
        var innhold: [String] = []
    }

    /// Strekningen og tognumrene i et dagsverk, som på vakta i Almanakk (Tor 20.12.2026: «innhold, ikke dagsverknummer»)
    static func innhold(_ v: TPODagsverk) -> [String] {
        var ut: [String] = []
        var steder: [String] = v.fra.isEmpty ? [] : [v.fra]
        for o in v.oppgaveTider ?? [] where (o.tekst + " " + o.type).range(of: "gangtid|\\bgang\\b|walk", options: [.caseInsensitive, .regularExpression]) == nil {
            let til = o.til.trimmingCharacters(in: .whitespaces)
            if !til.isEmpty && steder.last != til { steder.append(til) }
        }
        if !v.til.isEmpty && steder.last != v.til { steder.append(v.til) }
        if steder.count >= 2 { ut.append(steder.joined(separator: " → ")) }
        var sett = Set<String>()
        let tog = v.oppgaver.map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.range(of: "^\\d{3,5}[A-Za-z]?$", options: .regularExpression) != nil && sett.insert($0).inserted }
        if !tog.isEmpty { ut.append("tog " + tog.joined(separator: ", ")) }
        return ut
    }

    /// Forslagene for avvikene som vises nå, med teksten som nøkkel (for JobbEksport)
    static func forslag(_ snap: TPOSnapshot, _ privat: PrivateCalendar?) -> [String: Forslag] {
        analyse(snap, privat).forslag
    }

    /// Navnet på vakta ut fra tidene (Tor 18.12.2026): Tidlig = ferdig senest kl. 19 (middag hjemme),
    /// Natt = starter kl. 20 eller senere eller før kl. 05, ellers Kveld.
    static func vaktnavn(_ start: Date, _ slutt: Date) -> String {
        let c = TPOTime.cal
        let h = c.component(.hour, from: start)
        if h >= 20 || h < 5 { return "Natt" }
        let grense = c.date(bySettingHour: 19, minute: 0, second: 0, of: start) ?? start
        return slutt <= grense.addingTimeInterval(60) ? "Tidlig" : "Kveld"
    }

    private static func analyse(_ snap: TPOSnapshot, _ privat: PrivateCalendar?) -> (avvik: [(dato: String, tekst: String)], feil: [(dato: String, tekst: String)], ok: [String], forslag: [String: Forslag]) {
        guard let p = privat else { return ([], [], [], [:]) }
        let jobbKeys = Set(p.calendars.filter { $0.name.range(of: "jobb", options: .caseInsensitive) != nil }.map(\.key))
        guard !jobbKeys.isEmpty else { return ([], [], [], [:]) }
        // Samme hendelse kan ligge flere ganger (flere kalendere): fjern like
        var seen = Set<String>()
        let iJobb = p.events.filter { jobbKeys.contains($0.calendarKey) }.filter {
            seen.insert("\($0.title)|\($0.start.timeIntervalSince1970)|\($0.end.timeIntervalSince1970)").inserted
        }
        let frikjopHendelser = iJobb.filter(erFrikjop)
        let jobb = iJobb.filter { !$0.allDay && !erFrikjop($0) }
        guard let sisteDag = p.events.map(\.start).max() else { return ([], [], [], [:]) }
        let fra = TPOFormat.today(), til = TPOTime.ymd(sisteDag)
        let lang: (PrivateCalendar.Event) -> Bool = { $0.end.timeIntervalSince($0.start) >= 12 * 3600 }
        // Alle dagsverk i TPO med tider – hendelser som overlapper et av dem, varsles under det dagsverket
        let alleDv: [(TPODagsverk, Date, Date)] = snap.mine.flatMap { d in d.dagsverk.compactMap { v in
            guard let s = TPOTime.date(v.start), let e = TPOTime.date(v.slutt) else { return nil }
            return (v, s, e)
        } }
        var ut: [(dato: String, tekst: String)] = [], feil: [(dato: String, tekst: String)] = [], ok: [String] = []
        var forslag: [String: Forslag] = [:]
        for d in snap.mine where d.dato >= fra && d.dato <= til {
            let startPaaDagen = jobb.filter { TPOTime.ymd($0.start) == d.dato }.sorted { $0.start < $1.start }
            let dv: [(TPODagsverk, Date, Date)] = d.dagsverk.compactMap { v in
                guard let s = TPOTime.date(v.start), let e = TPOTime.date(v.slutt) else { return nil }
                return (v, s, e)
            }
            let frikjopIKal = frikjopHendelser.contains { dekker($0, d.dato) }
            let dag = TPOFormat.dayLabel(d.dato)
            let txt: ([PrivateCalendar.Event]) -> String = { $0.map { "\($0.title) \(TPOTime.hm($0.start))–\(TPOTime.hm($0.end))" }.joined(separator: ", ") }
            if dv.isEmpty {
                // Hendelser som overlapper et dagsverk (f.eks. en natt som går over midnatt) varsles der
                let egne = startPaaDagen.filter { e in !alleDv.contains { e.start < $0.2 && e.end > $0.1 } }
                // Dagen etter et dagsverk over midnatt heter også «Dag med tjeneste» – det er ikke frikjøp
                let fortsettelse = alleDv.contains { TPOTime.ymd($0.1) < d.dato && TPOTime.ymd($0.2.addingTimeInterval(-1)) >= d.dato }
                let er930 = !d.fri && !fortsettelse && (d.kode.isEmpty || d.kode.hasPrefix("930"))
                    && (d.kode.hasPrefix("930") || d.type.range(of: "tjeneste", options: .caseInsensitive) != nil)
                if er930 {
                    // 930 er ikke-jobb: TPO er fasit, «Frikjøpt dag» i kalenderen trengs ikke (Tor 18.12.2026).
                    // Rødt bare når kalenderen har en vakt den dagen.
                    if egne.isEmpty {
                        ok.append(d.dato)
                    } else {
                        let t = "\(dag): frikjøp (930) i TPO, men kalenderen har \(txt(egne))"
                        feil.append((d.dato, t))
                        if egne.count == 1, let e = egne.first { forslag[t] = Forslag(kalStart: e.start, kalSlutt: e.end, slett: true, kalTittel: e.title) }
                    }
                    continue
                }
                if frikjopIKal {
                    let tpo = d.fri ? "fri" + (d.kode.isEmpty ? "" : " (\(d.kode))") : (d.kode.isEmpty ? d.type : d.kode)
                    feil.append((d.dato, "\(dag): «Frikjøpt dag» i kalenderen, men TPO sier \(tpo)"))
                    continue
                }
                if !egne.isEmpty {
                    let tpo = d.fri ? "fri" + (d.kode.isEmpty ? "" : " (\(d.kode))") : (d.kode.isEmpty ? d.type : d.kode)
                    let t = "\(dag): TPO sier \(tpo), kalenderen har \(txt(egne))"
                    ut.append((d.dato, t))
                    if egne.count == 1, let e = egne.first { forslag[t] = Forslag(kalStart: e.start, kalSlutt: e.end, slett: true, kalTittel: e.title) }
                }
                continue
            }
            if frikjopIKal {
                let ids = dv.map { "\($0.0.id) \(TPOTime.hm($0.1))–\(TPOTime.hm($0.2))" }.joined(separator: ", ")
                feil.append((d.dato, "\(dag): «Frikjøpt dag» i kalenderen, men TPO har dagsverk \(ids)"))
            }
            for (v, s, e) in dv {
                let overlapper = jobb.filter { $0.start < e && $0.end > s }
                let stemmer = overlapper.contains { lang($0) }   // delt dagsverk som én lang hendelse
                    || overlapper.contains { abs($0.start.timeIntervalSince(s)) <= slakk && abs($0.end.timeIntervalSince(e)) <= slakk }
                if stemmer { continue }
                if overlapper.isEmpty {
                    ut.append((d.dato, "\(dag): ny tjeneste i TPO – dagsverk \(v.id) \(TPOTime.hm(s))–\(TPOTime.hm(e)) (ikke i kalenderen)"))
                } else {
                    let t = "\(dag): dagsverk \(v.id) er \(TPOTime.hm(s))–\(TPOTime.hm(e)) i TPO, kalenderen har \(txt(overlapper))"
                    ut.append((d.dato, t))
                    if overlapper.count == 1, let k = overlapper.first {
                        forslag[t] = Forslag(kalStart: k.start, kalSlutt: k.end, nyStart: s, nySlutt: e, navn: vaktnavn(s, e), slett: false,
                                             kalTittel: k.title, innhold: innhold(v))
                    }
                }
            }
        }
        return (ut, feil, ok, forslag)
    }
}


/// Én vakt endret i TPO: før og nå, innholdet i det nye dagsverket, Godta og Avvis – som i Almanakk (Tor 20.12.2026)
struct TPOEndringRad: View {
    let tekst: String
    let forslag: TPOAvvik.Forslag
    var rod = false
    let godta: () -> Void
    let avvis: () -> Void
    @Environment(\.dynamicTypeSize) private var skrift

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(TPOEndringRad.dag(tekst), systemImage: rod ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.orange)
            if skrift.isAccessibilitySize {
                // Stor skrift: rutenettet fikk for lav rad, så linjene og knappene la seg oppå hverandre (25.12.2026)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Før: \(foer)").strikethrough().foregroundStyle(.secondary)
                    Text("Nå: \(naa)").fontWeight(.semibold)
                    ForEach(Array(forslag.innhold.enumerated()), id: \.offset) { _, l in Text(l).fontWeight(.semibold) }
                }
                .font(.subheadline.monospacedDigit())
                .fixedSize(horizontal: false, vertical: true)
            } else {
                rutenett
            }
            HStack(spacing: 8) {
                // KnappEtikett, ikke Label: Label i en knapp med ramme ble en høy pille uten tekst når raden var trang
                Button(action: godta) {
                    KnappEtikett(tekst: forslag.slett ? "Slett vakta" : "Godta", symbol: forslag.slett ? "trash" : "checkmark", hoyde: 44, fyll: true)
                }
                .buttonStyle(.borderedProminent).tint(forslag.slett ? .red : .green)
                Button(action: avvis) {
                    KnappEtikett(tekst: "Avvis", symbol: "xmark", hoyde: 44, fyll: true)
                }
                .buttonStyle(.bordered)
            }
            .buttonBorderShape(.roundedRectangle(radius: 10))
            .padding(.top, 2)
        }
        .padding(.vertical, 4)
    }

    private var foer: String { "\(forslag.kalTittel) \(TPOTime.hm(forslag.kalStart))–\(TPOTime.hm(forslag.kalSlutt))" }

    private var rutenett: some View {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 3) {
            GridRow {
                Text("Før").foregroundStyle(.secondary)
                Text(foer)
                    .strikethrough().foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            GridRow {
                Text("Nå").foregroundStyle(.secondary)
                Text(naa).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(forslag.innhold.enumerated()), id: \.offset) { _, l in
                GridRow {
                    Color.clear.frame(width: 1, height: 1)
                    Text(l).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.subheadline.monospacedDigit())
    }

    private var naa: String {
        if forslag.slett { return "Ikke på jobb i TPO" }
        guard let s = forslag.nyStart, let e = forslag.nySlutt else { return tekst }
        return "\(forslag.navn ?? "Vakt") \(TPOTime.hm(s))–\(TPOTime.hm(e))"
    }

    /// «Fre. 8. Jan.: dagsverk …» → «Fre. 8. Jan.»
    static func dag(_ tekst: String) -> String {
        tekst.range(of: ": ").map { String(tekst[..<$0.lowerBound]) } ?? tekst
    }
}

/// Godta og Avvis fra Jobb til Almanakk (Tor 20.12.2026). Jobb skriver aldri i kalenderen selv: svaret legges i den
/// delte nøkkelringen, og Almanakk gjør endringen (eller lager gjøremålet) neste gang den åpnes.
/// Samme format som JobbSvarLager i almanakk-ios/Almanakk/Services/JobbSynk.swift – endres det, endre begge.
enum JobbSvar {
    struct Svar: Codable, Hashable { var nokkel: String; var handling: String; var tid: Date }

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "no.sparhell.almanakk",
         kSecAttrAccount as String: "jobb-svar",
         kSecAttrAccessGroup as String: "58JTXHRBED.no.sparhell.almanakk.shared"]
    }

    /// Svar de siste 14 dagene. Når Almanakk har gjort jobben, forsvinner avviket av seg selv (nye tider, eller avvist-merket).
    static func les() -> [Svar] {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return [] }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        let grense = Date().addingTimeInterval(-14 * 86400)
        return ((try? d.decode([Svar].self, from: data)) ?? []).filter { $0.tid > grense }
    }

    static func legg(_ s: Svar) { skriv(les().filter { $0.nokkel != s.nokkel } + [s]) }
    static func fjern(_ s: Svar) { skriv(les().filter { $0 != s }) }
    /// «Slett alt på denne telefonen»
    static func slettAlle() { SecItemDelete(query as CFDictionary) }

    private static func skriv(_ liste: [Svar]) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        guard let data = try? enc.encode(liste) else { return }
        let update: [String: Any] = [kSecValueData as String: data,
                                     kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if SecItemUpdate(query as CFDictionary, update as CFDictionary) == errSecItemNotFound {
            var add = query
            add.merge(update) { $1 }
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}


// MARK: - Ukeslinje øverst i TPO (Tor 21.12.2026: «gjør som Brev gjør»)

/// Én ukesrad fra kalenderen med dagsverkene dine. «Uka før og etter» viser tre uker, og månedsnavnet
/// åpner hele kalenderen. Trykk på en dag åpner dagssiden.
struct TPOUkeslinje: View {
    let snap: TPOSnapshot
    @ObservedObject var store: WebStore
    var apneDag: (String) -> Void
    var apneKalender: () -> Void
    @State private var utvidet = false
    @State private var privat = PrivateCalendar.load()
    @AppStorage("kal.skjult") private var skjultRaw = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let maaned: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.timeZone = TPOTime.tz; f.dateFormat = "LLLL yyyy"; return f
    }()

    var body: some View {
        let mandag = JK.monday(Date())
        let skjult = LedigeKalender.skjult(skjultRaw)
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button { apneKalender() } label: {
                    HStack(spacing: 4) {
                        Text(Self.maaned.string(from: Date()).capitalized(with: Locale(identifier: "nb_NO"))).font(.headline)
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Åpner hele kalenderen")
                Spacer(minLength: 4)
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { utvidet.toggle() }
                } label: {
                    Label(utvidet ? "Bare denne uka" : "Uka før og etter", systemImage: utvidet ? "chevron.up" : "chevron.down")
                        .font(.subheadline)
                }
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
            }
            .padding(.horizontal, 12)
            HStack(spacing: 0) {
                ForEach(Array(["M", "T", "O", "T", "F", "L", "S"].enumerated()), id: \.offset) { _, n in
                    Text(n).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 4)
            ForEach(utvidet ? [-1, 0, 1] : [0], id: \.self) { o in
                JKWeekRow(monday: JK.add(.weekOfYear, o, mandag), displayedMonth: JK.startOfMonth(Date()), height: 64,
                          items: { LedigeKalender.items($0, snap: snap, privat: privat, skjult: skjult) },
                          onTap: { apneDag(TPOTime.ymd($0)) }, visGrense: false, visUkenr: false)
            }
        }
        .padding(.top, 4)
        .onAppear { privat = PrivateCalendar.load() }
        #if DEBUG
        .onAppear { if Skjermtest.er("tpo-uker") { utvidet = true } }
        #endif
    }
}

// MARK: - Alle på jobb (bak en knapp, Tor 21.12.2026)

/// Én rad i «På jobb» – den samme i søket i TPO-fanen og på siden «Alle på jobb» (kodegjennomgang 21.12.2026).
/// Oppgavene kuttes aldri med ellipse.
struct PaaJobbRad: View {
    let r: TPORad
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(r.navn).bold().fixedSize(horizontal: false, vertical: true)
                if r.erRamme { Text("Ramme").font(.caption2.bold()).padding(.horizontal, 5).background(Color.orange.opacity(0.25), in: Capsule()).fixedSize() }
                Spacer()
                Text("\(r.start)–\(r.slutt)").monospacedDigit().foregroundStyle(.secondary).fixedSize()
            }
            Text(r.oppgaver).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("Dv \(r.dv)").font(.caption).foregroundStyle(.secondary)
                if !r.materiell.isEmpty { Text(r.materiell).font(.caption.bold()) }
            }
        }
    }
}

struct TPOPaaJobb: View {
    let snap: TPOSnapshot
    @State var dag: String
    @State private var sok = ""

    var body: some View {
        let dager = snap.dagsliste.keys.sorted()
        let rader = snap.dagsliste[dag] ?? []
        let q = sok.trimmingCharacters(in: .whitespaces).lowercased()
        let vis = q.isEmpty ? rader : rader.filter { ($0.navn + " " + $0.dv + " " + $0.oppgaver + " " + $0.materiell).lowercased().contains(q) }
        List {
            if dager.count > 1 {
                Picker("Dag", selection: $dag) {
                    ForEach(dager, id: \.self) { Text(TPOFormat.dayLabel($0)).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            if vis.isEmpty {
                Text(q.isEmpty ? "Ingen på jobb" : "Ingen treff på «\(sok)»").foregroundStyle(.secondary)
            }
            ForEach(vis) { PaaJobbRad(r: $0) }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("På jobb – \(snap.base)")
        .navigationSubtitle(TPOFormat.dayLabel(dag))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $sok, prompt: "Søk navn, lok, tog")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
    }
}

