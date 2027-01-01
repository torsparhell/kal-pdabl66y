import Foundation

/// En inkognito-samtale på PC-en
struct Inkhode: Decodable, Equatable, Sendable, Identifiable {
    var id: String, tittel: String
    var slettes: Date?
    var lagret: Bool
    /// Utgaven tjenesten har, og om den måtte flette inn det appen sendte
    var rev: Int?
    var flettet = false
    enum N: String, CodingKey { case id, tittel, slettes, lagret, rev, flettet }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: N.self)
        id = try c.decode(String.self, forKey: .id); tittel = c.verdi(.tittel, ""); slettes = c.valgfri(.slettes, String.self).flatMap(Tid.tolk)
        // true/false for de åpne, tidspunktet i lista over lagrede
        lagret = c.valgfri(.lagret, Bool.self) ?? (c.valgfri(.lagret, String.self) != nil)
        rev = c.valgfri(.rev); flettet = c.verdi(.flettet, false)
    }
}

/// Inkognito (Tor 27.12.2026): samtalen finnes bare i minnet, her og på PC-en. Den går ALDRI gjennom `Lager`, `valg`, widgeten, låst
/// skjerm, Siri, søket eller feilloggen, heller ikke tittel, utkast, vedlegg og lyd. «Lagre» lagrer på PC-en, aldri her.
/// Alt som skriver til enheten i Motor, spør `Motor.erInk` først.
extension Motor {
    nonisolated static func erInk(_ id: String) -> Bool { id.hasPrefix("ink-") }
    /// Samtalen som er framme, også i inkognito
    var apenId: String? { ink?.id ?? valg.samtale }
    /// Uten dette i tjenesten vises ikke de usensurerte modellene i det hele tatt
    var harInkognito: Bool { tilstand?.innstillinger.inkognitoTimer != nil }
    func usensurert(_ id: String) -> Bool { tilstand?.modell(id)?.bareInkognito ?? false }

    func hentInkliste() async {
        guard harInkognito, koblet, let t = tjeneste else { return }
        do {
            inkliste = try await t.inkognito()
            inklagret = try await t.inkognitoLagret()
        } catch { vis(Motorfeil.av(error), .inkognito) }
    }

