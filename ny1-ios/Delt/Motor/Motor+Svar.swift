import Foundation

enum Sendeutfall: Equatable { case tomt, koet, sendt, venterPaaKontakt, venterPaaModell(String), trengerModell }

extension Motor {
    // MARK: Sende

    /// Sender det som står i skrivefeltet. Svarer modellen, legges det i kø. Kan det ikke sendes nå, blir teksten stående og
    /// sendes av seg selv når det går.
    @discardableResult
    func send() -> Sendeutfall {
        guard !utkast.tomt else { return .tomt }
        let her = utkastId
        if svarer(her) || ko[her]?.contains(where: { !$0.holdt }) == true {
            koLegg(utkast, i: her)
            settUtkast(Utkast(), i: her)
            sjekkKo()
            return .koet
        }
        let bilder = utkast.vedlegg.contains { $0.type == .bilde }
        if let ink {
            guard koblet else { inkVenter = true; nyttForsok(); return .venterPaaKontakt }
            if let b = bildemodell { sendNaa(ink.id, utkast, b.id); return .sendt }
            let m = mottaker.flatMap { !bilder || serBilder($0.id) ? $0 : nil }
            if let m, m.erKlar { sendNaa(ink.id, utkast, m.id); return .sendt }
            inkVenter = true   // bare i minnet
            return m.map { .venterPaaModell($0.id) } ?? .trengerModell
        }
        guard koblet else {
            valg.ventende = .init(samtale: utkastId, modell: nil, tid: Date())
            nyttForsok()
            return .venterPaaKontakt
        }
        if let b = bildemodell { sendNaa(utkastId, utkast, b.id); return .sendt }
        if let m = mottaker, !bilder || serBilder(m.id) {
            if m.erKlar { sendNaa(utkastId, utkast, m.id); return .sendt }
            if m.status == .laster || m.status == .trapper {
                valg.ventende = .init(samtale: utkastId, modell: m.id, tid: Date())
                return .venterPaaModell(m.id)
            }
        }
        valg.ventende = .init(samtale: utkastId, modell: nil, tid: Date())
        return .trengerModell
    }
    /// «Last inn Gemma»: teksten sendes når den er klar
    func lastInnOgSend(_ id: String) {
        if ink != nil { inkVenter = true; return lastInn(id) }
        valg.ventende = .init(samtale: utkastId, modell: id, tid: Date())
        lastInn(id)
    }
    func ikkeSendLikevel() { if ink != nil { inkVenter = false } else { valg.ventende = nil } }

    /// Teksten venter, og ingen modell er klar eller på vei
    var trengerModell: Bool {
        guard koblet, bildemodell == nil else { return false }
        let bilder: Bool
        if ink != nil { guard inkVenter else { return false }; bilder = utkast.vedlegg.contains { $0.type == .bilde } }
        else { guard let v = valg.ventende, v.samtale == utkastId, v.modell == nil else { return false }; bilder = venteutkast(v).vedlegg.contains { $0.type == .bilde } }
        return !lastetTekst.contains { (ink != nil ? !$0.mac || $0.inkognito : !usensurert($0.id)) && ($0.erKlar || $0.status == .laster || $0.status == .trapper) && (!bilder || serBilder($0.id)) }
    }
    private func venteutkast(_ v: Skjermvalg.Ventende) -> Utkast { v.samtale == utkastId ? utkast : lager.utkast(v.samtale) }

    func sjekkVentende() {
        sjekkKo()
        if let ink, inkVenter, !svarer(ink.id) {
            if utkast.tomt { inkVenter = false }
            else if let b = bildemodell { sendNaa(ink.id, utkast, b.id) }
            else if let m = mottaker, m.erKlar, !utkast.vedlegg.contains(where: { $0.type == .bilde }) || serBilder(m.id) { sendNaa(ink.id, utkast, m.id) }
        }
        guard let v = valg.ventende, !svarer(v.samtale) else { return }
        let alder = Date().timeIntervalSince(v.tid)
        guard alder < tider.ventendeMaks else { valg.ventende = nil; return }
        let u = venteutkast(v)
        guard !u.tomt else { valg.ventende = nil; return }
        if v.modell == nil, ink == nil, let b = bildemodell { sendNaa(v.samtale, u, b.id) }
        else if let id = v.modell {
            guard let m = tilstand?.lastet(id) else {
                // Innlastingen gikk ikke. La Tor velge på nytt.
                if alder > 8 { valg.ventende?.modell = nil }
                return
            }
            if m.erKlar { sendNaa(v.samtale, u, id) }
        } else if let m = mottaker(ink: false), m.erKlar, !u.vedlegg.contains(where: { $0.type == .bilde }) || serBilder(m.id) {
            sendNaa(v.samtale, u, m.id)
        }
    }

