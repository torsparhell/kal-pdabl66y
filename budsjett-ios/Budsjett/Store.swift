import Foundation
import Felles
import SwiftUI
import Security
import WidgetKit
import Network

@MainActor
final class Store: ObservableObject {
    @Published var innlogget = API.shared.isLoggedIn
    @Published var maned = Date().forsteIManed
    @Published var oversikt: Oversikt?
    @Published var kategorier: [KategoriInfo] = []
    @Published var grupper: [GruppeInfo] = []
    @Published var laster = false
    @Published var feil: String?
    /// Tjenesten og feilkoden til `feil`, vist i feilbanneret (designgjennomgangen 20.12.2026).
    @Published var feilKode: String?
    @Published var synker = false
    /// Øker når en transaksjon er lagret, så åpne lister henter på nytt.
    @Published var transaksjonerEndret = 0

    var manedIso: String { Fmt.iso(maned) }

    /// Kategorier man kan velge på en transaksjon, gruppert som i budsjettet.
    var valgbareGrupper: [GruppeMedKategorier] {
        grupper.filter { !$0.skjult }.compactMap { g in
            let k = kategorier.filter { $0.gruppe_id == g.id && !$0.skjult && $0.spesial == nil }
            return k.isEmpty ? nil : GruppeMedKategorier(gruppe: g, kategorier: k)
        }
    }
    var inntektKategori: KategoriInfo? { kategorier.first { $0.spesial == "inntekt" } }
    var budsjettKontoer: [Konto] { (oversikt?.kontoer ?? []).filter { $0.pa_budsjett } }
    var sporingsKontoer: [Konto] { (oversikt?.kontoer ?? []).filter { !$0.pa_budsjett } }
    var alleKategorierIBudsjett: [BudsjettKategori] { (oversikt?.grupper ?? []).flatMap { $0.kategorier ?? [] } }
    func kategoriNavn(_ id: String?) -> String? { kategorier.first { $0.id == id }?.navn }

    func vis(_ e: Error) {
        if case APIError.notLoggedIn = e { innlogget = false; return }
        if (e as? URLError)?.code == .cancelled { return }
        settFeil(norskFeil(e), kode: Self.feilkode(e), detaljer: String(describing: e))
    }

    /// Endringer som venter på nett (regnet ut lokalt så lenge)
    @Published var ko: [BudsjettOp] = BudsjettKo.les()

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

    private static let usikkerTekst = "Fikk ikke svar fra serveren i tide, så endringen er kanskje lagret og kanskje ikke. Tallene er hentet på nytt – sjekk dem før du prøver igjen."

    /// Sender en endring. Uten nett legges den i køen og regnes ut lokalt med en gang.
    @discardableResult
    func skriv(_ handling: String, _ body: [String: Any]) async -> Bool {
        // Ligger det noe i køen, prøv å sende den først (høyst hvert 15. sekund, så hvert trykk ikke henger)
        if !ko.isEmpty, Date().timeIntervalSince(sisteKoForsok) > 15 { await sendKo() }
        if ko.isEmpty {
            do { try await API.shared.kall(handling, body); return true }
            catch let e as URLError where e.code != .cancelled {
                if !Self.sikkertIkkeSendt(e) && Self.kanIkkeGjentas(handling, body) {
                    settFeil(Self.usikkerTekst, kode: Self.feilkode(e))
                    await last()
                    return false
                }
                /* legges i køen under */
            }
            catch { vis(error); return false }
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
        ko.append(op); BudsjettKo.skriv(ko)
        BudsjettKo.anvendPaTransaksjoner(op)
        if var ov = oversikt { BudsjettKo.anvend(op, pa: &ov); oversikt = ov }
        if frakoblet == nil { frakoblet = .distantPast }
        return true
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
            var alle: [Transaksjon] = []
            var ok = true
            for n in (-11...1) {
                let m = Fmt.iso(naa.leggTilManeder(n))
                _ = try? await API.shared.kall("oversikt", ["maned": m])
                if n <= 0 {
                    if let l = try? await API.shared.hent(TransaksjonListe.self, "transaksjoner", ["maned": m, "limit": 1000]) {
                        alle += l.transaksjoner
                    } else { ok = false }
                }
            }
            for h in ["kategorier", "plan", "undergrupper", "regler", "koblinger"] { _ = try? await API.shared.kall(h) }
            _ = try? await API.shared.kall("historikk", ["maneder": 18])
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
        manedLasting = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let self, self.maned == onsket else { return }
            await self.last(bareFor: onsket)
        }
    }

