import Foundation
import Felles
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Security
import WidgetKit
import Network

/// Slik henter visningene lageret (`@Lager var store: Store`). På iPhone er det vanlig `@EnvironmentObject`.
/// På Mac leses det ene lageret direkte: 1.0.41 krasjet med Swifts feilstopp inne i SwiftUI mens en visning ble
/// tegnet, mest trolig fordi en del av vinduet ikke fikk lageret med seg fra miljøet (krasjrapport 1.1.2027).
/// Bruk aldri `@EnvironmentObject` direkte i kode Mac-appen deler.
#if os(macOS)
@MainActor @propertyWrapper
struct Lager: DynamicProperty {
    @ObservedObject private var store = Store.delt
    init() {}
    var wrappedValue: Store { store }
    var projectedValue: ObservedObject<Store>.Wrapper { $store }
}
#else
typealias Lager = EnvironmentObject<Store>
#endif

@MainActor
final class Store: ObservableObject {
    #if os(macOS)
    static let delt = Store()
    #endif
    @Published var innlogget = API.shared.isLoggedIn
    /// Måneden Tor så på sist huskes, så appen åpner der han var (Tor 13.12.2026, gk-budsjett-30)
    /// Sto han i måneden som var «nå», åpner appen i den nye måneden etter et månedsskifte – ellers ville januarlønna blitt
    /// fordelt i desember (kontroll 2026-12-22-ko-budsjett-2).
    @Published var maned = Store.manedVedStart() {
        didSet {
            UserDefaults.standard.set(maned, forKey: "budsjettManed")
            UserDefaults.standard.set(maned == Date().forsteIManed, forKey: "budsjettManedVarNaa")
        }
    }
    private static func manedVedStart() -> Date {
        let u = UserDefaults.standard, naa = Date().forsteIManed
        guard let sist = (u.object(forKey: "budsjettManed") as? Date)?.forsteIManed else { return naa }
        if sist == naa { u.set(true, forKey: "budsjettManedVarNaa") }
        return u.bool(forKey: "budsjettManedVarNaa") ? naa : sist
    }
    @Published var oversikt: Oversikt?
    @Published var kategorier: [KategoriInfo] = [] { didSet { regnValgbare() } }
    @Published var grupper: [GruppeInfo] = [] { didSet { regnValgbare() } }
    @Published var laster = false
    @Published var feil: String?
    /// Tjenesten og feilkoden til `feil`, vist i feilbanneret (designgjennomgangen 20.12.2026).
    @Published var feilKode: String?
    @Published var synker = false
    /// Øker når en transaksjon er lagret, så åpne lister henter på nytt.
    @Published var transaksjonerEndret = 0

    var manedIso: String { Fmt.iso(maned) }

    private struct Stempel: Decodable { var s: String }

    /// Når denne enheten sist lagret noe. Signalet om egne endringer venter litt, så flere lagringer gir én henting.
    private var sistSkrevet = Date.distantPast

