import Foundation

/// Det appen vet om en samtale på enheten uten å ha den i minnet
struct Lokalt: Equatable, Sendable { var hode: Samtalehode; var grunnlag: String?; var skitten: Bool }

struct Soketreff: Identifiable, Equatable, Sendable { var id: String; var tittel: String; var endret: String; var utdrag: String; var melding: Int? }

extension Motor {
    /// Samtalen skrivefeltet hører til: den åpne, eller den nye som ikke finnes ennå
    var utkastId: String { ink?.id ?? valg.samtale ?? valg.ny }

    func startSamtaler() {
        if let id = valg.samtale { apen = post(id)?.samtale; if apen == nil { valg.samtale = nil } }
        bytterUtkast = true; utkast = lager.utkast(utkastId); bytterUtkast = false
        ventelyd = lager.les("lyd") ?? []
        lesKo()
        Task { [weak self, lager] in
            let alle = await lager.alle()
            guard let self else { return }
            for l in alle where self.lokale[l.samtale.id] == nil { self.lokale[l.samtale.id] = Lokalt(hode: l.samtale.hode, grunnlag: l.grunnlag, skitten: l.skitten) }
            self.nyListe()
            if self.koblet { await self.synk() }
        }
    }

    func post(_ id: String) -> Lagret? {
        if let p = poster[id] { return p }
        guard !Self.erInk(id), let p = lager.hent(id) else { return nil }
        poster[id] = p
        return p
    }

    func nyListe() {
        var h = fjerne
        for (id, l) in lokale { h[id] = l.hode }
        for id in valg.slettet { h[id] = nil }
        let ny = h.values.sorted { $0.endret > $1.endret }
        if ny != liste { liste = ny }
    }

    // MARK: Åpne, endre, slette

    /// nil = startsiden med en ny samtale
    func aapne(_ id: String?) {
        guard id != valg.samtale || ink != nil else { return }
        if ink != nil { lukkInk() } else { lagreUtkast() }
        for i in poster.keys where !svarer(i) && i != id { poster[i] = nil }
        valg.samtale = id
        if let id { valg.ulest.removeAll { $0 == id } }
        apen = id.flatMap { post($0)?.samtale }
        bytterUtkast = true; utkast = lager.utkast(utkastId); bytterUtkast = false
        if id == nil { velg(nySamtale: true) }
        guard let id, !svarer(id) else { return }
        Task { await friskOpp(id) }
    }
    /// Henter samtalen på nytt fra PC-en hvis den er endret der
    func friskOpp(_ id: String) async {
        guard let t = tjeneste, post(id)?.skitten != true else { return }
        do {
            guard let s = try await t.samtale(id) else { return }
            guard !svarer(id), poster[id]?.skitten != true, poster[id]?.samtale.endret != s.endret else { return }
            settFraServer(s)
        } catch {
            if post(id) == nil { vis(Motorfeil.av(error), .samtaler) { [weak self] in Task { await self?.friskOpp(id) } } }
        }
    }
    private func settFraServer(_ s: Samtale) {
        let l = Lagret(samtale: s, grunnlag: s.endret, skitten: false)
        if poster[s.id] != nil || valg.samtale == s.id { poster[s.id] = l }
        lokale[s.id] = Lokalt(hode: s.hode, grunnlag: s.endret, skitten: false)
        lager.lagre(l)
        if valg.samtale == s.id { fraKoen = s.id; apen = s }   // hentet fra PC-en: siden skal ikke flytte seg
        nyListe()
    }

    func endre(_ id: String, lagre: Bool = true, _ f: (inout Samtale) -> Void) {
        guard var p = post(id) else { return }
        f(&p.samtale)
        p.skitten = true
        poster[id] = p
        if apenId == id { apen = p.samtale }
        if lagre { lagreSamtale(id) }
    }
    func lagreSamtale(_ id: String) {
        guard var p = poster[id], p.skitten else { return }
        p.samtale.endret = Tid.naa()
        poster[id] = p
        if apenId == id { apen?.endret = p.samtale.endret }
        if Self.erInk(id) { return }
        lokale[id] = Lokalt(hode: p.samtale.hode, grunnlag: p.grunnlag, skitten: true)
        lager.lagre(p)
        nyListe()
    }
    /// Setter inn en samtale som ikke finnes fra før (ny, gren, angret sletting)
    func leggInn(_ s: Samtale) {
        guard !Self.erInk(s.id) else { return }
        poster[s.id] = Lagret(samtale: s, grunnlag: nil, skitten: true)
        valg.slettet.removeAll { $0 == s.id }
        lagreSamtale(s.id)
    }