    /// Ny og tom, eller en lagret som åpnes videre. true når den er framme.
    func nyInk(fra: String? = nil) async -> Bool {
        guard let t = tjeneste else { return false }
        do {
            let h = try await t.nyInkognito(fra: fra)
            return fra == nil ? visInk(h, Samtale(id: h.id)) : await aapneInk(h.id)
        } catch { vis(Motorfeil.av(error), .inkognito); return false }
    }
    /// Bare en usensurert modell er klar (eller på vei): da går meldingen dit, i en ny inkognito (Tor 1.1.2027).
    /// nil når en vanlig modell kan ta den, eller Tor har bedt om å få lastet en. På Mac (Tor 1.1.2027) går modellen på
    /// MacBooken ikke foran den usensurerte på PC-en, med mindre han selv har valgt den.
    var tilInkognito: LastetModell? {
        guard ink == nil, koblet, harInkognito, bildemodell == nil, !svarer(utkastId) else { return nil }
        #if os(macOS)
        if let m = mottaker(ink: false), !m.mac || m.id == valg.skrivTil { return nil }
        #else
        if mottaker(ink: false) != nil { return nil }
        #endif
        if let v = valg.ventende, v.samtale == utkastId, v.modell != nil { return nil }
        return lastetTekst.first { usensurert($0.id) && ($0.erKlar || $0.status == .laster || $0.status == .trapper) }
    }
    /// Flytter det som står i skrivefeltet til en ny inkognito og sender det. Går det ikke, blir teksten stående.
    func sendIInkognito(_ modell: String) async -> Bool {
        guard !gaarTilInk, !utkast.tomt else { return false }
        gaarTilInk = true
        defer { gaarTilInk = false }
        let u = utkast, fra = utkastId
        guard await nyInk() else { return false }
        settUtkast(Utkast(), i: fra)   // det skal ikke bli liggende på enheten
        if valg.ventende?.samtale == fra { valg.ventende = nil }
        inkModell = modell
        utkast = u
        send()
        return true
    }
    /// Forespørselen som gjelder den åpne inkognitosamtalen, eldste først
    var nettforespoersel: Nettforespoersel? {
        guard let i = ink else { return nil }
        return tilstand?.nettforespoersler.first { $0.samtale == i.id && !nettBesvart.contains($0.id) }
    }
    /// omfang: «chat» eller «alltid» godkjenner hele domenet (Tor 1.1.2027, skisse)
    func svarNett(_ f: Nettforespoersel, godkjent: Bool, omfang: String? = nil) async {
        guard let t = tjeneste else { return }
        struct Kall: Encodable { var id: String; var godkjent: Bool; var omfang: String? }
        nettBesvart.insert(f.id)
        do { try await t.post("nett-svar", Kall(id: f.id, godkjent: godkjent, omfang: omfang)) }
        catch {
            nettBesvart.remove(f.id)
            vis(Motorfeil.av(error), .inkognito) { [weak self] in Task { await self?.svarNett(f, godkjent: godkjent, omfang: omfang) } }
        }
    }
    /// Fjerner et domene fra «leses uten å spørre», eller legger det tilbake (Angre)
    func endreNettsted(_ domene: String, fjern: Bool) {
        guard let t = tjeneste else { return }
        struct Kall: Encodable { var domene: String; var fjern: Bool }
        var liste = tilstand?.nettsteder ?? []
        liste.removeAll { $0 == domene }
        if !fjern { liste.append(domene); liste.sort() }
        tilstand?.nettsteder = liste
        Task {
            do { try await t.post("nettsteder", Kall(domene: domene, fjern: fjern)) }
            catch { vis(Motorfeil.av(error), .innstillinger) { [weak self] in self?.endreNettsted(domene, fjern: fjern) } }
        }
    }
    func aapneInk(_ id: String) async -> Bool {
        guard Self.erInk(id), let t = tjeneste else { return false }
        if svarer(id), let s = poster[id]?.samtale, let h = inkliste.first(where: { $0.id == id }) { return visInk(h, s) }
        do {
            let (h, s) = try await t.lesInkognito(id)
            return visInk(h, s)
        } catch {
            let f = Motorfeil.av(error)
            vis(f, .inkognito)
            if f.kode == "INKOGNITO_BORTE" { await hentInkliste() }
            return false
        }
    }
    private func visInk(_ h: Inkhode, _ s: Samtale) -> Bool {
        aapne(nil)
        lagreUtkast()   // det vanlige, før inkognito tar over skrivefeltet
        for i in poster.keys where Self.erInk(i) && !svarer(i) { poster[i] = nil }
        ink = h
        inkrev[h.id] = h.rev
        inkLagretAntall = h.lagret ? s.meldinger.count : 0
        poster[h.id] = Lagret(samtale: s, grunnlag: nil, skitten: false)
        apen = s
        utkast = inkutkast[h.id] ?? Utkast()
        ventPaaSletting()
        sjekkKo()
        return true
    }
    /// Går ut av samtalen. Den ligger på PC-en til tiden er ute.
    func lukkInk() {
        guard let i = ink else { return }
        inkutkast[i.id] = utkast.tomt ? nil : utkast
        ink = nil; inkVenter = false; apen = nil
        inkslett?.cancel(); inkslett = nil
        if !svarer(i.id) { poster[i.id] = nil }
    }
    private func glemInk(_ id: String) {
        inkutkast[id] = nil
        inkbilder = [:]   // resten hentes fra PC-en igjen
        slettetInk = nil
        koSlettet[id] = ko.removeValue(forKey: id)
        inkliste.removeAll { $0.id == id }
        stopp(id)
        if ink?.id == id { utkast = Utkast(); aapne(nil); inkBorte += 1 }   // aapne(nil) henter det vanlige utkastet tilbake
        poster[id] = nil
    }
    func slettInk(_ id: String) {
        guard let t = tjeneste else { return }
        let kopi = poster[id]?.samtale
        glemInk(id)
        // Til angre: innholdet hentes før slettingen, og angre venter på det selv om han trykker med en gang
        let hent = Task { () -> Samtale? in if let kopi { return kopi }; return try? await t.lesInkognito(id).1 }
        slettetInk = hent
        Task { [weak self] in
            _ = await hent.value
            do { try await t.kall("DELETE", "inkognito/" + id) } catch { self?.vis(Motorfeil.av(error), .inkognito) { [weak self] in self?.slettInk(id) } }
            await self?.hentInkliste()
        }
    }
    /// Gjenoppstiller sist slettet inkognito-samtale på PC-en, med ny id. true når den er framme.
    func angreSlettInk() async -> Bool {
        guard let t = tjeneste, let hent = slettetInk else { return false }
        guard var ny = await hent.value else { vis(.forstodIkke, .inkognito); return false }
        let gammel = ny.id
        do {
            let h = try await t.nyInkognito(fra: nil)
            ny.id = h.id
            for i in ny.meldinger.indices { for v in ny.meldinger[i].varianter.indices where ny.meldinger[i].varianter[v].pagaar { ny.meldinger[i].varianter[v].status = .stoppet } }
            try await t.skrivInkognito(ny)
            slettetInk = nil   // først nå: feiler noe over, kan han prøve igjen
            let framme = visInk(h, ny)
            if let k = koSlettet.removeValue(forKey: gammel) { ko[h.id] = k }
            await hentInkliste()
            return framme
        } catch {
            vis(Motorfeil.av(error), .inkognito) { [weak self] in Task { _ = await self?.angreSlettInk() } }
            return false
        }
    }
    func slettInkLagret(_ id: String) {
        guard let t = tjeneste else { return }
        inklagret.removeAll { $0.id == id }
        if ink?.id == id { ink?.lagret = false; inkLagretAntall = 0 }
        Task { [weak self] in
            do { try await t.kall("DELETE", "inkognito-lagret/" + id) } catch { self?.vis(Motorfeil.av(error), .inkognito) { [weak self] in self?.slettInkLagret(id) } }
        }
    }
    var inkErLagret: Bool { ink?.lagret == true && inkLagretAntall == apen?.meldinger.count }
    /// Hele samtalen lagres på PC-en
    func lagreInk() {
        guard let i = ink, let t = tjeneste, !svarer(i.id), let n = apen?.meldinger.count, n > 0 else { return }
        let forrige = sendInk(i.id)
        Task { [weak self] in
            await forrige?.value
            do {
                let h = try await t.lagreInkognito(i.id)
                guard let self, self.ink?.id == i.id else { return }
                self.ink = h; self.inkLagretAntall = n
            } catch { self?.vis(Motorfeil.av(error), .inkognito) { [weak self] in self?.lagreInk() } }
        }
    }

