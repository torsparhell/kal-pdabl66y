import Foundation

/// En melding han har skrevet mens modellen svarte (Tor 30.12.2026). Den venter under svaret og sendes når svaret er ferdig.
struct Koet: Identifiable, Equatable, Sendable {
    var id = UUID().uuidString.lowercased()
    var utkast: Utkast
    /// Sendes ikke av seg selv: han stoppet svaret, svaret feilet, eller appen ble startet på nytt midt i det
    var holdt = false

    init(_ utkast: Utkast) { self.utkast = utkast }
    init?(_ j: JSONVerdi) {
        guard let o = j.somObjekt, let id = o["id"]?.somTekst, let u = o["utkast"] else { return nil }
        self.id = id
        utkast = Utkast(u)
        holdt = o["holdt"]?.somBool ?? false
    }
    var json: JSONVerdi { .objekt(["id": .tekst(id), "utkast": utkast.json, "holdt": .bool(holdt)]) }
}

/// Køen: per samtale, i den rekkefølgen han skrev. Inkognito ligger bare i minnet.
extension Motor {
    func lesKo() {
        guard let o: JSONVerdi = lager.les("ko"), let samtaler = o.somObjekt else { return }
        for (id, j) in samtaler where !Self.erInk(id) {
            var liste = (j.somListe ?? []).compactMap(Koet.init)
            // Ble appen lukket midt i et svar, sender vi ikke av oss selv: han velger
            if let v = post(id)?.samtale.meldinger.last?.varianter.last, v.status != .ferdig {
                for i in liste.indices { liste[i].holdt = true }
            }
            if !liste.isEmpty { ko[id] = liste }
        }
    }
    func lagreKo() {
        let o = ko.filter { !Self.erInk($0.key) && !$0.value.isEmpty }.mapValues { JSONVerdi.liste($0.map(\.json)) }
        lager.lagre(JSONVerdi.objekt(o), som: "ko")
    }

    func koLegg(_ u: Utkast, i id: String) {
        ko[id, default: []].append(Koet(u))
        lagreKo()
    }
    /// Krysset. Gir tilbake en handling som angrer.
    func koFjern(_ kid: String, i id: String) -> (@MainActor () -> Void)? {
        guard let n = ko[id]?.firstIndex(where: { $0.id == kid }), let k = ko[id]?.remove(at: n) else { return nil }
        if ko[id]?.isEmpty == true { ko[id] = nil }
        lagreKo()
        return { [weak self] in
            guard let self, self.post(id) != nil else { return }
            var l = self.ko[id] ?? []
            l.insert(k, at: min(n, l.count))
            self.ko[id] = l
            self.lagreKo()
        }
    }

    /// «Send nå»: stopper svaret som skrives, og sender denne. false når den må vente likevel.
    @discardableResult
    func koSendNaa(_ kid: String, i id: String) -> Bool {
        guard var l = ko[id], let n = l.firstIndex(where: { $0.id == kid }) else { return false }
        var k = l.remove(at: n)
        k.holdt = false
        l.insert(k, at: 0)
        ko[id] = l
        lagreKo()
        if svarer(id) {
            koTvang.insert(id)
            stopp(id)
            return true
        }
        return sendKoet(kid, i: id, avSegSelv: false)
    }

    /// Sender den første som ikke holdes igjen, i hver samtale som er ledig
    func sjekkKo() {
        for (id, liste) in ko {
            if let k = liste.first(where: { !$0.holdt }) { sendKoet(k.id, i: id, avSegSelv: true) }
        }
    }

    /// Et svar (eller en rydding) i samtalen er over. Ble det stoppet eller feilet, sendes ingenting av seg selv.
    func koEtterSvar(_ id: String, stoppet: Bool) {
        if koTvang.remove(id) != nil {
            if let k = ko[id]?.first { sendKoet(k.id, i: id, avSegSelv: false) }
        } else if stoppet, var l = ko[id] {
            for i in l.indices { l[i].holdt = true }
            ko[id] = l
            lagreKo()
        }
    }

    @discardableResult
    private func sendKoet(_ kid: String, i id: String, avSegSelv: Bool) -> Bool {
        // Inkognito sendes bare mens den er framme, så bilder aldri går innom bildehjelperen og riktig modell velges
        guard koblet, !svarer(id), !Self.erInk(id) || ink?.id == id, post(id) != nil, let n = ko[id]?.firstIndex(where: { $0.id == kid }), let u = ko[id]?[n].utkast else { return false }
        let bilder = u.vedlegg.contains { $0.type == .bilde }
        let maal: String
        if Self.erInk(id) == (ink != nil), let b = bildemodell { maal = b.id }
        else if let m = mottaker(ink: Self.erInk(id)), m.erKlar, !bilder || serBilder(m.id) { maal = m.id }
        else { return false }
        ko[id]?.remove(at: n)
        if ko[id]?.isEmpty == true { ko[id] = nil }
        lagreKo()
        sendNaa(id, u, maal, fraKo: true)
        // Kom den av seg selv, skal siden ikke hoppe fra det han leser
        fraKoen = avSegSelv ? id : nil
        return true
    }
}
