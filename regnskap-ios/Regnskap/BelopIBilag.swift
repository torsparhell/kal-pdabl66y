import SwiftUI
import PDFKit
import Vision
#if canImport(UIKit)
import UIKit
#endif

// Beløpet i hvert vedlegg på søknaden (0.51, Tor 9.12.2026):
// «Her må jeg mye lettere kunne verifisere summen. For hver av de linjene her må du si meg hva du tror beløpet er og
// oppsummere til slutt. […] når jeg trykker på et vedlegg og det åpnes må det være en flytende checkmark og Endre-knapp
// som er festet til der du tror du har sett totalsummen og følger med når jeg zoomer inn og flytter rundt på meg.»
//
// Appen tegner hver side av vedlegget (PDF eller bilde) og leser den med Apples tekstgjenkjenning (gratis, på
// telefonen). Hvert beløp får en plass på siden. Appen gjetter hvilket som er totalen; Tor bekrefter med haken eller
// retter med Endre (trykk på et annet beløp, dra rammen eller skriv beløpet). Valget huskes på telefonen per søknad.

/// Et beløp funnet på en side. Plassen er i andeler av siden (0–1), med origo øverst til venstre.
struct BelopFunn: Codable, Hashable, Identifiable {
    var side: Int
    var x: Double, y: Double, b: Double, h: Double
    var ore: Int
    /// Resten av teksten på samme linje, f.eks. «totalt nok»
    var etikett: String
    var id: String { "\(side)-\(Int(x * 1000))-\(Int(y * 1000))-\(ore)" }
}

struct BelopLesing: Codable {
    var funn: [BelopFunn]
}

/// Det Tor har bekreftet eller rettet for ett vedlegg
struct BelopValg: Codable, Equatable {
    var ore: Int?
    var funn: BelopFunn?
    var sjekket: Bool
}

enum BelopFinner {
    // MARK: Sidene som bilder

    /// Høyst så mange sider tegnes og holdes i minnet samtidig, og høyst så mange punkter på den lengste siden.
    /// Før 8 sider à 2200 punkter (ca. 100 MB) – iOS kunne avslutte appen. 1400 punkter er rundt 170 dpi på en A4-side,
    /// nok for tekstgjenkjenningen (gjennomgang 21.12.2026).
    static let maksSider = 6
    static let maksPunkter: CGFloat = 1400

    /// Sidene i vedlegget som bilder (høyst `maksSider`). Tom liste når filen ikke er PDF eller bilde.
    static func sider(_ data: Data, type: String) async -> [PlattformBilde] {
        await Task.detached(priority: .userInitiated) { () -> [PlattformBilde] in
            if type.lowercased().contains("pdf") || data.starts(with: [0x25, 0x50, 0x44, 0x46]) {
                guard let pdf = PDFDocument(data: data) else { return [] }
                return (0..<min(pdf.pageCount, maksSider)).compactMap { i in
                    pdf.page(at: i)?.thumbnail(of: CGSize(width: maksPunkter, height: maksPunkter), for: .mediaBox)
                }
            }
            guard let bilde = PlattformBilde(data: data) else { return [] }
            return [opprett(bilde)]
        }.value
    }

