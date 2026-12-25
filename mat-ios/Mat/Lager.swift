import Felles
import SwiftUI

/// Alt appen vet. Ligger på telefonen og virker uten nett; synkes til mat_maltider og mat_profil.
/// Et måltid lagres i samme øyeblikk som det skrives eller tas bilde av (`venter`), og fylles ut når Claude har svart.
@MainActor
final class Lager: ObservableObject {
    static let delt = Lager()

    @Published var innlogget = API.innlogging.les() != nil
    @Published private(set) var maltider: [Maltid] = []
    @Published private(set) var profil = Profil()
    @Published private(set) var tolker: Set<UUID> = []
    /// Starten på øktene i Løft, til Uka
    @Published private(set) var okter: [Date] = []
    @Published var feil: Feilbanner?
    @Published var angre: Angre?
    /// Øker når et måltid er ferdig tolket (haptikk)
    @Published private(set) var ferdige = 0

    struct Feilbanner: Identifiable, Equatable {
        let id = UUID()
        let tjeneste: String
        let kode: Int
        let tekst: String
        let prov: (@MainActor () -> Void)?
        /// Jobben som feilet – lykkes den senere, tas banneret bort
        let jobb: String
        static func == (a: Feilbanner, b: Feilbanner) -> Bool { a.id == b.id }
    }
    struct Angre: Identifiable, Equatable {
        let id = UUID()
        let tekst: String
        let handling: @MainActor () -> Void
        static func == (a: Angre, b: Angre) -> Bool { a.id == b.id }
    }

    private struct Ko: Codable { var endret: Set<UUID> = []; var slettet: Set<UUID> = []; var profil = false }
    private var ko = Ko()
    private var sendtNaa: [UUID: Date] = [:]
    private var jobber: [UUID: Task<Void, Never>] = [:]
    private var synker = false
    private var synkIgjen = false
    private var sistHentet: Date?
    private let utsatt = UtsattLagring(sekunder: 0.8)

