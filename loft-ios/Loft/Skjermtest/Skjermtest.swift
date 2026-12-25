import SwiftUI
import UIKit

/// Bare i grenen skjermbilder/loft-ios (aldri main): viser de ekte skjermene med OPPDIKTEDE data, uten innlogging og nett.
/// Startes med -skjermbilde <navn>. Endelsen -s2 ruller én skjermhøyde, -bunn ruller helt ned.
@MainActor
enum Skjermtest {
    /// indre-<navn>: samme skjerm tegnet i et vindu på størrelse med den indre skjermen (669 x 951, bred størrelsesklasse),
    /// fordi simctl ikke kan brette ut Duo. Omtrentlig: søylen og bretten er ikke med.
    nonisolated static let indre = rått?.hasPrefix("indre-") ?? false
    nonisolated static let navn: String? = rått.map { $0.hasPrefix("indre-") ? String($0.dropFirst(6)) : $0 }
    nonisolated static let rått: String? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-skjermbilde"), a.indices.contains(i + 1) else { return nil }
        return a[i + 1]
    }()
    nonisolated static let paa = navn != nil
    nonisolated static let meg = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    nonisolated static let v1 = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    nonisolated static let v2 = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
    nonisolated static let v3 = UUID(uuidString: "00000000-0000-0000-0000-000000000004")!
    nonisolated static let v4 = UUID(uuidString: "00000000-0000-0000-0000-000000000005")!

    nonisolated static var grunn: String {
        var n = navn ?? ""
        for e in ["-s2", "-bunn"] where n.hasSuffix(e) { n = String(n.dropLast(e.count)) }
        return n
    }
    nonisolated static var fane: String {
        for f in ["fremgang", "senter", "venner"] where grunn.hasPrefix(f) { return f }
        return "idag"
    }

    static func ov(_ navn: String, _ muskler: [String], _ kg: Double, _ reps: Int, sett: Int = 4, ferdige: Int = 0, start: Date = Date(),
                   gruppe: String? = nil, tips: String? = nil, notat: String? = nil, rekord: Bool = false) -> Ovelse {
        let s = (0..<sett).map { i in
            Sett(kg: kg, reps: reps, ferdig: i < ferdige, tid: i < ferdige ? start.addingTimeInterval(Double(i) * 150) : nil,
                 rekord: rekord && i == ferdige - 1, type: i == 0 && sett > 3 ? "oppvarming" : nil, rpe: i == ferdige - 1 ? 8.5 : nil)
        }
        return Ovelse(navn: navn, utstyr: nil, muskler: muskler, mal: Mal(sett: sett, reps: reps, kg: kg, hvileSek: 120), sett: s,
                      tips: tips, gruppe: gruppe, notat: notat)
    }

    static func ferdigOkt(_ dager: Double, _ navn: String, _ ovelser: (Date) -> [Ovelse], oppsummering: String? = nil) -> Okt {
        let start = Date().addingTimeInterval(-dager * 86400)
        var o = Okt(start: start, slutt: start.addingTimeInterval(52 * 60), navn: navn, ovelser: ovelser(start))
        o.oppsummering = oppsummering
        o.folelse = "Bra"
        return o
    }

    static func aktivOkt(supersett: Bool = false, kort: Bool = false) -> Okt {
        let start = Date().addingTimeInterval(-31 * 60)
        if kort {
            return Okt(start: start, navn: "Push", ovelser: [ov("Benkpress", ["bryst"], 80, 8, ferdige: 2, start: start), ov("Sidehev", ["skuldre"], 10, 12)])
        }
        var o = Okt(start: start, navn: "Overkropp med ekstra skuldre og rygg", ovelser: [
            ov("Benkpress", ["bryst", "triceps"], 82.5, 8, ferdige: supersett ? 4 : 1, start: start,
               tips: "Hold skulderbladene samlet og senk stanga rolig til midt på brystet.", notat: "Stativ på hull 14, smalt grep"),
            ov("Skrå benkpress med manualer", ["bryst", "skuldre"], 32.5, 10, ferdige: supersett ? 1 : 0, start: start, gruppe: supersett ? "A" : nil,
               tips: "Benken på 30 grader. Albuene litt inn mot kroppen."),
            ov("Nedtrekk med bredt grep", ["rygg", "biceps"], 65, 12, gruppe: supersett ? "A" : nil),
            ov("Sittende skulderpress i maskin", ["skuldre", "triceps"], 112.5, 10),
            ov("Bulgarsk utfall", ["lår", "sete"], 22.5, 12),
            ov("Planke", ["mage"], 0, 45, sett: 3),
        ])
        o.aktiv = supersett ? 1 : 0
        o.endringer = [Endring(tekst: "Benkpress: 82,5 kg"), Endring(tekst: "La til Planke")]
        return o
    }

    static func fyll(_ l: Lager) {
        let n = navn ?? ""
        let tom = n.contains("-tom")
        l.innlogget = !n.hasPrefix("innlogging")
        l.aktiv = nil; l.visOkt = false; l.visFerdig = false; l.feil = nil; l.angre = nil
        l.okter = []; l.utstyr = []; l.profil = Profil(); l.deling = []; l.delte = []; l.navn = [:]
        UserDefaults.standard.set("test@example.com", forKey: "epost")
        for k in ["ferdig.okt", "ferdig.sagt", "ferdig.folelse"] { UserDefaults.standard.removeObject(forKey: k) }
        // Etterkontroll: rulleposisjonen slettes mellom bildene, bortsett fra «-husk» som skal vise at den huskes
        if !n.hasSuffix("-husk") { for f in ["idag", "fremgang", "senter", "venner"] { UserDefaults.standard.removeObject(forKey: "rullet." + f) } }
        if !tom || n.hasPrefix("okt") {
            l.profil.senter = "Testsenteret Sentrum Vest"
            l.profil.pt = "Dag 1: knebøy 4 x 6, benkpress 4 x 8, sittende roing 3 x 10.\nDag 2: markløft 3 x 5, skulderpress 3 x 8, nedtrekk 3 x 10.\nHvil to minutter mellom tunge sett."
            let ukedag = Calendar.current.component(.weekday, from: Date())
            for t in 6...21 { l.profil.travelhet["\(ukedag)-\(t)"] = [[0, 1, 2][t % 3], t > 15 ? 2 : 0] }
            var liste: [Okt] = []
            for u in 0..<9 {
                let d = Double(u) * 7
                let v = 82.5 - Double(u) * 2.5
                liste.append(ferdigOkt(d + 1, "Overkropp med ekstra skuldre", { s in [
                    ov("Benkpress", ["bryst", "triceps", "skuldre"], v, 8, ferdige: 4, start: s, notat: "Stativ på hull 14, smalt grep", rekord: u < 2),
                    ov("Skrå benkpress med manualer", ["bryst", "skuldre"], 30, 10, ferdige: 4, start: s),
                    ov("Sittende skulderpress i maskin", ["skuldre", "triceps"], 112.5, 10, ferdige: 4, start: s, rekord: u == 0)] },
                    oppsummering: "Sterk økt. Benkpressen gikk opp 2,5 kg fra sist, og hvilen var jevn hele veien."))
                liste.append(ferdigOkt(d + 4, "Bein", { s in [
                    ov("Knebøy", ["lår", "sete"], v + 20, 6, ferdige: 4, start: s),
                    ov("Bulgarsk utfall", ["lår", "sete"], 22.5, 12, ferdige: 3, start: s),
                    ov("Planke", ["mage"], 0, 45, sett: 3, ferdige: 3, start: s)] }))
            }
            l.okter = liste.sorted { $0.start > $1.start }
            l.profil.rutiner = [
                Rutine(navn: "Overkropp med ekstra skuldre", ovelser: liste[0].ovelser),
                Rutine(navn: "Bein", ovelser: liste[1].ovelser),
            ]
            l.utstyr = [
                Utstyr(senter: "Test", navn: "Kabelmaskin med dobbelt trekk", merke: "Testmerke", type: "kabel",
                       ovelser: ["Nedtrekk med bredt grep", "Triceps pushdown", "Face pulls", "Stående kabelflyes nedenfra", "Bicepscurl"],
                       bruk: "Flytt tappen til hullet i skulderhøyde. Velg vekt med pinnen."),
                Utstyr(senter: "Test", navn: "Benk", type: "benk", ovelser: ["Benkpress", "Skrå benkpress med manualer"]),
                Utstyr(senter: "Test", navn: "Tredemølle", type: "kondisjon", ovelser: []),
                Utstyr(senter: "Test", navn: "Beinpress 45 grader", type: "maskin", ovelser: ["Beinpress", "Leggpress i beinpressen"]),
            ]
            l.navn = [meg: "Ola", v1: "Kari", v2: "Alexander-Benjamin Testesen", v3: "Per", v4: "Anne-Margrethe Eksempelsen"]
            l.deling = [
                .init(id: UUID(), deler: meg, ser: v2, status: "forespurt"), .init(id: UUID(), deler: meg, ser: v3, status: "forespurt"),
                .init(id: UUID(), deler: meg, ser: v1, status: "godtatt"), .init(id: UUID(), deler: v1, ser: meg, status: "godtatt"),
                .init(id: UUID(), deler: meg, ser: v4, status: "godtatt"),
            ]
            func delt(_ e: UUID, _ t: Double, _ navn: String, _ kg: Double, _ r: Int) -> DeltOkt {
                DeltOkt(id: UUID(), eier: e, app: "loft-tor", tid: Date().addingTimeInterval(-t * 3600),
                        sammendrag: .init(navn: navn, minutter: 52, kg: kg, sett: 14, rekorder: r))
            }
            l.delte = [delt(v1, 3, "Bein", 8420, 2), delt(meg, 25, "Overkropp med ekstra skuldre", 9875, 1), delt(v4, 50, "Helkropp for nybegynnere", 3150, 0)]
            l.mineKudos = [l.delte[0].id]
            Helse.delt.bilde = Helse.Bilde(sovnTimer: 6.7, hrv: 40, hrvSnitt: 50, hvilepuls: 58, hvilepulsSnitt: 54, vekt: 80, vekt30: 81)
        }
        if n.hasPrefix("idag-pagar") || n.hasPrefix("okt") && !n.hasPrefix("oktdetalj") || ["velger", "usikker", "heleokta"].contains(where: { n.hasPrefix($0) }) {
            l.aktiv = aktivOkt(supersett: n.contains("supersett"), kort: n.contains("kort"))
            Coach.delt.lager = l
            Coach.delt.tilstand = .lytter
            Coach.delt.sisteSvar = n.contains("kort") ? nil : "Bra sett. Ta to minutter, og hold samme vekt på neste."
        }
        if n.hasPrefix("okt-tom") { l.aktiv?.ovelser = [] }
        if n.hasPrefix("okt-hvile") { l.hvileSlutt = Date().addingTimeInterval(95) }
        if n.hasPrefix("okt-rekord") { l.nyRekord = "Benkpress 82,5 × 10" }
        if n.hasPrefix("okt-supersett") { Spotify.delt.tilkoblet = true; Spotify.delt.sang = "En ganske lang oppdiktet sangtittel – Testbandet"; Spotify.delt.spiller = true }
        if n.hasPrefix("ferdig") {
            var o = aktivOkt()
            o.ovelser = [ov("Benkpress", ["bryst"], 82.5, 8, ferdige: 4, start: o.start, rekord: true),
                         ov("Skrå benkpress med manualer", ["bryst"], 32.5, 10, ferdige: 4, start: o.start.addingTimeInterval(700)),
                         ov("Nedtrekk med bredt grep", ["rygg"], 65, 12, ferdige: 4, start: o.start.addingTimeInterval(1400))]
            o.slutt = Date()
            if n.contains("venter") { l.oppsummeres = [o.id] } else {
                o.oppsummering = "Sterk økt med ny rekord i benkpress. Du holdt vekta gjennom alle settene, og hvilen var jevn. Neste gang prøver vi 85 kg på de to første settene."
            }
            l.aktiv = o
        }
        if n.hasPrefix("idag-entall") {
            l.okter.insert(ferdigOkt(0.5, "Kort runde", { s in [ov("Benkpress", ["bryst"], 85, 5, sett: 3, ferdige: 3, start: s, rekord: true)] }), at: 0)
        }
        if n.hasPrefix("okt-hvile-av") { Coach.delt.tilstand = .av; Coach.delt.sisteSvar = nil }
        if n.hasPrefix("idag-feil") {
            l.feil = .init(tjeneste: "Coachen (loft-coach)", kode: 503, tekst: "Tjenesten er opptatt akkurat nå.", prov: {})
        }
        if n.hasPrefix("idag-angre") { l.angre = .init(tekst: "«Overkropp med ekstra skuldre» er slettet", handling: {}) }
    }

    static func tegnIndre(_ lager: Lager) async {
        guard indre, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let ut = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("app.jpg")
        try? FileManager.default.removeItem(at: ut)
        let vindu = UIWindow(windowScene: scene)
        vindu.frame = CGRect(x: 0, y: 0, width: 669, height: 951)
        vindu.traitOverrides.horizontalSizeClass = .regular
        vindu.traitOverrides.verticalSizeClass = .regular
        vindu.rootViewController = UIHostingController(rootView: SkjermtestVisning(tegnes: true).environmentObject(lager).environmentObject(Coach.delt)
            .tint(Farge.handling).preferredColorScheme(.dark))
        vindu.isHidden = false
        try? await Task.sleep(for: .seconds(3))
        let bilde = UIGraphicsImageRenderer(bounds: vindu.bounds).image { _ in vindu.drawHierarchy(in: vindu.bounds, afterScreenUpdates: true) }
        try? bilde.jpegData(compressionQuality: 0.85)?.write(to: ut, options: .atomic)
    }

    /// Ruller den største rullevisningen i det øverste vinduet.
    static func rull() {
        guard let n = navn, n.hasSuffix("-s2") || n.hasSuffix("-bunn") else { return }
        guard var vc = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return }
        while let p = vc.presentedViewController { vc = p }
        var beste: UIScrollView?
        func let_(_ v: UIView) {
            if let s = v as? UIScrollView, s.window != nil, s.contentSize.height > s.bounds.height,
               s.bounds.height * s.bounds.width > (beste.map { $0.bounds.height * $0.bounds.width } ?? 0) { beste = s }
            v.subviews.forEach(let_)
        }
        let_(vc.view)
        guard let s = beste else { return }
        for _ in 0..<(n.hasSuffix("-bunn") ? 3 : 1) {
            let maks = max(-s.adjustedContentInset.top, s.contentSize.height - s.bounds.height + s.adjustedContentInset.bottom)
            let y = n.hasSuffix("-bunn") ? maks : min(maks, -s.adjustedContentInset.top + s.bounds.height * 0.75)
            s.setContentOffset(CGPoint(x: 0, y: y), animated: false)
            s.layoutIfNeeded()
        }
    }
}