    /// Samtalen slik den er nå, til minnet på PC-en. I rekkefølge, så en gammel utgave aldri kommer sist.
    @discardableResult
    func sendInk(_ id: String) -> Task<Void, Never>? {
        guard let t = tjeneste, let s = poster[id]?.samtale else { return nil }
        let forrige = inkko
        let ny = Task { [weak self] in
            await forrige?.value
            do {
                // Utgaven slik den er når turen kommer, med nummeret fra forrige svar
                var u = self?.poster[id]?.samtale ?? s
                if let r = self?.inkrev[id] { u.ekstra["rev"] = .tall(Double(r)) }
                let h = try await t.skrivInkognito(u)
                guard let self else { return }
                self.inkUsendt.remove(id)
                if !h.flettet { self.inkrev[id] = h.rev }
                if self.ink?.id == id { self.ink = h; self.ventPaaSletting() }
                else if !self.svarer(id) { self.poster[id] = nil }
            } catch {
                let f = Motorfeil.av(error)
                if f.kode == "INKOGNITO_BORTE" { self?.glemInk(id) } else { self?.inkUsendt.insert(id); self?.vis(f, .inkognito) }
            }
        }
        inkko = ny
        return ny
    }
    /// Samme samtale er åpen på PC-en eller en annen enhet (Tor 1.1.2027): hent den når PC-en sier at den er endret.
    /// Skrivefeltet røres ikke, og siden flytter seg ikke.
    func sjekkInkStand(_ stand: [Inkstand]) {
        guard let i = ink, !svarer(i.id), !henterInk, let t = tjeneste, let x = stand.first(where: { $0.id == i.id }) else { return }
        let merke = "\(i.id) \(x.rev) \(x.tegn) \(x.aktiv)"
        guard merke != inkMerke else { return }
        if inkUsendt.contains(i.id) { sendInk(i.id); return }
        henterInk = true
        Task { [weak self] in
            defer { self?.henterInk = false }
            await self?.inkko?.value
            guard let (h, s) = try? await t.lesInkognito(i.id), let self, self.ink?.id == i.id, !self.svarer(i.id), !self.inkUsendt.contains(i.id) else { return }
            self.inkMerke = merke
            self.inkrev[i.id] = h.rev
            self.ink = h
            self.poster[i.id] = Lagret(samtale: s, grunnlag: nil, skitten: false)
            if self.apen != s { self.fraKoen = i.id; self.apen = s }
            self.ventPaaSletting()
        }
    }
    /// Når tiden er ute, er den borte her også
    private func ventPaaSletting() {
        inkslett?.cancel()
        guard let i = ink, let d = i.slettes else { return }
        inkslett = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(1, d.timeIntervalSinceNow + 1)))
            guard let self, !Task.isCancelled, self.ink?.id == i.id, !self.svarer(i.id) else { return }
            self.glemInk(i.id)
        }
    }
    /// Etter et brudd eller når appen kommer fram: er den slettet imens (PC-en er startet på nytt), forsvinner den her
    func sjekkInk() {
        guard let i = ink, !svarer(i.id), let t = tjeneste else { return }
        if let d = i.slettes, d < Date() { return glemInk(i.id) }
        Task { [weak self] in
            do { let h = try await t.lesInkognito(i.id).0; if self?.ink?.id == i.id { self?.ink = h; self?.ventPaaSletting() } }
            catch { if Motorfeil.av(error).kode == "INKOGNITO_BORTE" { self?.glemInk(i.id) } }
        }
    }

    /// Lyden legges ikke i køen på enheten, men blir tekst med en gang. Fila er midlertidig og slettes uansett.
    func skrivUtInk(_ fil: URL) throws {
        guard let t = tjeneste, koblet, let i = ink else { throw Motorfeil.kontakt(.pcSvarerIkke) }
        let ut = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        do { if fil.pathExtension.lowercased() == "wav" { try FileManager.default.copyItem(at: fil, to: ut) } else { try Lydfil.tilWav(fil, ut: ut) } } catch { try? FileManager.default.removeItem(at: ut); throw error }
        skriverUtLyd = true
        Task { [weak self] in
            defer { try? FileManager.default.removeItem(at: ut) }
            do {
                let tekst = try await t.tale(ut, bytt: [], vanlig: false).tekst.trimmingCharacters(in: .whitespacesAndNewlines)
                if let self, self.ink?.id == i.id, !tekst.isEmpty { self.utkast.tekst += (self.utkast.tekst.isEmpty ? "" : " ") + tekst }
            } catch { self?.vis(Motorfeil.av(error), .tale) }
            self?.skriverUtLyd = false
        }
    }
}

