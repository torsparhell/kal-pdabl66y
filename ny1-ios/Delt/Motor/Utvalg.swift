import Foundation

/// Det som skal ligge på PC-en etterpå: `modeller` er alle som skal være lastet, `uten` er de som skal ut
struct Utvalg: Codable, Equatable, Sendable {
    struct En: Codable, Equatable, Sendable { var id: String; var kontekst: Int? }
    var modeller: [En] = []
    var uten: [String] = []
}

/// Svaret på /api/proev. Tallene er tjenestens egne, appen regner ikke ut plass selv.
struct Proev: Decodable, Equatable, Sendable {
    struct Tall: Decodable, Equatable, Sendable {
        var krever = 0.0, bruker = 0.0, ledig = 0.0, mangler = 0.0, igjen = 0.0
        enum N: String, CodingKey { case krever, bruker, ledig, mangler, igjen }
        init() {}
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: N.self)
            krever = c.verdi(.krever, 0); bruker = c.verdi(.bruker, krever); ledig = c.verdi(.ledig, 0); mangler = c.verdi(.mangler, 0); igjen = c.verdi(.igjen, 0)
        }
    }
    struct Plass: Decodable, Equatable, Sendable {
        var id: String, passer: Modell.Passer, gpu: Tall, ram: Tall, nedlastingGb: Double
        enum N: String, CodingKey { case id, passer, gpu, ram, nedlastingGb }
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: N.self)
            id = c.verdi(.id, ""); passer = c.verdi(.passer, .nei); gpu = c.verdi(.gpu, Tall()); ram = c.verdi(.ram, Tall()); nedlastingGb = c.verdi(.nedlastingGb, 0)
        }
    }
    struct Hindring: Decodable, Equatable, Sendable { var id: String; var kode: String; var tekst: String }
    var modeller: [Plass], samlet: Plass, hindringer: [Hindring], kanLastes: Bool
    enum N: String, CodingKey { case modeller, samlet, hindringer, kanLastes }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: N.self)
        modeller = c.liste(.modeller); samlet = try c.decode(Plass.self, forKey: .samlet); hindringer = c.liste(.hindringer)
        kanLastes = c.verdi(.kanLastes, samlet.passer != .nei)
    }
    func plass(_ id: String) -> Plass? { modeller.first { $0.id == id } }
}

/// Det Tor har huket av, men ikke gjort ennå
struct Huk: Equatable, Sendable {
    /// Skal lastes inn
    var inn: [String] = []
    /// Er lastet, men skal ut
    var ut: [String] = []
    var tomt: Bool { inn.isEmpty && ut.isEmpty }
}

extension Motor {
    /// Huk av og se om det får plass. Eldre tjenester kan det ikke, og da vises knappene per modell.
    var kanVelgeFlere: Bool { tilstand?.kanFlere == true && !gammelTjeneste }
    var lasterFlere: Flere? { tilstand?.flere.flatMap { $0.gaar ? $0 : nil } }
    func staarPaaTur(_ id: String) -> Bool { lasterFlere?.igjen.contains(id) == true }

    func huket(_ id: String) -> Bool { tilstand?.lastet(id) != nil ? !huk.ut.contains(id) : huk.inn.contains(id) || staarPaaTur(id) }
    func kanHukes(_ m: Modell) -> Bool {
        guard koblet, m.status != .lasterNed, !staarPaaTur(m.id) else { return false }
        return tilstand?.lastet(m.id)?.erKlar ?? true
    }
    func hukAv(_ id: String) {
        func snu(_ l: inout [String]) { if let i = l.firstIndex(of: id) { l.remove(at: i) } else { l.append(id) } }
        if tilstand?.lastet(id) != nil { snu(&huk.ut) } else { snu(&huk.inn) }
        sjekkUtvalg()
    }

