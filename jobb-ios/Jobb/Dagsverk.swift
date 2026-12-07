import SwiftUI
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

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        cfg.defaultWebpagePreferences.allowsContentJavaScript = false
        cfg.dataDetectorTypes = []
        let v = WKWebView(frame: .zero, configuration: cfg)
        v.isOpaque = false
        v.backgroundColor = .systemBackground
        v.navigationDelegate = context.coordinator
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

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        // Rull til oppgaven som pågår, slik skallet gjør
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.evaluateJavaScript("var c = document.querySelector('[data-cur]'); if (c) c.scrollIntoView({ block: 'center' }); true", completionHandler: nil)
        }
        // Ingen lenker fra bildet
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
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
    let dato: String
    @ObservedObject var store: WebStore
    var loggInn: () -> Void

    private var dag: TPODag? { store.tpo?.mine.first { $0.dato == dato } }
    private var iTopas: Bool { store.topasDager[dato] != nil }

    var body: some View {
        List {
            if iTopas {
                Section {
                    Button { store.visDagsverk(dato) } label: {
                        Label("Åpne i Dagsverk", systemImage: Site.dagsverk.symbol)
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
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
                ForEach(d.dagsverk) { v in
                    Section("Dagsverk \(v.id)") {
                        LabeledContent("Oppmøte", value: "\(TPOFormat.hm(v.start)) \(v.fra)")
                        LabeledContent("Ferdig", value: "\(TPOFormat.hm(v.slutt)) \(v.til)")
                        if !v.varighet.isEmpty { LabeledContent("Varighet", value: Self.varighet(v.varighet)) }
                    }
                    .monospacedDigit()
                    if !v.oppgaver.isEmpty {
                        Section("Oppgaver") {
                            ForEach(Array(v.oppgaver.enumerated()), id: \.offset) { _, o in
                                Text(o).font(.subheadline)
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
                if !store.tpoStatus.isEmpty {
                    Text(store.tpoStatus).font(.footnote).foregroundStyle(.secondary)
                }
                if store.tpoTrengerInnlogging {
                    Button("Logg inn i TPO", action: loggInn)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(Self.tittel(dato))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { store.refreshTPO(force: true) }
        // Vis kopien med en gang, og prøv å hente nytt (og logge inn) i bakgrunnen
        .onAppear { store.refreshTPO() }
    }

    static func tittel(_ ymd: String) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TPOTime.tz
        guard let d = f.date(from: ymd) else { return ymd }
        let o = DateFormatter(); o.locale = Locale(identifier: "nb_NO"); o.timeZone = TPOTime.tz; o.dateFormat = "EEEE d. MMMM"
        return o.string(from: d).capitalized(with: Locale(identifier: "nb_NO"))
    }

    /// «08:56» eller «PT8H56M» → «8 t 56 min»
    static func varighet(_ s: String) -> String {
        let tall = s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard tall.count >= 2 else { return s }
        return "\(tall[0]) t \(tall[1]) min"
    }
}