    /// En ny samtale med innholdet klart i skrivefeltet. Det som sto på startsiden, blir stående der.
    func nySamtale(_ tittel: String, _ u: Utkast) {
        var s = Samtale()
        s.tittel = Samtale.lagTittel(tittel)
        leggInn(s)
        aapne(s.id)
        settUtkast(u, i: s.id)
    }
    func giNavn(_ id: String, _ tittel: String) {
        let t = tittel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        endre(id) { $0.tittel = t }
        Task { await synk() }
    }
    /// Gir samtalen tilbake, så den kan angres
    func slett(_ id: String) -> Samtale? {
        guard !svarer(id) else { return nil }
        let s = post(id)?.samtale
        poster[id] = nil; lokale[id] = nil; fjerne[id] = nil
        if !valg.slettet.contains(id) { valg.slettet.append(id) }
        valg.rull[id] = nil; valg.ulest.removeAll { $0 == id }
        koSlettet[id] = ko.removeValue(forKey: id); lagreKo()
        if valg.samtale == id { aapne(nil) }
        lager.slett(id)
        nyListe()
        Task { await synk() }
        return s
    }
    func angreSlett(_ s: Samtale) {
        leggInn(s)
        if let k = koSlettet.removeValue(forKey: s.id) { ko[s.id] = k; lagreKo() }
        Task { await synk() }
    }
    func settUlest(_ id: String, _ ulest: Bool) {
        if ulest { if !valg.ulest.contains(id) { valg.ulest.append(id) } } else { valg.ulest.removeAll { $0 == id } }
    }

    /// Ny samtale med alt til og med denne meldingen
    func nyGren(fra melding: Int) {
        guard ink == nil, let a = apen, a.meldinger.indices.contains(melding) else { return }
        var g = a.gren(til: melding)
        // Så han ser at han står i en kopi
        if !g.tittel.isEmpty, !g.tittel.hasPrefix("Kopi: ") { g.tittel = "Kopi: " + g.tittel }
        leggInn(g)
        aapne(g.id)
        Task { await synk() }
    }

    // MARK: Utkast og rulling

    func utkastEndret() {
        guard !bytterUtkast, ink == nil else { return }
        let id = utkastId
        utsatt.snart("u-" + id) { [weak self] in guard let self, self.utkastId == id else { return }; self.lager.lagreUtkast(self.utkast, id) }
    }
    func lagreUtkast() { guard ink == nil else { return }; utsatt.avbryt("u-" + utkastId); lager.lagreUtkast(utkast, utkastId) }
    func settUtkast(_ u: Utkast, i id: String) {
        if Self.erInk(id) { if id == ink?.id { utkast = u } else { inkutkast[id] = u.tomt ? nil : u }; return }
        if id == utkastId { utkast = u; lagreUtkast() } else { lager.lagreUtkast(u, id) }
    }
    func rullet(_ melding: Int, bunn: Bool) {
        guard ink == nil, let id = valg.samtale else { return }
        valg.rull[id] = .init(melding: melding, bunn: bunn)
    }
    func lagreAlt() { utsatt.altNa(); lagreUtkast(); for i in kjorende.keys { lagreSamtale(i) }; lager.ferdig() }

    // MARK: Lik på PC-en og her

    /// Sender det som er endret her, og henter det som er endret på PC-en. Én om gangen.
    func synk() async {
        if synker {
            synkIgjen = true
            while synker { try? await Task.sleep(for: .milliseconds(30)) }
            return
        }
        guard let t = tjeneste else { return }
        synker = true
        defer { synker = false }
        repeat {
            synkIgjen = false
            do { try await enSynk(t) } catch {
                Motorfeil.av(error).logg(.samtaler)   // prøves igjen ved neste kontakt
                return
            }
        } while synkIgjen
    }