    /// Alltid hele utvalget, også de som alt er lastet og skal bli
    func utvalg(med ekstra: String? = nil) -> Utvalg {
        let blir = (tilstand?.lastet ?? []).filter { $0.status != .lasterUt && !huk.ut.contains($0.id) }.map { Utvalg.En(id: $0.id) }
        return Utvalg(modeller: blir + (huk.inn + (ekstra.map { [$0] } ?? [])).map { Utvalg.En(id: $0, kontekst: valg.kontekst[$0]) }, uten: huk.ut)
    }
    /// Svaret for akkurat det som er huket av nå. nil mens det regnes ut.
    var plassen: Proev? { !huk.tomt && proevet?.utvalg == utvalg() ? proevet?.svar : nil }

    /// Kalles når valget eller tilstanden på PC-en har endret seg
    func sjekkUtvalg() {
        guard let t = tilstand else { return }
        // Det som alt er lastet eller borte, er ikke et valg lenger
        let ny = Huk(inn: huk.inn.filter { id in t.lastet(id) == nil && t.modell(id).map { $0.status != .lasterNed } == true },
                     ut: huk.ut.filter { id in t.lastet(id).map { $0.status != .lasterUt } == true })
        if ny != huk { huk = ny }
        guard koblet, kanVelgeFlere, let tj = tjeneste else { return }
        let minnet = "\(Int(t.gpu.ledig * 10))/\(Int(t.ram.ledig * 2))/" + t.lastet.map { $0.id + $0.status.rawValue }.joined()
        if huk.tomt { proevet = nil; proevfeil = nil; proevd = nil } else {
            let u = utvalg()
            if proevd?.utvalg != u || proevd?.minnet != minnet { proevd = (u, minnet); hentPlass(tj, u) }
        }
        sjekkRader(tj, minnet)
    }
    private func hentPlass(_ tj: Tjeneste, _ u: Utvalg) {
        proevnr += 1
        let nr = proevnr
        Task { [weak self] in
            let r: Result<Proev, Motorfeil>
            do { r = .success(try await tj.proev(u)) } catch { r = .failure(Motorfeil.av(error)) }
            guard let self, nr > self.proevTatt, u == self.utvalg(), !self.huk.tomt else { return }
            self.proevTatt = nr
            switch r {
            case .success(let p): self.proevet = (u, p); self.proevfeil = nil
            case .failure(let f):
                if self.kanIkke(f) { return }
                self.proevfeil = f; self.proevd = nil   // prøves igjen ved neste melding fra PC-en
                if f.borte != nil { self.sjekkKontakt() }
            }
        }
    }
    /// En tjeneste som ikke kjenner kallet, svarer 404. Da brukes knappene per modell.
    private func kanIkke(_ f: Motorfeil) -> Bool {
        guard ["UKJENT", "HTTP 404", "HTTP 405"].contains(f.kode) else { return false }
        gammelTjeneste = true; huk = Huk(); proevet = nil; proevfeil = nil
        return true
    }

    /// For modellene som ikke er huket av: får de også plass ved siden av det som er valgt?
    private func sjekkRader(_ tj: Tjeneste, _ minnet: String) {
        guard serModeller, !sjekkerRader else { return }
        let u = utvalg()
        if let s = radsjekk, s.utvalg == u, s.minnet == minnet || Date().timeIntervalSince(s.tid) < 4 { return }
        radsjekk = (u, minnet, Date())
        sjekkerRader = true
        let ider = (tilstand?.modeller ?? []).map(\.id).filter { !huk.inn.contains($0) && tilstand?.lastet($0) == nil }
        Task { [weak self] in
            var ny: [String: Proev] = [:]
            for id in ider {
                guard let self, self.utvalg() == u else { break }
                do { ny[id] = try await tj.proev(self.utvalg(med: id)) } catch { if self.kanIkke(Motorfeil.av(error)) { break } }
            }
            guard let self else { return }
            self.sjekkerRader = false
            if self.utvalg() == u { self.radplass.merge(ny) { $1 } } else { self.sjekkUtvalg() }
        }
    }

    /// Det modellen krever på skjermkortet, etter tjenestens regning. nil til den har svart.
    func kreverPaaKortet(_ id: String) -> Double? { (plassen?.plass(id) ?? radplass[id]?.plass(id))?.gpu.krever }

