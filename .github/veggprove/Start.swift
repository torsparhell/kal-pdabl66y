// Prøven av veggen på en ekte iPad-simulator, i Release (Tor 28.12.2026: 0.8.0 krasjet på iPaden, og bare iPhone var prøvd).
// Ikke en del av appen: hjem-vegg-prove.yml legger den inn på byggemaskinen og tar bort @main fra HjemApp. Alt etter det er
// den ekte appen, med OPPDIKTEDE data. Alle nettkall svares lokalt (SBNett i skjermbilder/Motor.swift).

import GjorelisteKjerne
import CryptoKit
import SwiftUI
import UIKit

@main
enum VeggProve {
    static let del = ProcessInfo.processInfo.environment["VP_DEL"] ?? "vanlig"
    static func si(_ t: String) { print("VP \(del): \(t)"); fflush(stdout) }

    @MainActor static func main() {
        URLProtocol.registerClass(SBNett.self)
        SBNett.svarer = svar
        if del != "utlogget" {
            Keychain.save(Session(access_token: "oppdiktet-ikke-en-nokkel", refresh_token: "oppdiktet", expires_at: Date().timeIntervalSince1970 + 86_400 * 365, email: "oppdiktet@eksempel.invalid"))
            leggData()
        } else {
            Keychain.clear()   // nøkkelringen overlever at appen slettes
        }
        Task { @MainActor in await kjor() }
        HjemApp.main()
    }

    // MARK: Oppdiktede data, med samme form som på iPaden i gangen

    static func f(_ type: String, _ x: Int, _ y: Int, _ b: Int, _ h: Int, _ mer: [String: Any] = [:]) -> [String: Any] { ["type": type, "x": x, "y": y, "b": b, "h": h].merging(mer) { $1 } }
    static let borte = [f("bilder", 1, 0, 2, 4, ["sekunder": 3600, "kilde": "telefon"]), f("klokke", 0, 0, 1, 1), f("vaer", 0, 3, 1, 1), f("jobb", 0, 1, 1, 2)]
    static let nær = [f("klokke", 0, 0, 1, 1), f("kalender", 2, 0, 1, 2, ["skjulte": ["oppdiktet|skjult"]]), f("brev", 2, 2, 1, 2), f("husarbeid", 0, 1, 1, 3),
                      f("jobb", 1, 0, 1, 2), f("bilder", 1, 2, 1, 2, ["sekunder": 3600, "kilde": "telefon"])]
    /// Hvor mange av alt: hendelser, rader, varer, beskjeder, e-poster, gjøremål, poster, lys. «matrise-2» gir to.
    static let antall = Int(del.split(separator: "-").last ?? "") ?? 24
    static let konto = "00000000-0000-0000-0000-0000000000A1"
    static let lang = " med litt lang tekst så den går over flere linjer"

    static func json(_ o: Any) -> Data { (try? JSONSerialization.data(withJSONObject: o)) ?? Data() }

    struct Oppdiktet { var id: String, jobb: Bool, tittel: String, notat: String, start: Date, slutt: Date }
    nonisolated static func hendelser() -> [Oppdiktet] {
        let nå = Date(), dag = Calendar.current.startOfDay(for: nå)
        var ut: [Oppdiktet] = []
        for n in 0..<antall {
            // Få avtaler: etter vakta, så «Etter vakta» synes
            let fra: Date = nå.addingTimeInterval(TimeInterval(antall < 10 ? 36000 + 28800 + 1800 + n * 3600 : n * 2400 + 900))
            ut.append(Oppdiktet(id: "h\(n)", jobb: false, tittel: "Oppdiktet avtale \(n)" + (n % 3 == 0 ? lang : ""), notat: "", start: fra, slutt: fra.addingTimeInterval(3600)))
        }
        let tog = (0..<antall).map { "Tog 12\($0) AAA – BBB" }.joined(separator: "\n")
        for n in 0..<min(6, antall) {
            let fra: Date = antall < 10 ? nå.addingTimeInterval(TimeInterval(n * 86400 + 36000)) : dag.addingTimeInterval(TimeInterval(n * 86400 + 72000))
            ut.append(Oppdiktet(id: "v\(n)", jobb: true, tittel: "Vakt", notat: "––– Fra Jobb –––\nDagsverk 1\n20:00 AAA – 04:00 AAA\n\(tog)\n––– slutt Jobb –––", start: fra, slutt: fra.addingTimeInterval(28800)))
        }
        return ut
    }