    func synk() async {
        synker = true
        defer { synker = false }
        do {
            _ = try await API.shared.kall("synk", ["fra_app": true])
            await last()
        } catch { vis(error) }
    }

    func fordel(_ kategori: String, _ belop: Double) async {
        do {
            if await skriv("fordel", ["kategori_id": kategori, "maned": manedIso, "belop": belop]), ko.isEmpty { await last() }
        } catch { vis(error) }
    }

    func flytt(fra: String?, til: String?, _ belop: Double) async {
        do {
            var b: [String: Any] = ["maned": manedIso, "belop": belop]
            b["fra_kategori_id"] = fra ?? NSNull(); b["til_kategori_id"] = til ?? NSNull()
            if await skriv("flytt", b), ko.isEmpty { await last() }
        } catch { vis(error) }
    }

    func autoFordel(_ modus: String, kategorier: [String]? = nil) async {
        do {
            var b: [String: Any] = ["maned": manedIso, "modus": modus]
            if let kategorier { b["kategori_ids"] = kategorier }
            if await skriv("auto_fordel", b), ko.isEmpty { await last() }
        } catch { vis(error) }
    }

    /// Fordeler snittet av de siste 12 månedene til alle kategorier som har et snitt.
    func fordelSnitt12() async {
        let kat = (oversikt?.grupper ?? []).flatMap { $0.kategorier ?? [] }
        do {
            for k in kat {
                guard let s = k.snitt12, s > 0.5, abs(s - k.fordelt) > 0.5 else { continue }
                await skriv("fordel", ["kategori_id": k.id, "maned": manedIso, "belop": s])
            }
            if ko.isEmpty { await last() }
        } catch { vis(error) }
    }

    /// nil når hentingen feilet (feilen vises), så en feil ikke ser ut som en tom liste.
    func transaksjoner(_ filter: [String: Any]) async -> [Transaksjon]? {
        do { return try await API.shared.hent(TransaksjonListe.self, "transaksjoner", filter).transaksjoner }
        catch { vis(error); return nil }
    }

    func settKategori(_ ids: [String], _ kategori: String?, husk motpart: String? = nil) async {
        do {
            var b: [String: Any] = ["ids": ids, "kategori_id": jsonVerdi(kategori)]
            if let motpart { b["husk"] = true; b["motpart"] = motpart }
            await skriv("sett_kategori", b)
        }
    }