    /// Bildet rett vei og høyst `maksPunkter` på den lengste siden (tekstgjenkjenningen ser bort fra retningen i bildet)
    private static func opprett(_ b: PlattformBilde) -> PlattformBilde {
        let skala = min(1, maksPunkter / max(b.size.width, b.size.height))
        let str = CGSize(width: (b.size.width * skala).rounded(), height: (b.size.height * skala).rounded())
        #if os(iOS)
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: str, format: f).image { _ in b.draw(in: CGRect(origin: .zero, size: str)) }
        #else
        // Mac: bilder har ingen egen retning utenom pikslene, så det holder å tegne i riktig størrelse
        return NSImage(size: str, flipped: false) { r in b.draw(in: r); return true }
        #endif
    }

    // MARK: Lesing

    static func les(_ sider: [PlattformBilde]) async -> BelopLesing {
        var alle: [BelopFunn] = []
        for (i, s) in sider.enumerated() {
            alle += await les(side: s, nr: i)
        }
        return BelopLesing(funn: alle)
    }

    private static func les(side: PlattformBilde, nr: Int) async -> [BelopFunn] {
        guard let cg = side.cgBilde else { return [] }
        return await Task.detached(priority: .userInitiated) { () -> [BelopFunn] in
            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .accurate
            req.recognitionLanguages = ["nb-NO", "en-US"]
            req.usesLanguageCorrection = false
            do { try VNImageRequestHandler(cgImage: cg).perform([req]) } catch { return [] }
            var ut: [BelopFunn] = []
            for obs in req.results ?? [] {
                guard let kand = obs.topCandidates(1).first else { continue }
                let s = kand.string
                for (range, ore) in belop(i: s) {
                    guard let r = (try? kand.boundingBox(for: range))?.boundingBox else { continue }
                    var etikett = s
                    etikett.removeSubrange(range)
                    etikett = etikett.lowercased().filter { !$0.isNumber }
                        .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
                    ut.append(BelopFunn(side: nr, x: Double(r.minX), y: Double(1 - r.maxY), b: Double(r.width), h: Double(r.height), ore: ore, etikett: etikett))
                }
            }
            return ut
        }.value
    }

    private static let monstre: [NSRegularExpression] = [
        // Engelsk format «2,862.00» (komma som tusenskille) – Tor 17.12.2026: Banh Mi XO 2 862 ble lest som 373,30
        #"(?<![\d,.])(\d{1,3}(?:,\d{3})+\.\d{2})(?!\d)"#,
        #"(?<![\d,.])(-?\d{1,3}(?:[ .]\d{3})+,\d{2}|-?\d+[.,]\d{2})(?!\d|\.\d)"#,
        #"(?i)(?:kr\.?|nok)\s*(\d{1,3}(?:[ .]\d{3})+|\d+)(?![\d,.]|[ .]\d{3})"#,
        #"(?i)(?<![\d,.])(\d{1,3}(?:[ .]\d{3})+|\d+)\s*(?:kr\b|nok\b|,-)"#,
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    /// Beløpene i en tekstlinje med plassen i teksten (samme mønstre som bevisene i BilagBevis)
    static func belop(i s: String) -> [(Range<String.Index>, Int)] {
        let ns = s as NSString
        var ut: [(Range<String.Index>, Int)] = []
        var brukt: [NSRange] = []
        for (nummer, re) in monstre.enumerated() {
            for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) where m.numberOfRanges > 1 {
                let nr = m.range(at: 1)
                // Mønster 0 er engelsk format (komma ut); mønster 3 og 4 er hele kroner: punktum er tusenskille der («1.500 kr» ble lest som 1,50)
                guard nr.location != NSNotFound, !brukt.contains(where: { NSIntersectionRange($0, nr).length > 0 }),
                      let r = Range(nr, in: s),
                      let v = Tolker.tall(nummer == 0 ? String(s[r]).replacingOccurrences(of: ",", with: "")
                                          : nummer == 1 ? String(s[r]) : String(s[r]).replacingOccurrences(of: ".", with: "")),
                      v != 0, abs(v) < 10_000_000 else { continue }
                brukt.append(nr)
                ut.append((r, Int((abs(v) * 100).rounded())))
            }
        }
        return ut
    }

    // MARK: Gjetning

    private static let totalord = ["totalt", "total", "sum", "å betale", "a betale", "å betale", "beløp", "belop", "betalt",
                                   "amount", "to pay", "totalbeløp", "kortbetaling", "bankaxept", "visa", "betales"]

    /// Beløpet appen tror er totalen: ord som «Totalt» og etiketter Tor har valgt før teller mest, så samme beløp som
    /// linja, så det største beløpet.
    static func gjett(_ l: BelopLesing, forventet: Int?) -> BelopFunn? {
        let laerte = laerteEtiketter()
        return l.funn.max { poeng($0, forventet, laerte) < poeng($1, forventet, laerte) }
    }

    private static func poeng(_ f: BelopFunn, _ forventet: Int?, _ laerte: [String: Int]) -> Double {
        var p = 0.0
        if !f.etikett.isEmpty, laerte[f.etikett] != nil { p += 3 }
        if totalord.contains(where: { f.etikett.contains($0) }) { p += 2 }
        if let forventet, forventet == f.ore { p += 1.5 }
        return p + Double(f.ore) / 1e10   // det største beløpet avgjør når resten er likt
    }

    // MARK: Huskes på telefonen

    private static let etikettNokkel = "belop-etiketter-v1"

    static func laerteEtiketter() -> [String: Int] {
        UserDefaults.standard.dictionary(forKey: etikettNokkel) as? [String: Int] ?? [:]
    }

    /// Tor valgte et beløp med denne teksten ved siden av (f.eks. «totalt nok») – foretrekkes neste gang
    static func laer(_ f: BelopFunn) {
        guard f.etikett.count >= 3 else { return }
        var e = laerteEtiketter()
        e[f.etikett, default: 0] += 1
        UserDefaults.standard.set(e, forKey: etikettNokkel)
    }

    private static var mappe: URL {
        let m = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("belop-i-bilag-v1", isDirectory: true)
        try? FileManager.default.createDirectory(at: m, withIntermediateDirectories: true)
        return m
    }

    static func lagret(vedlegg: Int) -> BelopLesing? { lagret(nokkel: "\(vedlegg)") }
    static func lagre(_ l: BelopLesing, vedlegg: Int) { lagre(l, nokkel: "\(vedlegg)") }

    /// Nøkkel: vedlegg-id for e-postvedlegg, «b<id>» for bilag i Fiken-innboksen (kjøpssiden, 0.59)
    static func lagret(nokkel: String) -> BelopLesing? {
        guard let d = try? Data(contentsOf: mappe.appendingPathComponent("\(nokkel).json")) else { return nil }
        return try? JSONDecoder().decode(BelopLesing.self, from: d)
    }

    static func lagre(_ l: BelopLesing, nokkel: String) {
        try? JSONEncoder().encode(l).write(to: mappe.appendingPathComponent("\(nokkel).json"))
    }

    /// Bekreftet og rettet per søknad
    static func valg(soknad: String) -> [Int: BelopValg] {
        guard let d = UserDefaults.standard.data(forKey: "soknad-sjekk-v1-" + soknad),
              let v = try? JSONDecoder().decode([String: BelopValg].self, from: d) else { return [:] }
        return Dictionary(uniqueKeysWithValues: v.compactMap { k, v in Int(k).map { ($0, v) } })
    }

    static func lagre(_ v: [Int: BelopValg], soknad: String) {
        let s = Dictionary(uniqueKeysWithValues: v.map { (String($0.key), $0.value) })
        if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: "soknad-sjekk-v1-" + soknad) }
    }
}

