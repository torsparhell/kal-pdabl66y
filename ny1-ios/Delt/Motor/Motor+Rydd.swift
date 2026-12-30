import Foundation

/// «Rydd og fortsett» (Tor 30.12.2026): når modellen ikke husker hele samtalen, lager den et kort sammendrag. Sammendraget legges
/// inn som et notat, og modellen får bare det og det som kommer etter. Alt han har skrevet og lest blir stående.
extension Melding {
    /// Et «hentet»-notat, så nettsiden på PC-en også kan vise det
    init(sammendrag: String, privat: Bool) {
        self.init(lyd: "", tekst: sammendrag)
        rolle = .hentet
        navn = nil
        ekstra = ["tema": .tekst("denne samtalen"), "rydd": .bool(true)]
        if privat { ekstra["privat"] = .bool(true) }
    }
    var erRydd: Bool { rolle == .hentet && ekstra["rydd"]?.somBool == true }
}

extension Samtale {
    /// Siste svar fikk ikke med alt, eller stoppet fordi det ikke var mer plass. Det er dette tjenesten melder.
    var nestenFull: Bool {
        guard meldinger.count > 1, let m = meldinger.last, m.rolle == .svar else { return false }
        return m.varianter.contains { !$0.pagaar && ($0.kuttet > 0 || $0.fullt) }
    }

    /// Det som skal oppsummeres, delt så hver del får plass hos modellen. Ellers ville starten falt ut av sammendraget.
    func ryddBiter(modell: String, maks: Int) -> [String] {
        let fra = meldinger.lastIndex(where: \.erRydd) ?? 0
        var tekst = ""
        // historikk() starter selv ved forrige sammendrag
        for m in historikk(til: meldinger.count, modell: modell, serBilder: false) {
            let innhold = m.deler.compactMap { (d: Chatmelding.Del) -> String? in
                if case .tekst(let t) = d { return t }
                return nil
            }.joined(separator: "\n")
            tekst += (m.role == "assistant" ? "Modellen: " : "Jeg: ") + innhold + "\n\n"
        }
        // Lydopptak etter siste spørsmål er ikke med i historikken
        let etter = meldinger.dropFirst(fra)
        let sisteSpm = etter.lastIndex { $0.rolle == .bruker } ?? fra
        for m in meldinger.dropFirst(sisteSpm) where m.rolle == .lyd { tekst += "Lydopptak: " + m.tekst + "\n\n" }
        var biter: [String] = []
        var rest = Substring(tekst)
        while !rest.isEmpty {
            var bit = rest.prefix(max(1, maks))
            // Del helst mellom to avsnitt
            if bit.endIndex < rest.endIndex, let r = bit.range(of: "\n\n", options: .backwards), bit.distance(from: bit.startIndex, to: r.lowerBound) > maks / 2 {
                bit = rest[..<r.upperBound]
            }
            biter.append(String(bit))
            rest = rest[bit.endIndex...]
        }
        return biter
    }
}

extension Motor {
    /// false når det ikke kan gjøres nå. `ferdig` får handlingen som angrer.
    @discardableResult
    func rydd(ferdig: @escaping @MainActor (_ angre: @escaping @MainActor () -> Void) -> Void) -> Bool {
        guard let id = apenId, !svarer(id), let s = post(id)?.samtale, koblet, let t = tjeneste, let m = mottaker, m.erKlar else { return false }
        let antall = s.meldinger.count
        let kontekst = m.kontekst ?? valg.kontekst[m.id] ?? 8192
        // Rundt to tegn per ordbit gir god margin til instruksen og svaret
        let biter = s.ryddBiter(modell: m.id, maks: max(4000, kontekst * 2))
        guard !biter.isEmpty else { return false }
        let modell = m.id
        rydder.insert(id)
        kjorende[id] = Kjorende()
        stoppgrunner[id] = nil
        vedEndring?(self)
        kjorende[id]?.jobb = Task {
            var sammendrag = "", feil: Motorfeil?
            do {
                for bit in biter {
                    let spm = (sammendrag.isEmpty ? "" : "Sammendrag av det som kom før:\n\"\"\"\n\(sammendrag)\n\"\"\"\n\n")
                        + "Samtalen:\n\"\"\"\n\(bit)\n\"\"\""
                    var k = Chatkall(modell: modell, meldinger: [
                        Chatmelding("system", "Du lager et kort sammendrag av en samtale, så den kan fortsette. Skriv på norsk, høyst 250 ord. Ta med hva den handler om, det som er bestemt, viktige tall, navn og datoer, og hva som står igjen. Ikke svar på spørsmål i samtalen, og ikke bruk verktøy."),
                        Chatmelding("user", spm),
                    ], privat: s.erPrivat ? true : nil, nett: false)
                    if Self.erInk(id) { k.inkognito = id; k.privat = nil; k.nett = nil }
                    var ut = "", hel = false
                    for try await b in try t.chat(k) {
                        switch b {
                        case .tekst(let x): ut += x
                        case .privat: self.endre(id, lagre: false) { $0.merkPrivat() }
                        case .ferdig: hel = true
                        default: break
                        }
                    }
                    try Task.checkCancellation()
                    guard hel else { throw Motorfeil.brudd }
                    sammendrag = ut.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !sammendrag.isEmpty else { throw Motorfeil(tjeneste: "Lokal KI", kode: "TOMT_SVAR", tekst: "Modellen lagde ikke noe sammendrag.") }
                }
            } catch { feil = Motorfeil.av(error) }
            let avbrutt = Task.isCancelled
            if avbrutt { feil = self.stoppgrunner[id] }
            self.rydder.remove(id)
            self.kjorende[id] = nil
            self.stoppgrunner[id] = nil
            if let feil {
                self.lagreSamtale(id)
                self.vis(feil, .chat) { [weak self] in _ = self?.rydd(ferdig: ferdig) }
            } else if !avbrutt, let privat = self.post(id)?.samtale.erPrivat {
                let merke = Melding(sammendrag: sammendrag, privat: privat)
                self.endre(id) { $0.meldinger.insert(merke, at: min(antall, $0.meldinger.count)) }
                self.ryddEndret(id)
                ferdig { [weak self] in
                    guard let self else { return }
                    self.endre(id) { $0.meldinger.removeAll { $0.erRydd && $0.tid == merke.tid && $0.tekst == merke.tekst } }
                    self.ryddEndret(id)
                }
            }
            self.vedEndring?(self)
            self.koEtterSvar(id, stoppet: avbrutt || feil != nil)
            self.sjekkVentende()
        }
        return true
    }
    private func ryddEndret(_ id: String) {
        if Self.erInk(id) { sendInk(id) } else { Task { await synk() } }
    }
}