    func godkjenn(_ ids: [String]) async {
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

    func logout() {
        API.shared.signOut()
        innlogget = false
        oversikt = nil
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
    private var ventendeAngre: (() async -> Void)?
    private var angreJobb: Task<Void, Never>?

    /// Viser «<tekst>  Angre» nederst i 6 sekunder. `utfor` kjøres når tiden er ute, når et nytt tilbud kommer,
    /// eller når appen går i bakgrunnen; `angre` når Tor trykker Angre.
    func tilbyAngre(_ tekst: String, utfor: (() async -> Void)? = nil, angre: (() async -> Void)? = nil) {
        fullforVentende()
        ventendeUtfor = utfor
        ventendeAngre = angre
        let tilbud = AngreTilbud(id: UUID(), tekst: tekst)
        withAnimation(.snappy) { angreTilbud = tilbud }
        angreJobb = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, self?.angreTilbud?.id == tilbud.id else { return }
            self?.fullforVentende()
        }
    }

    /// Utfører det som venter og tar bort boblen.
    func fullforVentende() {
        angreJobb?.cancel()
        angreJobb = nil
        let utfor = ventendeUtfor
        ventendeUtfor = nil
        ventendeAngre = nil
        if angreTilbud != nil { withAnimation(.snappy) { angreTilbud = nil } }
        if let utfor { Task { await utfor() } }
    }

    /// «Angre» i boblen.
    func angre() {
        angreJobb?.cancel()
        angreJobb = nil
        let angre = ventendeAngre
        ventendeUtfor = nil
        ventendeAngre = nil
        withAnimation(.snappy) { angreTilbud = nil }
        if let angre { Task { await angre() } }
    }

    /// Sletter transaksjoner med angre-boble (før: «Slette transaksjonen?»-boks, og sveip slettet uten angre).
    func slettMedAngre(_ ider: [String]) {
        guard !ider.isEmpty else { return }
        withAnimation(.snappy) { slettet.formUnion(ider) }
        tilbyAngre(ider.count == 1 ? "Transaksjonen er slettet" : "\(ider.count) transaksjoner er slettet") { [weak self] in
            guard let self else { return }
            var feilet: [String] = []
            for id in ider {
                if !(await self.slett(id)) { feilet.append(id) }
            }
            if !feilet.isEmpty { withAnimation(.snappy) { self.slettet.subtract(feilet) } }
            if self.ko.isEmpty { await self.last() }
        } angre: { [weak self] in
            withAnimation(.snappy) { self?.slettet.subtract(ider) }
        }
    }

    /// Godtar forslagene med angre-boble (før: «Godta N forslag …?»-boks).
    func godtaMedAngre(_ ider: [String], tekst: String) {
        guard !ider.isEmpty else { return }
        withAnimation(.snappy) { godtatt.formUnion(ider) }
        tilbyAngre(tekst) { [weak self] in
            guard let self else { return }
            await self.godkjenn(ider)
            if self.ko.isEmpty { await self.last() }
        } angre: { [weak self] in
            withAnimation(.snappy) { self?.godtatt.subtract(ider) }
        }
    }

    /// Nullstiller fordelingen for måneden med en gang; Angre legger de gamle beløpene tilbake.
    func nullstillMedAngre() async {
        let maned = manedIso
        let navn = Fmt.manedNavn(self.maned)
        let for_ = alleKategorierIBudsjett.filter { abs($0.fordelt) > 0.004 }.map { ($0.id, $0.fordelt) }
        await autoFordel("null")
        tilbyAngre("Fordelingen for \(navn) er nullstilt", angre: { [weak self] in
            guard let self else { return }
            for (id, belop) in for_ { await self.skriv("fordel", ["kategori_id": id, "maned": maned, "belop": belop]) }
            if self.ko.isEmpty { await self.last() }
        })
    }

    /// Sletter et sparemål med angre-boble.
    func slettMalMedAngre(_ id: String, navn: String) {
        withAnimation(.snappy) { _ = slettet.insert(id) }
        tilbyAngre("«\(navn)» er slettet") { [weak self] in
            do { try await API.shared.kall("langtidsmal_slett", ["id": id]) }
            catch { withAnimation(.snappy) { _ = self?.slettet.remove(id) }; self?.vis(error) }
        } angre: { [weak self] in
            withAnimation(.snappy) { _ = self?.slettet.remove(id) }
        }
    }

    /// Fjerner bankkoblingen med angre-boble. Kontoene og transaksjonene blir liggende.
    func fjernKoblingMedAngre(_ id: String, bank: String) {
        withAnimation(.snappy) { _ = slettet.insert(id) }
        tilbyAngre("Koblingen til \(bank) er fjernet") { [weak self] in
            do { try await API.shared.kall("kobling_slett", ["id": id]); await self?.last() }
            catch { withAnimation(.snappy) { _ = self?.slettet.remove(id) }; self?.vis(error) }
        } angre: { [weak self] in
            withAnimation(.snappy) { _ = self?.slettet.remove(id) }
        }
    }

    // MARK: Skjulte kontoer (designvalg punkt 20 og 21, Tor 12.12.2026)

    /// Kontoen som nettopp ble skjult; angre-boblen vises mens den står her.
    @Published var nyligSkjult: SkjultKonto?
    /// Kontoer som er skjult (lukket), til «Skjulte kontoer» i Innstillinger.
    @Published var skjulteKontoer: [SkjultKonto] = []
    private var angreTimer: Task<Void, Never>?

    /// Skjuler kontoen med en gang og viser «<navn> skjult  Angre» nederst i 6 sekunder.
    func skjulKonto(_ k: Konto) async {
        let s = SkjultKonto(id: k.id, navn: k.navn, type: k.type, pa_budsjett: k.pa_budsjett, bank: k.bank)
        guard await settLukket(s, true) else { return }
        withAnimation(.snappy) { nyligSkjult = s }
        angreTimer?.cancel()
        angreTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { self?.nyligSkjult = nil }
        }
    }

