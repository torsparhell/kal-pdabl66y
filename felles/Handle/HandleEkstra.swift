#if os(iOS)
import CoreLocation
import Felles
import SwiftUI

// MARK: - Pakker, forslag, middager og avkryssingen (Tor 31.12.2026) – bare iPhone og iPad
//
// Ligger ved siden av HandleLager. Skriving går gjennom lagerets kø (uten nett og feilbanner virker likt);
// det som hentes herfra er pynt på lista og stopper den aldri.

struct HandlePakke: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var navn: String
    var varer: [String]
    var created_at: String
}

/// Ett tidligere kjøp: varen og dagen den ble krysset av.
struct HandleKjop: Codable, Equatable {
    var tekst: String
    var dag: Int
}

/// Svaret hans på et forslag: «Senere» eller ✕.
struct HandleForslagSvar: Codable, Equatable {
    var id: String
    var aldri: Bool
    var utsatt_til: String?
}

struct HandleRett: Codable, Identifiable, Equatable {
    struct Ingrediens: Codable, Equatable, Hashable {
        var vare: String
        var mengde: String
        var trolig_hjemme: Bool
    }
    var navn: String
    var emoji: String
    var ny: Bool
    var ingredienser: [Ingrediens]
    var steg: [String]
    var id: String { navn.lowercased() }
}

struct HandleAngreSvar {
    var id = UUID()
    var tekst: String
    var tilbake: () -> Void
    var send: () -> Void
}

private struct HandleMiddagDag: Codable { var dato: String; var forslag: [HandleRett] }
private struct HandleMiddagValg: Codable { var id: String; var liker: Bool }
private struct HandleKjopRad: Decodable { var tekst: String; var done_at: String? }

private struct HandleEkstraBuffer: Codable {
    var pakker: [HandlePakke] = []
    var svar: [HandleForslagSvar] = []
    var historikk: [HandleKjop] = []
    var middag: HandleMiddagDag?
    var likt: [String: Bool] = [:]
}

@MainActor
final class HandleEkstra: ObservableObject {
    static let felles = HandleEkstra()

    @Published private(set) var pakker: [HandlePakke] = []
    @Published private(set) var slettetPakke: HandlePakke?
    @Published private var svar: [HandleForslagSvar] = []
    @Published private var historikk: [HandleKjop] = []
    @Published private var middag: HandleMiddagDag?
    /// Rettens navn (små bokstaver) → «Lik» (true) eller «Ikke for oss» (false)
    @Published private(set) var likt: [String: Bool] = [:]
    /// «Aldri» og «Ikke for oss» som kan angres: sendes først når boblen er borte
    @Published private(set) var angreSvar: HandleAngreSvar?
    /// Varer som er trykket av, mens animasjonen spiller
    @Published private(set) var krysses = Set<String>()

    private struct Ventende { var vare: HandleVare; var klokke: Task<Void, Never> }
    private var venterKryss: [String: Ventende] = [:]
    private var sistHentet: Date?
    private var sistMiddag: Date?
    private static let nokkel = "handle.ekstra"
    private var lager: HandleLager { HandleLager.felles }

    private init() {
        guard let d = UserDefaults.standard.data(forKey: Self.nokkel),
              let b = try? JSONDecoder().decode(HandleEkstraBuffer.self, from: d) else { return }
        pakker = b.pakker; svar = b.svar; historikk = b.historikk; middag = b.middag; likt = b.likt
    }

    private func lagre() {
        let b = HandleEkstraBuffer(pakker: pakker, svar: svar, historikk: historikk, middag: middag, likt: likt)
        if let d = try? JSONEncoder().encode(b) { UserDefaults.standard.set(d, forKey: Self.nokkel) }
    }