// MARK: - Zoom

/// Hvor mye bilaget er zoomet og flyttet, så haken og Endre kan følge beløpet
final class ZoomStatus: ObservableObject {
    @Published var skala: CGFloat = 1
    @Published var forskyvning: CGPoint = .zero
}

// Mac-utgaven av BilagZoom (NSScrollView) ligger i regnskap-mac/RegnskapMac/MacBilagZoom.swift
#if os(iOS)
/// Sidene under hverandre i en vanlig UIScrollView (zoom med to fingre, dobbelttrykk, sprett som i Bilder)
struct BilagZoom: UIViewRepresentable {
    let sider: [PlattformBilde]
    /// Området som skal vises når sidene er nye (beløpet appen tror er totalen)
    var fokus: CGRect?
    let status: ZoomStatus

    static let bredde: CGFloat = 1000
    static let mellomrom: CGFloat = 16

    /// Sidenes plass i innholdet
    static func rammer(_ sider: [PlattformBilde]) -> [CGRect] {
        var y: CGFloat = 0
        return sider.map { s in
            let h = bredde * s.size.height / max(s.size.width, 1)
            defer { y += h + mellomrom }
            return CGRect(x: 0, y: y, width: bredde, height: h)
        }
    }

    func makeUIView(context: Context) -> ZoomFlate {
        let s = ZoomFlate()
        s.delegate = context.coordinator
        s.sett(sider)
        if let fokus { s.vis(fokus) }
        return s
    }

    func updateUIView(_ s: ZoomFlate, context: Context) {
        if s.sider.count != sider.count || zip(s.sider, sider).contains(where: { $0 !== $1 }) {
            s.sett(sider)
            if let fokus { s.vis(fokus) }
        }
    }

    func makeCoordinator() -> Delegat { Delegat(status) }