extension Tjeneste {
    private struct Fra: Encodable { var fra: String? }
    private struct Id: Encodable { var id: String }
    private func hode(_ d: Data) throws -> Inkhode {
        let h = try JSONDecoder().decode(Inkhode.self, from: d)
        guard Motor.erInk(h.id), Samtale.gyldig(h.id) else { throw Motorfeil.forstodIkke }   // en annen id kunne blitt lagret som en vanlig samtale
        return h
    }
    func inkognito() async throws -> [Inkhode] { try JSONDecoder().decode([Inkhode].self, from: await kall("GET", "inkognito")).filter { Motor.erInk($0.id) } }
    func inkognitoLagret() async throws -> [Inkhode] { try JSONDecoder().decode([Inkhode].self, from: await kall("GET", "inkognito-lagret")).filter { Motor.erInk($0.id) } }
    func nyInkognito(fra: String?) async throws -> Inkhode { try hode(await post("inkognito", Fra(fra: fra))) }
    func lesInkognito(_ id: String) async throws -> (Inkhode, Samtale) {
        let d = try await kall("GET", "inkognito/" + id, frist: 60)
        guard let s = Samtale(try JSONDecoder().decode(JSONVerdi.self, from: d), id: id) else { throw Motorfeil.forstodIkke }
        return (try hode(d), s)
    }
    func skrivInkognito(_ s: Samtale) async throws -> Inkhode { try hode(await kall("PUT", "inkognito/" + s.id, kropp: try JSONEncoder().encode(s.json), frist: 60)) }
    func lagreInkognito(_ id: String) async throws -> Inkhode { try hode(await post("inkognito-lagre", Id(id: id))) }
}