    static func leggData() {
        let l = UserDefaults.standard
        l.set(json(borte), forKey: "hjem.vegg.fliser"); l.set(json(nær), forKey: "hjem.vegg.fliser.naer")
        l.set(del.contains("rn") ? "rn" : "vanlig", forKey: "hjem.prove.ipad")
        l.set(del.contains("rn") ? "rn" : "vanlig", forKey: "hjem.prove.speil")
        l.set(false, forKey: "varsler"); l.set(30, forKey: "naer.minutter")   // står åpen gjennom hele prøven
        l.set(try? JSONEncoder().encode(SpotifyStyrer.Laat(uri: "spotify:track:oppdiktet", navn: "Oppdiktet sang med et ganske langt navn", artist: "Oppdiktet artist", lengde: 200)), forKey: "spotify.laat")
        let mappe = URL.applicationSupportDirectory.appending(path: "Telefonbilder")
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        for (n, s) in [CGSize(width: 1600, height: 1200), CGSize(width: 900, height: 1600), CGSize(width: 3000, height: 400)].enumerated() {
            let b = UIGraphicsImageRenderer(size: s).image { c in
                UIColor(hue: CGFloat(n) / 3, saturation: 0.5, brightness: 0.8, alpha: 1).setFill(); c.fill(CGRect(origin: .zero, size: s))
                UIColor.white.setFill(); c.cgContext.fillEllipse(in: CGRect(x: s.width * 0.6, y: s.height * 0.2, width: s.height * 0.3, height: s.height * 0.3))
            }
            try? b.jpegData(compressionQuality: 0.8)?.write(to: mappe.appending(path: "0\(n).jpg"))
        }
        struct Fil: Encodable { var calendars: [GCalendar]; var events: [CalEvent]; var saved: Date }
        let id = UUID(uuidString: konto)!
        let k = GCalendar(accountID: id, calendarID: "oppdiktet", name: "Oppdiktet", colorHex: "#2173F2", writable: true, primary: true, eier: true)
        let j = GCalendar(accountID: id, calendarID: "jobb", name: "Jobb", colorHex: "#F27321", writable: true, primary: false, eier: true)
        let e = hendelser().map { h in
            let kal = h.jobb ? j.id : k.id
            var c = CalEvent(id: "\(kal)|\(h.id)", calendarKey: kal, eventID: h.id, title: h.tittel, start: h.start, end: h.slutt, allDay: false)
            c.notes = h.notat
            return c
        }
        if let d = try? JSONEncoder().encode(Fil(calendars: [k, j], events: e, saved: .now)) {
            try? FileManager.default.createDirectory(at: Maanedslager.gammelFil.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? d.write(to: Maanedslager.gammelFil)
        }
        SBHandleData.skriv()
    }

    nonisolated static func svar(_ r: URLRequest) -> String? {
        let adr = r.url?.absoluteString.removingPercentEncoding ?? ""
        func tekst(_ o: Any) -> String { String(data: (try? JSONSerialization.data(withJSONObject: o)) ?? Data("[]".utf8), encoding: .utf8) ?? "[]" }
        if adr.contains("api.met.no") {
            let t = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 / 3600).rounded(.down) * 3600), iso = ISO8601DateFormatter()
            var rader: [[String: Any]] = []
            for n in 0..<80 {
                let timer: Int = n < 55 ? n : 55 + (n - 55) * 6
                let nå: [String: Any] = ["details": ["air_temperature": Double(n % 24) - 8.4, "wind_speed": 3.2]]
                let symbol: [String: Any] = ["symbol_code": n % 5 == 0 ? "lightsnowshowers_night" : "partlycloudy_night"]
                let neste: [String: Any] = ["summary": symbol, "details": ["precipitation_amount": n == 6 ? 0.7 : 0.0]]
                let data: [String: Any] = ["instant": nå, n < 55 ? "next_1_hours" : "next_6_hours": neste]
                rader.append(["time": iso.string(from: t.addingTimeInterval(TimeInterval(timer * 3600))), "data": data])
            }
            return tekst(["properties": ["timeseries": rader]])
        }
        let alt = 0..<antall, nå = ISO8601DateFormatter().string(from: Date()), idag = String(nå.prefix(10))
        if adr.contains("rpc/hjem_rn_kode"), adr.contains(kodeSha) { return String(data: kodeFil, encoding: .utf8) }
        // Kalenderen og e-posten rett fra Google, som på iPaden
        if adr.contains("rpc/brev_kontoer_synk") { return tekst([["konto_id": konto, "etikett": "Oppdiktet", "epost": "oppdiktet@eksempel.invalid", "type": "gmail"]]) }
        if adr.contains("brev-google-tilgang") { return tekst(["access_token": "oppdiktet", "expires_in": 3600]) }
        if adr.contains("/calendarList") {
            return tekst(["items": [["id": "oppdiktet", "summary": "Oppdiktet", "backgroundColor": "#2173F2", "accessRole": "owner", "primary": true],
                                    ["id": "jobb", "summary": "Jobb", "backgroundColor": "#F27321", "accessRole": "owner"]]])
        }
        if adr.contains("googleapis.com/calendar"), adr.contains("/events") {
            let k = URLComponents(url: r.url!, resolvingAgainstBaseURL: false)?.queryItems ?? [], iso = ISO8601DateFormatter()
            func grense(_ n: String) -> Date? { k.first { $0.name == n }?.value.flatMap { iso.date(from: $0) } }
            let fra = grense("timeMin") ?? .distantPast, til = grense("timeMax") ?? .distantFuture
            let mine = hendelser().filter { $0.jobb == adr.contains("/calendars/jobb/") && $0.slutt > fra && $0.start < til }
            return tekst(["items": mine.map { ["id": $0.id, "summary": $0.tittel, "description": $0.notat, "status": "confirmed", "start": ["dateTime": iso.string(from: $0.start)], "end": ["dateTime": iso.string(from: $0.slutt)]] as [String: Any] }])
        }
        if adr.contains("gmail.googleapis.com") {
            if adr.contains("/messages?") { return tekst(["messages": alt.map { ["id": "e\($0)"] }, "resultSizeEstimate": antall]) }
            let id = r.url?.lastPathComponent ?? "e0", n = Double(id.dropFirst()) ?? 0
            let hoder = [["name": "From", "value": "Oppdiktet avsender \(id) <a@eksempel.invalid>"], ["name": "Subject", "value": "Oppdiktet emne \(id)" + lang], ["name": "Message-ID", "value": "<\(id)@eksempel.invalid>"]]
            return tekst(["internalDate": String(Int((Date().timeIntervalSince1970 - n * 3600) * 1000)), "snippet": "Oppdiktet utdrag" + lang, "payload": ["headers": hoder]])
        }
        // Edge-funksjonene og databasefunksjonene
        if adr.contains("functions/v1/hjem/ha-status") {
            var e: [[String: Any]] = alt.map { ["id": "light.l\($0)", "state": $0 % 2 == 0 ? "on" : "off", "navn": "Oppdiktet lampe \($0)", "attr": ["brightness": 120]] }
            if antall > 0 { e += [["id": "vacuum.v", "state": "docked", "navn": "Oppdiktet støvsuger"], ["id": "climate.tesla", "state": "off", "navn": "Oppdiktet bil", "attr": ["temperature": 20]],
                                  ["id": "sensor.tesla_battery_level", "state": "71", "navn": "Batteri"], ["id": "media_player.m", "state": "playing", "navn": "Oppdiktet høyttaler"]] }
            return tekst(["entiteter": e])
        }
        if adr.contains("functions/v1/budsjett") {
            let poster: [[String: Any]] = alt.map { ["id": "k\($0)", "navn": $0 < 3 ? ["Dagligvarer", "Diverse", "Strøm"][$0] : "Oppdiktet post \($0)", "aktivitet": -100.0 * Double($0), "tilgjengelig": $0 == 1 ? -50.0 : 900.0] }
            let mnd: [[String: Any]] = (0..<min(antall, 12)).map { ["maned": "2026-\(String(format: "%02d", $0 + 1))-01", "sum": 1000.0 + Double($0 * $0)] }
            return tekst(["grupper": [["kategorier": poster]], "nettoformue": mnd])
        }
        if adr.contains("rpc/hjem_sparing") {
            return tekst(["kontoer": alt.map { ["id": "s\($0)", "navn": "Oppdiktet konto \($0)", "saldo": 1000.0 * Double($0 + 1)] as [String: Any] },
                          "historikk": alt.map { ["dato": "2026-01-\(String(format: "%02d", $0 + 1))", "sum": 1000.0 * Double($0)] as [String: Any] }])
        }
        if adr.contains("functions/v1/hjem/") { return "{\"ikkeOppsatt\":true}" }
        guard (r.httpMethod ?? "GET") == "GET" else { return nil }
        if adr.contains("/rest/v1/tasks") {
            guard !adr.contains("offset=") || adr.contains("offset=0") else { return "[]" }
            return tekst(alt.flatMap { n in ["o", "tody-"].map { ["id": "\($0)\(n)", "t": "Oppdiktet \($0 == "o" ? "gjøremål" : "husarbeid") \(n)" + (n % 3 == 0 ? lang : ""), "p": $0 == "o" ? "jobb" : "hjem", "d": idag, "updated_at": nå, "done": false] as [String: Any] } })
        }
        if adr.contains("/rest/v1/hjem_liste") {
            guard !adr.contains("done=eq.true") else { return "[]" }
            let liste = adr.contains("eq.handle") ? "handle" : "huske"
            return tekst(alt.map { ["id": "\(liste)\($0)", "liste": liste, "tekst": "Oppdiktet \(liste) \($0)" + ($0 % 3 == 0 ? lang : ""), "done": false, "frist": idag, "created_at": nå, "laget_av": "Tor"] as [String: Any] })
        }
        if adr.contains("/rest/v1/hjem_beskjed") {
            return tekst(alt.map { ["id": "b\($0)", "fra": "Tor", "til": "Alle", "tekst": "Oppdiktet beskjed \($0)" + lang, "arkivert": false, "created_at": nå] as [String: Any] })
        }
        guard adr.contains("/rest/v1/hjem_innstillinger") else { return nil }
        if adr.contains("eq.sted") { return tekst([["id": "sted", "data": ["lat": 60.0, "lon": 10.0, "navn": "Oppdiktet"]]]) }
        if adr.contains("sparemal") { return tekst([["id": "sparemal", "data": ["mal": alt.map { ["id": "m\($0)", "navn": "Oppdiktet mål \($0)", "konto": "alle", "belop": 5000.0 * Double($0)] as [String: Any] }]]]) }
        if adr.contains("hjem.prove*") {
            guard del.contains("rn") else { return "[]" }
            if del.contains("bilder") { return tekst(bildeRader()) }
            func med(_ f: [[String: Any]]) -> [[String: Any]] { f.map { $0.merging(["id": $0["type"] ?? ""]) { $1 } } }
            // «rn-swift»: flisene i React Native-veggen tegnes av Swift
            let typer: [String] = del.contains("rn-swift") ? ["klokke", "vaer", "jobb", "bilder", "kalender", "brev", "husarbeid"] : []
            return tekst([["id": "hjem.prove.rn.valg.swift", "data": ["v": typer]]] + ["", "gang."].flatMap { v in
                [["id": "hjem.prove.rn.vegg.\(v)Tor.borte", "data": ["v": med(borte)]], ["id": "hjem.prove.rn.vegg.\(v)Tor.naer", "data": ["v": med(nær)]]] as [[String: Any]] })
        }
        guard adr.contains("like.hjem.vegg") else { return nil }
        return tekst([["id": "hjem.vegg.fliser", "data": ["v": borte, "fra": "x"]], ["id": "hjem.vegg.fliser.naer", "data": ["v": nær, "fra": "x"]]] as [[String: Any]])
    }

    // MARK: Bilder med tastaturet oppe (Tor 28.12.2026)

    static let kodeNavn = ProcessInfo.processInfo.environment["VP_KODE"] ?? "foer"
    static let kodeFil: Data = Bundle.main.url(forResource: "kode-\(kodeNavn)", withExtension: "txt").flatMap { try? Data(contentsOf: $0) } ?? Data()
    static let kodeSha = SHA256.hash(data: kodeFil).map { String(format: "%02x", $0) }.joined()

    /// Koden over nett ligger i raden i samme form som på serveren, med den gamle utgaven ved siden av
    nonisolated static func bildeRader() -> [[String: Any]] {
        func med(_ f: [[String: Any]]) -> [[String: Any]] { f.map { $0.merging(["id": $0["type"] ?? ""]) { a, _ in a } } }
        let motor = ProcessInfo.processInfo.environment["VP_MOTOR"] ?? ""
        func u(_ sha: String, _ bro: Int) -> [String: Any] { ["bro": bro, "sha": sha, "motor": motor, "kode": "https://oppdiktet.invalid/rest/v1/rpc/hjem_rn_kode?sha=\(sha)"] }
        let smartL = f("smart", 0, 1, 1, 3), smartN = f("smart", 0, 0, 1, 4)
        let l = [f("klokke", 0, 0, 1, 1), smartL, f("bilder", 1, 0, 2, 4, ["sekunder": 3600, "kilde": "telefon"])]
        let n = [smartN, f("vaer", 1, 0, 1, 2), f("kalender", 2, 0, 1, 2), f("liste", 1, 2, 1, 2), f("handle", 2, 2, 1, 1)]
        var ut: [[String: Any]] = [["id": "hjem.prove.rn", "data": ["v": u(String(repeating: "a", count: 64), 3).merging(["utgaver": [u(kodeSha, 5)]]) { a, _ in a }]]]
        for v in ["", "gang."] {
            ut.append(["id": "hjem.prove.rn.vegg.\(v)Tor.borte", "data": ["v": med(l)]])
            ut.append(["id": "hjem.prove.rn.vegg.\(v)Tor.naer", "data": ["v": med(n)]])
        }
        for v in ["liste", "liste@gang.Tor"] { ut.append(["id": "hjem.prove.rn.innhold.\(v)", "data": ["v": ["type": "liste", "navn": "Oppdiktet liste", "rader": (0..<4).map { ["id": "r\($0)", "tekst": "Oppdiktet punkt \($0)", "ferdig": false] as [String: Any] }] as [String: Any]] as [String: Any]]) }
        return ut
    }

    @MainActor static func alleVinduer() -> [UIWindow] { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).filter { !$0.isHidden } }
    @MainActor static func let_<T>(_ v: UIView, _ treff: (UIView) -> T?) -> T? {
        guard !v.isHidden, v.alpha > 0.01 else { return nil }
        for u in v.subviews.reversed() { if let t = let_(u, treff) { return t } }
        return treff(v)
    }
    @MainActor static func finn<T>(_ treff: (UIView) -> T?) -> T? {
        for v in alleVinduer().filter({ $0 !== tastVindu }).sorted(by: { $0.windowLevel > $1.windowLevel }) {
            var kjede = [v.rootViewController].compactMap { $0 }
            while let n = kjede.last?.presentedViewController { kjede.append(n) }
            for k in kjede.reversed() { if let t = let_(k.view, treff) { return t } }
        }
        return nil
    }
    @MainActor static func felt(_ navn: String) -> UIView? {
        finn { v in
            if let t = v as? UITextField, (t.placeholder ?? t.attributedPlaceholder?.string ?? "").contains(navn) || (t.accessibilityLabel ?? "").contains(navn) { return t }
            if let t = v as? UITextView, (t.accessibilityLabel ?? "").contains(navn) { return t }
            return nil
        }
    }
    @MainActor static func fokus(_ navn: String) async -> Bool {
        guard let t = felt(navn) else { si("fant ikke feltet \(navn)"); return false }
        // Simulatoren uten vindu kan ikke snus på ordentlig: tastaturet la seg langs feil kant. Derfor et tegnet tastatur i målene til et
        // liggende iPad 9 (408 pt), med de samme beskjedene som systemet sender. Appen flytter seg som på en ekte skjerm.
        (t as? UITextField)?.inputView = UIView(frame: .zero); (t as? UITextView)?.inputView = UIView(frame: .zero)
        let ok = t.becomeFirstResponder(); await vent(0.8)
        falskt(true); await vent(2.2)
        let r = t.convert(t.bounds, to: nil)
        si("felt «\(navn)» i fokus \(ok), y \(Int(r.minY))–\(Int(r.maxY)), tastaturet fra y \(Int(tast.minY)) (høyde \(Int(tast.height)))\(r.maxY > tast.minY ? " DEKKET" : "")")
        return ok
    }
    @MainActor static func skriv(_ t: String) async {
        if let k = finn({ v -> UIKeyInput? in v.isFirstResponder ? v as? UIKeyInput : nil }) { k.insertText(t) } else { si("ingen har fokus") }
        await vent(1.5)
    }
    @MainActor static var tastVindu: UIWindow?
    @MainActor static func falskt(_ oppe: Bool) {
        guard let sc = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let b = sc.coordinateSpace.bounds, pad = UIDevice.current.userInterfaceIdiom == .pad, h: CGFloat = pad ? 408 : 291
        let opp = CGRect(x: 0, y: b.height - h, width: b.width, height: h), nede = CGRect(x: 0, y: b.height, width: b.width, height: h)
        tast = oppe ? opp : nede
        let info: [AnyHashable: Any] = [UIResponder.keyboardFrameBeginUserInfoKey: oppe ? nede : opp, UIResponder.keyboardFrameEndUserInfoKey: oppe ? opp : nede,
                                        UIResponder.keyboardAnimationDurationUserInfoKey: 0.25, UIResponder.keyboardAnimationCurveUserInfoKey: 7, UIResponder.keyboardIsLocalUserInfoKey: true]
        for n in oppe ? [UIResponder.keyboardWillShowNotification, UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardDidShowNotification] : [UIResponder.keyboardWillHideNotification, UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardDidHideNotification] {
            NotificationCenter.default.post(name: n, object: nil, userInfo: info)
        }
        tastVindu?.isHidden = true; tastVindu = nil
        guard oppe else { return }
        let v = UIWindow(windowScene: sc); v.windowLevel = .alert + 10; v.isUserInteractionEnabled = false; v.frame = b; v.backgroundColor = .clear
        let vc = UIViewController(); vc.view.backgroundColor = .clear; v.rootViewController = vc
        let flate = UIView(frame: opp); flate.backgroundColor = UIColor(white: 0.82, alpha: 1); vc.view.addSubview(flate)
        let rader = ["qwertyuiopå", "asdfghjkløæ", "zxcvbnm,."], topp: CGFloat = pad ? 55 : 44, rh = (h - topp - 8) / 4
        for (y, rad) in rader.enumerated() { let kb = b.width / 12; for (x, c) in rad.enumerated() {
            let l = UILabel(frame: CGRect(x: CGFloat(x) * kb + CGFloat(y) * kb * 0.4 + 4, y: topp + CGFloat(y) * rh + 4, width: kb - 8, height: rh - 8)); l.text = String(c); l.textAlignment = .center; l.backgroundColor = .white; l.layer.cornerRadius = 6; l.clipsToBounds = true; l.font = .systemFont(ofSize: 22); flate.addSubview(l)
        } }
        let m = UILabel(frame: CGRect(x: b.width * 0.22, y: topp + 3 * rh + 4, width: b.width * 0.56, height: rh - 8)); m.backgroundColor = .white; m.layer.cornerRadius = 6; m.clipsToBounds = true; flate.addSubview(m)
        v.isHidden = false; tastVindu = v
    }
    @MainActor static func ned() async { falskt(false); for v in alleVinduer() { v.endEditing(true) }; await vent(1.2) }
    @MainActor static func trykk(_ navn: String, _ vente: Double = 1.5) async {
        let ok = finn { v in (v.accessibilityLabel ?? "") == navn && v.accessibilityActivate() ? true : nil } ?? false
        if !ok { si("fikk ikke trykket «\(navn)»") }
        await vent(vente)
    }
    @MainActor static var tast = CGRect.zero
    @MainActor static func bilde(_ n: String) async { si("BILDE \(n)"); await vent(4) }

    /// Skjermen snus på ordentlig, så tastaturet også ligger riktig
    @MainActor static func snu() async {
        guard del.hasPrefix("rn"), let v = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        UIDevice.current.setValue(UIDeviceOrientation.landscapeLeft.rawValue, forKey: "orientation")
        v.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { si("snu: \($0)") }
        await vent(3)
        si("retning \(v.effectiveGeometry.interfaceOrientation.rawValue), skjerm \(Int(v.screen.bounds.width))x\(Int(v.screen.bounds.height))")
    }
    @MainActor static func forste(_ navn: String, _ vente: Double = 2) async {
        func let2(_ v: UIView) -> Bool { if (v.accessibilityLabel ?? "") == navn, v.accessibilityActivate() { return true }; for u in v.subviews where let2(u) { return true }; return false }
        if !alleVinduer().contains(where: { let2($0) }) { si("fikk ikke trykket «\(navn)»") }
        await vent(vente)
    }
    @MainActor static func bilder() async {
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { n in
            let r = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect) ?? .zero
            MainActor.assumeIsolated { tast = r }
        }
        await snu()
        si("kode \(kodeNavn) \(kodeSha.prefix(8)), \(kodeFil.count) byte, i bruk \(RNKode.shared.info)")
        await vent(4)
        await bilde("01-vegg-aapen")
        if await fokus("Legg til") { await bilde("02-liste-paa-veggen-tastatur"); await ned() }
        RNBro.shared.leggTil(); await vent(4)
        await bilde("03-leggtil")
        if await fokus("Søk i flisene") { await bilde("04-leggtil-tastatur"); await skriv("vær"); await bilde("05-leggtil-sok"); await trykk("Himmelen i kveld", 1); await bilde("06-leggtil-lagt-til"); await ned() }
        await trykk("Tøm søket")
        await trykk("Home Assistant"); await bilde("07-leggtil-app"); await trykk("Alle")
        await trykk("Min rekkefølge"); await bilde("08-leggtil-min"); await trykk("Populære"); await trykk("Apper")
        await trykk("Ferdig", 2)
        RNBro.shared.si(["type": "innstillinger"]); await vent(3)
        if await fokus("Søk i innstillinger") { await skriv("lås"); await bilde("09-innstillinger-tastatur"); await ned() }
        await trykk("Ferdig", 2)
        Vegg.shared.rediger = true; await vent(2)
        await bilde("10-rediger")
        await forste("Endre", 3); await bilde("11-smart-blyant")
        await trykk("Viser det beste fra"); await bilde("12-smart-fliser")
        if await fokus("Søk i flisene") { await skriv("sp"); await bilde("13-smart-fliser-tastatur"); await ned() }
        await trykk("Spotify", 1)
        await trykk("Ferdig", 2)
        await trykk("Endre", 3); await trykk("Flere valg"); await trykk("Utseende"); if await fokus("Navn") { await bilde("14-blyant-navn-tastatur"); await ned() }
        await trykk("Ferdig", 2)
        Vegg.shared.rediger = false; await vent(1)
        Naerhet.shared.lås(); await vent(6)
        await bilde("15-laast")
        await vent(65); await bilde("16-laast-etter-et-minutt")
        si("kode i bruk til slutt \(RNKode.shared.info)")
    }

    // MARK: Gangen i prøven

    @MainActor static func vent(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }

    @MainActor static func tilstand() -> String {
        let v = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first
        return "skjerm \(Int(v?.bounds.width ?? 0))x\(Int(v?.bounds.height ?? 0)), \(Naerhet.shared.nær ? "åpen" : "låst"), \(Vegg.shared.oppsett.rawValue), viser \(ProveData.shared.ipad), "
            + "fra Swift i React Native \(RNBro.shared.rammer.map(\.flis.type.rawValue)), \(data())"
    }
    /// Så en tom prøve aldri går for å være en full
    @MainActor static func data() -> String {
        let l = VeggKalender.shared.lager, k = Calendar.current, m = MacData.shared
        let h = (0..<3).reduce(0) { n, i in n + (k.date(byAdding: .day, value: i, to: .now).map { l.events(on: $0).count } ?? 0) }
        return "hendelser \(h), huskeliste \(Store.shared.liste.count), varer \(HandleLager.felles.varer.count), beskjeder \(Store.shared.beskjeder.count), e-post \(VeggBrev.shared.brev.count), "
            + "budsjett \(VeggBudsjett.shared.kategorier.count), formue \(VeggBudsjett.shared.formue.count), sparemål \(m.sparemal.count), lys \(m.lys.count), vær \(Store.shared.vaer != nil), gjøreliste \(GjorelisteUtlogging.antallOppgaver)"
    }

    /// Alt hentes en gang til her, så prøven ikke er avhengig av når appens egne runder går. Mangler noe, er prøven rød.
    @MainActor static func fyll() async -> Bool {
        await Store.shared.last()
        await MacData.shared.lastInnstillinger(); await MacData.shared.lastSparing(); await MacData.shared.lastHA()
        await VeggKalender.shared.hent(); await VeggBrev.shared.hent(); await VeggBudsjett.shared.hent(tving: true)
        let l = VeggKalender.shared.lager, k = Calendar.current
        let h = (0..<3).reduce(0) { n, i in n + (k.date(byAdding: .day, value: i, to: .now).map { l.events(on: $0).count } ?? 0) }
        let tall = [h, Store.shared.liste.count, HandleLager.felles.varer.count, Store.shared.beskjeder.count, VeggBrev.shared.brev.count,
                    VeggBudsjett.shared.kategorier.count, VeggBudsjett.shared.formue.count, MacData.shared.sparemal.count, MacData.shared.lys.count]
        guard Store.shared.vaer != nil, tall.allSatisfy({ antall == 0 ? $0 == 0 : $0 >= min(antall, 10) || antall < 10 }) else { si("FEIL: de oppdiktede dataene kom ikke fram: \(data())"); return false }
        return true
    }

    /// Hver flistype Swift tegner, i alle målene en flis kan ha, i begge stilene
    @MainActor static func matrise(_ låst: Bool) async {
        guard let s = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { si("FEIL: fant ikke vinduet"); return }
        let v = UIWindow(windowScene: s)
        v.windowLevel = .normal + 1
        for h in 1...4 { for b in 1...3 { for enkel in [false, true] {
            si("\(låst ? "låst" : "åpen") \(b)x\(h)\(enkel ? " enkel" : "")")
            let fliser = FlisType.allCases.filter { $0 != .profil }.map { t in
                var f = VeggFlis(type: t, x: 0, y: 0, b: b, h: h)
                if t == .bilder { f.kilde = "telefon"; f.sekunder = 3600 }
                if enkel { f.utseende = "tradisjonell"; f.visTittel = false; f.stil = "kompakt" }
                return f
            }
            v.rootViewController = UIHostingController(rootView: ScrollView {
                VStack(spacing: 10) { ForEach(fliser) { VeggInnholdAlene(flis: $0).frame(width: 353 * CGFloat(b) - 10, height: 180 * CGFloat(h) - 10).clipped() } }
            }.dynamicTypeSize(.xxLarge ... .accessibility3).environmentObject(Store.shared).environmentObject(MacData.shared))
            v.isHidden = false
            await vent(h == 1 && b == 1 && !enkel ? 6 : 1.5)
        } } }
        v.isHidden = true
        v.rootViewController = nil
    }

    @MainActor static func åpne() async -> Bool {
        Naerhet.shared.prøveÅpne()
        guard await fyll() else { return false }
        await vent(6)
        guard Naerhet.shared.nær else { si("FEIL: veggen åpnet ikke"); return false }
        return true
    }

    @MainActor static func kjor() async {
        let lenge = Double(ProcessInfo.processInfo.environment["VP_LENGE"] ?? "") ?? 0
        await vent(8)
        si("\(UIDevice.current.systemVersion), iPad \(UIDevice.current.userInterfaceIdiom == .pad), innlogget \(Store.shared.innlogget), fast vegg \(Store.shared.erFastVegg), \(tilstand())")
        guard del != "utlogget" else { si("FERDIG"); return }
        if del.hasPrefix("matrise") {
            guard await fyll() else { return }
            await matrise(true)
            guard await åpne() else { return }
            await matrise(false)
            si(data())
            si("FERDIG"); return
        }
        var speil: UIWindow?
        if del.hasPrefix("speil") {
            // Den indre skjermen på iPhone Duo kan ikke åpnes fra kommandolinja: speilet legges over i iPadens form
            guard let s = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { si("FEIL: fant ikke vinduet"); return }
            for (n, o) in [("hjem.vegg.fliser", borte), ("hjem.vegg.fliser.naer", nær)] { if let d = try? JSONDecoder().decode([VeggFlis].self, from: json(o)) { Vegg.shared.bruk(d, for: n) } }
            Store.shared.speiler = true
            Naerhet.shared.start(vegg: false, speil: true)
            let v = UIWindow(windowScene: s)
            v.windowLevel = .normal + 1
            v.rootViewController = UIHostingController(rootView: VeggSpeil(innstillinger: {}).environment(\.horizontalSizeClass, .regular).environmentObject(Store.shared).environmentObject(MacData.shared))
            v.isHidden = false
            speil = v
            await vent(5)
        }
        if del.contains("igjen") { await vent(3); si("LÅS etter omstart, uten å røre noe: åpen \(Naerhet.shared.nær)"); si("FERDIG"); return }
        guard await åpne() else { return }
        si(tilstand())
        guard Vegg.shared.oppsett == .nær else { si("FEIL: Nær vises ikke"); return }
        if del.contains("bilder") { await bilder(); si("FERDIG"); return }
        if del.contains("laas") {
            let n = Naerhet.shared
            si("LÅS regel finger \(n.regel.finger) husk \(n.regel.husk) ikon \(n.ikon)")
            si("LÅS åpnet: \(n.nær)")
            Vegg.shared.profil = "Elisabeth"; await vent(1); let e = n.nær; Vegg.shared.profil = "Tor"; await vent(1)
            si("LÅS etter profilbytte: hos henne \(e), tilbake \(n.nær)")
            n.besøk = true; await vent(1); let b = n.nær; n.besøk = false; await vent(1)
            si("LÅS under Besøk \(b), etterpå \(n.nær)")
            n.lås(); await vent(5); si("LÅS låst: åpen \(n.nær)")
            n.medFinger(); await vent(3); si("LÅS uten et ekte trykk: åpen \(n.nær)")
            n.prøveÅpne(); await vent(2); si("LÅS åpnet igjen: \(n.nær)")
            await bilde("20-telefon-aapen")
            si("FERDIG"); return
        }
        if lenge > 0 { await vent(lenge); si("etter \(Int(lenge)) s: \(tilstand())") }
        // Låst og åpnet igjen, som når klokka går og kommer
        for _ in 0..<2 { Naerhet.shared.lås(); await vent(2); Naerhet.shared.prøveÅpne(); await vent(2) }
        Naerhet.shared.lås(); await vent(3)
        si(tilstand())
        Vegg.shared.rediger = true; si("rediger"); await vent(3)
        Vegg.shared.rediger = false; Naerhet.shared.besøk = true; si("besøk"); await vent(3)
        Naerhet.shared.besøk = false; UserDefaults.standard.set(true, forKey: "topp.klokke"); si("klokke i toppen"); await vent(3)
        speil?.isHidden = true
        si("FERDIG")
    }
}