    /// Fra «Snakk sammen»: rett til modellen, uten å røre det som står i skrivefeltet. false når ingen modell er klar.
    func siHoyt(_ tekst: String, bilde: Vedlegg?) -> Bool {
        guard ink == nil, !svarer(utkastId), let m = mottaker, m.erKlar else { return false }
        let mitt = utkast
        sendNaa(utkastId, Utkast(tekst: tekst, vedlegg: bilde.map { [$0] } ?? []), m.id, muntlig: true)
        utkast = mitt
        return true
    }

    /// `fraKo`: meldingen kommer fra køen, så det han skriver nå skal bli stående i skrivefeltet
    func sendNaa(_ id: String, _ u: Utkast, _ modell: String, muntlig: Bool = false, fraKo: Bool = false) {
        fraKoen = nil
        if !fraKo { if Self.erInk(id) { inkVenter = false } else if valg.ventende?.samtale == id { valg.ventende = nil } }   // en annen samtale kan fortsatt vente
        let ny = post(id) == nil
        if ny { leggInn(Samtale(id: id)) }
        endre(id) { s in
            s.meldinger.append(Melding(bruker: u.tekst.trimmingCharacters(in: .whitespacesAndNewlines), vedlegg: u.vedlegg))
            if s.tittel.isEmpty { s.tittel = Samtale.lagTittel(u.tekst.allSatisfy(\.isWhitespace) ? u.vedlegg.first?.navn ?? "Ny samtale" : u.tekst) }
        }
        if !fraKo { settUtkast(Utkast(), i: id) }
        if id == valg.ny {
            valg.ny = UUID().uuidString.lowercased()
            if valg.samtale == nil { valg.samtale = id; apen = post(id)?.samtale }
        }
        if Self.erInk(id) { sendInk(id) } else { valg.rull[id] = .init(melding: 0, bunn: true) }
        nyttSvar(id, modell, muntlig: muntlig || (self.muntlig && id == valg.samtale))
    }

    private func nyttSvar(_ id: String, _ modell: String, muntlig: Bool = false) {
        let navn = tilstand?.navn(modell) ?? modell
        endre(id) { $0.meldinger.append(Melding(svar: modell, navn: navn)) }
        guard let n = post(id)?.samtale.meldinger.count else { return }
        kjor(id, n - 1, 0, modell, muntlig: muntlig)
    }

    /// Samme spørsmål til en annen modell. Svarene blir liggende ved siden av hverandre.
    func prov(_ modell: String, paa melding: Int) {
        guard let a = apen, !svarer(a.id), a.meldinger.indices.contains(melding), a.meldinger[melding].rolle == .svar else { return }
        let navn = tilstand?.navn(modell) ?? modell
        endre(a.id) { s in
            s.meldinger[melding].varianter.removeAll { $0.modell == modell }
            s.meldinger[melding].varianter.append(Variant(modell: modell, navn: navn))
        }
        guard let n = post(a.id)?.samtale.meldinger[melding].varianter.count else { return }
        kjor(a.id, melding, n - 1, modell)
    }