    final class Delegat: NSObject, UIScrollViewDelegate {
        let status: ZoomStatus
        init(_ s: ZoomStatus) { status = s }
        func viewForZooming(in s: UIScrollView) -> UIView? { (s as? ZoomFlate)?.innhold }
        func scrollViewDidZoom(_ s: UIScrollView) { (s as? ZoomFlate)?.sentrer(); oppdater(s) }
        func scrollViewDidScroll(_ s: UIScrollView) { oppdater(s) }
        private func oppdater(_ s: UIScrollView) {
            if status.skala != s.zoomScale { status.skala = s.zoomScale }
            if status.forskyvning != s.contentOffset { status.forskyvning = s.contentOffset }
        }
    }
}

final class ZoomFlate: UIScrollView {
    let innhold = UIView()
    private(set) var sider: [PlattformBilde] = []
    private var bredde: CGFloat = 0
    private var venter: CGRect?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(innhold)
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        alwaysBounceVertical = true
        decelerationRate = .fast
        backgroundColor = .secondarySystemBackground
        let dobbel = UITapGestureRecognizer(target: self, action: #selector(dobbeltrykk(_:)))
        dobbel.numberOfTapsRequired = 2
        addGestureRecognizer(dobbel)
    }
    required init?(coder: NSCoder) { fatalError() }

    func sett(_ nye: [PlattformBilde]) {
        sider = nye
        innhold.subviews.forEach { $0.removeFromSuperview() }
        zoomScale = 1
        let rammer = BilagZoom.rammer(nye)
        for (s, r) in zip(nye, rammer) {
            let v = UIImageView(image: s)
            v.frame = r
            v.backgroundColor = .white
            innhold.addSubview(v)
        }
        let h = max((rammer.last?.maxY ?? 0), 1)
        innhold.frame = CGRect(x: 0, y: 0, width: BilagZoom.bredde, height: h)
        contentSize = innhold.frame.size
        bredde = 0
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.width != bredde else { return }
        bredde = bounds.width
        let min = bounds.width / BilagZoom.bredde
        minimumZoomScale = min
        maximumZoomScale = min * 8
        zoomScale = min
        sentrer()
        if let r = venter { venter = nil; vis(r) }
    }

    func sentrer() {
        let dy = max(0, (bounds.height - contentSize.height) / 2)
        if contentInset.top != dy { contentInset = UIEdgeInsets(top: dy, left: 0, bottom: dy, right: 0) }
    }

    /// Ruller så området står midt på skjermen (zoomer litt inn hvis siden er liten)
    func vis(_ r: CGRect) {
        guard bredde > 0 else { venter = r; return }
        let k = zoomScale
        var p = CGPoint(x: r.midX * k - bounds.width / 2, y: r.midY * k - bounds.height / 2)
        p.x = Swift.min(Swift.max(p.x, -contentInset.left), Swift.max(contentSize.width - bounds.width, 0))
        p.y = Swift.min(Swift.max(p.y, -contentInset.top), Swift.max(contentSize.height - bounds.height + contentInset.bottom, -contentInset.top))
        setContentOffset(p, animated: true)
    }

    @objc private func dobbeltrykk(_ g: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale * 1.2 {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let p = g.location(in: innhold)
            let w = bounds.width / (minimumZoomScale * 2.5)
            zoom(to: CGRect(x: p.x - w / 2, y: p.y - w / 2, width: w, height: w), animated: true)
        }
    }
}

#endif

// MARK: - Visningen

/// Ett vedlegg med rammen rundt beløpet, haken og Endre. Samme side åpnes fra Vedlegg-lista og fra kvitteringen på linja.
/// Ett bilag fra Fiken-innboksen med beløpsrammen (den grønne boksen), uansett hvor det åpnes fra.
/// Tor 17.12.2026: «to funksjoner for å se bilag hvorav bare én har grønn boks» – banklinja brukte FikenBilagVisning
/// uten rammen, Innboks brukte BelopVisning. Nå åpner alle innboksbilag denne, og et sjekket beløp lagres likt overalt.
struct InnboksBilagVisning: View {
    let dokument: Int
    let navn: String
    /// Beløpet bilaget skal ha (banklinja), i øre – brukes til å gjette riktig beløp
    var forventet: Int? = nil
    var leverandor: String? = nil
    var visLukk = true
    @State private var lesninger: [Int: BelopLesing] = [:]
    @State private var valg: [Int: BelopValg] = [:]
    /// Beløpet som står lagret på serveren (så det ikke lagres på nytt bare fordi siden åpnes)
    @State private var lagretOre: Int?
    /// Lagringen av beløpet feilet: banner øverst med «Prøv igjen» (gjennomgang 21.12.2026 – før bare logget)
    @State private var feil: String?
    @State private var ulagretOre: Int?

