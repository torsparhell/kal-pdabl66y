// Skjermbilder av Hjemme med OPPDIKTEDE data (se Motor.swift i samme mappe). Fila er ikke en del av appen.
// Viser at React Native-skjermen kommer i gang: klokka tegnes av React Native (Tor 28.12.2026).

import SwiftUI

@main
struct SkjermbildeApp: App {
    @UIApplicationDelegateAdaptor(HjemAppDelegate.self) private var appDelegate
    var body: some Scene { WindowGroup { SkjermbildeRot(app: "hjem", scener: SBHjem.scener) } }
}

@MainActor
enum SBHjem {
    /// Legger inn en vegg før broen leser den
    static func legg(fest: Bool) {
        let k = DateFormatter(); k.dateFormat = "yyyy-MM-dd"
        let f = { (id: String, type: String, x: Int, y: Int, b: Int, h: Int) in ["id": id, "type": type, "x": x, "y": y, "b": b, "h": h] as [String: Any] }
        let p = "hjem.prove.rn."
        let rader: [String: Any] = [
            p + "vegg.Tor.borte": [f("n", "nedtelling", 0, 0, 2, 2), f("l", "liste", 2, 0, 1, 3), f("t", "notat", 0, 2, 1, 1), f("k", "timer", 1, 2, 1, 1),
                                   f("g", "gjestenett", 0, 3, 1, 1), f("klokke", "klokke", 1, 3, 2, 1)],
            p + "innhold.n": ["type": "nedtelling", "navn": "Nyttårsaften", "hilsen": "Godt nytt år!", "dato": k.string(from: .now.addingTimeInterval(fest ? 0 : 3 * 86400))],
            p + "innhold.l": ["type": "liste", "navn": "Før gjestene", "rader": [["id": "1", "tekst": "Støvsuge", "ferdig": true], ["id": "2", "tekst": "Dekke bord", "ferdig": false]]],
            p + "innhold.t": ["type": "notat", "tekst": "Pakke i boden"],
            p + "innhold.k": ["type": "timer"],
            p + "innhold.g": ["type": "gjestenett", "nett": "Eksempelnett", "passord": "eksempel"],
        ]
        UserDefaults.standard.set(try? JSONSerialization.data(withJSONObject: rader), forKey: "hjem.rn.rader")
    }

    static func skriv(_ hva: String) async {
        try? await Task.sleep(for: .seconds(4))
        func tekster(_ v: UIView) -> [String] { [v.accessibilityLabel].compactMap { $0 } + v.subviews.flatMap(tekster) }
        let vinduer = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        print("RN \(hva): i gang \(UserDefaults.standard.object(forKey: "hjem.rn.prover") == nil), stoppet \(RNKode.shared.stoppet), ekte fliser \(RNBro.shared.rammer.map { "\($0.flis.type) \(Int($0.x)),\(Int($0.y)) \(Int($0.b))x\(Int($0.h))" }), fang \(RNBro.shared.fang)")
        print("RN \(hva) viser: \(vinduer.flatMap(tekster))")
        fflush(stdout)
    }

    /// Krasjet 28.12.2026: React Native spør appens delegat etter «window» når appen går i bakgrunnen.
    /// Og: innstillingene til en ekte flis skal gå til React Native og tilbake.
    static func prøvFlisvalg() async {
        let vindu = Selector(("window")), d = UIApplication.shared.delegate as? NSObject
        print("RN vindu: svarer \(d?.responds(to: vindu) == true), fikk \(d?.perform(vindu)?.takeUnretainedValue() is UIWindow)")
        Vegg.shared.rediger = true
        try? await Task.sleep(for: .seconds(3))
        RNBro.shared.ta(#"{"type":"innstillinger","flis":{"id":"klokke","type":"klokke","x":1,"y":3,"b":2,"h":1}}"#)
        if var f = RNBro.shared.flisvalg { f.utseende = "livlig"; RNBro.shared.endret(f) }
        await skriv("flisvalg")
        print("RN flisvalg kom tilbake: \(RNBro.shared.rammer.contains { $0.flis.type == .klokke && $0.flis.utseende == "livlig" && $0.flis.b == 2 })")
        fflush(stdout)
        // Paletten på klokka: lagret i React Native, og flisa får stilen
        print("RN stiler: \(VeggFlis(type: .klokke, x: 0, y: 0, b: 1, h: 1).harStiler), kalender \(VeggFlis(type: .kalender, x: 0, y: 0, b: 1, h: 1).harStiler)")
        fflush(stdout)
        Vegg.shared.rediger = false
    }

    static var scener: [SBScene] {
        [
            SBScene("vegg", sider: 1, for_: { legg(fest: false) }, etter: { await skriv("vegg") }) { vegg },
            SBScene("rediger", sider: 1, etter: { Vegg.shared.rediger = true; await skriv("rediger") }) { vegg },
            SBScene("flisvalg", sider: 1, etter: { await prøvFlisvalg() }) { vegg },
            SBScene("legg-til", sider: 1, etter: { Vegg.shared.visLeggTil = true; await skriv("legg-til") }) { vegg },
        ]
    }

    /// Tegnet i iPadens mål og krympet, som på den indre skjermen
    static var vegg: AnyView {
        AnyView(GeometryReader { g in
            let s = min(g.size.width / 1080, g.size.height / 810)
            ReactVegg(innstillinger: {}).environmentObject(Store.shared).environmentObject(MacData.shared).environment(\.veggSkala, s)
                .frame(width: 1080, height: 810).scaleEffect(s).frame(width: g.size.width, height: g.size.height)
        })
    }
}