    private static let mappe: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("mat", isDirectory: true)
        try? FileManager.default.createDirectory(at: d.appendingPathComponent("bilder"), withIntermediateDirectories: true)
        return d
    }()
    private static let skriveko = DispatchQueue(label: "no.sparhell.mat.lagring", qos: .utility)

    init() {
        if Skjermbilde.paa {
            innlogget = !Skjermbilde.er("innlogging")
            maltider = Skjermbilde.maltider.sorted { $0.tid > $1.tid }; profil = Skjermbilde.profil; tolker = Skjermbilde.tolkes; okter = Skjermbilde.okter
            if Skjermbilde.er("idag-feil") { feil = Feilbanner(tjeneste: "Mat-tolkingen", kode: 502, tekst: "Måltidet ble for langt. Del det i to.", prov: {}, jobb: "tolk") }
            if Skjermbilde.er("idag-angre") { angre = Angre(tekst: "Slettet Hjemmelaget lasagne med kjøttdeig, spinat, mozzarella og salat", handling: {}) }
            return
        }
        maltider = les("maltider.json") ?? []
        profil = les("profil.json") ?? Profil()
        ko = les("ko.json") ?? Ko()
        guard !maltider.isEmpty else { return }
        // Bilder av måltider som er slettet, ryddes ved neste oppstart (Angre trenger dem til da)
        let brukes = Set(maltider.map { "\($0.id.uuidString).jpg" }), mappe = Self.mappe.appendingPathComponent("bilder")
        Self.skriveko.async {
            for f in (try? FileManager.default.contentsOfDirectory(at: mappe, includingPropertiesForKeys: nil)) ?? [] where !brukes.contains(f.lastPathComponent) && f.pathExtension == "jpg" {
                let laget = (try? f.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
                if laget < Date().addingTimeInterval(-86_400) { try? FileManager.default.removeItem(at: f) }
            }
        }
    }

    // MARK: Lagring på telefonen

    private func les<T: Decodable>(_ navn: String) -> T? {
        let fil = Self.mappe.appendingPathComponent(navn)
        guard let d = try? Data(contentsOf: fil) else { return nil }
        do { return try JSONDecoder().decode(T.self, from: d) } catch {
            // Tas vare på, så neste lagring ikke skriver over noe som ikke er sendt
            try? d.write(to: fil.appendingPathExtension("uleselig"), options: .atomic)
            Feillogg.logg("les-fil", "Kunne ikke lese \(navn)", feil: error)
            return nil
        }
    }

    func lagreLokalt() {
        let filer: [(String, Data?)] = [("maltider.json", try? JSONEncoder().encode(maltider)), ("profil.json", try? JSONEncoder().encode(profil)), ("ko.json", try? JSONEncoder().encode(ko))]
        let mappe = Self.mappe
        Self.skriveko.async { for (n, d) in filer { try? d?.write(to: mappe.appendingPathComponent(n), options: .atomic) } }
    }

    static func bildefil(_ id: UUID) -> URL { mappe.appendingPathComponent("bilder/\(id.uuidString).jpg") }

    // MARK: Feil og angre

    func visFeil(_ e: Error, sted: String, jobb: String? = nil, prov: (@MainActor () -> Void)? = nil) {
        if e is CancellationError { return }
        let f = e as? API.Feil
        let b = Feilbanner(tjeneste: f?.tjeneste ?? "Mat", kode: f?.kode ?? (e as NSError).code, tekst: f?.tekst ?? "Svaret kunne ikke leses", prov: prov, jobb: jobb ?? sted)
        feil = b
        Feillogg.logg(sted, "\(b.tjeneste) \(b.kode): \(b.tekst)", feil: e)
    }

    /// Jobben gikk bra: banneret om at den stoppet, skal ikke stå igjen.
    private func loest(_ jobb: String) { if feil?.jobb == jobb { feil = nil } }

    func visAngre(_ tekst: String, _ handling: @escaping @MainActor () -> Void) {
        let a = Angre(tekst: tekst, handling: handling)
        angre = a
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))   // sjekk-ok: så lenge angre-boblen står
            if self?.angre == a { self?.angre = nil }
        }
    }

    // MARK: Måltider

    func maltid(_ id: UUID) -> Maltid? { maltider.first { $0.id == id } }

    /// Lagrer måltidet nå. Alt som endrer et måltid, går hit.
    func lagre(_ m: Maltid) {
        if let i = maltider.firstIndex(where: { $0.id == m.id }) {
            guard maltider[i] != m else { return }
            maltider[i] = m
        } else { maltider.append(m) }
        maltider.sort { $0.tid > $1.tid }
        ko.slettet.remove(m.id)
        if m.venter == nil, !m.varer.isEmpty { ko.endret.insert(m.id) }
        lagreLokalt()
        utsatt.snart("synk") { [weak self] in Task { await self?.synk() } }
        if m.venter == nil { utsatt.snart("helse-\(m.id)") { Task { await Helse.delt.skriv(m) } } }
    }

    /// Nytt måltid fra tekst og/eller bilde. Står i lista med en gang, og tolkes i bakgrunnen.
    @discardableResult
    func logg(tekst: String, bilde: Data? = nil, tid: Date = Date()) -> UUID {
        var m = Maltid()
        m.tid = tid; m.venter = tekst; m.kilde = bilde == nil ? "tekst" : "bilde"
        if let bilde { try? bilde.write(to: Self.bildefil(m.id), options: .atomic) }
        lagre(m)
        tolk(m.id)
        return m.id
    }

    /// Teksten er endret (mens han skriver): tolk på nytt med hele teksten.
    func nyTekst(_ id: UUID, _ tekst: String) {
        guard var m = maltid(id), m.venter != tekst else { return }
        m.venter = tekst; m.stopp = nil
        lagre(m)
        tolk(id)
    }

    func tolk(_ id: UUID) {
        guard let start = maltid(id), let tekst = start.venter else { return }
        jobber[id]?.cancel()
        tolker.insert(id)
        jobber[id] = Task { [weak self] in
            do {
                let bilde = try? Data(contentsOf: Self.bildefil(id))
                let t = try await API.tolk(tekst: tekst, bilde: bilde)
                guard let self, !Task.isCancelled, var m = self.maltid(id), m.venter == tekst else { return }
                m.tittel = t.tittel; m.varer = Regler.behold(forrige: m.tolket ?? [], naa: m.varer, ny: t.varer); m.tolket = t.varer
                let s = Regler.etterTolking(sporsmal: m.sporsmal, svar: m.svar, forSvar: m.forSvar, tolket: t.varer, varer: m.varer, nytt: t.sporsmal)
                m.sporsmal = s.sporsmal; m.svar = s.svar; m.forSvar = s.forSvar; m.venter = nil; m.stopp = nil
                self.lagre(m)
                self.loest("tolk-\(id)")
                self.ferdige += 1
            } catch {
                guard let self, !Task.isCancelled, !(error is CancellationError), var m = self.maltid(id) else { return }
                let f = error as? API.Feil
                m.stopp = f?.kode == 422 ? f?.tekst : (f?.tjeneste == "Nettet" ? "Venter på nett" : f?.tekst ?? "Svaret kunne ikke leses")
                self.lagre(m)
                if f?.kode == 422 { self.loest("tolk-\(id)") }   // tjenesten svarte
                if f?.kode != 422, f?.tjeneste != "Nettet" { self.visFeil(error, sted: "tolk", jobb: "tolk-\(id)", prov: { self.tolk(id) }) }
            }
            guard let self, !Task.isCancelled else { return }
            self.tolker.remove(id)
            self.jobber[id] = nil
        }
    }

    /// Det som ikke ble tolket sist (uten nett, eller appen ble lukket), prøves igjen.
    private func tolkVentende() {
        for m in maltider where m.venter != nil && !tolker.contains(m.id) && !(m.stopp?.hasPrefix("Fant ingen") ?? false) { tolk(m.id) }
    }

    /// Samme måltid en gang til, nå.
    @discardableResult
    func loggIgjen(_ m: Maltid, tid: Date = Date()) -> UUID {
        var n = Maltid()
        n.tid = tid; n.tittel = m.tittel; n.kilde = "som_for"
        n.varer = m.varer.map { var v = $0; v.id = UUID(); return v }
        if let b = try? Data(contentsOf: Self.bildefil(m.id)) { try? b.write(to: Self.bildefil(n.id), options: .atomic) }
        lagre(n)
        visAngre("Lagret \(n.visTittel)") { [weak self] in self?.slett(n.id, stille: true) }
        return n.id
    }

    @discardableResult
    func loggVare(_ v: Vare, tid: Date = Date()) -> UUID {
        var m = Maltid()
        m.tid = tid; m.tittel = v.navn; m.varer = [v]; m.kilde = "skann"
        lagre(m)
        return m.id
    }

    func svar(_ id: UUID, _ valg: Sporsmal.Valg) {
        guard var m = maltid(id), let s = m.sporsmal else { return }
        if let gammelt = m.svar, let g = s.valg.first(where: { $0.tekst == gammelt }) { m.varer = Regler.utenSvar(m.varer, lagtTil: g.varer, for_: m.forSvar) }
        if m.svar == valg.tekst { m.svar = nil; m.forSvar = nil } else {
            m.svar = valg.tekst
            m.forSvar = m.varer.reduce(into: [:]) { $0[$1.navn, default: 0] += 1 }
            m.varer += valg.varer.map { var v = $0; v.id = UUID(); return v }
        }
        lagre(m)
    }

    func slett(_ id: UUID, stille: Bool = false) {
        guard let m = maltid(id) else { return }
        jobber[id]?.cancel(); jobber[id] = nil; tolker.remove(id)
        maltider.removeAll { $0.id == id }
        loest("tolk-\(id)")
        ko.endret.remove(id); ko.slettet.insert(id)
        lagreLokalt()
        utsatt.avbryt("helse-\(id)")
        Task { await Helse.delt.slett(id) }
        utsatt.snart("synk") { [weak self] in Task { await self?.synk() } }
        guard !stille else { return }
        visAngre("Slettet \(m.visTittel)") { [weak self] in
            self?.lagre(m)
            if m.venter != nil { self?.tolk(m.id) }
        }
    }

    // MARK: Mål

    func settMaal(_ m: [Maal]) {
        guard m != profil.maal else { return }
        profil.maal = m
        ko.profil = true
        lagreLokalt()
        utsatt.snart("synk") { [weak self] in Task { await self?.synk() } }
    }

    // MARK: Synk

    private struct Rad: Decodable { let id: UUID; let tid: String; let tittel: String; let varer: [Vare]; let kilde: String }
    private struct Profilrad: Decodable { let data: Profil }
    private struct Oktrad: Decodable { let start: String }

    func hent(tving: Bool = true) async {
        guard innlogget else { return }
        if !tving, let s = sistHentet, Date().timeIntervalSince(s) < 60 { return }
        await synk(hent: true)
    }

    private func synk(hent: Bool = false) async {
        guard innlogget else { return }
        if synker { synkIgjen = true; return }
        synker = true
        defer {
            synker = false
            if synkIgjen { synkIgjen = false; utsatt.snart("synk") { [weak self] in Task { await self?.synk() } } }
        }
        var henter = false
        do {
            for id in ko.endret {
                guard let m = maltid(id) else { ko.endret.remove(id); continue }
                try await API.rest("mat_maltider?on_conflict=id", metode: "POST",
                                   body: ["id": id.uuidString, "tid": API.iso(m.tid), "tittel": m.tittel, "varer": API.json(m.varer), "kilde": m.kilde, "oppdatert": API.iso(Date())],
                                   prefer: "resolution=merge-duplicates,return=minimal")
                sendtNaa[id] = Date()
                if maltid(id) == m { ko.endret.remove(id) }   // endret mens den ble sendt: sendes en gang til
            }
            for id in ko.slettet {
                try await API.rest("mat_maltider?id=eq.\(id.uuidString)", metode: "DELETE")
                ko.slettet.remove(id)
            }
            if ko.profil {
                let p = profil
                try await API.rest("mat_profil?on_conflict=id", metode: "POST", body: ["id": "tor", "data": API.json(p), "oppdatert": API.iso(Date())], prefer: "resolution=merge-duplicates,return=minimal")
                if profil == p { ko.profil = false }
            }
            lagreLokalt()
            loest("synk")
            if hent { henter = true; try await hentAlt(); loest("hent") }
        } catch {
            lagreLokalt()
            // Uten nett: alt ligger på telefonen og sendes senere, så det trengs ikke et banner
            if (error as? API.Feil)?.tjeneste == "Innlogging" { innlogget = false; return }
            if (error as? API.Feil)?.tjeneste != "Nettet" { visFeil(error, sted: "synk", jobb: henter ? "hent" : "synk", prov: { [weak self] in Task { await self?.hent() } }) }
        }
        if hent { tolkVentende() }
    }

    private func hentAlt() async throws {
        let start = Date()
        let fra = Calendar.current.date(byAdding: .day, value: -90, to: Calendar.current.startOfDay(for: start)) ?? start
        let fraTekst = API.iso(fra).replacingOccurrences(of: "+", with: "%2B")
        async let rader = API.rest("mat_maltider?select=id,tid,tittel,varer,kilde&tid=gte.\(fraTekst)&order=tid.desc&limit=1000")
        async let prof = API.rest("mat_profil?select=data&id=eq.tor")
        async let okt = API.rest("loft_tor_okter?select=start&slutt=not.is.null&order=start.desc&limit=60")
        let sky = try JSONDecoder().decode([Rad].self, from: await rader).map { r -> Maltid in
            // Kan ett tidspunkt ikke leses, stopper hentingen – ellers ville måltidet sett ut som slettet
            guard let t = Regler.dato(r.tid) else { throw API.Feil(tjeneste: "Supabase", kode: 0, tekst: "Kunne ikke lese tidspunktet på et måltid") }
            var m = Maltid()
            m.id = r.id; m.tid = t; m.tittel = r.tittel; m.varer = r.varer; m.kilde = r.kilde
            return m
        }
        let p = try JSONDecoder().decode([Profilrad].self, from: await prof).first?.data
        okter = try JSONDecoder().decode([Oktrad].self, from: await okt).compactMap { Regler.dato($0.start) }
        let nylig = Set(sendtNaa.filter { $0.value >= start.addingTimeInterval(-2) }.keys)
        maltider = Regler.flett(lokale: maltider, sky: sky, venter: ko.endret, slettet: ko.slettet, nylig: nylig, fra: fra)
        if let p, !ko.profil { profil = p }
        sendtNaa = sendtNaa.filter { Date().timeIntervalSince($0.value) < 60 }
        sistHentet = Date()
        lagreLokalt()
    }

    func altNaa() { utsatt.altNa(); lagreLokalt() }

    // MARK: Konto

    func loggInn(epost: String, passord: String) async throws {
        try await API.innlogging.loggInn(epost: epost, passord: passord)
        innlogget = true
        await hent()
    }

    func loggUt() {
        API.innlogging.loggUt()
        innlogget = false
    }
}