    /// Ved utlogging
    func tom() {
        venterKryss.values.forEach { $0.klokke.cancel() }
        venterKryss = [:]; krysses = []; angreSvar = nil
        pakker = []; slettetPakke = nil; svar = []; historikk = []; middag = nil; likt = [:]
        sistHentet = nil; sistMiddag = nil
        UserDefaults.standard.removeObject(forKey: Self.nokkel)
    }

    // MARK: Avkryssing

    /// Haken spiller ferdig før raden glir ned til «Handlet nå». Et nytt trykk imens angrer.
    func kryss(_ v: HandleVare, rolig: Bool) {
        if let ventende = venterKryss.removeValue(forKey: v.id) {
            ventende.klokke.cancel()
            krysses.remove(v.id)
            return
        }
        guard !rolig else { lager.kryssAv(v); return }   // Reduser bevegelse: med en gang
        krysses.insert(v.id)
        venterKryss[v.id] = Ventende(vare: v, klokke: Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            self?.fullfor(v.id)
        })
    }

    private func fullfor(_ id: String) {
        guard let ventende = venterKryss.removeValue(forKey: id) else { return }
        ventende.klokke.cancel()
        lager.kryssAv(ventende.vare)
        krysses.remove(id)
    }

    /// Når appen legges bort: det som er trykket av, lagres med en gang.
    func fullforKryss() {
        for id in Array(venterKryss.keys) { fullfor(id) }
        fullforSvar()
    }

    // MARK: Angre «Aldri» og «Ikke for oss»

    private func visAngre(_ ny: HandleAngreSvar) {
        lager.fullforAngre()
        withAnimation(.snappy) { angreSvar = ny }
        let id = ny.id
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            if self?.angreSvar?.id == id { self?.fullforSvar() }
        }
    }

    func angreSisteSvar() {
        guard let s = angreSvar else { return }
        withAnimation(.snappy) { angreSvar = nil; s.tilbake() }
        lagre()
    }

    func fullforSvar() {
        guard let s = angreSvar else { return }
        withAnimation(.snappy) { angreSvar = nil }
        s.send()
    }

    // MARK: Hente

    private func venter(_ tabell: String) -> Bool { lager.ko.contains { $0.tabell == tabell } }

    /// Pakker, svar, kjøpshistorikk og liker-valg. Høyst hver sjette time, `alt` henter nå.
    func last(alt: Bool = false) async {
        guard !lager.utlogget else { return }
        guard alt || sistHentet.map({ Date().timeIntervalSince($0) > 6 * 3600 }) ?? true else { return }
        sistHentet = Date()
        do {
            let p: [HandlePakke] = try await lager.hent("handle_pakke", [
                URLQueryItem(name: "select", value: "id,navn,varer,created_at"), URLQueryItem(name: "order", value: "created_at")])
            let s: [HandleForslagSvar] = try await lager.hent("handle_forslag", [URLQueryItem(name: "select", value: "id,aldri,utsatt_til")])
            let l: [HandleMiddagValg] = try await lager.hent("handle_middag_valg", [URLQueryItem(name: "select", value: "id,liker")])
            let siden = HandleLager.iso(Date().addingTimeInterval(-365 * 24 * 3600))
            let h: [HandleKjopRad] = try await lager.hent("hjem_liste", [
                URLQueryItem(name: "select", value: "tekst,done_at"), URLQueryItem(name: "liste", value: "eq.handle"),
                URLQueryItem(name: "done", value: "eq.true"), URLQueryItem(name: "done_at", value: "gte.\(siden)"),
                URLQueryItem(name: "order", value: "done_at.desc"), URLQueryItem(name: "limit", value: "1000")])
            if !venter("handle_pakke"), slettetPakke == nil { pakker = p }
            if !venter("handle_forslag"), angreSvar == nil { svar = s }
            if !venter("handle_middag_valg"), angreSvar == nil { likt = Dictionary(l.map { ($0.id, $0.liker) }) { a, _ in a } }
            historikk = h.compactMap { Self.kjop($0.tekst, $0.done_at) }
            lagre()
        } catch {
            sistHentet = nil
            Feillogg.logg("handle-ekstra", "Pakker og forslag kunne ikke hentes", feil: error)
        }
    }

    /// Setter inn raden hvis den mangler, og skriver så feltene.
    private func skriv(_ tabell: String, _ id: String, _ felter: [String: Any]) {
        lager.iKo(.settInn(tabell, id, felter.merging(["id": id]) { a, _ in a }))
        lager.iKo(.oppdater(tabell, id, felter.merging(["updated_at": HandleLager.iso()]) { a, _ in a }))
    }

    // MARK: «Claude foreslår»

    private static func dag(_ d: Date) -> Int { Calendar.current.ordinality(of: .day, in: .era, for: d) ?? 0 }

    private static func kjop(_ tekst: String, _ tid: String?) -> HandleKjop? {
        HandleLager.dato(tid).map { HandleKjop(tekst: tekst, dag: dag($0)) }
    }

    /// Regnes ut på telefonen av det som er krysset av før. Høyst tre.
    var kjopsforslag: [String] {
        let naa = Date()
        var skjul = Set(lager.varer.map { $0.tekst.lowercased() })
        for s in svar where s.aldri || (HandleLager.dato(s.utsatt_til).map { $0 > naa } ?? false) { skjul.insert(s.id) }
        let alle = historikk + lager.handlet.compactMap { Self.kjop($0.tekst, $0.done_at) }
        return Self.forfalte(alle, idag: Self.dag(naa), skjul: skjul)
    }

    /// Bare når det er ganske sikkert: minst fire kjøpsdager, jevne mellomrom, og tiden er omtrent ute.
    /// Er det gått dobbelt så lenge, har han trolig sluttet å kjøpe den.
    nonisolated static func forfalte(_ kjop: [HandleKjop], idag: Int, skjul: Set<String>) -> [String] {
        let grupper = Dictionary(grouping: kjop) { $0.tekst.trimmingCharacters(in: .whitespaces).lowercased() }
        let funn: [(tekst: String, grad: Double)] = grupper.compactMap { navn, mine in
            guard !skjul.contains(navn), !navn.contains("http"), !navn.contains("www.") else { return nil }
            let dager = Set(mine.map(\.dag)).sorted()
            guard dager.count >= 4, let sist = dager.last, let siste = mine.max(by: { $0.dag < $1.dag }) else { return nil }
            let mellom = zip(dager.dropFirst(), dager).map { Double($0 - $1) }.suffix(6)
            let midt = mellom.sorted()[mellom.count / 2]
            let avvik = mellom.reduce(0) { $0 + abs($1 - midt) } / Double(mellom.count)
            let grad = Double(idag - sist) / midt
            guard midt >= 3, avvik / midt <= 0.35, grad >= 0.85, grad <= 2 else { return nil }
            return (siste.tekst, grad)
        }
        // De som er nærmest «akkurat nå», først
        let sortert = funn.sorted { a, b in
            let x = abs(a.grad - 1), y = abs(b.grad - 1)
            return x == y ? a.tekst < b.tekst : x < y
        }
        return sortert.prefix(3).map { $0.tekst }
    }

    /// «Senere» (tre dager) eller ✕ (aldri igjen).
    func avvis(_ tekst: String, aldri: Bool) {
        let id = tekst.trimmingCharacters(in: .whitespaces).lowercased()
        let til = aldri ? nil : HandleLager.iso(Date().addingTimeInterval(3 * 24 * 3600))
        fullforSvar()
        let forrige = svar.first { $0.id == id }
        withAnimation(.snappy) {
            svar.removeAll { $0.id == id }
            svar.append(HandleForslagSvar(id: id, aldri: aldri, utsatt_til: til))
        }
        let send = { [weak self] in
            self?.skriv("handle_forslag", id, ["aldri": aldri, "utsatt_til": til ?? NSNull()])
            return
        }
        guard aldri else { lagre(); send(); return }
        // Lagres ikke på enheten før boblen er borte: lukkes appen før, sendes svaret av fullforKryss
        visAngre(HandleAngreSvar(tekst: "\(tekst) foreslås ikke mer", tilbake: { [weak self] in
            self?.svar.removeAll { $0.id == id }
            if let forrige { self?.svar.append(forrige) }
        }, send: { [weak self] in self?.lagre(); send() }))
    }

    // MARK: Middager

    private static var idag: String {
        var k = Calendar(identifier: .gregorian)
        k.timeZone = TimeZone(identifier: "Europe/Oslo") ?? .current
        let d = k.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", d.year ?? 0, d.month ?? 0, d.day ?? 0)
    }

    var middager: [HandleRett] {
        guard let m = middag, m.dato == Self.idag else { return [] }
        return m.forslag.filter { likt[$0.id] != false }
    }

    /// Henter dagens forslag én gang. Feiler det, prøves det igjen tidligst om en time.
    func hentMiddag() async {
        guard !lager.utlogget, middag?.dato != Self.idag,
              sistMiddag.map({ Date().timeIntervalSince($0) > 3600 }) ?? true,
              let tilgang = HandleOppsett.tilgang, let token = await tilgang() else { return }
        sistMiddag = Date()
        var r = URLRequest(url: Supabase.url.appendingPathComponent("functions/v1/handle-middag"))
        r.httpMethod = "POST"
        r.timeoutInterval = 60
        r.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (data, svar) = try await URLSession.shared.data(for: r)
            let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
            if kode == 403 { return }   // bare Tor har middager
            guard kode == 200 else { Feillogg.logg("handle-middag", "Middagsforslagene feilet (\(kode))"); return }
            let dag = try JSONDecoder().decode(HandleMiddagDag.self, from: data)
            withAnimation(.snappy) { middag = dag }
            lagre()
        } catch {
            Feillogg.logg("handle-middag", "Middagsforslagene kunne ikke hentes", feil: error)
        }
    }

    func velg(_ rett: HandleRett, liker: Bool) {
        fullforSvar()
        let forrige = likt[rett.id]
        withAnimation(.snappy) { likt[rett.id] = liker }
        let send = { [weak self] in
            self?.lagre()
            self?.skriv("handle_middag_valg", rett.id, ["navn": rett.navn, "liker": liker])
            return
        }
        guard !liker else { send(); return }
        visAngre(HandleAngreSvar(tekst: "\(rett.navn) foreslås ikke mer",
                                 tilbake: { [weak self] in self?.likt[rett.id] = forrige }, send: send))
    }

    /// I butikken: innenfor en av ringene «Ring meg» passer på, eller han har krysset av noe de siste 45 minuttene.
    func iButikken() -> Bool {
        let grense = Date().addingTimeInterval(-45 * 60)
        if lager.handlet.contains(where: { HandleLager.dato($0.done_at).map { $0 > grense } ?? false }) { return true }
        // Bor han inne i ringen til en butikk, skal det ikke telle hjemme
        guard !UserDefaults.standard.bool(forKey: "handle.erHjemme") else { return false }
        let posisjon = CLLocationManager()
        guard let her = posisjon.location, her.timestamp.timeIntervalSinceNow > -300 else { return false }
        return posisjon.monitoredRegions.contains { ring in
            guard ring.identifier.hasPrefix("butikk-"), let r = ring as? CLCircularRegion else { return false }
            return her.distance(from: CLLocation(latitude: r.center.latitude, longitude: r.center.longitude)) < r.radius
        }
    }

    // MARK: Pakker

    private static func felter(_ p: HandlePakke) -> [String: Any] { ["navn": p.navn, "varer": p.varer] }

    func nyPakke() -> HandlePakke {
        let p = HandlePakke(id: UUID().uuidString.lowercased(), navn: "", varer: [], created_at: HandleLager.iso())
        pakker.append(p)
        lagre()
        lager.iKo(.settInn("handle_pakke", p.id, Self.felter(p).merging(["id": p.id]) { a, _ in a }))
        return p
    }

    func lagrePakke(_ p: HandlePakke) {
        guard let i = pakker.firstIndex(where: { $0.id == p.id }), pakker[i] != p else { return }
        pakker[i] = p
        lagre()
        lager.iKo(.oppdater("handle_pakke", p.id, Self.felter(p).merging(["updated_at": HandleLager.iso()]) { a, _ in a }))
    }

    /// Slettingen sendes først når «Angre» har stått i seks sekunder.
    func slettPakke(_ p: HandlePakke) {
        fullforPakkeSletting()
        withAnimation(.snappy) { slettetPakke = p; pakker.removeAll { $0.id == p.id } }
        lagre()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            if self?.slettetPakke?.id == p.id { self?.fullforPakkeSletting() }
        }
    }

    /// En ny pakke det aldri ble skrevet noe i, fjernes uten «Angre».
    func forkastPakke(_ p: HandlePakke) {
        pakker.removeAll { $0.id == p.id }
        lagre()
        lager.iKo(.slett("handle_pakke", p.id))
    }

    func angrePakkeSletting() {
        guard let p = slettetPakke else { return }
        withAnimation(.snappy) { slettetPakke = nil; pakker.append(p); pakker.sort { $0.created_at < $1.created_at } }
        lagre()
    }

    func fullforPakkeSletting() {
        guard let p = slettetPakke else { return }
        slettetPakke = nil
        lager.iKo(.slett("handle_pakke", p.id))
    }
}

