import Combine
import Foundation

/// Gjørelista som data, til fliser som tegnes av React Native i Hjem (Tor 28.12.2026). Samme liste, kø og Angre som i flisa.
@MainActor
public enum GjorelisteBro {
    /// Noe i lista er endret
    public static let endret = PassthroughSubject<Void, Never>()
    private static var lytter: AnyCancellable?
    private static var lagerlytter: AnyCancellable?

    public static var feil: String? { Holder.shared.feil }

    /// Holder lista fersk så lenge den er ønsket
    public static func hold(_ okt: @escaping () async throws -> HjemOkt) async {
        if API.vert == nil { API.vert = okt }
        if lytter == nil {
            lytter = Holder.shared.$store.sink { s in
                lagerlytter = s?.objectWillChange.sink { _ in endret.send() }
                endret.send()
            }
        }
        await Holder.shared.hold()
    }

    /// Åpne gjøremål og husarbeid i samme rekkefølge som i appen, og det som er gjort i dag
    public static func data() -> [[String: Any]]? {
        guard let s = Holder.shared.store else { return nil }
        let hus = s.fonteneForfalt() + s.choreList(), husId = Set(hus.map(\.id))
        let andre = s.todoList().filter { !husId.contains($0.id) && !s.isChore($0) }
        func rad(_ t: TaskRow, husarbeid: Bool, gjort: Bool) -> [String: Any] {
            let deler = Store.todyTittel(t.t).0.components(separatedBy: " · ")
            var o: [String: Any] = ["id": t.id, "tekst": deler[0], "poeng": s.pts(t), "husarbeid": husarbeid]
            if deler.count == 2 { o["rom"] = deler[1] }
            o["prosjekt"] = t.p; o["frist"] = t.frist ?? t.d; o["minutter"] = t.m
            if gjort { o["gjort"] = ISO8601DateFormatter.flex(t.done_at ?? "").map { ($0.timeIntervalSince1970 * 1000).rounded() } ?? 0; o["av"] = t.gjort_av }
            return o
        }
        return hus.map { rad($0, husarbeid: true, gjort: false) } + andre.map { rad($0, husarbeid: false, gjort: false) }
            + s.doneToday().map { rad($0, husarbeid: s.isChore($0), gjort: true) }
    }

    /// Poeng, dagsmål og Hjemme-ringen
    public static func tall() -> [String: Any]? {
        guard let s = Holder.shared.store else { return nil }
        let st = s.todayStats(), h = s.hjemmeStatus(), m = s.malStatus()
        return ["poeng": st.p, "gjort": st.n, "hjemmeGjort": h.gjort, "hjemmeMal": h.mal, "mal": m.mal, "naadd": m.nadd, "ukasBeste": s.weekBest()]
    }

    /// Alt toppen av Gjøreliste viser: dagsmålet, ajour og det som er kommet siden sist
    public static func poeng() -> [String: Any]? {
        guard let s = Holder.shared.store else { return nil }
        let st = s.todayStats(), h = s.hjemmeStatus(), m = s.malStatus()
        var o: [String: Any] = ["idag": st.p, "gjort": st.n, "nadd": m.nadd, "ukasBeste": s.weekBest(), "topp": s.settings.topp,
                                "maal": ["verdi": m.verdi, "maal": m.mal, "enhet": s.aktiv(.dagsmal) ? "oppgaver" : "poeng", "tekst": m.tekst],
                                "hjemmeGjort": h.gjort, "hjemmeMaal": h.mal, "andre": s.andreTing(on: s.today).antall]
        if s.aktiv(.ajour) { o["ajour"] = ["tekst": s.ajourTekst(), "linje": s.ajourLinje()] }
        if let x = s.sidenSist, x.dag == s.today { o["sidenSist"] = ["pluss": x.pluss, "ny": x.ny] }
        return o
    }

