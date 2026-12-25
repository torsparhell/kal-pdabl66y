import SwiftUI
import Felles
import WebKit

// MARK: - Lagret bilde av Dagsverk-siden (Tor 6.12.2026)
//
// TOPAS bruker lang tid på å laste. Skallet sender et bilde av Dagsverk-siden (ferdig HTML)
// til appen hver gang det har ferske data. Neste gang appen åpnes vises bildet med en gang,
// mens TOPAS lastes i bakgrunnen. Når skallet er klart, tar det over.
// Fila ligger bare på telefonen, er tatt ut av iCloud-sikkerhetskopien og er kryptert når
// telefonen er låst (som TPO-kopien), og slettes med «Slett alt».

enum DagsverkCache {
    private static var file: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("dagsverk-bilde.html")
    }

    static func load() -> (html: String, lagret: Date)? {
        guard let html = try? String(contentsOf: file, encoding: .utf8), !html.isEmpty else { return nil }
        let dato = (try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date) ?? Date()
        return (html, dato)
    }

    static func save(_ html: String) {
        try? Data(html.utf8).write(to: file, options: [.atomic, .completeFileProtectionUnlessOpen])
        Personvern.beskytt(file)
    }

    static func clear() { try? FileManager.default.removeItem(at: file) }

    /// Datoene TOPAS har dagsverk for (forrige, denne og neste), fra skallet.
    static var topasDager: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "topas.dager") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "topas.dager") }
    }

    /// Togene Tor selv kjører per dato (DRIVING.TRAIN i TOPAS). Andre tog i dagsverket er pass.
    /// Bare de siste 14 dagene beholdes. Slettes med «Slett alt».
    static var kjoreTog: [String: [String]] {
        get { UserDefaults.standard.dictionary(forKey: "topas.kjoretog") as? [String: [String]] ?? [:] }
        set {
            let grense = ISO8601DateFormatter.string(from: Date().addingTimeInterval(-14 * 86400), timeZone: .current, formatOptions: [.withFullDate])
            UserDefaults.standard.set(newValue.filter { $0.key >= grense }, forKey: "topas.kjoretog")
        }
    }
}