    var body: some View {
        BelopVisning(filer: [SoknadForslag.Fil(id: dokument, navn: navn)], indeks: 0, tittel: { _ in "Beløpet i bilaget" },
                     forventet: { _ in forventet }, lesninger: $lesninger, valg: $valg, fraFiken: true, visLukk: visLukk) { _, _ in }
            .onAppear {
                // Tor 18.12.2026: bilaget åpnet igjen med 373,30 selv om 2 862 var lagret – vis det lagrede beløpet
                guard valg[dokument] == nil, let b = BilagInfoLager.delt.sjekketBelop("innboks:\(dokument)") else { return }
                let ore = Int((abs(b) * 100).rounded())
                lagretOre = ore
                valg[dokument] = BelopValg(ore: ore, funn: nil, sjekket: true)
            }
            .onChange(of: valg[dokument]?.ore) { _, ore in
                guard let ore, valg[dokument]?.sjekket == true, ore != lagretOre else { return }
                lagretOre = ore
                BilagInfoLager.delt.settSjekket("innboks:\(dokument)", belop: Double(ore) / 100)
                Task { await lagre(ore) }
            }
            .feilBanner($feil, sted: "Lagre beløpet i bilaget", provIgjen: {
                if let ore = ulagretOre { Task { await lagre(ore) } }
            })
    }

    /// Lagrer beløpet på serveren. Feiler det, står beløpet fortsatt som sjekket på telefonen (serverens svar overstyrer
    /// det ikke) og Tor får banneret med «Prøv igjen»
    private func lagre(_ ore: Int) async {
        do {
            _ = try await Bilagsbelop.lagre(dokument: dokument, ore: ore, leverandor: leverandor)
            ulagretOre = nil
            BilagInfoLager.delt.sjekketLagret("innboks:\(dokument)")
            await BilagInfoLager.delt.hent()
        } catch {
            ulagretOre = ore
            feil = "Beløpet ble ikke lagret: \(norskFeil(error))"
        }
    }
}

/// Lagrer beløpet Tor har sjekket i et innboksbilag, så koblingen bruker det (felles for kjøpssiden og banklinja)
enum Bilagsbelop {
    /// Svarer om databasen festet bilaget på et ført kjøp med samme beløp
    static func lagre(dokument: Int, ore: Int, leverandor: String?) async throws -> Bool {
        var body: [String: Any] = ["p_document_id": dokument, "p_belop": Double(ore) / 100]
        if let leverandor { body["p_leverandor"] = leverandor }
        let d = try await API.rpc("regnskap_innboks_belop", body)
        let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
        return j?["fest_kjop_id"] is NSNumber
    }
}