    /// Prøver det siste svaret om igjen, etter en feil eller et brudd
    func svarIgjen() {
        guard let a = apen, !svarer(a.id), let siste = a.meldinger.last, siste.rolle == .svar, let v = siste.varianter.last else { return }
        if siste.varianter.count > 1 { return prov(v.modell, paa: a.meldinger.count - 1) }
        if koblet, tilstand?.modell(v.modell)?.type == .bilde {
            endre(a.id) { $0.meldinger.removeLast() }
            return nyttSvar(a.id, v.modell)
        }
        let klar = tilstand?.lastet(v.modell)?.erKlar == true ? v.modell : mottaker.flatMap { $0.erKlar ? $0.id : nil }
        if koblet, let klar {
            endre(a.id) { $0.meldinger.removeLast() }
            return nyttSvar(a.id, klar)
        }
        // Ingen å spørre nå: spørsmålet går tilbake i skrivefeltet og sendes når det går
        guard a.meldinger.count > 1, a.meldinger[a.meldinger.count - 2].rolle == .bruker else { return }
        let m = a.meldinger[a.meldinger.count - 2]
        endre(a.id) { $0.meldinger.removeLast(2) }
        utkast = Utkast(tekst: [m.tekst, utkast.tekst].filter { !$0.isEmpty }.joined(separator: "\n"), vedlegg: m.vedlegg + utkast.vedlegg)
        send()
    }

    /// «Ny» under et bilde: samme bestilling en gang til. Det forrige bildet blir stående, og det han skriver nå røres ikke.
    func nyttBilde(_ melding: Int, modell: String) {
        guard koblet, let a = apen, !svarer(a.id), melding > 0, a.meldinger.indices.contains(melding), a.meldinger[melding - 1].rolle == .bruker else { return }
        sendNaa(a.id, Utkast(tekst: a.meldinger[melding - 1].tekst, vedlegg: []), modell, fraKo: true)
    }

    /// Stopper svaret i én samtale. Uten id: den som er framme.
    func stopp(_ id: String? = nil) {
        guard let id = id ?? apen?.id, let k = kjorende[id] else { return }
        // PC-en skriver videre til den får beskjed
        if let sid = k.svarId, let t = tjeneste { Task { try? await t.stoppSvar(sid) } }
        k.jobb?.cancel()
    }
    /// iOS gir ikke mer tid i bakgrunnen. Svar PC-en ikke kan hente fram igjen, stoppes her.
    func stoppIBakgrunnen() {
        for (id, k) in kjorende where k.svarId == nil { stoppgrunner[id] = .bakgrunn; k.jobb?.cancel() }
        lagreAlt()
    }