struct SkjermtestVisning: View {
    @EnvironmentObject var lager: Lager
    var tegnes = false
    @State private var ark = false

    var body: some View {
        innhold
            .task {
                try? await Task.sleep(for: .milliseconds(500))
                if Skjermtest.indre, !tegnes { await Skjermtest.tegnIndre(lager); return }
                ark = true
                for _ in 0..<3 {
                    try? await Task.sleep(for: .milliseconds(700))
                    Skjermtest.rull()
                }
            }
    }

    @ViewBuilder private var innhold: some View {
        switch Skjermtest.grunn {
        case "innlogging": Innlogging()
        case "innlogging-feil": Innlogging(feil: "Kontoen svarer ikke (feil 503). Prøv igjen om litt.")
        case "dagsform": Hovedvisning().sheet(isPresented: $ark) { DagsformArk().environmentObject(lager) }
        case "innstillinger": Hovedvisning().sheet(isPresented: $ark) { Innstillinger().environmentObject(lager) }
        case "utstyr": Hovedvisning().sheet(isPresented: $ark) { UtstyrSide(utstyr: lager.utstyr[0]).environmentObject(lager) }
        case "utstyr-ny": Hovedvisning().sheet(isPresented: $ark) {
            UtstyrSide(utstyr: Utstyr(senter: "Test", navn: "", type: "maskin", ovelser: []), ny: true).environmentObject(lager)
        }
        case "oktdetalj": NavigationStack { OktDetalj(okt: lager.okter[0]) }
        case "ovelse": NavigationStack { OvelseFremgang(navn: "Skrå benkpress med manualer") }
        case "venneliste", "venneliste-tom": NavigationStack { VenneListe() }
        case "velger": OktSkjerm().sheet(isPresented: $ark) { OvelseVelger(modus: .leggTil).environmentObject(lager) }
        case "velger-bytt": OktSkjerm().sheet(isPresented: $ark) { OvelseVelger(modus: .bytt).environmentObject(lager) }
        case "usikker": OktSkjerm().sheet(isPresented: $ark) { UsikkerArk().environmentObject(lager).environmentObject(Coach.delt) }
        case "heleokta": OktSkjerm().sheet(isPresented: $ark) { HeleOkta().environmentObject(lager) }
        case "ferdig", "ferdig-venter": OktSkjerm().sheet(isPresented: $ark) { FerdigSkjerm().environmentObject(lager) }
        case "laaseskjerm": laaseskjerm
        case let n where n.hasPrefix("okt"): OktSkjerm().meldinger()
        default: Hovedvisning()
        }
    }

    private var laaseskjerm: some View {
        VStack(spacing: 24) {
            ForEach(0..<3, id: \.self) { i in
                Laaseskjerm(s: OktAktivitet.ContentState(
                    ovelse: i == 1 ? "Sittende skulderpress i maskin" : "Benkpress", sett: 2, av: 4, kg: 112.5, reps: 10,
                    hvileSlutt: i == 1 ? Date().addingTimeInterval(95) : nil, puls: i == 2 ? nil : 135, coachLytter: i != 2,
                    sang: i == 1 ? "En ganske lang oppdiktet sangtittel – Testbandet" : nil))
                    .background(Color(red: 0.1, green: 0.1, blue: 0.13), in: RoundedRectangle(cornerRadius: 22))
                    .padding(.horizontal, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black)
    }
}