    /// Kjedene: oppvask, klesvask, søppel og fontenen, med stegene slik de står i Gjøreliste
    public static func kjeder() -> [[String: Any]]? {
        guard let s = Holder.shared.store else { return nil }
        return Chains.groups.map { g in
            let alle = Chains.chains(in: g.id)
            var steg: [[String: Any]] = [], bonus: [[String: Any]] = []
            for c in alle {
                let runde = s.displayRun(c)
                for x in c.steps {
                    let slag = s.stepKind(x.id, run: runde)
                    var o: [String: Any] = ["id": x.id, "navn": x.title, "symbol": x.symbol, "poeng": s.stepPoints(x)]
                    if let slag { o["gjort"] = true; if let m = Chains.kindLabel[slag] { o["merke"] = slag == "elisabeth" ? "Elisabeth" : m } }
                    steg.append(o)
                }
                if c.bonus > 0 {
                    let tekst = alle.count > 1 ? c.steps.map(\.title).joined(separator: " og ") : "alle \(c.steps.count)"
                    bonus.append(["tekst": "\(tekst): +\(c.bonus)", "tatt": s.bonusEarned(c, run: runde)])
                }
            }
            return ["id": g.id, "navn": g.name, "symbol": g.symbol, "venter": s.groupHasOpenRun(g.id), "steg": steg, "bonus": bonus]
        }
    }
    /// Det Hjemme kan angre, etter id-en til oppgaven eller steget. Lista selv husker bare det siste, i tre sekunder.
    private static var angrepunkter = Angrefrister<UndoItem>()
    private static func husk(_ id: String, _ s: Store, før: UUID?) -> Bool {
        guard let u = s.undoItem, u.id != før else { return false }
        let nr = angrepunkter.legg(id, u)
        Task { try? await Task.sleep(for: .seconds(angretid)); _ = angrepunkter.utløp(nr) }
        return true
    }
    public static let angretid = 21.0
    public static func kanAngres(_ id: String) -> Bool { angrepunkter.finnes(id) }
    /// Kontoen er logget ut: ingenting av det gamle kan angres på den neste
    static func glemAngre() { _ = angrepunkter.tøm() }
    /// Angrer akkurat denne avkryssingen, steget eller det nye gjøremålet. false: for sent.
    public static func angre(_ id: String) async -> Bool {
        guard let s = Holder.shared.store, let u = angrepunkter.angre(id) else { return false }
        await s.undo(u)
        return true
    }

    /// Ett steg i en kjede. Angre er den vanlige bobla i lista.
    public static func steg(_ id: String) async -> Bool {
        guard let s = Holder.shared.store, Chains.step(id) != nil else { return false }
        let før = s.undoItem?.id
        await s.logStep(id)
        _ = husk(id, s, før: før)
        return true
    }

    /// Plakaten på fridager, eller nil når den er nede
    public static func plakat() -> [String: Any]? {
        guard let s = Holder.shared.store, let p = s.plakat else { return nil }
        return ["tittel": p.tittel, "symbol": p.symbol, "oppgaver": s.plakatOppgaver.map { ["id": $0.id, "tittel": $0.t] }]
    }
    public static func settPlakat(nede: Bool) { Holder.shared.store?.settPlakat(nede: nede) }

    /// Det som kan angres i gjørelista nå, til «Nylig gjort» i Hjem. nil til lista er i gang.
    public static var angrepunkt: AnyPublisher<(id: String, ny: Bool)?, Never>? {
        Holder.shared.store?.$undoItem.map { $0.map { (id: $0.id.uuidString, ny: $0.prev == nil) } }.eraseToAnyPublisher()
    }
    public static func angre(punkt: String) async {
        guard let s = Holder.shared.store, let u = s.undoItem, u.id.uuidString == punkt else { return }
        await s.undo(u)
    }

    public static func kryss(_ id: String) async -> Bool {
        guard let s = Holder.shared.store, let t = s.tasks.first(where: { $0.id == id }) else { return false }
        let før = s.undoItem?.id
        await s.complete(t)
        _ = husk(id, s, før: før)
        return true
    }
    /// Nytt gjøremål. Svarer med id-en.
    public static func ny(_ tekst: String) async -> String? {
        guard let s = Holder.shared.store else { return nil }
        let før = s.undoItem?.id
        guard let id = await s.add(tekst) else { return nil }
        _ = husk(id, s, før: før)
        return id
    }
}