struct BelopVisning: View {
    let filer: [SoknadForslag.Fil]
    @State var indeks: Int
    let tittel: (SoknadForslag.Fil) -> String
    let forventet: (SoknadForslag.Fil) -> Int?
    @Binding var lesninger: [Int: BelopLesing]
    @Binding var valg: [Int: BelopValg]
    /// Filene er bilag i Fiken-innboksen (id = document_id), ikke e-postvedlegg. Kjøpssiden (BokforView) bruker samme visning.
    var fraFiken = false
    /// Uten egen Lukk-knapp når siden rundt alt har en (forhåndsvisningen på banklinja)
    var visLukk = true
    /// Tor rettet beløpet i et vedlegg (vedlegg-id, øre) – retter linja som hører til
    let rettet: (Int, Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var zoom = ZoomStatus()
    @State private var sider: [PlattformBilde]?
    @State private var url: URL?
    /// Fila slik den ligger på telefonen – til «Del» (også når bilaget tegnes som sider)
    @State private var delFil: URL?
    @State private var feil: String?
    @State private var endrer = false
    @State private var utkast: BelopFunn?
    @State private var tekst = ""
    @State private var dra: CGSize = .zero
    @State private var bekreftet = 0
    @State private var skrivBelop = false
    /// Hva som skjer mens vedlegget leses (vises i Venter)
    @State private var steg = ""
    @FocusState private var iFeltet: Bool

    private var fil: SoknadForslag.Fil { filer[indeks] }
    private var lesing: BelopLesing? { lesninger[fil.id] }
    private var gjettet: BelopFunn? { lesing.flatMap { BelopFinner.gjett($0, forventet: forventet(fil)) } }
    /// Rammen som vises: Tors valg, ellers beløpet han har lagret (funnet på siden), ellers gjetningen
    private var aktiv: BelopFunn? {
        if let f = valg[fil.id]?.funn { return f }
        if let ore = valg[fil.id]?.ore, let f = lesing?.funn.first(where: { $0.ore == ore }) { return f }
        return gjettet
    }
    private var aktivOre: Int? { valg[fil.id]?.ore ?? aktiv?.ore }

    var body: some View {
        innhold
            .navigationTitle(endrer ? "Endre beløp" : "\(tittel(fil)) · \(indeks + 1) av \(filer.count)")
            .navigationSubtitle(endrer ? "Trykk på et annet beløp, eller dra rammen" : "")
            .tittelInline()
            .toolbar {
                if endrer {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { avbrytEndre() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Ferdig") { ferdigEndre() }.disabled(tolkBelop(tekst) == nil)
                    }
                    // Talltastaturet har ingen Retur-tast: lagreknappen står også rett over tastaturet
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Lagre beløpet") { ferdigEndre() }
                            .bold()
                            .disabled(tolkBelop(tekst) == nil)
                    }
                } else {
                    if visLukk {
                        ToolbarItem(placement: .cancellationAction) { Button("Lukk") { dismiss() } }
                    }
                    // Skisse 6 (Tor 12.12.2026): «Del» – systemets delingsark med fila
                    if let delFil {
                        ToolbarItem(placement: .soyleTopp) {
                            ShareLink(item: delFil) { Label("Del", systemImage: "square.and.arrow.up") }
                        }
                    }
                    if indeks + 1 < filer.count {
                        ToolbarItem(placement: .primaryAction) {
                            Button { ga(til: indeks + 1) } label: { Label("Neste vedlegg", systemImage: "chevron.right") }
                        }
                    }
                }
            }
            .modifier(SkrivBilagsbelop(vis: $skrivBelop, tekst: $tekst, handling: "Bruk beløpet på bilaget",
                                       lagre: { ferdigEndre() }, avbryt: { dismiss() }))
            .sensoryFeedback(.success, trigger: bekreftet)
            .task(id: fil.id) { await last() }
    }

    @ViewBuilder
    private var innhold: some View {
        if let sider, !sider.isEmpty {
            BilagZoom(sider: sider, fokus: aktiv.map { innholdRamme($0, BilagZoom.rammer(sider)) }, status: zoom)
                .overlay { GeometryReader { g in lag(g.size, sider) }.clipped() }
        } else if let url {
            // Filtypen kan ikke tegnes (f.eks. regneark): vis den, og la Tor skrive beløpet
            Hurtigvisning(url: url)
        } else if let feil {
            ContentUnavailableView("Kunne ikke åpne filen", systemImage: "doc.questionmark", description: Text(feil))
        } else {
            Venter(steg.isEmpty ? "Åpner vedlegget" : steg)
        }
    }

    /// Rammene, haken og Endre over bilaget, regnet om fra sidens plass til skjermen ved hver zoom og flytting
    @ViewBuilder
    private func lag(_ str: CGSize, _ sider: [PlattformBilde]) -> some View {
        let rammer = BilagZoom.rammer(sider)
        ZStack(alignment: .topLeading) {
            if endrer {
                ForEach(lesing?.funn ?? []) { f in
                    let r = skjerm(f, rammer)
                    Button { velg(f) } label: {
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(width: max(r.width, 24), height: max(r.height, 24))
                    .offset(x: r.minX - max(0, 24 - r.width) / 2, y: r.minY - max(0, 24 - r.height) / 2)
                    .accessibilityLabel("Velg \(belopTekst(Double(f.ore) / 100))")
                }
            }
            if let f = endrer ? utkast : aktiv {
                let r = skjerm(f, rammer).offsetBy(dx: endrer ? dra.width : 0, dy: endrer ? dra.height : 0)
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(Color.green, lineWidth: 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.green.opacity(0.15)))
                    .frame(width: r.width, height: r.height)
                    .offset(x: r.minX, y: r.minY)
                    .allowsHitTesting(endrer)
                    .gesture(DragGesture()
                        .onChanged { dra = $0.translation }
                        .onEnded { _ in slipp(rammer) })
                if endrer { belopFelt(r, str) } else { knapper(r, str) }
            }
        }
        .frame(width: str.width, height: str.height, alignment: .topLeading)
    }