    enum Plassord: Equatable { case ja, delvis, lite, fullt, nei, mangler(Double) }
    /// Får den plass? Ett ord eller tall til raden.
    func plassord(_ m: Modell) -> Plassord {
        let valgt = huk.inn.contains(m.id)
        if !valgt, !huk.inn.isEmpty, let p = plassen, p.samlet.passer != .ja { return .fullt }
        guard let p = valgt ? plassen?.plass(m.id) : radplass[m.id]?.samlet else {
            return m.passer == .ja && m.bytt.isEmpty ? .ja : m.mangler > 0 ? .mangler(m.mangler) : m.passer == .nei ? .nei : .delvis
        }
        if p.passer == .ja { return .ja }
        if p.gpu.mangler > 0 { return .mangler(p.gpu.mangler) }
        return p.ram.mangler > 0 ? .lite : p.passer == .nei ? .nei : .delvis
    }

    /// Linja over knappen, og om noe er i veien
    var plasslinje: (tekst: String, advarsel: Bool) {
        if let f = proevfeil { return ("Fikk ikke regnet ut plassen. \(f.tekst) Feilkode \(f.kode)", true) }
        guard let p = plassen else { return ("Regner ut plassen", false) }
        let g = p.samlet.gpu, r = p.samlet.ram, slutt = p.kanLastes ? "Går, men tregere." : "Lukk noe først."
        if !p.hindringer.isEmpty { return (p.hindringer.map { $0.tekst + ($0.kode == "HOLDT" ? " Trykk på navnet og slå av «Hold lastet»." : " Vent til den er ferdig.") }.joined(separator: " "), true) }
        if huk.inn.isEmpty { return ("Da blir \(Norsk.tall(g.igjen > 0 ? g.igjen : g.ledig)) GB ledig på skjermkortet.", false) }
        if r.mangler > 0 { return ("Mangler \(Norsk.tall(r.mangler)) GB minne. \(slutt)", true) }
        if p.samlet.passer == .ja { return ("Får plass. \(Norsk.tall(g.igjen)) GB blir igjen." + (p.samlet.nedlastingGb > 0 ? " Henter \(Norsk.tall(p.samlet.nedlastingGb)) GB først." : ""), false) }
        return ("Mangler \(Norsk.tall(g.mangler)) GB på skjermkortet. \(slutt)", true)
    }
    /// Knappen sier hele handlingen
    var utvalgsknapp: String {
        func navnet(_ l: [String]) -> String { l.count == 1 ? navn(l) : "\(l.count) modeller" }
        if huk.inn.isEmpty { return "Last ut \(navnet(huk.ut))" }
        let henter = huk.inn.contains { tilstand?.modell($0)?.status != .nedlastet }
        return (henter ? "Last ned og inn " : "Last inn ") + navnet(huk.inn) + (huk.ut.isEmpty ? "" : ", og ta ut \(navnet(huk.ut))")
    }

    func lastValgte() {
        guard !huk.tomt, lasterFlere == nil, !senderUtvalg else { return }
        if let f = huk.inn.first(where: { tilstand?.modell($0)?.type == .tekst && !usensurert($0) }) { valg.skrivTil = f }
        if let f = huk.inn.first(where: usensurert) ?? (ink != nil ? huk.inn.first(where: { tilstand?.modell($0)?.type == .tekst }) : nil) { inkModell = f }
        lastFlere(utvalg())
    }
    func lastFlere(_ u: Utvalg) {
        guard let t = tjeneste else { return }
        senderUtvalg = true
        Task { [weak self] in
            do { try await t.post("last-flere", u) } catch {
                let f = Motorfeil.av(error)
                if self?.kanIkke(f) != true { self?.vis(f, .modeller) { [weak self] in self?.lastFlere(u) } }
            }
            self?.senderUtvalg = false
        }
    }
    func avbrytFlere() { gjor("avbryt-flere", [:], .modeller) }
}