    private func enSynk(_ t: Tjeneste) async throws {
        for id in valg.slettet {
            try await t.slett(id)
            // Angret mens vi slettet: da ligger den i `lokale` igjen og sendes under
            valg.slettet.removeAll { $0 == id }
        }
        var paaPC = Dictionary(try await t.samtaler().map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for (id, l) in lokale where l.skitten && !svarer(id) {
            try await send(id, t, paaPC[id])
            // Lista ble hentet før denne ble sendt. Uten dette så den ut som slettet på PC-en, og forsvant her.
            if let n = lokale[id], !n.skitten { paaPC[id] = n.hode }
        }
        for (id, l) in lokale where !l.skitten && l.grunnlag != nil && paaPC[id] == nil && id != valg.samtale && !valg.slettet.contains(id) {
            lokale[id] = nil; poster[id] = nil; lager.slett(id); valg.ulest.removeAll { $0 == id }   // slettet på PC-en
        }
        fjerne = paaPC
        nyListe()
        // De nyeste ligger på enheten, så de kan leses uten nett
        for h in paaPC.values.sorted(by: { $0.endret > $1.endret }).prefix(60) where !valg.slettet.contains(h.id) && !svarer(h.id) {
            if let l = lokale[h.id], l.skitten || l.grunnlag == h.endret { continue }
            if let s = try await t.samtale(h.id), lokale[h.id]?.skitten != true, !svarer(h.id) { settFraServer(s) }   // han kan ha sendt mens den ble hentet
        }
    }

    private func send(_ id: String, _ t: Tjeneste, _ fjern: Samtalehode?) async throws {
        guard let p = post(id), p.skitten else { return }
        if let fjern, fjern.endret != p.grunnlag, let s = try await t.samtale(id) {
            switch Samtale.flett(lokal: p.samtale, server: s, grunnlag: p.grunnlag) {
            case .lokal: break
            case .server: poster[id]?.skitten = false; settFraServer(s); return
            case .begge:
                var kopi = Samtale()
                kopi.tittel = p.samtale.tittel; kopi.meldinger = p.samtale.meldinger; kopi.ekstra = p.samtale.ekstra
                poster[id]?.skitten = false
                settFraServer(s)
                leggInn(kopi)
                synkIgjen = true
                return
            }
        }
        // `basis` sier hvilken utgave denne bygger på. Uten den fletter PC-en, så ingenting slettes (Tor 1.1.2027).
        var u = p.samtale
        u.ekstra["basis"] = .av(fjern?.endret)
        try await t.lagre(u)
        guard var n = poster[id] else { return }
        n.grunnlag = p.samtale.endret
        n.skitten = n.samtale.endret != p.samtale.endret
        poster[id] = n
        lokale[id] = Lokalt(hode: n.samtale.hode, grunnlag: n.grunnlag, skitten: n.skitten)
        lager.lagre(n)
        if id != valg.samtale, !svarer(id), !n.skitten { poster[id] = nil }
    }

    // MARK: Søk

    /// Søker i alt som ligger på enheten, også uten nett. Alle ordene må være med.
    func sok(_ s: String) async -> [Soketreff] {
        let ord = s.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !ord.isEmpty else { return [] }
        let slettet = Set(valg.slettet)
        return await Self.sok(ord, i: await lager.alle().filter { !slettet.contains($0.samtale.id) }.map(\.samtale))
    }
    nonisolated static func sok(_ ord: [String], i alle: [Samtale]) async -> [Soketreff] {
        func har(_ t: String, _ o: String) -> Bool { t.range(of: o, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        return alle.compactMap { s -> Soketreff? in
            let tekster = s.meldinger.map { m in ([m.tekst] + m.varianter.map(\.tekst) + m.vedlegg.map { $0.navn + " " + $0.tekst }).joined(separator: "\n") }
            guard ord.allSatisfy({ o in har(s.tittel, o) || tekster.contains { har($0, o) } }) else { return nil }
            let nr = tekster.firstIndex { har($0, ord[0]) }
            return Soketreff(id: s.id, tittel: s.tittel, endret: s.endret, utdrag: nr.map { utdrag(tekster[$0], ord[0]) } ?? "", melding: nr)
        }.sorted { $0.endret > $1.endret }
    }
    nonisolated static func utdrag(_ t: String, _ o: String) -> String {
        guard let r = t.range(of: o, options: [.caseInsensitive, .diacriticInsensitive]) else { return "" }
        var fra = t.index(r.lowerBound, offsetBy: -40, limitedBy: t.startIndex) ?? t.startIndex
        if fra != t.startIndex, let m = t[fra..<r.lowerBound].firstIndex(where: \.isWhitespace) { fra = t.index(after: m) }
        let til = t.index(r.upperBound, offsetBy: 90, limitedBy: t.endIndex) ?? t.endIndex
        return t[fra..<til].split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