    /// Haken og Endre rett under beløpet (over når det står nederst på skjermen), høyrejustert mot beløpet
    private func knapper(_ r: CGRect, _ str: CGSize) -> some View {
        let bredde: CGFloat = 230
        let x = min(max(8, r.maxX - bredde), str.width - bredde - 8)
        let y = r.maxY + 56 > str.height ? r.minY - 52 : r.maxY + 8
        return HStack(spacing: 8) {
            Button { bekreft() } label: {
                HStack(spacing: 6) { Image(systemName: "checkmark"); Text(aktivOre.map { belopTekst(Double($0) / 100) } ?? "Riktig") }.fixedSize()
                    .monospacedDigit()
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .accessibilityLabel("Riktig beløp")
            Button("Endre") { startEndre() }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .background(Capsule().fill(.regularMaterial))
        }
        .controlSize(.large)
        .frame(width: bredde, alignment: .trailing)
        .offset(x: x, y: y)
    }

    /// I Endre: beløpet skrives rett under rammen, der haken sto
    private func belopFelt(_ r: CGRect, _ str: CGSize) -> some View {
        let bredde: CGFloat = 170
        let x = min(max(8, r.maxX - bredde), str.width - bredde - 8)
        let y = r.maxY + 56 > str.height ? r.minY - 52 : r.maxY + 8
        return TextField("", text: $tekst, prompt: Text("0,00"))
            .tastatur(.desimal)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .font(.title3)
            .focused($iFeltet)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(.regularMaterial))
            .overlay(Capsule().strokeBorder(Color.accentColor, lineWidth: 1.5))
            .frame(width: bredde)
            .offset(x: x, y: y)
            .accessibilityLabel("Riktig beløp")
    }

    // MARK: Regning

    private func skjerm(_ f: BelopFunn, _ rammer: [CGRect]) -> CGRect {
        guard rammer.indices.contains(f.side) else { return .zero }
        let s = rammer[f.side]
        let i = CGRect(x: s.minX + CGFloat(f.x) * s.width, y: s.minY + CGFloat(f.y) * s.height, width: CGFloat(f.b) * s.width, height: CGFloat(f.h) * s.height)
            .insetBy(dx: -6, dy: -4)
        let k = zoom.skala, o = zoom.forskyvning
        return CGRect(x: i.minX * k - o.x, y: i.minY * k - o.y, width: i.width * k, height: i.height * k)
    }

    private func innholdRamme(_ f: BelopFunn, _ rammer: [CGRect]) -> CGRect {
        guard rammer.indices.contains(f.side) else { return .zero }
        let s = rammer[f.side]
        return CGRect(x: s.minX + CGFloat(f.x) * s.width, y: s.minY + CGFloat(f.y) * s.height, width: CGFloat(f.b) * s.width, height: CGFloat(f.h) * s.height)
    }

    // MARK: Handlinger

