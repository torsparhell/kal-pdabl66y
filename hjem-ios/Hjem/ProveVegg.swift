import Felles
import SwiftUI
import WebKit

// Prøveveggen (Tor 28.12.2026): en alternativ veggskjerm der ramma rundt flisene styres fra serveren.
// Flisene er de ekte (VeggInnholdAlene). Plass, form, farge, animasjon og frie lag leses fra raden «hjem.prove»
// i hjem_innstillinger. Hva iPaden viser står i «hjem.prove.valg». Vanlig vegg er ikke berørt.

struct ProveOppsett: Decodable, Equatable {
    struct Flis: Decodable, Equatable {
        var x: Double?, y: Double?, b: Double?, h: Double?
        var skjul: Bool?
        /// «rund», «trekant», «sekskant», eller egne punkter [[x, y]] fra 0 til 1
        var form: String?
        var punkter: [[Double]]?
        var radius: Double?
        var vri: Double?
        /// «sprett», «puls», «sveve» eller «vugg»
        var anim: String?
        var farger: [String]?
        /// Størrelsen på innholdet, 1 er vanlig
        var tekst: Double?
        /// Innholdet flyttet, i deler av flisa
        var flytt: [Double]?
        /// Dreier fargene i innholdet (grader), også i Gjøreliste og Almanakk
        var fargetone: Double?
        var modus: String?
        // De samme valgene som på den vanlige flisa
        var utseende: String?, sluttid: String?, stil: String?, visning: String?
        var antall: Int?, maneder: Int?
        var bareHus: Bool?
    }
    /// En fri flis: alt som kan lages i en nettside
    struct Fri: Decodable, Equatable, Identifiable {
        var id: String
        var html: String
        /// Tar plassen til denne flisa (f.eks. «beskjed»), ellers x, y, b, h
        var erstatter: String?
        var ramme: Flis?
    }
    var fliser: [String: Flis]?
    /// Legges oppå «fliser» når Tor er nær
    var naer: [String: Flis]?
    var fri: [Fri]?
    var bak: String?
    var foran: String?
}

@MainActor
final class ProveData: ObservableObject {
    static let shared = ProveData()
    private static let oppsettId = "hjem.prove", valgId = "hjem.prove.valg"
    /// Det samme valget på hver vegg (Vegger.swift)
    static let valgNøkkel = "hjem.vegg.valg"

    @Published private(set) var oppsett = ProveOppsett()
    /// «vanlig», «prove» eller «rn» (React Native): det iPaden viser
    @Published private(set) var ipad: String = UserDefaults.standard.string(forKey: "hjem.prove.ipad") ?? "vanlig"
    @Published private(set) var feil: String?

    private struct Rad<T: Decodable>: Decodable { var v: T }

    private init() {
        if let d = UserDefaults.standard.data(forKey: "hjem.prove.oppsett") { les(d) }
    }

    private func les(_ raw: Data) {
        do {
            let ny = try JSONDecoder().decode(Rad<ProveOppsett>.self, from: raw).v
            if ny != oppsett { withAnimation(.spring) { oppsett = ny } }
            UserDefaults.standard.set(raw, forKey: "hjem.prove.oppsett")
        } catch {
            Feillogg.logg("vegg.prove.lesing", "\(error)")
        }
    }

    func ta(_ id: String, _ raw: Data, tid: String? = nil) {
        if id == Self.oppsettId { les(raw) }
        if id == "hjem.prove.rn" { RNKode.shared.ta(raw) }
        if id == RNTillatt.rad { RNTillatt.shared.ta(raw) }
        RNBro.shared.ta(id, raw, tid: tid)
        if id == Self.valgId {
            Vegger.shared.ta(id, raw)
            // Den felles raden gjelder bare til veggene har hver sin
            if Vegger.shared.rnId == nil, let v = try? JSONDecoder().decode(Rad<String>.self, from: raw).v { sett(v) }
        }
    }

    private func sett(_ v: String) {
        guard v != ipad else { return }
        ipad = v
        UserDefaults.standard.set(v, forKey: "hjem.prove.ipad")
    }

    /// En annen vegg vises, eller valget på den er endret
    func byttetVegg() { if let v = Vegger.shared.vist { sett(Vegger.shared.viser(v)) } }

