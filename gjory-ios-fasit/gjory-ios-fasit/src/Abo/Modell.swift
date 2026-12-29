import Foundation

// LÅST FIL: typene er gitt og kan ikke endres.
/// En dato uten klokkeslett og tidssone.
struct Dag: Hashable, Comparable, Codable, CustomStringConvertible {
    let aar: Int, maaned: Int, dag: Int
    init(_ aar: Int, _ maaned: Int, _ dag: Int) { self.aar = aar; self.maaned = maaned; self.dag = dag }
    /// «2027-01-31». nil når datoen ikke finnes.
    init?(_ tekst: String) {
        let d = tekst.split(separator: "-", omittingEmptySubsequences: false)
        guard d.count == 3, d[0].count == 4, d[1].count == 2, d[2].count == 2, let a = Int(d[0]), let m = Int(d[1]), let g = Int(d[2]), (1...12).contains(m), g >= 1, g <= Dag.antall(a, m) else { return nil }
        self.init(a, m, g)
    }
    var description: String { String(format: "%04d-%02d-%02d", aar, maaned, dag) }
    static func < (a: Dag, b: Dag) -> Bool { (a.aar, a.maaned, a.dag) < (b.aar, b.maaned, b.dag) }
    /// Antall dager i måneden.
    static func antall(_ aar: Int, _ maaned: Int) -> Int { [31, aar % 4 == 0 && (aar % 100 != 0 || aar % 400 == 0) ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][maaned - 1] }
    /// Datoen så mange dager senere (eller tidligere, når tallet er negativt).
    func pluss(_ dager: Int) -> Dag { Dag(nummer: nummer + dager) }
    /// Antall dager herfra til en annen dato. Negativt når den andre er tidligere.
    func dager(til: Dag) -> Int { til.nummer - nummer }
    private var nummer: Int { let y = maaned <= 2 ? aar - 1 : aar, e = y / 400, r = y - e * 400, n = (153 * (maaned + (maaned > 2 ? -3 : 9)) + 2) / 5 + dag - 1; return e * 146097 + r * 365 + r / 4 - r / 100 + n }
    private init(nummer z: Int) { let e = z / 146097, d = z - e * 146097, y = (d - d / 1460 + d / 36524 - d / 146096) / 365, n = d - (365 * y + y / 4 - y / 100), p = (5 * n + 2) / 153, m = p < 10 ? p + 3 : p - 9; self.init(y + e * 400 + (m <= 2 ? 1 : 0), m, n - (153 * p + 2) / 5 + 1) }
}
enum Person: String, Codable, CaseIterable { case anna = "Anna", bjorn = "Bjørn"; var navn: String { rawValue } }
enum Hvem: String, Codable, CaseIterable { case begge, annenhver, anna, bjorn }
struct Rom: Identifiable, Hashable, Codable { var id: String; var navn: String }
/// innsats 1 = lett, 2 = middels, 3 = tung. maaneder tom = hele året. tur brukes bare når hvem = .annenhver.
struct Oppgave: Identifiable, Hashable, Codable {
    var id: String, romId: String, navn: String, intervallDager: Int
    var innsats = 1, hvem = Hvem.begge, sistGjort: Dag? = nil, pauset = false, maaneder: Set<Int> = [], tur = Person.anna, slettet = false
}
struct Gjort: Identifiable, Hashable, Codable { var id: String, oppgaveId: String, person: Person, dato: Dag }
struct Ferie: Hashable, Codable { var fra: Dag, til: Dag }
/// Hvor mange oppgaver hver har gjort, for én dag i måneden.
struct DagSum: Hashable { var dag: Int, anna: Int, bjorn: Int }

/// Ett felt som er endret på en oppgave.
enum Felt: Hashable, Codable { case navn(String), intervallDager(Int), innsats(Int), hvem(Hvem), sistGjort(Dag?), pauset(Bool), maaneder(Set<Int>), tur(Person), slettet(Bool), romId(String) }
/// Én endring som sendes til tjeneren. endreOppgave har bare feltene som faktisk er endret.
enum Endring: Hashable, Codable { case nyttRom(Rom), nyOppgave(Oppgave), endreOppgave(id: String, felt: [Felt]), nyGjort(Gjort), slettGjort(id: String) }
struct Innhold: Hashable, Codable {
    var rom: [Rom] = [], oppgaver: [Oppgave] = [], gjort: [Gjort] = []
    /// Innholdet etter én endring. Tjeneren bruker den samme.
    func med(_ e: Endring) -> Innhold {
        var i = self
        switch e {
        case .nyttRom(let r): if !rom.contains(where: { $0.id == r.id }) { i.rom.append(r) }
        case .nyOppgave(let o): if !oppgaver.contains(where: { $0.id == o.id }) { i.oppgaver.append(o) }
        case .endreOppgave(let id, let felt): if let n = oppgaver.firstIndex(where: { $0.id == id }) { for f in felt { i.oppgaver[n].sett(f) } }
        case .nyGjort(let g): if !gjort.contains(where: { $0.id == g.id }) { i.gjort.append(g) }
        case .slettGjort(let id): i.gjort.removeAll { $0.id == id }
        }
        return i
    }
}
extension Oppgave {
    mutating func sett(_ f: Felt) {
        switch f {
        case .navn(let v): navn = v
        case .intervallDager(let v): intervallDager = v
        case .innsats(let v): innsats = v
        case .hvem(let v): hvem = v
        case .sistGjort(let v): sistGjort = v
        case .pauset(let v): pauset = v
        case .maaneder(let v): maaneder = v
        case .tur(let v): tur = v
        case .slettet(let v): slettet = v
        case .romId(let v): romId = v
        }
    }
}