    private func last() async {
        sider = nil; url = nil; delFil = nil; feil = nil; endrer = false; dra = .zero
        // Byttes det fil mens denne leses, skal lesingen ikke havne på den nye fila (gjennomgang 12.12.2026)
        let id = fil.id
        do {
            steg = fraFiken ? "Henter vedlegget fra Fiken" : "Henter vedlegget fra e-posten"
            let f = try await FilHenter.hent(bilag: fraFiken ? id : nil, vedlegg: fraFiken ? nil : id, navn: fil.navn)
            guard !Task.isCancelled, id == fil.id else { return }
            steg = "Gjør vedlegget om til bilder"
            let s = await BelopFinner.sider(await f.lesData(), type: f.type)
            guard !Task.isCancelled, id == fil.id else { return }
            delFil = f.url
            if s.isEmpty {
                url = f.url
                tekst = aktivOre.map { belopTekst(Double($0) / 100) } ?? ""
                skrivBelop = true
                return
            }
            if lesninger[id] == nil {
                let nokkel = fraFiken ? "b\(id)" : "\(id)"
                let l: BelopLesing
                if let g = BelopFinner.lagret(nokkel: nokkel) { l = g } else {
                    steg = s.count == 1 ? "Leter etter beløpet i vedlegget" : "Leter etter beløpet på \(s.count) sider"
                    l = await BelopFinner.les(s)
                }
                BelopFinner.lagre(l, nokkel: nokkel)
                lesninger[id] = l
            }
            guard !Task.isCancelled, id == fil.id else { return }
            sider = s
            if aktiv == nil {
                // Fant ikke noe beløp: la Tor dra rammen dit summen står, eller skrive den
                startEndre()
            }
        } catch {
            feil = norskFeil(error)
        }
    }

    private func bekreft() {
        var v = valg[fil.id] ?? BelopValg(ore: nil, funn: nil, sjekket: false)
        v.ore = aktivOre
        v.funn = aktiv
        v.sjekket = true
        valg[fil.id] = v
        if let a = aktiv { BelopFinner.laer(a) }
        bekreftet += 1
        neste()
    }

    /// Neste vedlegg som ikke er sjekket; er alle sjekket, lukkes visningen
    private func neste() {
        let rekke = Array(filer.indices.dropFirst(indeks + 1)) + Array(filer.indices.prefix(indeks))
        if let i = rekke.first(where: { valg[filer[$0].id]?.sjekket != true }) {
            ga(til: i)
        } else {
            dismiss()
        }
    }

    private func ga(til i: Int) {
        withAnimation(.snappy) { indeks = i }
    }

    private func startEndre() {
        utkast = aktiv ?? BelopFunn(side: 0, x: 0.35, y: 0.45, b: 0.3, h: 0.035, ore: 0, etikett: "")
        tekst = aktivOre.map { belopTekst(Double($0) / 100) } ?? ""
        dra = .zero
        endrer = true
        if aktiv == nil || sider?.isEmpty != false { iFeltet = true }
    }

    private func avbrytEndre() {
        endrer = false
        dra = .zero
        iFeltet = false
    }

    private func velg(_ f: BelopFunn) {
        utkast = f
        dra = .zero
        tekst = belopTekst(Double(f.ore) / 100)
    }

    /// Rammen er dratt: fest den til beløpet den havnet på, ellers bli stående der (beløpet skrives i feltet)
    private func slipp(_ rammer: [CGRect]) {
        guard var u = utkast, rammer.indices.contains(u.side) else { dra = .zero; return }
        let k = zoom.skala
        let s = rammer[u.side]
        u.x += Double(dra.width / k / s.width)
        u.y += Double(dra.height / k / s.height)
        u.x = min(max(u.x, 0), 1 - u.b)
        u.y = min(max(u.y, 0), 1 - u.h)
        dra = .zero
        let mx: Double = u.x + u.b / 2, my: Double = u.y + u.h / 2
        func avstand(_ f: BelopFunn) -> Double { hypot(f.x + f.b / 2 - mx, f.y + f.h / 2 - my) }
        let naer = (lesing?.funn ?? []).filter { $0.side == u.side }.min { avstand($0) < avstand($1) }
        if let n = naer, abs(n.x + n.b / 2 - mx) < max(n.b, u.b), abs(n.y + n.h / 2 - my) < max(n.h, u.h) * 1.5 {
            velg(n)
        } else {
            u.ore = 0
            u.etikett = ""
            utkast = u
            iFeltet = true
        }
    }

    private func ferdigEndre() {
        guard let v = tolkBelop(tekst) else { return }
        let ore = Int((v * 100).rounded())
        var f = utkast
        if f?.ore == 0 { f?.ore = ore }
        valg[fil.id] = BelopValg(ore: ore, funn: sider?.isEmpty == false ? f : nil, sjekket: true)
        if let f, f.ore == ore { BelopFinner.laer(f) }
        if let fv = forventet(fil), fv != ore { rettet(fil.id, ore) }
        endrer = false
        iFeltet = false
        bekreftet += 1
        neste()
    }
}