    func hent() async {
        guard API.shared.isLoggedIn else { return }
        do {
            let nr = RNBro.shared.endringer
            // Side for side: serveren gir høyst 1000 rader, og en rad som mangler, ville blitt tatt for slettet
            var rader: [Innstilling] = []
            while true {
                let side = try await API.shared.hent([Innstilling].self, "hjem_innstillinger", query: [
                    URLQueryItem(name: "select", value: "id,data"), URLQueryItem(name: "or", value: "(id.like.hjem.prove*,id.like.hjem.rn.valg.*,id.eq.hjem.tillatt)"),
                    URLQueryItem(name: "order", value: "id.asc"), URLQueryItem(name: "limit", value: "300"),
                ] + (rader.last.map { [URLQueryItem(name: "id", value: "gt." + $0.id)] } ?? []))
                rader += side
                if side.count < 300 { break }
            }
            // Noe ble endret her mens den hentet: svaret kan være eldre, og ny flis ville blitt meldt som slettet
            guard nr == RNBro.shared.endringer else {
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { await hent() }
                return
            }
            for r in rader { ta(r.id, r.data.raw) }
            RNBro.shared.hentet(Set(rader.map(\.id)))
        } catch {
            if !erAvbrutt(error), !(error is URLError) { Feillogg.logg("vegg.prove.henting", "\(error)") }
        }
    }

    func settIpad(_ v: String) {
        let før = ipad
        guard v != før else { return }
        ipad = v
        feil = nil
        let id = Vegger.shared.rnId.map { VeggNokkel.rad(Self.valgNøkkel, $0) } ?? Self.valgId
        Task {
            do {
                let body = try JSONSerialization.data(withJSONObject: ["id": id, "data": ["v": v], "updated_at": Dato.iso()])
                try await API.shared.rest("POST", "hjem_innstillinger", query: [URLQueryItem(name: "on_conflict", value: "id")],
                                          body: body, prefer: "resolution=merge-duplicates,return=minimal")
                UserDefaults.standard.set(v, forKey: "hjem.prove.ipad")
                Vegger.shared.ta(id, try JSONSerialization.data(withJSONObject: ["v": v]))
            } catch {
                ipad = før
                feil = "Veggen ble ikke byttet: \(hjemFeiltekst(error)) (\(hjemFeilkode(error)))"
                Feillogg.logg("vegg.prove.valg", "\(error)")
            }
        }
    }
}

/// Velger mellom vanlig vegg og prøveveggen. iPaden følger valget på serveren; iPhone Duo kan velge for seg selv.
struct VeggValg: View {
    var innstillinger: () -> Void
    @ObservedObject private var data = ProveData.shared
    @AppStorage("hjem.prove.speil") private var speil = ""

    var body: some View {
        let egen = UIDevice.current.userInterfaceIdiom == .phone && !speil.isEmpty
        Group {
            if (egen ? speil : data.ipad) == "rn" {
                ReactVegg(innstillinger: innstillinger)
            } else if (egen ? speil : data.ipad) == "prove" {
                ProveVegg(innstillinger: innstillinger)
            } else {
                VeggView(innstillinger: innstillinger)
            }
        }
        .task { await data.hent() }
    }
}

private struct ProveVegg: View {
    var innstillinger: () -> Void
    @EnvironmentObject var store: Store
    @ObservedObject private var vegg = Vegg.shared
    @ObservedObject private var nærhet = Naerhet.shared
    @ObservedObject private var data = ProveData.shared
    @State private var full: ProveOppsett.Fri?
    private let luft: CGFloat = 10

    private struct Plass: Identifiable {
        var id: String
        var flis: VeggFlis?
        var fri: ProveOppsett.Fri?
        var ramme: ProveOppsett.Flis
        var x: Double, y: Double, b: Double, h: Double
    }

    private var plasser: [Plass] {
        let o = data.oppsett
        var endringer = o.fliser ?? [:]
        if vegg.oppsett == .nær { endringer.merge(o.naer ?? [:]) { _, ny in ny } }
        var ut: [Plass] = []
        var funnet: Set<String> = []
        // Utgangspunktet er veggen slik den er satt opp, så prøveveggen følger profil og Nær/Borte
        for f in vegg.fliser where f.type != .profil {
            let r = endringer[f.type.rawValue] ?? .init()
            funnet.insert(f.type.rawValue)
            if let fri = o.fri?.first(where: { $0.erstatter == f.type.rawValue }) {
                let e = fri.ramme ?? .init()
                ut.append(Plass(id: "fri." + fri.id, fri: fri, ramme: e, x: e.x ?? Double(f.x), y: e.y ?? Double(f.y), b: e.b ?? Double(f.b), h: e.h ?? Double(f.h)))
                continue
            }
            guard r.skjul != true else { continue }
            ut.append(plass(f, r))
        }
        // Fliser som bare finnes på prøveveggen. Elisabeth får ikke Tors, og penger bare når han er nær.
        for (navn, r) in endringer.sorted(by: { $0.key < $1.key }) where !funnet.contains(navn) && r.skjul != true {
            guard let t = FlisType(rawValue: navn), t != .profil, let x = r.x, let y = r.y, let b = r.b, let h = r.h,
                  VeggFlis(type: t, x: 0, y: 0, b: 1, h: 1).kanVises else { continue }
            ut.append(plass(VeggFlis(type: t, x: rute(x), y: rute(y), b: max(1, rute(b)), h: max(1, rute(h))), r))
        }
        for fri in o.fri ?? [] where fri.erstatter == nil {
            let e = fri.ramme ?? .init()
            ut.append(Plass(id: "fri." + fri.id, fri: fri, ramme: e, x: e.x ?? 0, y: e.y ?? 0, b: e.b ?? 1, h: e.h ?? 1))
        }
        return ut
    }