    private func kjor(_ id: String, _ nr: Int, _ vnr: Int, _ modell: String, muntlig: Bool = false) {
        guard let t = tjeneste, let s = post(id)?.samtale else { return }
        let lastet = tilstand?.lastet(modell)
        let bytt = tilstand?.modell(modell)?.bytt ?? []
        let muntligSvar = muntlig ? [Chatmelding("system", "Svaret leses høyt. Svar kort og muntlig på norsk, uten lister, overskrifter og tegn.")] : []
        var k = Chatkall(modell: modell, meldinger: muntligSvar + s.historikk(til: nr, modell: modell, serBilder: senderBilder(modell)),
                         kontekst: lastet == nil ? valg.kontekst[modell] : nil, bytt: lastet == nil && !bytt.isEmpty ? bytt : nil,
                         samtale: id, torsTekst: s.meldinger.filter { $0.rolle == .bruker && !$0.tekst.isEmpty }.map(\.tekst), privat: s.erPrivat ? true : nil, nett: s.nettAv ? false : nil)
        if Self.erInk(id) { k.inkognito = id; k.samtale = nil; k.torsTekst = nil; k.privat = nil; k.nett = nil }
        // I inkognito bare med en PC som kan varsle: den holder svaret i minnet og legger det i samtalen (Tor 1.1.2027)
        if tilstand?.kanFortsette == true, !Self.erInk(id) || tilstand?.varsler != nil { k.svarId = UUID().uuidString.lowercased() }
        kjorende[id] = Kjorende(svarId: k.svarId)
        stoppgrunner[id] = nil
        vedEndring?(self)
        @MainActor func endreSvar(_ f: (inout Variant) -> Void) {
            endre(id, lagre: false) { s in
                guard s.meldinger.indices.contains(nr), s.meldinger[nr].varianter.indices.contains(vnr) else { return }
                f(&s.meldinger[nr].varianter[vnr])
            }
        }
        endreSvar { $0.status = .skriver }
        kjorende[id]?.jobb = Task { [tider] in
            var tekst = "", tanke = "", tegnet = Date.distantPast, ferdig = false, feil: Motorfeil?
            var lagret = Date()
            @MainActor func tegn() {
                guard !tekst.isEmpty || !tanke.isEmpty else { return }
                endreSvar { $0.tekst += tekst; $0.tanker += tanke; $0.hvorfor = nil }
                tekst = ""; tanke = ""; tegnet = Date()
                if tegnet.timeIntervalSince(lagret) > 1.5 { lagret = tegnet; self.lagreSamtale(id) }
            }
            do {
                var strom = try t.chat(k), forsok = 0, sett = 0
                while true {
                    do {
                        for try await b in strom {
                            switch b {
                            case .venter(let hvorfor, _): endreSvar { $0.hvorfor = hvorfor }
                            case .leser(let hva): endreSvar { $0.hvorfor = hva; $0.leggSteg(hva) }
                            case .kuttet(let n): endreSvar { $0.kuttet = n }
                            case .privat: self.endre(id, lagre: false) { $0.merkPrivat() }
                            case .bildeStatus(let hva, let prosent):
                                let andel = prosent.map { min(max($0 / 100, 0), 1) }
                                let ord = hva == "laster" ? "Laster \(self.tilstand?.navn(modell) ?? modell)" : "Tegner"
                                endreSvar { $0.framdrift = andel; $0.hvorfor = andel.map { "\(ord), \(Int($0 * 100)) %" } ?? ord }
                            case .bilde(let bid): endreSvar { $0.bilde = bid; $0.hvorfor = nil; $0.framdrift = nil }; self.lagreSamtale(id)
                            case .tekst(let x): tekst += x
                            case .tanke(let x): tanke += x
                            case .ferdig(let grunn, let fart):
                                ferdig = true
                                endreSvar { $0.fart = fart.map { ($0 * 10).rounded() / 10 }; $0.fullt = grunn == "length" }
                            }
                            if Date().timeIntervalSince(tegnet) > tider.tegning { tegn() }
                        }
                        if !ferdig, !Task.isCancelled { throw Motorfeil.brudd }
                        break
                    } catch {
                        // Forbindelsen røk, oftest fordi appen lå bak. PC-en har skrevet videre: hent alt på nytt.
                        // Et brudd mens appen ligger bak, teller ikke som et forsøk: der venter vi på ham, eller på at iOS vekker appen.
                        guard let sid = k.svarId, !Task.isCancelled, Motorfeil.av(error).borte != nil, forsok < 5 || self.iBakgrunnen else { throw error }
                        if !self.iBakgrunnen { forsok += 1 }
                        while self.iBakgrunnen, sett == self.bakSjekk { try await Task.sleep(for: .milliseconds(300)) }
                        sett = self.bakSjekk
                        try await Task.sleep(for: .seconds(max(0, forsok - 1)))
                        tekst = ""; tanke = ""
                        endreSvar { $0.tekst = ""; $0.tanker = ""; $0.steg = [] }
                        strom = t.svar(sid)
                    }
                }
            } catch { feil = Motorfeil.av(error) }
            tegn()
            let avbrutt = Task.isCancelled
            if avbrutt { feil = self.stoppgrunner[id] }
            endreSvar { v in
                v.hvorfor = nil; v.framdrift = nil
                if let feil { v.status = .feil; v.feilkode = feil.kode; v.feiltekst = feil.tekst }
                else if avbrutt { v.status = .stoppet }
                else if v.tekst.isEmpty, v.bilde == nil { v.status = .feil; v.feilkode = "TOMT_SVAR"; v.feiltekst = "Modellen svarte uten tekst." }
                else { v.status = .ferdig }
            }
            self.svarFerdig(id, feil, avbrutt: avbrutt)
        }
    }