    /// «Angre» i boblen: kontoen vises igjen.
    func angreSkjulKonto() async {
        guard let s = nyligSkjult else { return }
        angreTimer?.cancel()
        withAnimation(.snappy) { nyligSkjult = nil }
        await visKontoIgjen(s)
    }

    /// «Vis igjen» i lista over skjulte kontoer.
    func visKontoIgjen(_ s: SkjultKonto) async {
        withAnimation(.snappy) { skjulteKontoer.removeAll { $0.id == s.id } }
        _ = await settLukket(s, false)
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
                                   aaSePaa: (ov.ukategorisert ?? 0) + (ov.ikke_godkjent ?? 0), oppdatert: .now, harData: true)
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

// MARK: - Planlagte transaksjoner (FORSLAG 20.12.2026, gren forslag/budsjett-planlagte). Delt med Mac.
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
    func neste(etter d: Date) -> Date? {
        let c = Calendar(identifier: .gregorian)
        switch self {
        case .aldri: return nil
        case .ukentlig: return c.date(byAdding: .day, value: 7, to: d)
        case .annenhver: return c.date(byAdding: .day, value: 14, to: d)
        case .manedlig: return c.date(byAdding: .month, value: 1, to: d)
        case .kvartal: return c.date(byAdding: .month, value: 3, to: d)
        case .arlig: return c.date(byAdding: .year, value: 1, to: d)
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
    @Published var nyligSlettet: Planlagt?

    var sortert: [Planlagt] { alle.sorted { $0.neste < $1.neste } }

    /// Henter lista (uten nett: sist hentede, via Mellomlager)
    func hent(_ store: Store) async {
        do { alle = try await API.shared.hent(PlanlagtListe.self, "planlagte").planlagte }
        catch { store.vis(error) }
    }

    func lagre(_ p: Planlagt, _ store: Store) async {
        if let i = alle.firstIndex(where: { $0.id == p.id }) { alle[i] = p } else { alle.append(p) }
        if !(await store.skriv("planlagt_lagre", p.json)) { await hent(store) }
    }

    func slett(_ p: Planlagt, _ store: Store) async {
        alle.removeAll { $0.id == p.id }
        withAnimation { nyligSlettet = p }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(6))
            if self.nyligSlettet?.id == p.id { withAnimation { self.nyligSlettet = nil } }
        }
        _ = await store.skriv("planlagt_slett", ["id": p.id])
    }

    func angre(_ store: Store) async {
        guard let p = nyligSlettet else { return }
        withAnimation { nyligSlettet = nil }
        await lagre(p, store)
    }

    /// Serveren fører det som har forfalt og flytter datoene frem. Tallene hentes på nytt bare når noe ble ført.
    func kjorForfalte(_ store: Store) async {
        struct Svar: Decodable { var fort: Int? }
        guard let svar = try? await API.shared.hent(Svar.self, "planlagte_kjor"), (svar.fort ?? 0) > 0 else { return }
        await store.last()
        await hent(store)
    }
}