    /// Live (Tor 24.12.2026): endres en transaksjon mens appen vises, for eksempel når Claude flytter den i databasen,
    /// hentes tallene og åpne lister på nytt. Går til visningen forsvinner.
    /// Supabase Realtime sier fra når noe er endret (BudsjettLive), og først da spørres serveren. Før ble den spurt hvert
    /// 4. sekund, 900 kall i timen, også mens Tor jobbet i en annen app (feiljakt 2026-12-25-kode-budsjett-stempel-kvote).
    /// Står ikke forbindelsen, spørres det hvert 30. sekund; står den, hvert 10. minutt for sikkerhets skyld.
    func folgMed() async {
        let live = BudsjettLive()
        defer { live.steng() }
        var forrige: String?
        var sistSpurt = Date.distantPast
        var ventTil = Date.distantPast
        while !Task.isCancelled {
            #if os(macOS)
            let synlig = NSApp.occlusionState.contains(.visible), borte = false
            #else
            let synlig = UIApplication.shared.applicationState == .active, borte = UIApplication.shared.applicationState == .background
            #endif
            if borte || !innlogget { live.steng() } else if synlig { live.kobleTil() }
            let naa = Date()
            let sporNaa = Self.skalSporre(tilkoblet: live.tilkoblet, endret: live.endret, sidenSpurt: naa.timeIntervalSince(sistSpurt),
                                          sidenSkrevet: naa.timeIntervalSince(sistSkrevet))
            if synlig, innlogget, ko.isEmpty, naa >= ventTil, sporNaa {
                sistSpurt = naa
                live.endret = false
                if let ny = try? await API.shared.hent(Stempel.self, "stempel") {
                    if let forrige, forrige != ny.s { await last(); transaksjonerEndret += 1 }
                    forrige = ny.s
                } else {
                    // Stille ved feil: uten nett skal det ikke komme et banner. Prøver igjen om et halvt minutt.
                    live.endret = true
                    ventTil = Date().addingTimeInterval(30)
                }
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    nonisolated static func skalSporre(tilkoblet: Bool, endret: Bool, sidenSpurt: TimeInterval, sidenSkrevet: TimeInterval) -> Bool {
        guard tilkoblet else { return sidenSpurt >= 30 }
        return (endret && sidenSkrevet >= 5) || sidenSpurt >= 600
    }

    /// Kategorier man kan velge på en transaksjon, gruppert som i budsjettet.
    /// Regnes ut én gang når kategoriene endres, ikke for hver rad som tegner kategorimenyen (yt-budsjett-2).
    private(set) var valgbareGrupper: [GruppeMedKategorier] = []
    private func regnValgbare() {
        valgbareGrupper = grupper.filter { !$0.skjult }.compactMap { g in
            let k = kategorier.filter { $0.gruppe_id == g.id && !$0.skjult && $0.spesial == nil }
            return k.isEmpty ? nil : GruppeMedKategorier(gruppe: g, kategorier: k)
        }
    }
    var inntektKategori: KategoriInfo? { kategorier.first { $0.spesial == "inntekt" } }
    var budsjettKontoer: [Konto] { (oversikt?.kontoer ?? []).filter { $0.pa_budsjett } }
    var sporingsKontoer: [Konto] { (oversikt?.kontoer ?? []).filter { !$0.pa_budsjett } }
    var alleKategorierIBudsjett: [BudsjettKategori] { (oversikt?.grupper ?? []).flatMap { $0.kategorier ?? [] } }
    func kategoriNavn(_ id: String?) -> String? { kategorier.first { $0.id == id }?.navn }

    /// Siden ble lukket eller hentingen startet på nytt: ikke en feil
    nonisolated static func avbrutt(_ e: Error) -> Bool { e is CancellationError || (e as? URLError)?.code == .cancelled }

    func vis(_ e: Error) {
        if case APIError.notLoggedIn = e { innlogget = false; return }
        if (e as? URLError)?.code == .cancelled { return }
        settFeil(norskFeil(e), kode: Self.feilkode(e), detaljer: String(describing: e))
        // Serveren sier nei også etter fornying: be om innlogging. Køen og tallene på enheten beholdes (29.12.2026).
        if case APIError.http(401, _) = e { innlogget = false }
    }

    /// Som `vis`, og «Prøv igjen» i banneret kjører sidens egen henting på nytt
    func vis(_ e: Error, provIgjen p: @escaping () async -> Void) {
        provIgjen = p
        vis(e)
    }
    /// Siden fikk tallene sine likevel: feilen er ikke lenger sann
    func hentetLikevel() { feil = nil; provIgjen = nil }

    /// Endringer som venter på nett (regnet ut lokalt så lenge)
    @Published var ko: [BudsjettOp] = BudsjettKo.les()
    /// Tor har valgt «Logg ut når de er sendt»: logger ut så snart køen er tom (skisse 1 A, 21.12.2026).
    @Published var loggUtNarSendt = false
    /// Handlingen som sist feilet, så «Prøv igjen» i banneret gjør den på nytt – ikke bare laster tallene (gk-budsjett-03).
    var provIgjen: (() async -> Void)?

    /// Følger med på nettet og sender køen så snart det er tilbake (før ble den bare sendt ved neste innlasting).
    private let nettvakt = NWPathMonitor()
    private var senderKo = false
    private var sisteKoForsok = Date.distantPast

    init() {
        nettvakt.pathUpdateHandler = { [weak self] sti in
            guard sti.status == .satisfied else { return }
            Task { @MainActor [weak self] in
                guard let self, !self.ko.isEmpty, self.innlogget else { return }
                await self.last()
            }
        }
        nettvakt.start(queue: DispatchQueue(label: "budsjett.nettvakt", qos: .utility))
        // Tallene fra sist vises med en gang; ferske hentes i bakgrunnen (feiljakt 2026-12-22-yt-budsjett-1).
        if innlogget { visLagret() }
    }

    /// Viser det som sist ble hentet for måneden (fra lageret på enheten), med køen lagt oppå. Gjør ingenting når
    /// det ikke finnes noe lagret. Før startet appen med tomt skjermbilde og hjul til nettet hadde svart.
    private func visLagret() {
        if let l = Mellomlager.hent("oversikt", ["maned": manedIso]),
           var ov = try? JSONDecoder().decode(Oversikt.self, from: l.data) {
            for op in ko { BudsjettKo.anvend(op, pa: &ov) }
            oversikt = ov
        }
        if kategorier.isEmpty, let l = Mellomlager.hent("kategorier", [:]),
           let kl = try? JSONDecoder().decode(KategoriListe.self, from: l.data) {
            kategorier = kl.kategorier
            grupper = kl.grupper
        }
    }

    /// Sist tallene kom ferske fra serveren
    private var sistHentet = Date.distantPast

    /// Appen kom fram igjen: henter på nytt og fører planlagte som har forfalt (gk-budsjett-10) – men ikke når en
    /// henting alt pågår (oppstart) eller forrige er under 30 sekunder gammel og ingenting venter (yt-budsjett-1 og -4).
    func framkomst() async {
        // Appen har ligget åpen over et månedsskifte mens han sto i «denne måneden»: gå til den nye, som ved oppstart.
        // Ellers ville januarlønna blitt fordelt i desember (kontroll 2026-12-22-ko-budsjett-6).
        if innlogget, maned != Date().forsteIManed, UserDefaults.standard.bool(forKey: "budsjettManedVarNaa") {
            maned = Date().forsteIManed
            visLagret()
            sistHentet = .distantPast
        }
        guard innlogget, !laster, !ko.isEmpty || Date().timeIntervalSince(sistHentet) > 30 else { return }
        await last()
        if innlogget { await PlanlagteLager.shared.kjorForfalte(self) }
    }

    /// Feil der forespørselen sikkert aldri nådde serveren. Ved tidsavbrudd eller brudd underveis
    /// kan serveren ha rukket å lagre, og da må en endring som legger til (flytt) ikke sendes på nytt.
    nonisolated static func sikkertIkkeSendt(_ e: URLError) -> Bool {
        [.notConnectedToInternet, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed,
         .dataNotAllowed, .internationalRoamingOff, .callIsActive, .secureConnectionFailed].contains(e.code)
    }

    /// Endringer som gir dobbel virkning om de utføres to ganger. «transaksjon_lagre» har en klient-id
    /// (`id` eller `ny_id`), så serveren lager ikke en ny rad om den kommer på nytt.
    nonisolated static func kanIkkeGjentas(_ handling: String, _ body: [String: Any]) -> Bool {
        switch handling {
        case "flytt": return true
        case "transaksjon_lagre": return body["id"] as? String == nil && body["ny_id"] as? String == nil
        default: return false
        }
    }

    nonisolated static func innloggingsfeil(_ kode: Int) -> Bool { kode == 401 || kode == 403 }

    private static let usikkerTekst = "Fikk ikke svar fra serveren i tide, så endringen er kanskje lagret og kanskje ikke. Tallene er hentet på nytt – sjekk dem før du prøver igjen."

    /// Sender en endring. Uten nett legges den i køen og regnes ut lokalt med en gang.
    @discardableResult
    func skriv(_ handling: String, _ body: [String: Any]) async -> Bool {
        // Ligger det noe i køen, prøv å sende den først (høyst hvert 15. sekund, så hvert trykk ikke henger)
        if !ko.isEmpty, Date().timeIntervalSince(sisteKoForsok) > 15 { await sendKo() }
        if ko.isEmpty {
            do { try await API.shared.kall(handling, body); provIgjen = nil; sistSkrevet = Date(); return true }
            catch let e as URLError where e.code != .cancelled {
                if !Self.sikkertIkkeSendt(e) && Self.kanIkkeGjentas(handling, body) {
                    settFeil(Self.usikkerTekst, kode: Self.feilkode(e))
                    await last()
                    return false
                }
                /* legges i køen under */
            }
            catch APIError.notLoggedIn {
                // Innloggingen er borte: endringen legges i køen og sendes når Tor har logget inn igjen (gk-budsjett-02).
                innlogget = false
            }
            catch let a as APIError {
                // Midlertidig feil på serveren (5xx/408/429): i køen som i sendKo, ikke tapt (gk-budsjett-02).
                // En flytting kan ha gått gjennom og legges ikke i køen.
                // 401/403: avvist på grunn av innloggingen, så ingenting er gjort. Endringen venter i køen (29.12.2026).
                if case .http(let kode, _) = a, Self.innloggingsfeil(kode) {
                    vis(a)   // 401: viser innloggingen
                } else {
                    guard case .http(let kode, _) = a, kode >= 500 || kode == 408 || kode == 429, !Self.kanIkkeGjentas(handling, body) else {
                        huskProvIgjen(handling, body); vis(a); return false
                    }
                }
            }
            catch is SupabaseFeil {
                // Fornyingen av innloggingen feilet midlertidig: endringen venter i køen (gk-budsjett-02).
            }
            catch {
                if (error as? URLError)?.code == .cancelled || error is CancellationError { return false }
                huskProvIgjen(handling, body); vis(error); return false
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return false }
        var op = BudsjettOp(handling: handling, body: data, maned: body["maned"] as? String)
        if handling == "sett_kategori" {
            // Husk kategorien før endringen, så endringen kan regnes på nytt oppå tallene ved ny lasting (gk-budsjett-08)
            let ids = Set(body["ids"] as? [String] ?? [])
            var gamle: [String: String] = [:]
            for t in Mellomlager.alleTransaksjoner() where ids.contains(t.id) { gamle[t.id] = t.kategori_id ?? "" }
            op.gamle = gamle
        }
        op.fjernes = BudsjettKo.fjernes(op, blant: Mellomlager.alleTransaksjoner())   // før radene endres under
        ko.append(op); BudsjettKo.skriv(ko)
        BudsjettKo.anvendPaTransaksjoner(op)
        if var ov = oversikt { BudsjettKo.anvend(op, pa: &ov); oversikt = ov }
        if frakoblet == nil { frakoblet = .distantPast }
        return true
    }

    /// Mac: satt når appen er i ferd med å avsluttes (⌘Q). Da rekker ingen Task å kjøre og ingenting kan vente på
    /// nettet, så det som skal lagres, legges rett i køen på disk og sendes ved neste start (feiljakt 2026-12-22-ff-budsjett-1).
    static var avslutter = false

    /// Legger en endring rett i køen på disk, uten å prøve nettet. Bare for avslutning.
    func skrivNa(_ handling: String, _ body: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        ko.append(BudsjettOp(handling: handling, body: data, maned: body["maned"] as? String))
        BudsjettKo.skriv(ko)
    }

    /// Som `lagre`, men rett i køen på disk (avslutning)
    func lagreNa(_ t: [String: Any]) {
        var t = t
        if t["id"] as? String == nil { t["id"] = nil; t["ny_id"] = UUID().uuidString.lowercased() }
        skrivNa("transaksjon_lagre", t)
    }

    /// «Prøv igjen» i feilbanneret sender den samme endringen på nytt (gk-budsjett-03).
    private func huskProvIgjen(_ handling: String, _ body: [String: Any]) {
        provIgjen = { [weak self] in
            guard let self else { return }
            if await self.skriv(handling, body), self.ko.isEmpty { await self.last() }
        }
    }

    /// Sender køen i rekkefølge når det er nett. Bare én sending om gangen, så ingen endring går to ganger.
    func sendKo() async {
        guard !senderKo else { return }
        senderKo = true
        defer { senderKo = false }
        sisteKoForsok = Date()
        while let op = ko.first {
            // Sendes i en egen oppgave, så den ikke avbrytes når skjermen som startet lastingen lukkes. Før kunne en
            // flytting nå serveren, bli avbrutt før svaret kom, bli liggende i køen og bli gjort to ganger (gk-budsjett-08).
            do { _ = try await Task { try await API.shared.kall(op.handling, op.dict) }.value }
            catch let e as URLError where e.code != .cancelled {
                // Kan ha gått gjennom: en flytting sendes ikke på nytt, Tor får beskjed om å sjekke.
                guard !Self.sikkertIkkeSendt(e) && Self.kanIkkeGjentas(op.handling, op.dict) else { return }
                settFeil(Self.usikkerTekst, kode: Self.feilkode(e))
            }
            catch APIError.notLoggedIn {
                // Innloggingen er borte: endringen blir liggende i køen til Tor har logget inn igjen.
                innlogget = false; return
            }
            catch let a as APIError {
                // Innloggingen ble avvist: endringen blir liggende til Tor er inne igjen. Før ble hele køen tømt her (29.12.2026).
                if case .http(let kode, _) = a, Self.innloggingsfeil(kode) {
                    settFeil("Innloggingen ble ikke godtatt. Endringene venter og sendes når du er logget inn.", kode: Self.feilkode(a))
                    if kode == 401 { innlogget = false }
                    return
                }
                // Midlertidig feil på serveren (5xx): endringen blir liggende og sendes på nytt senere (høyst fire forsøk).
                // En flytting kan ha gått gjennom og sendes ikke på nytt.
                if case .http(let kode, _) = a, kode >= 500 || kode == 408 || kode == 429, (op.forsok ?? 0) < 4, !Self.kanIkkeGjentas(op.handling, op.dict) {
                    if let i = ko.firstIndex(where: { $0.id == op.id }) { ko[i].forsok = (op.forsok ?? 0) + 1; BudsjettKo.skriv(ko) }
                    settFeil("Serveren hadde en feil, så en endring venter. Den sendes på nytt senere.", kode: Self.feilkode(a))
                    return
                }
                settFeil("En endring kunne ikke lagres: \(norskFeil(a))", kode: Self.feilkode(a), detaljer: String(describing: a))
            }
            catch {
                // Avbrutt (f.eks. skjermen ble lukket): endringen blir liggende og sendes neste gang.
                if (error as? URLError)?.code == .cancelled || error is CancellationError { return }
                // Fornyingen av innloggingen feilet midlertidig (429/5xx): køen blir liggende. Før falt hver endring
                // i køen gjennom hit og ble fjernet – alt som ventet forsvant på én gang.
                if error is SupabaseFeil {
                    settFeil("Fikk ikke fornyet innloggingen akkurat nå. Endringene venter og sendes senere.", kode: Self.feilkode(error))
                    return
                }
                settFeil("En endring kunne ikke lagres: \(norskFeil(error))", kode: Self.feilkode(error), detaljer: String(describing: error))
            }
            ko.removeAll { $0.id == op.id }; BudsjettKo.skriv(ko)
        }
        sisteKoForsok = .distantPast
        if loggUtNarSendt && ko.isEmpty { logout() }
    }

    func last(bareFor onsket: Date? = nil) async {
        guard innlogget else { return }
        if !ko.isEmpty { await sendKo() }
        laster = true
        defer { laster = false }
        let iso = manedIso
        do {
            async let o = API.shared.hent(Oversikt.self, "oversikt", ["maned": iso])
            async let k = API.shared.hent(KategoriListe.self, "kategorier")
            let (hentet, kl) = try await (o, k)
            // Har brukeren byttet måned mens vi ventet, vises ikke dette svaret.
            if let onsket, onsket != maned { return }
            guard iso == manedIso else { return }
            // Endringer som fortsatt venter i køen (uten nett), legges oppå tallene som ble hentet – ellers hoppet
            // tallene tilbake til de gamle ved hver ny lasting (feiljakt gk-budsjett-08).
            var medKo = hentet
            for op in ko { BudsjettKo.anvend(op, pa: &medKo) }
            let ov = medKo
            oversikt = ov
            if iso == Fmt.iso(Date().forsteIManed) { publiserWidget(ov) }
            kategorier = kl.kategorier
            grupper = kl.grupper
            frakoblet = API.frakobletData ?? (ko.isEmpty ? nil : .distantPast)
            if API.frakobletData == nil { sistHentet = Date() }
            if API.frakobletData == nil && ko.isEmpty {
                Task { await Mellomlager.planleggSamtykkevarsler(ov.koblinger ?? []) }
                forhandsHent()
            }
        } catch { vis(error) }
    }

    /// Satt når tallene som vises kommer fra telefonen (uten nett)
    @Published var frakoblet: Date?
    private var forhandsHenter = false

    /// Henter de siste 12 månedene i bakgrunnen (høyst hver 6. time), så alt kan leses uten nett.
    func forhandsHent() {
        let sist = UserDefaults.standard.object(forKey: "forhandshentet") as? Date ?? .distantPast
        guard !forhandsHenter, Date().timeIntervalSince(sist) > 6 * 3600 else { return }
        forhandsHenter = true
        Task.detached(priority: .background) {
            let naa = Date().forsteIManed
            // Månedene hentes fire om gangen, ikke 25+ kall etter hverandre (gk-budsjett-35)
            let (alle, ok) = await withTaskGroup(of: [Transaksjon]?.self) { gruppe -> ([Transaksjon], Bool) in
                var alle: [Transaksjon] = [], ok = true, igang = 0
                for n in (-11...1) {
                    if igang >= 4, let r = await gruppe.next() { igang -= 1; if let r { alle += r } else { ok = false } }
                    igang += 1
                    gruppe.addTask {
                        let m = Fmt.iso(naa.leggTilManeder(n))
                        _ = try? await API.shared.kall("oversikt", ["maned": m])
                        guard n <= 0 else { return [] }
                        return (try? await API.shared.hent(TransaksjonListe.self, "transaksjoner", ["maned": m, "limit": 1000]))?.transaksjoner
                    }
                }
                for await r in gruppe { if let r { alle += r } else { ok = false } }
                return (alle, ok)
            }
            await withTaskGroup(of: Void.self) { g in
                for h in ["kategorier", "plan", "undergrupper", "regler", "koblinger"] { g.addTask { _ = try? await API.shared.kall(h) } }
                g.addTask { _ = try? await API.shared.kall("historikk", ["maneder": 18]) }
            }
            if ok { Mellomlager.lagreAlle(alle); UserDefaults.standard.set(Date(), forKey: "forhandshentet") }
            await MainActor.run { [weak self] in self?.forhandsHenter = false }
        }
    }

    private var manedLasting: Task<Void, Never>?

    /// Bytter måned med en gang (tittelen oppdateres straks) og henter tallene
    /// først når brukeren har sluttet å trykke. Eldre svar som kommer for sent, forkastes.
    func byttManed(_ n: Int) {
        maned = maned.leggTilManeder(n)
        lastManedSnart()
    }

    func gaTilDenneManed() {
        maned = Date().forsteIManed
        lastManedSnart()
    }

    private func lastManedSnart() {
        manedLasting?.cancel()
        let onsket = maned
        // Har enheten tallene for måneden fra før, vises de straks; ferske kommer rett etter (yt-budsjett-1)
        visLagret()
        manedLasting = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let self, self.maned == onsket else { return }
            await self.last(bareFor: onsket)
        }
    }

    /// Dra-ned slipper med en gang: bankene hentes i bakgrunnen, og tallene oppdateres når svarene kommer (Tor 25.12.2026)
    func synkIBakgrunnen() { Task { await synk() } }

    func synk() async {
        guard !synker else { return }
        // Låst PC: å hente er å be om å låse opp
        if PCBudsjett.shared.iBruk && !PCBudsjett.shared.apen { PCBudsjett.shared.onsket += 1; return }
        synker = true
        defer { synker = false }
        do {
            _ = try await API.shared.kall("synk", ["fra_app": true])
            await last()
        } catch { vis(error) }
    }

    /// Tallene på skjermen hører til måneden i tittelen. Er måneden nettopp byttet og de nye tallene ikke hentet, ville
    /// et beløp regnet ut fra forrige måneds tall blitt lagret i den nye (kontroll 2026-12-22-ko-budsjett-9).
    private func riktigManed() async -> Bool {
        if tallForManeden { return true }
        await last()
        return tallForManeden
    }
    private var tallForManeden: Bool { oversikt.map { $0.maned.prefix(10) == manedIso.prefix(10) } ?? false }

    /// `maned`: måneden beløpet ble skrevet i, når den kan være en annen enn den som vises nå
    @discardableResult
    func fordel(_ kategori: String, _ belop: Double, maned: String? = nil) async -> Bool {
        if maned == nil, !tallForManeden { await last(); return false }   // beløpet er regnet ut fra feil måned
        let b: [String: Any] = ["kategori_id": kategori, "maned": maned ?? manedIso, "belop": belop]
        // Tallene endres på maskinen før serveren har svart (Tor 23.12: alt som kan skje lokalt, skal skje lokalt)
        if var ov = oversikt, let data = try? JSONSerialization.data(withJSONObject: b) {
            BudsjettKo.anvend(BudsjettOp(handling: "fordel", body: data, maned: maned ?? manedIso), pa: &ov)
            oversikt = ov
        }
        // Gikk det ikke, henter last() de riktige tallene tilbake
        let lagret = await skriv("fordel", b)
        if lagret { if ko.isEmpty { await last() } } else { await last() }
        return lagret
    }

    func flytt(fra: String?, til: String?, _ belop: Double) async {
        var b: [String: Any] = ["maned": manedIso, "belop": belop]
        b["fra_kategori_id"] = fra ?? NSNull(); b["til_kategori_id"] = til ?? NSNull()
        if await skriv("flytt", b), ko.isEmpty { await last() }
    }

    /// false når serveren sa nei (banneret viser feilen)
    @discardableResult
    func autoFordel(_ modus: String, kategorier: [String]? = nil) async -> Bool {
        var b: [String: Any] = ["maned": manedIso, "modus": modus]
        if let kategorier { b["kategori_ids"] = kategorier }
        guard await skriv("auto_fordel", b) else { return false }
        if ko.isEmpty { await last() }
        return true
    }

    /// Tryllestaven: serveren fyller ut hele måneden ut fra forbruk, mål og snitt (uten KI fra 2.1.2027). Legges ikke i køen uten
    /// nett – en fordeling som kommer av seg selv timer senere, ville overrasket. Angre legger de gamle beløpene tilbake.
    @Published var fordeler = false
    func fordelSmart() async { await fordel("fordel_smart", "er fordelt") }

    /// Den egne knappen «Spør Lokal KI» (2.1.2027): det eneste stedet KI foreslår fordelingen.
    @Published var spørKI = false
    func fordelKI() async {
        guard !fordeler else { return }
        spørKI = true
        defer { spørKI = false }
        await fordel("fordel_ki", "er fordelt av Lokal KI")
    }

    private func fordel(_ handling: String, _ ferdig: String) async {
        guard !fordeler, await riktigManed() else { return }
        fordeler = true
        defer { fordeler = false }
        let maned = manedIso
        let navn = Fmt.manedNavn(self.maned)
        let for_ = alleKategorierIBudsjett.map { ($0.id, $0.fordelt) }
        do {
            _ = try await API.shared.kall(handling, ["maned": maned])
            await last()
            tilbyAngre("\(navn) \(ferdig)", angre: { [weak self] in
                guard let self else { return }
                let belop = Dictionary(for_, uniquingKeysWith: { a, _ in a })
                if await self.skriv("fordel_flere", ["maned": maned, "belop": belop]), self.ko.isEmpty { await self.last() }
            })
        } catch { vis(error) }
    }

    /// Hurtigvalget for hele måneden øker bare (Tor 25.12.2026): en kategori som alt har mer enn snittet, står, og et
    /// nedbetalt lån (negativt fordelt) får ikke pengene lagt tilbake. Samme regel som «auto_fordel» på serveren.
    nonisolated static func snitt12Belop(_ kat: [BudsjettKategori]) -> [String: Double] {
        var belop: [String: Double] = [:]
        for k in kat {
            guard let s = k.snitt12, s > 0.5, s - k.fordelt > 0.5, k.fordelt >= 0 else { continue }
            belop[k.id] = s
        }
        return belop
    }

    /// Fordeler snittet av de siste 12 månedene til alle kategorier som har et snitt.
    func fordelSnitt12() async {
        guard await riktigManed() else { return }
        let belop = Self.snitt12Belop((oversikt?.grupper ?? []).flatMap { $0.kategorier ?? [] })
        // Én forespørsel for alle kategoriene, ikke én per kategori (gk-budsjett-35)
        guard !belop.isEmpty else { return }
        if await skriv("fordel_flere", ["maned": manedIso, "belop": belop]), ko.isEmpty { await last() }
    }

    /// nil når hentingen feilet (feilen vises), så en feil ikke ser ut som en tom liste.
    func transaksjoner(_ filter: [String: Any]) async -> [Transaksjon]? {
        do { return try await API.shared.hent(TransaksjonListe.self, "transaksjoner", filter).transaksjoner }
        catch { vis(error); return nil }
    }

    @discardableResult
    func settKategori(_ ids: [String], _ kategori: String?, husk motpart: String? = nil) async -> Bool {
        var b: [String: Any] = ["ids": ids, "kategori_id": jsonVerdi(kategori)]
        if let motpart { b["husk"] = true; b["motpart"] = motpart }
        return await skriv("sett_kategori", b)
    }

    @discardableResult
    func godkjenn(_ ids: [String]) async -> Bool {
        await skriv("godkjenn", ["ids": ids])
    }

    func lagre(_ t: [String: Any]) async -> Bool {
        // Ny transaksjon får id-en sin her, så den ikke lages to ganger om svaret uteblir og den sendes på nytt.
        var t = t
        if t["id"] as? String == nil { t["id"] = nil; t["ny_id"] = UUID().uuidString.lowercased() }
        let ok = await skriv("transaksjon_lagre", t)
        // Lister som viser transaksjoner, henter på nytt (autolagringen kan bli ferdig etter at arket er lukket)
        if ok { transaksjonerEndret += 1 }
        return ok
    }

    func slett(_ id: String) async -> Bool {
        await skriv("transaksjon_slett", ["id": id])
    }

    /// Sender en ny rad (konto, mål, kategori) etter at arket er lukket, så Lagre ikke venter på nettet (gk-budsjett-07).
    /// `ny_id` gjør at et nytt forsøk ikke lager raden to ganger (gk-budsjett-09). Feiler det, viser banneret
    /// feilen, og «Prøv igjen» sender det samme på nytt.
    func sendNy(_ handling: String, _ body: [String: Any]) {
        var b = body
        if b["id"] == nil && b["ny_id"] == nil { b["ny_id"] = UUID().uuidString.lowercased() }
        let sendt = b
        // Mac, ⌘Q: en Task rekker aldri å kjøre, så endringen legges rett i køen på disk (kontroll 2026-12-22-slutt-apper-3)
        if Self.avslutter, handling != "skill_ut" { skrivNa(handling, sendt); return }
        // Uten nett legges endringen i køen, som alle andre – før sto den bare i feilbanneret og var borte når appen ble
        // lukket (kontroll 2026-12-22-ko-budsjett-3). «skill_ut» har ingen klient-id på serveren og sendes ikke blindt på nytt.
        if handling != "skill_ut" {
            Task { if await skriv(handling, sendt) { transaksjonerEndret += 1; if ko.isEmpty { await last() } } }
            return
        }
        Task {
            do { try await API.shared.kall(handling, sendt); provIgjen = nil; transaksjonerEndret += 1; await last() }
            catch {
                provIgjen = { [weak self] in self?.sendNy(handling, sendt) }
                vis(error)
            }
        }
    }

    /// Ugyldig beløp: sier fra i banneret i stedet for å hoppe over det (gk-budsjett-13).
    func ugyldigRente(_ tekst: String) {
        settFeil("Fant ikke en rente i «\(tekst)». Skriv f.eks. 5,25.", kode: "Budsjett · rente")
    }

    func ugyldigBelop(_ tekst: String) {
        settFeil("Fant ikke et beløp i «\(tekst)». Skriv f.eks. 1 500 eller -30 000.", kode: "Budsjett · beløp")
    }

    /// «Logg ut når de er sendt»: prøver å sende køen nå; resten sendes når nettet kommer, og så logges det ut.
    func loggUtNarKoErSendt() {
        loggUtNarSendt = true
        Task { await sendKo(); if ko.isEmpty { logout() } }
    }

    func logout() {
        loggUtNarSendt = false
        API.shared.signOut()
        innlogget = false
        oversikt = nil
        sistHentet = .distantPast
        Mellomlager.slettAlt()
        BudsjettKo.slett(); ko = []
        UserDefaults.standard.removeObject(forKey: "forhandshentet")
        // Widgeten skal ikke vise tallene etter utlogging.
        BudsjettWidgetData.slett()
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Angre-boble (designgjennomgangen 20.12.2026)
    // Sletting, nullstilling, fjerning av bankkobling og godkjenning av forslag gjøres med en gang, uten «Slette …?»-boks.
    // Det som ikke kan angres på serveren (sletting, fjerning av kobling, godkjenning), venter i 6 sekunder og skjules
    // så lenge; trykker Tor Angre, sendes det aldri. Går appen i bakgrunnen, sendes det med en gang.

    @Published var angreTilbud: AngreTilbud?
    /// Transaksjoner, mål og bankkoblinger som er slettet (eller venter på å bli det). Skjules i listene.
    @Published var slettet: Set<String> = []
    /// Forslag som er godtatt (eller venter på det). Skjules i Til gjennomgang.
    @Published var godtatt: Set<String> = []
    private var ventendeUtfor: (() async -> Void)?
    /// Det samme som `ventendeUtfor`, men uten venting: brukes når appen avsluttes mens boblen står
    private var ventendeVedAvslutning: (() -> Void)?
    private var ventendeAngre: (() async -> Void)?
    private var angreJobb: Task<Void, Never>?

    /// Viser «<tekst>  Angre» nederst i 6 sekunder. `utfor` kjøres når tiden er ute, når et nytt tilbud kommer,
    /// eller når appen går i bakgrunnen; `angre` når Tor trykker Angre.
    func tilbyAngre(_ tekst: String, utfor: (() async -> Void)? = nil, angre: (() async -> Void)? = nil) {
        fullforVentende()
        ventendeUtfor = utfor
        ventendeAngre = angre
        let tilbud = AngreTilbud(id: UUID(), tekst: tekst)
        withAnimation(Bevegelse.snappy) { angreTilbud = tilbud }
        angreJobb = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, self?.angreTilbud?.id == tilbud.id else { return }
            self?.fullforVentende()
        }
    }

    /// Kalles rett etter `tilbyAngre`: hva som skal legges i køen på disk hvis Mac-appen avsluttes mens boblen står
    func vedAvslutning(_ f: @escaping () -> Void) { ventendeVedAvslutning = f }

    /// Utfører det som venter og tar bort boblen.
    func fullforVentende() {
        angreJobb?.cancel()
        angreJobb = nil
        let utfor = ventendeUtfor, straks = ventendeVedAvslutning
        ventendeUtfor = nil
        ventendeVedAvslutning = nil
        ventendeAngre = nil
        if angreTilbud != nil { withAnimation(Bevegelse.snappy) { angreTilbud = nil } }
        // Ved ⌘Q rekker ikke en Task å kjøre: det som venter, legges rett i køen på disk (feiljakt 2026-12-22-ff-budsjett-1)
        if Self.avslutter, let straks { straks(); return }
        if let utfor { Task { await utfor() } }
    }

    /// «Angre» i boblen.
    func angre() {
        angreJobb?.cancel()
        angreJobb = nil
        let angre = ventendeAngre
        ventendeUtfor = nil
        ventendeVedAvslutning = nil
        ventendeAngre = nil
        withAnimation(Bevegelse.snappy) { angreTilbud = nil }
        if let angre { Task { await angre() } }
    }

    /// Sletter transaksjoner med angre-boble (før: «Slette transaksjonen?»-boks, og sveip slettet uten angre).
    func slettMedAngre(_ ider: [String]) {
        guard !ider.isEmpty else { return }
        withAnimation(Bevegelse.snappy) { slettet.formUnion(ider) }
        tilbyAngre(ider.count == 1 ? "Transaksjonen er slettet" : "\(ider.count) transaksjoner er slettet") { [weak self] in
            guard let self else { return }
            var feilet: [String] = []
            for id in ider {
                if !(await self.slett(id)) { feilet.append(id) }
            }
            if !feilet.isEmpty { withAnimation(Bevegelse.snappy) { self.slettet.subtract(feilet) } }
            if self.ko.isEmpty { await self.last() }
        } angre: { [weak self] in
            withAnimation(Bevegelse.snappy) { self?.slettet.subtract(ider) }
        }
        vedAvslutning { [weak self] in for id in ider { self?.skrivNa("transaksjon_slett", ["id": id]) } }
    }

    /// Godtar forslagene med angre-boble (før: «Godta N forslag …?»-boks).
    func godtaMedAngre(_ ider: [String], tekst: String) {
        guard !ider.isEmpty else { return }
        withAnimation(Bevegelse.snappy) { godtatt.formUnion(ider) }
        tilbyAngre(tekst) { [weak self] in
            guard let self else { return }
            await self.godkjenn(ider)
            if self.ko.isEmpty { await self.last() }
        } angre: { [weak self] in
            withAnimation(Bevegelse.snappy) { self?.godtatt.subtract(ider) }
        }
        vedAvslutning { [weak self] in self?.skrivNa("godkjenn", ["ids": ider]) }
    }

    /// Nullstiller fordelingen for måneden med en gang; Angre legger de gamle beløpene tilbake.
    func nullstillMedAngre() async {
        guard await riktigManed() else { return }   // Angre legger tilbake tallene som vises
        let maned = manedIso
        let navn = Fmt.manedNavn(self.maned)
        let for_ = alleKategorierIBudsjett.filter { abs($0.fordelt) > 0.004 }.map { ($0.id, $0.fordelt) }
        guard await autoFordel("null") else { return }
        tilbyAngre("Fordelingen for \(navn) er nullstilt", angre: { [weak self] in
            guard let self else { return }
            let belop = Dictionary(for_, uniquingKeysWith: { a, _ in a })
            if await self.skriv("fordel_flere", ["maned": maned, "belop": belop]), self.ko.isEmpty { await self.last() }
        })
    }

    /// Sletter et sparemål med angre-boble.
    func slettMalMedAngre(_ id: String, navn: String) {
        withAnimation(Bevegelse.snappy) { _ = slettet.insert(id) }
        tilbyAngre("«\(navn)» er slettet") { [weak self] in
            do { try await API.shared.kall("langtidsmal_slett", ["id": id]) }
            catch { withAnimation(Bevegelse.snappy) { _ = self?.slettet.remove(id) }; self?.vis(error) }
        } angre: { [weak self] in
            withAnimation(Bevegelse.snappy) { _ = self?.slettet.remove(id) }
        }
        // Mac ⌘Q mens boblen står: slettingen legges i køen på disk (rest fra 2026-12-22-ff-budsjett-1)
        vedAvslutning { [weak self] in self?.skrivNa("langtidsmal_slett", ["id": id]) }
    }

    /// Fjerner bankkoblingen med angre-boble. Kontoene og transaksjonene blir liggende.
    func fjernKoblingMedAngre(_ id: String, bank: String) {
        withAnimation(Bevegelse.snappy) { _ = slettet.insert(id) }
        tilbyAngre("Koblingen til \(bank) er fjernet") { [weak self] in
            do { try await API.shared.kall("kobling_slett", ["id": id]); await self?.last() }
            catch { withAnimation(Bevegelse.snappy) { _ = self?.slettet.remove(id) }; self?.vis(error) }
        } angre: { [weak self] in
            withAnimation(Bevegelse.snappy) { _ = self?.slettet.remove(id) }
        }
        vedAvslutning { [weak self] in self?.skrivNa("kobling_slett", ["id": id]) }
    }

    // MARK: Skjulte kontoer (designvalg punkt 20 og 21, Tor 12.12.2026)

    /// Kontoer som er skjult (lukket), til «Skjulte kontoer» i Innstillinger.
    @Published var skjulteKontoer: [SkjultKonto] = []

    /// Skjuler kontoen med en gang og viser «<navn> skjult  Angre» i den felles angre-boblen (før egen boble, gk-budsjett-28).
    func skjulKonto(_ k: Konto) async {
        let s = SkjultKonto(id: k.id, navn: k.navn, type: k.type, pa_budsjett: k.pa_budsjett, bank: k.bank)
        guard await settLukket(s, true) else { return }
        tilbyAngre("\(k.navn) skjult", angre: { [weak self] in await self?.visKontoIgjen(s) })
    }

    /// «Vis igjen» i lista over skjulte kontoer.
    func visKontoIgjen(_ s: SkjultKonto) async {
        withAnimation(Bevegelse.snappy) { skjulteKontoer.removeAll { $0.id == s.id } }
        _ = await settLukket(s, false)
    }

    /// Endrer navn, type eller «I budsjettet» på en konto som finnes. Felles for iPhone og Mac.
    /// Det nye valget vises med en gang; feiler lagringen, legges det gamle tilbake (yt-budsjett-6).
    func endreKonto(_ k: Konto, navn: String? = nil, type: String? = nil, paBudsjett: Bool? = nil) async {
        let navn = navn?.trimmingCharacters(in: .whitespaces)
        if let navn, navn.isEmpty { return }   // tomt navn lagres ikke (gk-budsjett-13)
        var ny = k
        if let navn { ny.navn = navn }
        if let type { ny.type = type }
        if let paBudsjett { ny.pa_budsjett = paBudsjett }
        if let i = oversikt?.kontoer.firstIndex(where: { $0.id == k.id }) { oversikt?.kontoer[i] = ny }
        do {
            try await API.shared.kall("konto_lagre", ["id": k.id, "navn": ny.navn, "type": ny.type,
                                                      "pa_budsjett": ny.pa_budsjett, "lukket": false])
            await last()
        } catch {
            if let i = oversikt?.kontoer.firstIndex(where: { $0.id == k.id }) { oversikt?.kontoer[i] = k }
            vis(error)
        }
    }

    func hentSkjulteKontoer() async {
        // Uten nett beholdes forrige liste (uten feilboks hver gang Innstillinger åpnes).
        if let l = try? await API.shared.hent(SkjulteKontoerListe.self, "skjulte_kontoer") { skjulteKontoer = l.kontoer }
    }

    private func settLukket(_ s: SkjultKonto, _ lukket: Bool) async -> Bool {
        do {
            try await API.shared.kall("konto_lagre", ["id": s.id, "navn": s.navn, "type": s.type,
                                                      "pa_budsjett": s.pa_budsjett, "lukket": lukket])
            await last()
            await hentSkjulteKontoer()
            return true
        } catch {
            vis(error)
            await hentSkjulteKontoer()
            return false
        }
    }

    /// Klar til fordeling, overforbruk og transaksjoner å se på – til widgeten (bare for inneværende måned).
    private func publiserWidget(_ ov: Oversikt) {
        let kat = ov.grupper.flatMap { $0.kategorier ?? [] }
        let over = kat.filter { $0.tilgjengelig < -0.5 && $0.spesial == nil }.sorted { $0.tilgjengelig < $1.tilgjengelig }.map(\.navn)
        var d = BudsjettWidgetData(klar: ov.klar_til_fordeling, overforbruk: over,
                                   aaSePaa: ov.tilGjennomgang, oppdatert: .now, harData: true)
        let gammel = BudsjettWidgetData.les()
        d.oppdatert = gammel.oppdatert
        guard d != gammel else { return }
        d.oppdatert = .now
        guard let data = try? JSONEncoder().encode(d) else { return }
        BudsjettWidgetData.skriv(data)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

// MARK: - Felles med widgeten (samme definisjon ligger i BudsjettWidgets/BudsjettWidgets.swift – hold dem like)

struct BudsjettWidgetData: Codable, Equatable {
    var klar: Double = 0
    var overforbruk: [String] = []
    var aaSePaa: Int = 0
    var oppdatert: Date = .distantPast
    var harData = false
    /// Lagres i en egen delt nøkkelring-gruppe (bare denne enheten), ikke i en app-gruppe:
    /// appen signeres i skyen ved opplasting, og det tåler ikke app-grupper (1.12.2026).
    static let gruppe = "58JTXHRBED.no.sparhell.budsjett.widget"
    private static var sok: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.budsjett.widget",
         kSecAttrAccount as String: "widget", kSecAttrAccessGroup as String: gruppe]
    }
    static func lesData() -> Data? {
        var q = sok; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var r: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess ? r as? Data : nil
    }
    static func skriv(_ d: Data) {
        let st = SecItemUpdate(sok as CFDictionary, [kSecValueData as String: d] as CFDictionary)
        if st == errSecItemNotFound {
            var q = sok; q[kSecValueData as String] = d; q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(q as CFDictionary, nil)
        }
    }
    static func slett() { SecItemDelete(sok as CFDictionary) }
    static func les() -> BudsjettWidgetData {
        guard let d = lesData(),
              let v = try? JSONDecoder().decode(BudsjettWidgetData.self, from: d) else { return BudsjettWidgetData() }
        return v
    }
}

// MARK: - Planlagte transaksjoner (Tor sa ja 20.12.2026). Delt med Mac.
enum Gjentakelse: String, Codable, CaseIterable, Identifiable {
    case aldri, ukentlig, annenhver, manedlig, kvartal, arlig
    var id: String { rawValue }
    var navn: String {
        switch self {
        case .aldri: return "Én gang"
        case .ukentlig: return "Hver uke"
        case .annenhver: return "Annenhver uke"
        case .manedlig: return "Hver måned"
        case .kvartal: return "Hvert kvartal"
        case .arlig: return "Hvert år"
        }
    }
}

struct Planlagt: Codable, Identifiable, Hashable {
    var id = UUID().uuidString.lowercased()
    var konto_id: String
    var belop: Double
    var motpart: String?
    var kategori_id: String?
    var notat: String?
    /// yyyy-MM-dd
    var neste: String
    var gjentakelse: Gjentakelse = .manedlig

    var nesteDato: Date {
        get { Fmt.dag(neste) ?? Date() }
        set { neste = Fmt.iso(newValue) }
    }
    var json: [String: Any] {
        ["id": id, "konto_id": konto_id, "belop": belop, "motpart": jsonVerdi(motpart), "kategori_id": jsonVerdi(kategori_id),
         "notat": jsonVerdi(notat), "neste": neste, "gjentakelse": gjentakelse.rawValue]
    }
}
struct PlanlagtListe: Decodable { var planlagte: [Planlagt] }

@MainActor
final class PlanlagteLager: ObservableObject {
    static let shared = PlanlagteLager()
    @Published var alle: [Planlagt] = []

    var sortert: [Planlagt] { alle.sorted { $0.neste < $1.neste } }

    /// Henter lista (uten nett: sist hentede, via Mellomlager)
    func hent(_ store: Store) async {
        do { alle = try await API.shared.hent(PlanlagtListe.self, "planlagte").planlagte }
        catch { store.vis(error) }
    }

    /// `apnet`: raden slik den sto da skjemaet ble åpnet (eller sist lagret).
    func lagre(_ p: Planlagt, apnet: Planlagt? = nil, _ store: Store) async {
        let json = endring(p, apnet: apnet)
        var p = p
        // Datoen er ikke rørt i skjemaet: den som står i lista nå, gjelder (betalingen kan være ført imens)
        if let apnet, apnet.neste == p.neste, let naa = alle.first(where: { $0.id == p.id }) { p.neste = naa.neste }
        if let i = alle.firstIndex(where: { $0.id == p.id }) { alle[i] = p } else { alle.append(p) }
        if !(await store.skriv("planlagt_lagre", json)) { await hent(store) }
    }

    /// Raden slik den sendes. `neste_sett` er datoen som sto her før endringen, så serveren ser om den andre enheten har
    /// ført betalingen og flyttet datoen imens (kontroll 2026-12-22-ko-budsjett-8).
    /// Skjemaet sender med raden det åpnet med: sto det åpent mens betalingen ble ført, har lista alt den nye datoen, og
    /// da la «Ferdig» den gamle datoen tilbake så betalingen ble ført to ganger (kontroll 2026-12-22-slutt-apper-1).
    func endring(_ p: Planlagt, apnet: Planlagt? = nil) -> [String: Any] {
        var json = p.json
        if let gammel = apnet ?? alle.first(where: { $0.id == p.id }) { json["neste_sett"] = gammel.neste }
        return json
    }

    /// Slettes med den felles angre-boblen (samme på iPhone og Mac, gk-budsjett-26 og -28): fjernes fra lista med en gang
    /// og sendes når angre-tiden er ute.
    func slett(_ p: Planlagt, _ store: Store) async {
        withAnimation(Bevegelse.snappy) { alle.removeAll { $0.id == p.id } }
        let navn = (p.motpart ?? "").isEmpty ? "Planlagt" : p.motpart!
        store.tilbyAngre("\(navn) slettet") {
            _ = await store.skriv("planlagt_slett", ["id": p.id])
        } angre: { [weak self] in
            withAnimation(Bevegelse.snappy) { self?.alle.append(p) }
        }
        store.vedAvslutning { store.skrivNa("planlagt_slett", ["id": p.id]) }
    }

    /// Serveren fører det som har forfalt og flytter datoene frem. Tallene hentes på nytt bare når noe ble ført.
    func kjorForfalte(_ store: Store) async {
        struct Svar: Decodable { var fort: Int? }
        let svar: Svar
        do { svar = try await API.shared.hent(Svar.self, "planlagte_kjor") }
        catch {
            // Uten nett prøves det igjen neste gang appen blir aktiv; andre feil vises (før svelget, gk-budsjett-10).
            if !(error is URLError) { store.vis(error) }
            return
        }
        guard (svar.fort ?? 0) > 0 else { return }
        await store.last()
        await hent(store)
    }
}

/// Hører etter det tomme signalet databasen sender når en transaksjon endres (emnet «budsjett», bare for eieren –
/// supabase/migrasjoner/2026-12-25-budsjett_live_signal.sql). Ingen tall går denne veien.
@MainActor
final class BudsjettLive {
    private(set) var tilkoblet = false
    /// Satt når noe er endret, og når forbindelsen er ny (da kan et signal ha gått tapt)
    var endret = false
    private var jobb: Task<Void, Never>?
    private var nr = 0
    private var feilet = 0
    private var nesteForsok = Date.distantPast
    private var sistHort = Date()
    private static let emne = "realtime:budsjett"

    /// Gjør ingenting når forbindelsen står. Etter brudd ventes det 2, 4, 8 … sekunder (høyst 60).
    func kobleTil() {
        guard jobb == nil, Date() >= nesteForsok else { return }
        nr += 1
        let denne = nr
        jobb = Task { [weak self] in
            await self?.kjor(denne)
            guard let self, self.nr == denne else { return }
            self.tilkoblet = false
            self.jobb = nil
            self.feilet += 1
            self.nesteForsok = Date().addingTimeInterval(Double(min(60, 1 << min(self.feilet, 6))))
        }
    }

    func steng() {
        nr += 1
        jobb?.cancel()
        jobb = nil
        tilkoblet = false
        nesteForsok = .distantPast
    }

    private func kjor(_ denne: Int) async {
        guard let token = try? await API.shared.token(), !Task.isCancelled,
              var c = URLComponents(url: Config.url, resolvingAgainstBaseURL: false) else { return }
        c.scheme = "wss"
        c.path = "/realtime/v1/websocket"
        c.queryItems = [URLQueryItem(name: "apikey", value: Config.key), URLQueryItem(name: "vsn", value: "1.0.0")]
        guard let url = c.url else { return }
        let ws = URLSession.shared.webSocketTask(with: url)
        ws.resume()
        sistHort = Date()
        let config: [String: Any] = ["private": true, "broadcast": ["self": false], "presence": ["key": ""]]
        Self.send(ws, ["topic": Self.emne, "event": "phx_join", "ref": "1", "join_ref": "1",
                       "payload": ["config": config, "access_token": token] as [String: Any]])
        let hjerte = Task { [weak self] in
            var runde = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(25))
                guard !Task.isCancelled, let self else { return }
                // To hjerteslag uten svar: forbindelsen er død, så den stenges og åpnes på nytt
                if Date().timeIntervalSince(self.sistHort) > 70 { ws.cancel(with: .goingAway, reason: nil); return }
                runde += 1
                Self.send(ws, ["topic": "phoenix", "event": "heartbeat", "payload": [String: Any](), "ref": "h\(runde)"])
                // Innloggingen varer en time – gi forbindelsen en ny i god tid
                if runde % 36 == 0, let ny = try? await API.shared.token() {
                    Self.send(ws, ["topic": Self.emne, "event": "access_token", "payload": ["access_token": ny], "ref": "t\(runde)", "join_ref": "1"])
                }
            }
        }
        defer { hjerte.cancel(); ws.cancel(with: .goingAway, reason: nil) }
        await withTaskCancellationHandler {
            while !Task.isCancelled, let m = try? await ws.receive() {
                guard nr == denne else { return }
                sistHort = Date()
                guard case .string(let tekst) = m else { continue }
                switch Self.tolk(tekst) {
                case .koblet:
                    feilet = 0
                    tilkoblet = true
                    endret = true
                case .endret: endret = true
                case .brudd: return
                case .annet: break
                }
            }
        } onCancel: { ws.cancel(with: .goingAway, reason: nil) }
    }

    enum Melding { case koblet, endret, brudd, annet }

    nonisolated static func tolk(_ tekst: String) -> Melding {
        guard let o = try? JSONSerialization.jsonObject(with: Data(tekst.utf8)) as? [String: Any],
              o["topic"] as? String == "realtime:budsjett", let hva = o["event"] as? String else { return .annet }
        let status = (o["payload"] as? [String: Any])?["status"] as? String
        switch hva {
        case "phx_reply":
            if status != "ok" { return .brudd }
            return o["ref"] as? String == "1" ? .koblet : .annet
        case "broadcast": return .endret
        case "phx_error", "phx_close": return .brudd
        case "system": return status == "error" ? .brudd : .annet
        default: return .annet
        }
    }

    private nonisolated static func send(_ ws: URLSessionWebSocketTask, _ o: [String: Any]) {
        guard let d = try? JSONSerialization.data(withJSONObject: o), let s = String(data: d, encoding: .utf8) else { return }
        ws.send(.string(s)) { _ in }
    }
}