/// Bildet av Dagsverk-siden, vist over TOPAS-fanen til skallet er klart. Ingen skript fra siden kjøres.
struct DagsverkBilde: UIViewRepresentable {
    let html: String
    let lagret: Date
    /// Hentingen av nye data feilet (uten nett): linja sier det og får «Prøv igjen» (skisse 10, 12.12.2026)
    var feilet = false
    var provIgjen: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    /// Linja nederst i kopien. Skript fra siden kjøres ikke, men appen kan selv bytte teksten.
    /// Uten nett: «Lagret kopi fra … – uten nett» + «Prøv igjen», oransje når kopien er over ett døgn gammel.
    private var linjeSkript: String {
        guard feilet else {
            return "var d = document.querySelector('.oppdatert'); if (d && d.dataset.jobbOrig != null) { d.innerHTML = d.dataset.jobbOrig; d.removeAttribute('style'); } true"
        }
        let gammel = Date().timeIntervalSince(lagret) > 86400
        let tekst = "Lagret kopi fra \(TPOFormat.ago(lagret)) – uten nett".htmlEscaped
        let knapp = "<a href=\"\(Self.provIgjenSkjema)://na\" style=\"display:inline-block;min-height:44px;line-height:44px;padding:0 16px;border-radius:22px;"
            + "background:var(--warntx,#6b3d05);color:var(--warnbg,#fdf0dc);font-size:14px;font-weight:700;text-decoration:none;white-space:nowrap\">Prøv igjen</a>"
        let stil = "display:flex;flex-wrap:wrap;align-items:center;justify-content:center;gap:6px 12px;font-size:13px;"
            + (gammel ? "color:var(--late,#a84d00);font-weight:600;" : "")
        let arg = (try? JSONSerialization.data(withJSONObject: ["<span>\(tekst)</span>" + knapp, stil])).flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\",\"\"]"
        return """
            (function (h, stil) {
              var d = document.querySelector('.oppdatert');
              if (!d) {
                var m = document.querySelector('.main') || document.body; if (!m) return;
                d = document.createElement('div'); d.className = 'xs dim oppdatert'; d.dataset.jobbOrig = ''; m.appendChild(d);
              }
              if (d.dataset.jobbOrig == null) d.dataset.jobbOrig = d.innerHTML;
              d.innerHTML = h; d.setAttribute('style', stil);
            })(...\(arg)); true
            """
    }
    static let provIgjenSkjema = "jobb-kopi"

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        cfg.defaultWebpagePreferences.allowsContentJavaScript = false
        cfg.dataDetectorTypes = []
        let v = WKWebView(frame: .zero, configuration: cfg)
        v.isOpaque = false
        v.backgroundColor = .systemBackground
        v.navigationDelegate = context.coordinator
        context.coordinator.provIgjen = provIgjen
        context.coordinator.linjeSkript = linjeSkript
        v.scrollView.contentInsetAdjustmentBehavior = .automatic
        let merknad = "Lagret kopi fra \(TPOFormat.ago(lagret)) – henter nytt … "
        let body = html.replacingOccurrences(of: "<div class=\"xs dim oppdatert\">",
                                             with: "<div class=\"xs dim oppdatert\">" + merknad.htmlEscaped)
        v.loadHTMLString("""
            <!doctype html><html lang="nb"><head><meta charset="utf-8">
            <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
            </head><body style="margin:0">\(body)</body></html>
            """, baseURL: nil)
        return v
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        let c = context.coordinator
        c.provIgjen = provIgjen
        let skript = linjeSkript
        guard skript != c.linjeSkript else { return }
        c.linjeSkript = skript
        if c.lastet { uiView.evaluateJavaScript(skript, completionHandler: nil) }
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        var provIgjen: () -> Void = {}
        var linjeSkript = ""
        var lastet = false
        // Rull til oppgaven som pågår, slik skallet gjør
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            lastet = true
            webView.evaluateJavaScript("var c = document.querySelector('[data-cur]'); if (c) c.scrollIntoView({ block: 'center' }); true", completionHandler: nil)
            if !linjeSkript.isEmpty { webView.evaluateJavaScript(linjeSkript, completionHandler: nil) }
        }
        // Ingen lenker fra bildet – bare «Prøv igjen» i linja om lagret kopi
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if action.request.url?.scheme == DagsverkBilde.provIgjenSkjema {
                decisionHandler(.cancel)
                provIgjen()
                return
            }
            decisionHandler(action.navigationType == .other ? .allow : .cancel)
        }
    }
}

private extension String {
    var htmlEscaped: String {
        replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }
}

// MARK: - Ett dagsverk fra TPO (Tor 6.12.2026)
//
// Trykk på en dag i TPO (eller «Se i Jobb» i Almanakk) for å se dagsverket. Er dagen snart,
// finnes den også i TOPAS – da er «Åpne i Dagsverk» øverst. Ellers vises detaljene fra TPO.
// Er du ikke innlogget i TPO, vises den lagrede kopien mens appen prøver å logge inn og hente nytt.

struct TPODagDetalj: View {
    @ObservedObject var store: WebStore
    /// Kalenderknapp i søylen – ikke når siden er åpnet fra kalenderen selv
    var visKalender = true
    var loggInn: () -> Void
    /// Dagen som vises – pilene ▲▼ i søylen blar én dag om gangen (Tor 21.12.2026, skisse B)
    @State private var dato: String
    @State private var privat = PrivateCalendar.load()
    @State private var visKal = false

    init(dato: String, store: WebStore, visKalender: Bool = true, loggInn: @escaping () -> Void) {
        _dato = State(initialValue: dato)
        self.store = store
        self.visKalender = visKalender
        self.loggInn = loggInn
    }

    private var dag: TPODag? { store.tpo?.mine.first { $0.dato == dato } }
    private var alleDager: [String] { (store.tpo?.mine.map(\.dato) ?? []).sorted() }
    private var forrige: String? { alleDager.last { $0 < dato } }
    private var neste: String? { alleDager.first { $0 > dato } }
    private var ledige: [TPODagsverk] { store.tpo?.ledige.filter { $0.start.hasPrefix(dato) } ?? [] }
    private var private_: [PrivateCalendar.Event] {
        let alle = (privat?.visibleEvents ?? []).filter { TPOTime.ymd($0.start) == dato || ($0.allDay && TPOTime.ymd($0.start) <= dato && TPOTime.ymd($0.end.addingTimeInterval(-1)) >= dato) }
        // Samme avtale i to kalendere vises én gang (Tor 21.12.2026: «Fredrikstad» sto to ganger)
        var sett = Set<String>()
        return alle.filter { sett.insert("\($0.title)|\($0.start.timeIntervalSince1970)|\($0.end.timeIntervalSince1970)").inserted }
    }
    private var iTopas: Bool { store.topasDager[dato] != nil }