    private func svarFerdig(_ id: String, _ feil: Motorfeil?, avbrutt: Bool) {
        lagreSamtale(id)
        kjorende[id] = nil; stoppgrunner[id] = nil
        if Self.erInk(id) { if feil?.kode == "INKOGNITO_BORTE" { sjekkInk() } else { sendInk(id) } }
        if !avbrutt, !Self.erInk(id), id != valg.samtale, !valg.ulest.contains(id) { valg.ulest.append(id) }
        if let feil { feil.logg(.chat); if feil.borte != nil { sjekkKontakt() }; if !avbrutt { vedFerdig?(.feil(id)) } }
        else if !avbrutt {
            let d = Self.dag()
            if valg.svarDag != d { valg.svarDag = d; valg.svarAntall = 0 }
            valg.svarAntall += 1
            ferdige += 1
            vedFerdig?(post(id)?.samtale.meldinger.last?.varianter.last?.bilde != nil ? .bilde(id) : .svar(id))
        }
        vedEndring?(self)
        koEtterSvar(id, stoppet: avbrutt || feil != nil)
        sjekkVentende()
        Task { await synk() }
    }
    static func dag(_ d: Date = Date()) -> String { d.formatted(.iso8601.year().month().day().dateSeparator(.dash)) }
    var svarIDag: Int { valg.svarDag == Self.dag() ? valg.svarAntall : 0 }

    // MARK: Lyd til tekst

    /// Lyden legges trygt på enheten først, og blir tekst når PC-en kan ta den
    func skrivUt(_ fil: URL, navn: String, maal: Ventelyd.Maal) throws {
        if ink != nil { return try skrivUtInk(fil) }
        let l = Ventelyd(id: UUID().uuidString.lowercased(), samtale: utkastId, navn: navn, maal: maal)
        let ut = lydfil(l)
        if fil.pathExtension.lowercased() == "wav" { try FileManager.default.copyItem(at: fil, to: ut) } else { try Lydfil.tilWav(fil, ut: ut) }
        ventelyd.append(l)
        lager.lagre(ventelyd, som: "lyd")
        sjekkLyd()
    }
    private func lydfil(_ l: Ventelyd) -> URL { lager.lydmappe.appendingPathComponent(l.id + ".wav") }
    func fjernLyd(_ id: String) {
        guard let l = ventelyd.first(where: { $0.id == id }) else { return }
        try? FileManager.default.removeItem(at: lydfil(l))
        ventelyd.removeAll { $0.id == id }
        lydTrengerBytte = []
        lager.lagre(ventelyd, som: "lyd")
    }
    func byttForLyd() { let b = lydTrengerBytte; lydTrengerBytte = []; sjekkLyd(bytt: b) }

    func sjekkLyd(bytt: [String] = []) {
        guard koblet, !skriverUtLyd, lydTrengerBytte.isEmpty, let l = ventelyd.first, let t = tjeneste, lokalFeil == nil else { return }
        skriverUtLyd = true
        Task {
            do {
                let tekst = try await t.tale(lydfil(l), bytt: bytt, vanlig: true).tekst.trimmingCharacters(in: .whitespacesAndNewlines)
                skriverUtLyd = false
                guard ventelyd.contains(where: { $0.id == l.id }) else { return sjekkLyd() }   // fjernet imens
                fjernLyd(l.id)
                taImot(tekst, l)
                sjekkLyd()
            } catch {
                skriverUtLyd = false
                let f = Motorfeil.av(error)
                if f.kode == "KREVER_BYTTE", !f.bytt.isEmpty { lydTrengerBytte = f.bytt; return }
                if f.borte != nil { return sjekkKontakt() }
                vis(f, .tale) { [weak self] in self?.sjekkLyd() }
            }
        }
    }
    private func taImot(_ tekst: String, _ l: Ventelyd) {
        switch l.maal {
        case .utkast, .send:
            guard !tekst.isEmpty else { return }
            var u = l.samtale == utkastId ? utkast : lager.utkast(l.samtale)
            u.tekst = u.tekst.isEmpty ? tekst : u.tekst + (u.tekst.last?.isWhitespace == true ? "" : " ") + tekst
            settUtkast(u, i: l.samtale)
            if l.maal == .send, l.samtale == utkastId { sendTale += 1 }
        case .melding:
            if post(l.samtale) == nil { leggInn(Samtale(id: l.samtale)) }
            endre(l.samtale) { s in
                s.meldinger.append(Melding(lyd: l.navn, tekst: tekst.isEmpty ? "Fant ikke noe tale i opptaket." : tekst))
                if s.tittel.isEmpty { s.tittel = Samtale.lagTittel(l.navn) }
            }
            if l.samtale == valg.ny { lagreUtkast(); valg.ny = UUID().uuidString.lowercased(); if valg.samtale == nil { aapne(l.samtale) } }
            Task { await synk() }
        }
    }
}