    /// Et urimelig tall fra serveren skal ikke krasje appen
    private func rute(_ v: Double) -> Int { Int(min(12, max(-12, v)).rounded()) }

    private func plass(_ grunn: VeggFlis, _ r: ProveOppsett.Flis) -> Plass {
        var f = grunn
        f.b = max(1, rute(r.b ?? Double(f.b)))
        f.h = max(1, rute(r.h ?? Double(f.h)))
        if let v = r.utseende { f.utseende = v } else if r.farger != nil { f.utseende = "livlig" }
        if let v = r.sluttid { f.sluttid = v }
        if let v = r.stil { f.stil = v }
        if let v = r.visning { f.visning = v }
        if let v = r.antall { f.antall = v }
        if let v = r.maneder { f.maneder = v }
        if let v = r.bareHus { f.bareHus = v }
        return Plass(id: f.type.rawValue, flis: f, ramme: r, x: r.x ?? Double(grunn.x), y: r.y ?? Double(grunn.y),
                     b: r.b ?? Double(grunn.b), h: r.h ?? Double(grunn.h))
    }

    var body: some View {
        VStack(spacing: 10) {
            Klokkelinje(innstillinger: innstillinger, prøve: true).padding(.horizontal, -10)
                .zIndex(1)
            if let grunn = store.frakoblet {
                Label(grunn, systemImage: "wifi.slash").font(.headline).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            GeometryReader { g in
                let cb = (g.size.width - luft * 2) / 3, ch = (g.size.height - luft * 3) / 4
                ZStack(alignment: .topLeading) {
                    ForEach(plasser) { p in
                        let b = min(9999, max(20, cb * p.b + luft * (p.b - 1))), h = min(9999, max(20, ch * p.h + luft * (p.h - 1)))
                        ramme(p, b: b, h: h)
                            .offset(x: p.x * (cb + luft), y: p.y * (ch + luft))
                    }
                }
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            }
            // Laget foran tar aldri trykk, og dekker aldri toppmenyen: innstillingene er alltid mulig å nå
            .overlay {
                if let html = data.oppsett.foran, !html.isEmpty { FriNettside(html: html).allowsHitTesting(false).padding(-10) }
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .background {
            ZStack {
                Color(.systemGroupedBackground)
                if let html = data.oppsett.bak, !html.isEmpty { FriNettside(html: html).allowsHitTesting(false) }
            }
            .ignoresSafeArea()
        }
        .dynamicTypeSize(.xxLarge ... .accessibility3)
        .modifier(VeggHenting())
        .fullScreenCover(item: $full) { fri in
            ZStack(alignment: .topTrailing) {
                Color.black.ignoresSafeArea()
                FriNettside(html: fri.html).ignoresSafeArea()
                Button { full = nil } label: { KnappEtikett(tekst: "Lukk", symbol: "xmark") }
                    .buttonStyle(.borderedProminent)
                    .padding(16)
            }
        }
        .onChange(of: nærhet.nær, initial: true) { følgNærhet() }
        .onChange(of: vegg.profil) { følgNærhet() }
        .onAppear { vegg.rediger = false }
    }

    private func følgNærhet() { vegg.oppsett = nærhet.nær && vegg.profil == "Tor" ? .nær : .borte }

    private func ramme(_ p: Plass, b: CGFloat, h: CGFloat) -> some View {
        let r = p.ramme
        let farger = r.farger?.map { Color(hex: $0) }
        let form = ProveForm(navn: r.form, punkter: r.punkter, radius: r.radius ?? 28)
        let s = min(3, max(0.3, r.tekst ?? 1))
        return ZStack {
            if let farger, !farger.isEmpty { LinearGradient(colors: farger, startPoint: .topLeading, endPoint: .bottomTrailing) }
            if let flis = p.flis {
                VeggInnholdAlene(flis: flis)
                    .environment(\.flisFarger, farger)
                    .frame(width: b / s, height: h / s, alignment: .top)
                    .scaleEffect(s)
                    .frame(width: b, height: h)
                    .hueRotation(.degrees(r.fargetone ?? 0))
                    .offset(x: (r.flytt?.first ?? 0) * b, y: (r.flytt?.dropFirst().first ?? 0) * h)
            } else if let fri = p.fri {
                FriNettside(html: fri.html).allowsHitTesting(false)
            }
        }
        .frame(width: b, height: h)
        .modifier(ProveModus(modus: r.modus))
        .clipShape(form)
        .contentShape(form)
        // Fri flis: trykk åpner den i fullskjerm
        .overlay {
            if let fri = p.fri {
                Button { full = fri } label: { Color.clear.contentShape(form) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Vis i fullskjerm")
            }
        }
        .rotationEffect(.degrees(r.vri ?? 0))
        .modifier(ProveAnimasjon(navn: r.anim))
    }
}

private struct ProveModus: ViewModifier {
    var modus: String?
    func body(content: Content) -> some View {
        switch modus {
        case "lys": content.environment(\.colorScheme, .light)
        case "mork": content.environment(\.colorScheme, .dark)
        default: content
        }
    }
}

private struct ProveForm: Shape {
    var navn: String?
    var punkter: [[Double]]?
    var radius: Double

    func path(in r: CGRect) -> Path {
        var p = punkter?.filter { $0.count == 2 } ?? []
        if p.count < 3 {
            switch navn {
            case "rund": return Path(ellipseIn: r)
            case "trekant": p = [[0.5, 0], [1, 1], [0, 1]]
            case "sekskant": p = [[0.25, 0], [0.75, 0], [1, 0.5], [0.75, 1], [0.25, 1], [0, 0.5]]
            default: return Path(roundedRect: r, cornerRadius: max(0, radius))
            }
        }
        var vei = Path()
        vei.addLines(p.map { CGPoint(x: r.minX + $0[0] * r.width, y: r.minY + $0[1] * r.height) })
        vei.closeSubpath()
        return vei
    }
}

private struct ProveAnimasjon: ViewModifier {
    var navn: String?
    @Environment(\.accessibilityReduceMotion) private var roligere

    func body(content: Content) -> some View {
        if let navn, ["sprett", "puls", "sveve", "vugg"].contains(navn), !roligere {
            content.phaseAnimator([false, true]) { flis, ute in
                flis
                    .offset(y: ute && navn == "sprett" ? -14 : ute && navn == "sveve" ? -6 : 0)
                    .scaleEffect(ute && navn == "puls" ? 1.04 : 1)
                    .rotationEffect(.degrees(navn == "vugg" ? (ute ? 2 : -2) : 0))
            } animation: { _ in
                navn == "sprett" ? .bouncy(duration: 0.6, extraBounce: 0.2) : .easeInOut(duration: navn == "sveve" ? 2.2 : 1)
            }
        } else {
            content
        }
    }
}

/// Fritt innhold som nettside: flammer, pikselkunst, spill eller video. Uten lagring, uten kobling til appen,
/// og den kan ikke bla seg bort fra det den fikk.
private struct FriNettside: UIViewRepresentable {
    var html: String

    final class Vakt: NSObject, WKNavigationDelegate {
        var sist = ""
        func webView(_ w: WKWebView, decidePolicyFor handling: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard handling.targetFrame?.isMainFrame == true else { return .allow }
            return handling.request.url?.absoluteString == "about:blank" ? .allow : .cancel
        }
        func webViewWebContentProcessDidTerminate(_ w: WKWebView) { w.loadHTMLString(sist, baseURL: nil) }
    }

    func makeCoordinator() -> Vakt { Vakt() }

    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        let w = WKWebView(frame: .zero, configuration: c)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.scrollView.backgroundColor = .clear
        w.scrollView.isScrollEnabled = false
        w.scrollView.contentInsetAdjustmentBehavior = .never
        w.navigationDelegate = context.coordinator
        return w
    }

    func updateUIView(_ w: WKWebView, context: Context) {
        let side = "<meta name='viewport' content='width=device-width,initial-scale=1'><style>html,body{margin:0;height:100%;overflow:hidden;background:transparent}</style>" + html
        guard side != context.coordinator.sist else { return }
        context.coordinator.sist = side
        w.loadHTMLString(side, baseURL: nil)
    }
}

extension EnvironmentValues {
    /// Fargene prøveveggen har gitt flisa. nil på den vanlige veggen.
    @Entry var flisFarger: [Color]? = nil
}