    var body: some View {
        List {
            // Dato med ‹ › vannrett øverst, som i TPO (Tor 21.12.2026: «ikke vertikale knapper»)
            Section {
                HStack(spacing: 10) {
                    Button { if let f = forrige { withAnimation { dato = f } } } label: {
                        Image(systemName: "chevron.left").font(.body.bold()).frame(width: 44, height: 40)
                    }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
                    .disabled(forrige == nil)
                    .accessibilityLabel("Forrige dag")
                    Text(TPOFormat.dayLabel(dato)).font(.headline).frame(maxWidth: .infinity)
                    Button { if let n = neste { withAnimation { dato = n } } } label: {
                        Image(systemName: "chevron.right").font(.body.bold()).frame(width: 44, height: 40)
                    }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
                    .disabled(neste == nil)
                    .accessibilityLabel("Neste dag")
                    if visKalender, store.tpo != nil {
                        Button { visKal = true } label: {
                            Image(systemName: "calendar").font(.body.bold()).frame(width: 44, height: 40)
                        }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule)
                        .accessibilityLabel("Kalender")
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            if iTopas {
                Section {
                    Button { store.visDagsverk(dato) } label: {
                        KnappEtikett(tekst: "Åpne i Dagsverk", symbol: Site.dagsverk.symbol, hoyde: 44, fyll: true)
                            .font(.headline)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle(radius: 14))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } footer: {
                    Text("Dagsverket ligger i TOPAS, med tog, sanntid, lok og vognopptak.")
                }
            }

            if let d = dag {
                if d.dagsverk.isEmpty {
                    Section {
                        Label(d.fri ? "Fri" + (d.kode.isEmpty ? "" : " (\(d.kode))") : (d.kode.isEmpty ? d.type : d.kode),
                              systemImage: d.fri ? "moon.zzz" : "calendar")
                        if !d.fri {
                            Text("TPO har ikke lagt inn noe dagsverk for denne dagen ennå.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                // Som i TPO: farget topp med nummeret, tider og strekning stort, så én tett rad per oppgave (Tor 21.12.2026)
                ForEach(d.dagsverk) { v in
                    Section {
                        TPODagsverkKort(v: v)
                            .listRowInsets(EdgeInsets())
                        ForEach(Array(Self.rader(v).enumerated()), id: \.offset) { _, r in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(r.tid).font(.subheadline.bold()).monospacedDigit()
                                    if !r.strekning.isEmpty { Text(r.strekning).font(.subheadline.bold()).foregroundStyle(.secondary) }
                                }
                                .fixedSize()
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(r.tekst).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                                    if !r.type.isEmpty { Text(r.type).font(.caption).foregroundStyle(.secondary) }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                // Det som før sto i kalenderens dag-ark: private avtaler og ledige tjenester (én dagsside, skisse B)
                if !private_.isEmpty {
                    Section("Private avtaler") {
                        ForEach(private_) { e in
                            HStack {
                                Circle().fill(privat?.color(e.calendarKey) ?? .gray).frame(width: 8, height: 8)
                                Text(e.title)
                                Spacer()
                                Text(e.allDay ? "hele dagen" : "\(TPOTime.hm(e.start))–\(TPOTime.hm(e.end))").foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
                }
                if let s = store.tpo, !ledige.isEmpty {
                    Section("Ledige tjenester") {
                        ForEach(ledige) { v in
                            let r = LedigeKalender.vurder(v, snap: s, privat: privat)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text("Dv \(v.id)").bold()
                                    Spacer()
                                    Text("\(v.fra) \(TPOFormat.hm(v.start))–\(v.til) \(TPOFormat.hm(v.slutt))").monospacedDigit()
                                }
                                if !v.oppgaver.isEmpty { Text(v.oppgaver.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary) }
                                Label(r.tekst, systemImage: r.nivaa == .passer ? "checkmark.circle.fill" : r.nivaa == .krasj ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                                    .font(.footnote.bold())
                                    .foregroundStyle(r.nivaa == .passer ? Color.green : Color.orange)
                            }
                        }
                    }
                }
            } else if store.tpo != nil {
                Section { Text("TPO har ingenting for denne dagen.").foregroundStyle(.secondary) }
            } else {
                Section { Text("Ingen data fra TPO ennå.").foregroundStyle(.secondary) }
            }

            Section {
                if let s = store.tpo {
                    Label("Fra TPO, hentet \(TPOFormat.ago(s.hentetDato))", systemImage: "clock.arrow.circlepath")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                // «Lagret fra TPO …» sier det samme som linja over (Tor 21.12.2026)
                if !store.tpoStatus.isEmpty, !store.tpoStatus.hasPrefix("Lagret fra TPO") {
                    Text(store.tpoStatus).font(.footnote).foregroundStyle(.secondary)
                }
                if store.tpoTrengerInnlogging {
                    Button("Logg inn i TPO", action: loggInn)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationDestination(isPresented: $visKal) { if let s = store.tpo { LedigeKalender(snap: s, store: store) } }
        .navigationTitle(Self.tittel(dato))
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: dato)
        .onAppear { privat = PrivateCalendar.load() }
        .refreshable { store.refreshTPO(force: true) }
        // Vis kopien med en gang, og prøv å hente nytt (og logge inn) i bakgrunnen
        .onAppear { store.refreshTPO() }
    }

    struct Rad { var tid: String; var strekning: String; var tekst: String; var type: String }

    /// Oppgavene med tid og strekning når TPO har gitt dem, ellers bare teksten
    static func rader(_ v: TPODagsverk) -> [Rad] {
        guard let t = v.oppgaveTider, !t.isEmpty else { return v.oppgaver.map { Rad(tid: "", strekning: "", tekst: $0, type: "") } }
        var fra = v.fra
        return t.map { o in
            let r = Rad(tid: "\(TPOFormat.hm(o.start))–\(TPOFormat.hm(o.slutt))",
                        strekning: o.til.isEmpty || o.til == fra ? fra : "\(fra)–\(o.til)",
                        tekst: o.tekst, type: o.type == o.tekst ? "" : o.type)
            if !o.til.isEmpty { fra = o.til }
            return r
        }
    }

    static func tittel(_ ymd: String) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TPOTime.tz
        guard let d = f.date(from: ymd) else { return ymd }
        let o = DateFormatter(); o.locale = Locale(identifier: "nb_NO"); o.timeZone = TPOTime.tz; o.dateFormat = "EEEE d. MMMM"
        let t = o.string(from: d)   // «Fredag 25. desember» – måneden med liten bokstav
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    /// «08:56» eller «PT8H56M» → «8 t 56 min»
    static func varighet(_ s: String) -> String {
        let tall = s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard tall.count >= 2 else { return s }
        return "\(tall[0]) t \(tall[1]) min"
    }
}

/// Toppen av et dagsverk, som i TPO: farget linje med nummeret, tidene og strekningen stort, varighet og vaktnavn
struct TPODagsverkKort: View {
    let v: TPODagsverk
    static let farge = Color(red: 0.0, green: 0.45, blue: 0.70)

    var body: some View {
        let s = TPOTime.date(v.start), e = TPOTime.date(v.slutt)
        VStack(alignment: .leading, spacing: 0) {
            Label("Dagsverk \(v.id)", systemImage: "briefcase.fill")
                .font(.headline)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Self.farge)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(TPOFormat.hm(v.start))–\(TPOFormat.hm(v.slutt))").font(.title2.bold()).monospacedDigit()
                    if !v.varighet.isEmpty { Text(TPODagDetalj.varighet(v.varighet)).font(.subheadline).foregroundStyle(.secondary) }
                    Spacer(minLength: 4)
                    if let s, let e {
                        Text(TPOAvvik.vaktnavn(s, e)).font(.caption.bold())
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Color(.systemGray5), in: Capsule())
                    }
                }
                Text("\(v.fra)–\(v.til)").font(.title3.bold())
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
    }
}

