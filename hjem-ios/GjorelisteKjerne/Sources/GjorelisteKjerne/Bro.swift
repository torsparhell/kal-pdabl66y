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

    public static func kryss(_ id: String) async -> Bool {
        guard let s = Holder.shared.store, let t = s.tasks.first(where: { $0.id == id }) else { return false }
        await s.complete(t)
        return true
    }
    /// Angrer den siste avkryssingen, når den gjaldt denne oppgaven
    public static func angre(_ id: String) async -> Bool {
        guard let s = Holder.shared.store, let u = s.undoItem, u.prev?.id == id else { return false }
        await s.undo(u)
        return true
    }
    /// Nytt gjøremål. Svarer med id-en.
    public static func ny(_ tekst: String) async -> String? { await Holder.shared.store?.add(tekst) }
    public static func fjern(_ id: String) async -> Bool {
        guard let s = Holder.shared.store, let u = s.undoItem, u.prev == nil else { return false }
        await s.undo(u)
        return true
    }
}