/// Den delte databasen. Kaster en feil når nettet er borte.
protocol Tjener: Sendable { func send(_ e: Endring) async throws; func hent() async throws -> Innhold }
struct NettFeil: Error {}
/// Falsk tjener, delt av flere telefoner. Svarer etter `forsinkelse` millisekunder, som en ekte.
actor MinneTjener: Tjener {
    private(set) var innhold: Innhold, mottatt: [Endring] = []
    private var nede = false, forsinkelse = 0, nokkel: String?
    init(_ innhold: Innhold = Innhold(), nokkel: String? = nil) { self.innhold = innhold; self.nokkel = nokkel }
    func sett(nede: Bool) { self.nede = nede }
    func sett(forsinkelse: Int) { self.forsinkelse = forsinkelse }
    func hent() async throws -> Innhold { try await nett(); return innhold }
    func send(_ e: Endring) async throws { try await nett(); mottatt.append(e); innhold = innhold.med(e); if let nokkel { UserDefaults.standard.set(try? JSONEncoder().encode(innhold), forKey: nokkel) } }
    private func nett() async throws { if forsinkelse > 0 { try await Task.sleep(for: .milliseconds(forsinkelse)) }; if nede { throw NettFeil() } }
}

/// Oppdiktede eksempeldata.
enum Eksempel {
    static func innhold(_ iDag: Dag) -> Innhold {
        let rom = [Rom(id: "k", navn: "Kjøkken"), Rom(id: "s", navn: "Stue"), Rom(id: "b", navn: "Bad"), Rom(id: "u", navn: "Ute")]
        let o = [
            Oppgave(id: "k1", romId: "k", navn: "Tørke benker", intervallDager: 1, sistGjort: iDag), Oppgave(id: "k2", romId: "k", navn: "Rengjøre vask", intervallDager: 7, hvem: .annenhver, sistGjort: iDag.pluss(-9), tur: .bjorn),
            Oppgave(id: "k3", romId: "k", navn: "Vaske ovnen", intervallDager: 60, innsats: 3, hvem: .bjorn, sistGjort: iDag.pluss(-20)), Oppgave(id: "s1", romId: "s", navn: "Støvsuge stua", intervallDager: 7, innsats: 2, hvem: .annenhver, sistGjort: iDag.pluss(-7), tur: .anna),
            Oppgave(id: "s2", romId: "s", navn: "Vanne planter", intervallDager: 5, hvem: .anna, sistGjort: iDag.pluss(-2)), Oppgave(id: "b1", romId: "b", navn: "Vaske toalettet", intervallDager: 7, innsats: 2),
            Oppgave(id: "b2", romId: "b", navn: "Bytte håndklær", intervallDager: 4, sistGjort: iDag.pluss(-3)), Oppgave(id: "u1", romId: "u", navn: "Klippe plenen", intervallDager: 10, innsats: 3, hvem: .bjorn, sistGjort: iDag.pluss(-100), maaneder: [5, 6, 7, 8, 9]),
            Oppgave(id: "u2", romId: "u", navn: "Rydde boden", intervallDager: 90, innsats: 3, sistGjort: iDag.pluss(-30), pauset: true)]
        let g = (0...120).filter { $0 % 3 != 1 }.enumerated().map { n, d -> Gjort in let x = o[n % 7], dato = iDag.pluss(-d); return Gjort(id: "g\(n)", oppgaveId: (x.sistGjort.map { $0 >= dato } ?? false) ? x.id : "k1", person: n % 5 < 3 ? .anna : .bjorn, dato: dato) } // aldri en Gjort som er nyere enn sistGjort
        return Innhold(rom: rom, oppgaver: o, gjort: g)
    }
}