// MARK: - Haken (som i Hjemme): spretter, spinner og glimter

struct HandleHake: View {
    let paa: Bool
    @Environment(\.accessibilityReduceMotion) private var rolig
    private struct Stilling { var skala = 1.0; var vinkel = 0.0 }

    var body: some View {
        let stille = rolig
        return Image(systemName: paa ? "checkmark.circle.fill" : "circle")
            .font(.title2)
            .foregroundStyle(paa ? AnyShapeStyle(Color.green) : AnyShapeStyle(.tertiary))
            .keyframeAnimator(initialValue: Stilling(), trigger: paa) { bilde, s in
                bilde
                    .scaleEffect(stille ? 1 : s.skala)
                    .rotationEffect(.degrees(stille ? 0 : s.vinkel))
            } keyframes: { _ in
                KeyframeTrack(\.skala) {
                    MoveKeyframe(0.4)
                    SpringKeyframe(1.45, duration: 0.25, spring: .bouncy)
                    SpringKeyframe(1.0, duration: 0.35, spring: .bouncy)
                }
                KeyframeTrack(\.vinkel) {
                    MoveKeyframe(-200)
                    CubicKeyframe(0, duration: 0.5)
                }
            }
            .overlay { if paa && !rolig { HandleGlimt() } }
    }
}

/// Ringen og prikkene ut fra haken. Tar aldri imot trykk.
private struct HandleGlimt: View {
    @State private var ute = false
    private static let farger: [Color] = [.yellow, .green, .red, .blue, .pink, .mint]

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.green, lineWidth: 3)
                .frame(width: 26, height: 26)
                .scaleEffect(ute ? 2.2 : 0.3)
            ForEach(0..<12, id: \.self) { i in
                let v = Double(i) / 12 * 2 * .pi
                let lengde = i % 2 == 0 ? 34.0 : 24.0
                Circle()
                    .fill(Self.farger[i % Self.farger.count])
                    .frame(width: 6, height: 6)
                    .offset(x: ute ? cos(v) * lengde : 0, y: ute ? sin(v) * lengde : 0)
            }
        }
        .opacity(ute ? 0 : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { withAnimation(.easeOut(duration: 0.8)) { ute = true } }
    }
}
#endif
