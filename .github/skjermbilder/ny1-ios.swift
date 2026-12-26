// Skjermbilder av Lokal KI med OPPDIKTEDE data (se Motor.swift i samme mappe). Fila er ikke en del av appen.
// Svarene kommer fra LiksomTjeneste, som bare finnes i Debug.

import Felles
import SwiftUI

@main
struct SkjermbildeApp: App {
    var body: some Scene { WindowGroup { SkjermbildeRot(app: "ny1", scener: SBLokalKI.scener) } }
}

@MainActor
enum SBLokalKI {
    static var ramme: Ramme!
    static func ny(lastet: [String] = ["gemma-4-12b"], samtale: Samtale? = nil, sti: [Ramme.Side] = [], feil: URLError.Code? = nil, utkast: String = "", _ etter: () -> Void = {}) {
        LiksomTjeneste.nullstill(lastet: lastet); etter()
        let lager = Lager(mappe: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        var t = Motor.Tider(); t.nettvakt = false
        let m = Motor(lager: lager, nett: LiksomTjeneste.nett, tider: t, adresse: { LiksomTjeneste.adresse })
        m.vekkekall = {}
        for (i, n) in ["Tekst til årsmøtet", "Hva er en varmepumpe?", "Oppskrift på rundstykker til mange, med grovt mel og lang heving"].enumerated() {
            var s = Samtale(id: "gammel-\(i)"); s.tittel = n; s.meldinger = [Melding(bruker: n)]; LiksomTjeneste.leggSamtale(s); m.leggInn(s)
        }
        if let samtale { m.leggInn(samtale); m.aapne(samtale.id) }
        m.valg.svarDag = Motor.dag(); m.valg.svarAntall = 14
        m.utkast.tekst = utkast
        ramme = Ramme(motor: m); ramme.sti = sti
        LiksomTjeneste.oppsett.feil = feil
        m.start()
    }
    static func samtale(toSvar: Bool = false, privat: Bool = false) -> Samtale {
        var s = Samtale(id: "tog"); s.tittel = "Kort om nattog"
        s.meldinger = [Melding(bruker: "Lag et kort sammendrag", vedlegg: [Vedlegg(type: .pdf, navn: "Nattog i Norden.pdf", tekst: "x", sider: 12)]), Melding(svar: "gemma-4-12b", navn: "Gemma 4 12B")]
        s.meldinger[1].varianter[0].tekst = "## Det viktigste\n\nNattog er **roligere**, men krever mer planlegging.\n\n1. Sjekk ruta kvelden før\n2. Ta med vann og noe varmt\n3. Sov når du kan\n\n| Strekning | Tid |\n|---|---|\n| Nord til sør | 9 t 40 min |\n| Øst til vest | 6 t 50 min |"
        s.meldinger[1].varianter[0].status = .ferdig; s.meldinger[1].varianter[0].fart = 41.3
        if privat { s.merkPrivat(); s.meldinger[1].varianter[0].kuttet = 4 }
        if toSvar { var v = Variant(modell: "qwen4-35b", navn: "Qwen 4 35B"); v.tekst = "Nattog sparer en dag og en hotellnatt. **Bestill tidlig**, for kupeene blir fort borte."; v.status = .ferdig; v.fart = 24.5; s.meldinger[1].varianter.append(v) }
        return s
    }
    static func stille() async { try? await Task.sleep(for: .seconds(0.8)) }
    static func rot() -> AnyView { AnyView(Rot(ramme: ramme).id(ObjectIdentifier(ramme)).tint(.accentColor)) }

    static var scener: [SBScene] {
        [
            SBScene("start", sider: 1, for_: { ny() }) { rot() },
            SBScene("start-uten-modell", sider: 1, for_: { ny(lastet: [], utkast: "Skriv en hilsen til naboen") }, etter: { ramme.send() }) { rot() },
            SBScene("start-laster", sider: 1, for_: { ny(lastet: []) { LiksomTjeneste.sett("gemma-4-12b", "laster", framdrift: 0.62) } }) { rot() },
            SBScene("pc-sover", sider: 1, for_: { ny(feil: .timedOut) }) { rot() },
            SBScene("tailscale-av", sider: 1, for_: { ny(feil: .cannotFindHost) }) { rot() },
            SBScene("samtale", sider: 2, for_: { ny(samtale: samtale(), sti: [.samtale]) }) { rot() },
            SBScene("samtale-to-svar", sider: 2, for_: { ny(samtale: samtale(toSvar: true), sti: [.samtale]) }) { rot() },
            SBScene("samtale-privat", sider: 1, for_: { ny(samtale: samtale(privat: true), sti: [.samtale]) { LiksomTjeneste.settEkstra(["nett": ["apen": false]]) } }) { rot() },
            SBScene("inkognito", sider: 1, for_: { ny(lastet: ["gemma-4-12b-usensurert"]) }, etter: {
                await stille(); guard await ramme.motor.nyInk() else { return }
                ramme.sti = [.samtale]; LiksomTjeneste.oppsett.svar = ["Her er et **kort** svar.\n\n- Ett\n- To"]; LiksomTjeneste.oppsett.tanker = []
                ramme.motor.utkast.tekst = "Gi meg to punkter"; ramme.motor.send(); await stille()
            }) { rot() },
            SBScene("samtaler", sider: 1, for_: { ny(sti: [.samtaler]) }) { rot() },
            SBScene("modeller", sider: 3, for_: { ny(sti: [.modeller]) }) { rot() },
            SBScene("modeller-valgt", sider: 2, for_: { ny(sti: [.modeller]) }, etter: { ramme.motor.hukAv("qwen-liten"); await stille() }) { rot() },
            SBScene("modeller-mangler", sider: 1, for_: { ny(sti: [.modeller]) }, etter: { ramme.motor.hukAv("qwen4-35b"); await stille() }) { rot() },
            SBScene("modeller-bytte", sider: 1, for_: { ny(sti: [.modeller]) }, etter: { for i in ["gemma-4-12b", "qwen-liten", "nb-whisper"] { ramme.motor.hukAv(i) }; await stille() }) { rot() },
            SBScene("modeller-laster", sider: 1, for_: { ny(lastet: ["gemma-4-12b"], sti: [.modeller]) }, etter: { LiksomTjeneste.oppsett.lastetid = 20; ramme.motor.hukAv("qwen-liten"); await stille(); ramme.motor.lastValgte(); await stille() }) { rot() },
            SBScene("modeller-eldre-tjeneste", sider: 1, for_: { ny(sti: [.modeller]) { LiksomTjeneste.oppsett.gammel = true } }) { rot() },
            SBScene("modeller-usensurert", sider: 3, for_: { ny(lastet: ["gemma-4-12b-usensurert"], sti: [.modeller]) }) { rot() },
            SBScene("logg", sider: 1, for_: { ny(sti: [.modeller, .logg]) }) { rot() },
            // «Snakk sammen» er ikke med: spørsmålet om mikrofon blir stående over alle bildene etterpå
            SBScene("innstillinger", sider: 1, for_: { ny(sti: [.innstillinger]) }) { rot() },
            SBScene("jobb", sider: 1, for_: { ny() }) { AnyView(SBArk { JobbArk(jobb: Jobb.ferdige[0], ramme: ramme) }) },
        ]
    }
}
