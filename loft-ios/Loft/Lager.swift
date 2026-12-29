import Felles
import AudioToolbox
import Foundation
import SwiftUI
import UserNotifications

/// Alt appen vet: økter, utstyret på senteret og profilen. Kopi på telefonen (virker uten nett),
/// synk til Supabase (loft_tor_okter, loft_tor_utstyr, loft_tor_profil).
@MainActor
final class Lager: ObservableObject {
    /// Én for hele appen, laget ved oppstart: knappene på låseskjermen og meldinger fra klokka kan starte appen i
    /// bakgrunnen uten at noen skjerm tegnes (ko-loft-04).
    static let delt = Lager()
    @Published var innlogget = API.innlogging.les() != nil
    @Published var okter: [Okt] = [] { didSet { scoreBuffer = [:] } }
    /// Styrkescore per dag, husket til øktene endres – Fremgang og Økt ferdig spør 10–12 ganger per tegning,
    /// og pulsen fra klokka tegner på nytt hvert par sekund (gk 21.12.2026).
    private var scoreBuffer: [Int: Int] = [:]
    /// Økta slik den var før Ferdig, så «Tilbake til økta» gir alt tilbake (gk 21.12.2026).
    private var forAvslutt: Okt?
    @Published var aktiv: Okt? { didSet { Klokke.delt.send(); LiveAktivitet.oppdater(self) } }
    @Published var utstyr: [Utstyr] = []
    @Published var profil = Profil()
    @Published var hvileSlutt: Date? { didSet { Klokke.delt.send(); LiveAktivitet.oppdater(self); planleggHvilevarsel() } }
    private var hvileJobb: Task<Void, Never>?

    /// Når hvilen er over: lyd og vibrasjon i appen, og et varsel når telefonen er låst eller appen i bakgrunnen –
    /// også når coachen ikke lytter (gk 21.12.2026). Coachen sier i tillegg hva neste sett er når den lytter.
    private func planleggHvilevarsel() {
        let senter = UNUserNotificationCenter.current()
        senter.removePendingNotificationRequests(withIdentifiers: ["hvile"])
        hvileJobb?.cancel()
        guard let slutt = hvileSlutt else { return }
        let framover = slutt > Date()   // false: hvilen ble avsluttet nå (pulsen falt, «−15 s»)
        if framover {
            let innhold = UNMutableNotificationContent()
            innhold.title = "Hvilen er over"
            if let o = aktiv?.aktivOvelse, let s = o.nesteSett {
                innhold.body = "\(o.navn): \(Format.kg(s.kg)) kg × \(s.reps)"
            } else {
                innhold.body = "Klar for neste sett."
            }
            innhold.sound = .default
            Task {
                let status = await senter.notificationSettings().authorizationStatus
                if status == .notDetermined { _ = try? await senter.requestAuthorization(options: [.alert, .sound]) }
                // Hvilen kan være hoppet over eller endret mens vi ventet: da legges ikke dette varselet inn (fe-loft-4)
                guard self.hvileSlutt == slutt else { return }
                try? await senter.add(UNNotificationRequest(identifier: "hvile", content: innhold,
                                                             trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, slutt.timeIntervalSinceNow), repeats: false)))
            }
        }
        hvileJobb = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, slutt.timeIntervalSinceNow)))
            guard !Task.isCancelled, let self, self.hvileSlutt == slutt, Coach.delt.tilstand == .av else { return }
            // Var appen i ro da hvilen gikk ut, har varselet alt sagt fra – ikke lyd først når den åpnes igjen
            if framover, Date().timeIntervalSince(slutt) < 3 {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                AudioServicesPlaySystemSound(1007)
            }
            // Som når coachen lytter: hvilen er over og kortet går bort, ikke stående på 0:00 (ko-loft-03).
            // Et sekund etter, så varselet og klokka rekker å si fra først.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, self.hvileSlutt == slutt else { return }
            self.hvileSlutt = nil
        }
    }
    /// Puls fra klokka (nil uten klokke). Brukes til å avslutte hvilen når pulsen har falt, eller forlenge den litt.
    /// Ikke @Published: ingen skjerm viser pulsen, og hver måling (hvert 4. sekund) tegnet alt som følger Lager på nytt
    /// (yt-loft-1). Coachen og låseskjermen leser den direkte.
    var puls: Double? { didSet { if puls.map({ Int($0 / 5) }) != oldValue.map({ Int($0 / 5) }) { LiveAktivitet.oppdater(self) } } }
    private var pulsTopp: Double?
    private var pulsVedSettSlutt: Double?
    /// Når hvilen som går, startet. Ringen regner andelen ut fra den, ikke ut fra neste øvelses hviletid.
    private(set) var hvileStart: Date?
    private var hvileForlenget = false
    @Published var feil: Feilbanner?
    @Published var angre: Angre?
    @Published var lagerOkt = false
    @Published var visOkt = false
    @Published var visFerdig = false
    @Published var nyRekord: String?
    @Published var delte: [DeltOkt] = []
    @Published var mineKudos: Set<UUID> = []
    @Published var deling: [Deling] = []
    @Published var navn: [UUID: String] = [:]

    /// En rad i trening_deling: deler viser øktene sine til ser. «forespurt» = ser har bedt om det, ikke godtatt ennå.
    struct Deling: Codable, Identifiable, Hashable {
        var id: UUID
        var deler: UUID
        var ser: UUID
        var status: String
    }

    struct Feilbanner: Identifiable, Equatable {
        let id = UUID()
        let tjeneste: String
        let kode: Int
        let tekst: String
        let prov: (@MainActor () -> Void)?
        /// Hvor feilen oppsto («hent» tas bort igjen når en senere henting går bra)
        var sted = ""
        static func == (a: Feilbanner, b: Feilbanner) -> Bool { a.id == b.id }
    }

    struct Angre: Identifiable, Equatable {
        let id = UUID()
        let tekst: String
        let handling: @MainActor () -> Void
        static func == (a: Angre, b: Angre) -> Bool { a.id == b.id }
    }

    private let mappe: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("loft", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    /// Det som ikke har kommet fram til skyen ennå (gk 21.12.2026): sendes ved neste henting, og hentingen
    /// overskriver det aldri med skyens eldre utgave. Ligger i venter.json, så det overlever at appen lukkes.
    struct Venter: Codable {
        var profil = false
        var utstyr: Set<UUID> = []
        var slettUtstyr: Set<UUID> = []
        var okter: Set<UUID> = []
        var slettOkter: Set<UUID> = []
        /// Ferdige økter som skal deles med vennene / krysses av i Gjøreliste, men som ikke har nådd fram (ko-loft-05).
        var deling: Set<UUID> = []
        var gjoreliste: Set<UUID> = []
        /// Økter denne telefonen vet har ligget i skyen (se Regn.flett).
        var kjent: Set<UUID> = []

        init() {}
        /// Eldre venter.json mangler de nye feltene: resten skal likevel leses, ellers ble det som ventet glemt.
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            profil = try c.decodeIfPresent(Bool.self, forKey: .profil) ?? false
            utstyr = try c.decodeIfPresent(Set<UUID>.self, forKey: .utstyr) ?? []
            slettUtstyr = try c.decodeIfPresent(Set<UUID>.self, forKey: .slettUtstyr) ?? []
            okter = try c.decodeIfPresent(Set<UUID>.self, forKey: .okter) ?? []
            slettOkter = try c.decodeIfPresent(Set<UUID>.self, forKey: .slettOkter) ?? []
            deling = try c.decodeIfPresent(Set<UUID>.self, forKey: .deling) ?? []
            gjoreliste = try c.decodeIfPresent(Set<UUID>.self, forKey: .gjoreliste) ?? []
            kjent = try c.decodeIfPresent(Set<UUID>.self, forKey: .kjent) ?? []
        }
    }
    private var venter = Venter() { didSet { skriv(venter, "venter.json") } }
    private var sistHentet: Date?
    private var henterNaa = false

    init() {
        okter = les("okter.json") ?? []
        utstyr = les("utstyr.json") ?? []
        profil = les("profil.json") ?? Profil()
        aktiv = les("aktiv.json")
        venter = les("venter.json") ?? Venter()
        // Ble appen lukket på «Økt ferdig», åpnes den der igjen – ellers sto økta som «pågår», men var avsluttet
        if aktiv?.slutt != nil { visOkt = true; visFerdig = true }
        Spotify.delt.klientId = UserDefaults.standard.string(forKey: "spotifyKlient")
    }

    // MARK: Lagring på telefonen

    private func les<T: Decodable>(_ navn: String) -> T? {
        guard let d = try? Data(contentsOf: mappe.appendingPathComponent(navn)) else { return nil }
        do { return try API.dekoder.decode(T.self, from: d) } catch {
            // Kan fila ikke leses, tas den vare på: neste lagring ville ellers skrevet over økter som ikke er sendt
            try? d.write(to: mappe.appendingPathComponent(navn + ".uleselig"), options: .atomic)
            Feillogg.logg("les-fil", "Kunne ikke lese \(navn)", detaljer: ["feil": String(describing: error).prefix(300).description])
            return nil
        }
    }

    private func skriv<T: Encodable>(_ v: T?, _ navn: String) {
        let url = mappe.appendingPathComponent(navn)
        guard let v else { try? FileManager.default.removeItem(at: url); return }
        if let d = try? API.koder.encode(v) { try? d.write(to: url, options: .atomic) }
    }

    /// Lagrer på telefonen litt etter siste endring og utenfor hovedtråden – ikke alle filene synkront per
    /// tastetrykk (gk 21.12.2026). `lagreLokaltNaa()` skriver med en gang (når appen går i bakgrunnen).
    private var skriveJobb: Task<Void, Never>?
    func lagreLokalt() {
        skriveJobb?.cancel()
        skriveJobb = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self else { return }
            self.lagreLokaltNaa()
        }
    }

    private static let skriveko = DispatchQueue(label: "no.sparhell.loft.lagring", qos: .utility)

    func lagreLokaltNaa() {
        skriveJobb?.cancel()
        let filer: [(Data?, String)] = [
            (try? API.koder.encode(okter), "okter.json"), (try? API.koder.encode(utstyr), "utstyr.json"),
            (try? API.koder.encode(profil), "profil.json"), (aktiv.flatMap { try? API.koder.encode($0) }, "aktiv.json"),
        ]
        let mappe = self.mappe
        // Én fast kø som skriver i rekkefølge: to lagringer tett på hverandre kan ikke ende med den eldste sist (fe-loft-3)
        Self.skriveko.async {
            for (d, navn) in filer {
                let url = mappe.appendingPathComponent(navn)
                if let d { try? d.write(to: url, options: .atomic) } else { try? FileManager.default.removeItem(at: url) }
            }
        }
    }

    /// Økta som pågår, skrevet med en gang et sett er hakket av: fra låseskjermen og klokka kan appen legges i ro før
    /// lagringen 0,4 s senere, og da var settet borte hvis den ble avsluttet (ko-loft-04).
    private func lagreAktivNaa() {
        guard let d = aktiv.flatMap({ try? API.koder.encode($0) }) else { return }
        let url = mappe.appendingPathComponent("aktiv.json")
        Self.skriveko.async { try? d.write(to: url, options: .atomic) }
    }

    // MARK: Feil og angre

    func visFeil(_ e: Error, sted: String, prov: (@MainActor () -> Void)? = nil) {
        let f = e as? API.Feil
        let tjeneste = f?.tjeneste ?? "Nettet"
        let kode = f?.kode ?? (e as NSError).code
        // Banneret får en norsk setning; råteksten fra serveren går bare til app_feil.
        let tekst = f?.norsk ?? (e is URLError ? e.localizedDescription : Regn.bannertekst(kode: f?.kode))
        feil = Feilbanner(tjeneste: tjeneste, kode: kode, tekst: tekst, prov: prov, sted: sted)
        Feillogg.logg(sted, "\(tjeneste) \(kode): \(tekst)", detaljer: ["feil": String(describing: e)])
    }

    func visAngre(_ tekst: String, _ handling: @escaping @MainActor () -> Void) {
        let a = Angre(tekst: tekst, handling: handling)
        angre = a
        Task {
            try? await Task.sleep(for: .seconds(6))
            if angre?.id == a.id { angre = nil }
        }
    }

    // MARK: Innlogging og henting

    /// nil: ferdig innlogget. Ellers mangler koden fra Proton, og ingenting er lagret ennå (29.12.2026).
    func loggInn(epost: String, passord: String) async throws -> HalvInnlogging? {
        if let halv = try await API.innlogging.loggInn(epost: epost, passord: passord) { return halv }
        await inne()
        return nil
    }

    /// Godtatt kode eller passkey: først nå lagres økta, og det som venter sendes
    func taInn(_ okt: SupabaseOkt) async {
        API.innlogging.lagre(okt)
        await inne()
    }

    private func inne() async {
        API.glemId()
        innlogget = true
        await hent()
    }

    /// Logg ut stopper coachen og låseskjermen og tømmer telefonen, så neste konto ikke laster opp Tors økter
    /// som sine (gk 21.12.2026). Det som ikke rakk skyen, sendes først hvis det går.
    func loggUt() async {
        await sendVentende()
        // Ingenting Tor har logget skal forsvinne (ny-loft-1): ligger noe bare på telefonen, logges det ikke ut.
        // Banneret sier hva som venter, og «Prøv igjen» sender og logger ut når det har gått.
        var venterPa: [String] = []
        if aktiv != nil { venterPa.append("økta som pågår (gjør den ferdig eller forkast den)") }
        if !venter.okter.isEmpty { venterPa.append(venter.okter.count == 1 ? "1 økt" : "\(venter.okter.count) økter") }
        if !venter.utstyr.isEmpty { venterPa.append(venter.utstyr.count == 1 ? "1 apparat" : "\(venter.utstyr.count) apparater") }
        if venter.profil { venterPa.append("profilen") }
        let slettinger = venter.slettOkter.count + venter.slettUtstyr.count
        if slettinger > 0 { venterPa.append(slettinger == 1 ? "1 sletting" : "\(slettinger) slettinger") }
        if venterPa.isEmpty, !venter.deling.isEmpty { venterPa.append("delingen med vennene") }
        if venterPa.isEmpty, !venter.gjoreliste.isEmpty { venterPa.append("avkryssingen i Gjøreliste") }
        if !venterPa.isEmpty {
            feil = Feilbanner(tjeneste: "Skyen", kode: 0,
                              tekst: "Du er fortsatt logget inn. Dette er ikke lagret i skyen ennå og ligger bare på telefonen: " + venterPa.joined(separator: ", ") + ".",
                              prov: { [weak self] in Task { await self?.loggUt() } })
            Feillogg.logg("loggUt", "Utlogging stoppet: noe er ikke lagret i skyen", detaljer: ["venter": venterPa.joined(separator: ", ")])
            return
        }
        Coach.delt.stopp()
        LiveAktivitet.avslutt()
        aktiv = nil; hvileSlutt = nil; visOkt = false; visFerdig = false
        okter = []; utstyr = []; profil = Profil(); delte = []; deling = []; navn = [:]; mineKudos = []
        venter = Venter()
        sistHentet = nil
        for f in ["okter.json", "utstyr.json", "profil.json", "aktiv.json", "venter.json"] {
            try? FileManager.default.removeItem(at: mappe.appendingPathComponent(f))
        }
        API.innlogging.loggUt()
        API.glemId()
        innlogget = false
    }

    /// Henter fra skyen. Først sendes det som venter, og det som fortsatt venter, overskrives ikke av skyen.
    /// Når appen bare kommer tilbake (ikke dra-for-å-oppdatere), hentes øktene høyst hvert femte minutt (gk 21.12.2026).
    func hent(tving: Bool = true) async {
        guard innlogget else { return }
        guard !henterNaa else { return }   // oppstarten og «appen kom fram» spør samtidig
        henterNaa = true
        defer { henterNaa = false }
        // Er innloggingen utløpt, vises innloggingen med en gang – ikke bare et banner som aldri kan lykkes. Aldri midt i en økt.
        if aktiv == nil, API.innlogging.les() == nil { API.glemId(); innlogget = false; return }
        await sendVentende()
        if !tving, let s = sistHentet, Date().timeIntervalSince(s) < 300 { await hentVenner(); return }
        do {
            struct Rad: Decodable { var data: Okt }
            // Slik det var da spørsmålet ble sendt: det som endres mens svaret er på vei, skrives ikke over av det
            let okterFor = Dictionary(okter.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let kjentFor = venter.kjent, slettesFor = venter.slettOkter
            let d = try await API.rest("loft_tor_okter?select=data&slutt=not.is.null&order=start.desc&limit=300")
            let fraSky = try API.dekoder.decode([Rad].self, from: d).map(\.data)
            // Fletting (Regn.flett): det som venter, overskrives ikke, og en økt som er slettet på en annen enhet, kommer ikke igjen.
            guard innlogget else { return }   // logget ut imens
            let eldste = fraSky.count < 300 ? Date.distantPast : (fraSky.last?.start ?? .distantPast)
            let endretNaa = Set(okter.filter { okterFor[$0.id] != $0 }.map(\.id))
            let borte = Set(okterFor.keys).union(slettesFor).subtracting(okter.map(\.id))
            let f = Regn.flett(lokale: okter, sky: fraSky, venter: venter.okter.union(endretNaa), slettes: venter.slettOkter.union(borte),
                               kjent: kjentFor, grense: eldste)
            okter = f.okter
            venter.kjent = Set(fraSky.map(\.id))
            for o in f.lastOpp { venter.okter.insert(o.id); Task { await lastOpp(o) } }

            struct URad: Decodable { var id: UUID; var senter: String; var navn: String; var merke: String?; var type: String?; var ovelser: [String]; var bruk: String? }
            let utstyrFor = utstyr
            let u = try await API.rest("loft_tor_utstyr?select=id,senter,navn,merke,type,ovelser,bruk&order=opprettet.desc")
            var nytt = try API.dekoder.decode([URad].self, from: u).map {
                Utstyr(id: $0.id, senter: $0.senter, navn: $0.navn, merke: $0.merke, type: $0.type, ovelser: $0.ovelser, bruk: $0.bruk)
            }.filter { !venter.slettUtstyr.contains($0.id) }
            for id in venter.utstyr {
                guard let lokal = utstyr.first(where: { $0.id == id }) else { continue }
                if let i = nytt.firstIndex(where: { $0.id == id }) { nytt[i] = lokal } else { nytt.insert(lokal, at: 0) }
            }
            guard innlogget else { return }
            if utstyr == utstyrFor { utstyr = nytt }

            struct PRad: Decodable { var data: Profil }
            let profilFor = profil
            let p = try await API.rest("loft_tor_profil?select=data&id=eq.tor")
            if !venter.profil, profil == profilFor, let pr = try API.dekoder.decode([PRad].self, from: p).first { profil = pr.data }
            // Spotifys klient-ID (fra Spotifys utviklerside, ikke hemmelig med PKCE) ligger i en egen rad, så den kan
            // settes i databasen uten ny app-versjon og uten at appen skriver over den.
            struct SRad: Decodable { struct D: Decodable { var klient: String? }; var data: D }
            let sp = try await API.rest("loft_tor_profil?select=data&id=eq.spotify")
            if let k = try API.dekoder.decode([SRad].self, from: sp).first?.data.klient {
                Spotify.delt.klientId = k
                UserDefaults.standard.set(k, forKey: "spotifyKlient")
            }
            sistHentet = Date()
            // Hentingen gikk bra: banneret om at den feilet, skal ikke bli stående (kontroll 26.12.2026, synk2-1)
            if feil?.sted == "hent" { feil = nil }
            lagreLokalt()
            await hentVenner()
        } catch {
            // Innloggingen gikk ut underveis, eller koden mangler: vis innloggingen. Alt på telefonen beholdes.
            if aktiv == nil, API.innlogging.les() == nil { API.glemId(); innlogget = false; return }
            // Tatt fram uten dekning: ikke banner, alt virker fra telefonen (Regn.visHentefeil). Ekte feil og det han
            // selv ba om (dra for å oppdatere, «Prøv igjen», første start) vises som før.
            guard Regn.visHentefeil(automatisk: !tving, urlKode: (error as? URLError)?.errorCode) else { return }
            visFeil(error, sted: "hent") { Task { await self.hent() } }
        }
    }

    /// Sender alt som venter: profil, utstyr, økter og slettinger. Det som feiler, venter til neste gang.
    func sendVentende() async {
        guard innlogget else { return }
        if venter.profil { await sendProfil() }
        for id in venter.utstyr { if let u = utstyr.first(where: { $0.id == id }) { await sendUtstyr(u) } else { venter.utstyr.remove(id) } }
        for id in venter.slettUtstyr {
            if (try? await API.rest("loft_tor_utstyr?id=eq.\(id.uuidString)", metode: "DELETE")) != nil { venter.slettUtstyr.remove(id) }
        }
        for id in venter.okter { if let o = okter.first(where: { $0.id == id }) { await lastOpp(o) } else { venter.okter.remove(id) } }
        for id in venter.slettOkter { await slettISkyen(id) }
        for id in venter.deling { if let o = okter.first(where: { $0.id == id }) { await del(o, stille: true) } else { venter.deling.remove(id) } }
        for id in venter.gjoreliste { if let o = okter.first(where: { $0.id == id }) { await kryssAvTrening(o, stille: true) } else { venter.gjoreliste.remove(id) } }
    }

    func lastOpp(_ o: Okt) async {
        do {
            var rad: [String: Any] = [
                "id": o.id.uuidString, "start": ISO8601DateFormatter().string(from: o.start), "navn": o.navn,
                "data": API.json(o), "delt": o.delt, "oppdatert": ISO8601DateFormatter().string(from: Date()),
            ]
            if let s = o.slutt { rad["slutt"] = ISO8601DateFormatter().string(from: s) }
            if let s = o.oppsummering { rad["oppsummering"] = s }
            try await API.rest("loft_tor_okter?on_conflict=id", metode: "POST", body: rad, prefer: "resolution=merge-duplicates,return=minimal")
            venter.kjent.insert(o.id)
            // Er økta rettet igjen mens denne opplastingen gikk, står den på ventelista til den nye utgaven er sendt
            if okter.first(where: { $0.id == o.id }).map({ $0 == o }) ?? true { venter.okter.remove(o.id) }
        } catch {
            venter.okter.insert(o.id)
            Feillogg.logg("lastOpp", error.localizedDescription)   // prøves igjen ved neste henting
        }
    }

    /// Profilen (Program fra PT, senternavn, rutiner) lagres når han har sluttet å skrive et øyeblikk, og bare den
    /// siste utgaven sendes – ikke ett kall per tastetrykk som kan komme fram i feil rekkefølge (gk 21.12.2026).
    private var profilJobb: Task<Void, Never>?
    func lagreProfil() {
        lagreLokalt()
        venter.profil = true
        profilJobb?.cancel()
        profilJobb = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled, let self else { return }
            await self.sendProfil()
        }
    }

    private func sendProfil() async {
        let p = profil
        do {
            try await API.rest("loft_tor_profil?on_conflict=id", metode: "POST",
                               body: ["id": "tor", "data": API.json(p), "oppdatert": ISO8601DateFormatter().string(from: Date())],
                               prefer: "resolution=merge-duplicates,return=minimal")
            if p == profil { venter.profil = false }
        } catch { Feillogg.logg("profil", error.localizedDescription) }   // venter til neste henting
    }

    private func sendUtstyr(_ u: Utstyr) async {
        do {
            let rad: [String: Any] = ["id": u.id.uuidString, "senter": u.senter, "navn": u.navn, "ovelser": u.ovelser,
                                      "merke": u.merke ?? NSNull(), "type": u.type ?? NSNull(), "bruk": u.bruk ?? NSNull()]
            try await API.rest("loft_tor_utstyr?on_conflict=id", metode: "POST", body: rad, prefer: "resolution=merge-duplicates,return=minimal")
            if utstyr.first(where: { $0.id == u.id }) == u { venter.utstyr.remove(u.id) }
        } catch {
            venter.utstyr.insert(u.id)
            Feillogg.logg("utstyr", error.localizedDescription)
        }
    }

    /// Sletter økta i skyen, også det delte sammendraget hos vennene (gk 21.12.2026). Feiler det, prøves det igjen.
    private func slettISkyen(_ id: UUID) async {
        do {
            try await API.rest("loft_tor_okter?id=eq.\(id.uuidString)", metode: "DELETE")
            try await API.rest("trening_delte_okter?app=eq.loft-tor&kilde_id=eq.\(id.uuidString)", metode: "DELETE")
            venter.slettOkter.remove(id)
            venter.kjent.remove(id)
        } catch {
            venter.slettOkter.insert(id)
            Feillogg.logg("slett-okt", error.localizedDescription)
        }
    }

    // MARK: Kroppen: hvor uthvilt hver muskel er (0–100)

    static let muskler = ["bryst", "rygg", "skuldre", "biceps", "triceps", "mage", "lår", "hamstrings", "sete", "legger"]

    var restitusjon: [String: Int] {
        var trett: [String: Double] = [:]
        let naa = Date()
        for o in okter.prefix(20) {
            for ov in o.ovelser {
                for s in ov.ferdigeSett {
                    let timer = naa.timeIntervalSince(s.tid ?? o.start) / 3600
                    guard timer < 24 * 7 else { continue }
                    let vekt = exp(-timer / 30)          // halvert etter ca. 21 timer
                    for (i, m) in ov.muskler.enumerated() { trett[m, default: 0] += vekt * (i == 0 ? 1 : 0.5) }
                }
            }
        }
        return Dictionary(uniqueKeysWithValues: Self.muskler.map { ($0, max(0, min(100, Int(100 - (trett[$0] ?? 0) * 9)))) })
    }

    /// «Kroppen er klar»: snittet av de store muskelgruppene.
    var klar: Int {
        let r = restitusjon
        let store = ["bryst", "rygg", "skuldre", "lår", "hamstrings", "sete"]
        return store.map { r[$0] ?? 100 }.reduce(0, +) / store.count
    }

    /// Forslag til fokus i dag ut fra hva som er uthvilt (gratis, på telefonen).
    var forslag: (navn: String, hvorfor: String) {
        let r = restitusjon
        func snitt(_ m: [String]) -> Int { m.map { r[$0] ?? 100 }.reduce(0, +) / m.count }
        let valg: [(String, [String])] = [("Push", ["bryst", "skuldre", "triceps"]), ("Pull", ["rygg", "biceps"]),
                                          ("Bein", ["lår", "hamstrings", "sete"])]
        let beste = valg.max { snitt($0.1) < snitt($1.1) }!
        if valg.allSatisfy({ snitt($0.1) > 85 }) { return ("Hele kroppen", "Alt er uthvilt") }
        let trettest = valg.min { snitt($0.1) < snitt($1.1) }!
        let uthvilt = beste.1.joined(separator: ", ")
        return (beste.0, "\(uthvilt.prefix(1).uppercased() + uthvilt.dropFirst()) er uthvilt. \(trettest.0) trenger litt mer hvile")
    }

    // MARK: Styrke og rekorder

    static func e1rm(_ s: Sett) -> Double { Regn.e1rm(s) }

    /// Beste sett for en øvelse før (og uten) økta som pågår.
    func beste(_ navn: String, unntatt: UUID? = nil) -> (kg: Double, e1rm: Double, repsPaaKg: [Double: Int]) {
        var kg = 0.0, e = 0.0
        var reps: [Double: Int] = [:]
        for o in okter where o.id != unntatt {
            for ov in o.ovelser where ov.navn.lowercased() == navn.lowercased() {
                for s in ov.ferdigeSett {
                    kg = max(kg, s.kg); e = max(e, Self.e1rm(s))
                    reps[s.kg] = max(reps[s.kg] ?? 0, s.reps)
                }
            }
        }
        return (kg, e, reps)
    }

    /// Hvor mange reps på denne vekta som gir ny rekord (nil hvis ingen historikk). Samme regel som i fullforSett,
    /// også mot settene tidligere i økta: før lovte den rekord for sett som ikke ble det (ko-loft-08).
    func rekordReps(_ navn: String, kg: Double) -> Int? {
        let for0 = beste(navn, unntatt: aktiv?.id).e1rm
        guard for0 > 0 else { return nil }
        let iDag = aktiv?.ovelser.filter { $0.navn.lowercased() == navn.lowercased() }.flatMap(\.ferdigeSett).map(Self.e1rm).max() ?? 0
        return Regn.rekordReps(kg: kg, beste: max(for0, iDag))
    }

    func forrige(_ navn: String) -> [Sett] {
        for o in okter where o.id != aktiv?.id {
            if let ov = o.ovelser.first(where: { $0.navn.lowercased() == navn.lowercased() && !$0.ferdigeSett.isEmpty }) { return ov.ferdigeSett }
        }
        return []
    }

    /// Styrkescore: summen av beste estimerte 1RM i de fem øvelsene han gjør oftest, siste 30 dager før en dato.
    func styrkescore(per dato: Date = Date()) -> Int {
        let dag = Int(Calendar.current.startOfDay(for: dato).timeIntervalSince1970 / 86400)
        let medAktiv = aktiv.map { $0.start <= dato && $0.slutt != nil } ?? false
        if !medAktiv, let s = scoreBuffer[dag] { return s }
        let s = Regn.styrkescore(okter, per: dato)
        if !medAktiv { scoreBuffer[dag] = s }
        return s
    }

    // MARK: Rolig på senteret (lært av det Tor selv sier)

    func nokkel(_ d: Date) -> String {
        let k = Calendar.current.dateComponents([.weekday, .hour], from: d)
        return "\(k.weekday ?? 0)-\(k.hour ?? 0)"
    }

    func rapporterTravelhet(_ niva: Int, tid: Date = Date()) {
        profil.travelhet[nokkel(tid), default: []].append(niva)
        if profil.travelhet[nokkel(tid)]!.count > 12 { profil.travelhet[nokkel(tid)]!.removeFirst() }
        lagreProfil()
    }

    /// Snitt 0–2 per time i dag (nil = ingen rapporter ennå for den timen).
    struct Time: Identifiable { var time: Int; var niva: Double?; var id: Int { time } }

    var travelhetIDag: [Time] {
        let ukedag = Calendar.current.component(.weekday, from: Date())
        return (6...23).map { t in
            let r = profil.travelhet["\(ukedag)-\(t)"] ?? []
            return Time(time: t, niva: r.isEmpty ? nil : Double(r.reduce(0, +)) / Double(r.count))
        }
    }

    // MARK: Puls og hvile

    func nyPuls(_ b: Double) {
        puls = b
        // Er hvilen over (også når coachen er av og ingen har ryddet den bort), er han i gang med settet: følg toppen.
        // Før ble hvilen «avsluttet» på nytt for hver måling, så klokka dunket hvert 4. sekund og nullstilte tellingen.
        guard let slutt = hvileSlutt, slutt > Date(), let start = hvileStart else {
            pulsTopp = max(pulsTopp ?? 0, b)
            return
        }
        let gatt = Date().timeIntervalSince(start)
        let planlagt = slutt.timeIntervalSince(start)
        guard let topp = pulsVedSettSlutt, topp > 90 else { return }
        if gatt >= max(45, planlagt * 0.6), b <= topp - 25 {
            hvileSlutt = Date()                       // pulsen har falt: klar nå (coachen og klokka sier fra)
        } else if !hvileForlenget, Date() >= slutt.addingTimeInterval(-3), b > topp - 8 {
            hvileForlenget = true                     // pulsen er fortsatt høy: 20 sekunder til, én gang
            hvileSlutt = slutt.addingTimeInterval(20)
            endreAktiv { $0.endringer.append(Endring(tekst: "Hvilen forlenget 20 s, pulsen var fortsatt \(Int(b))")) }
        }
    }

    // MARK: Økta

    func lagOkt(_ form: Dagsform) async {
        guard aktiv == nil, !lagerOkt else { return }   // «Prøv igjen» i banneret kan trykkes etter at en annen økt er startet
        lagerOkt = true
        defer { lagerOkt = false }
        rapporterTravelhet(["Tomt": 0, "Litt folk": 1, "Fullt": 2][form.senter] ?? 1)
        let historikk: [[String: Any]] = okter.prefix(8).map { o in
            ["dato": ISO8601DateFormatter().string(from: o.start), "navn": o.navn, "folelse": o.folelse ?? "",
             "humor": o.humor.compactMap(\.ord),
             "ovelser": o.ovelser.map { ov in ["navn": ov.navn, "sett": ov.ferdigeSett.map { "\(Format.kg($0.kg))x\($0.reps)" }] }]
        }
        let body: [String: Any] = [
            "handling": "lag_okt", "dagsform": API.json(form), "sagt": form.sagt,
            "utstyr": utstyr.map { ["navn": $0.navn, "ovelser": $0.ovelser] },
            "historikk": historikk, "restitusjon": restitusjon, "profil": profil.notater,
            "helse": Helse.delt.bilde.somOrdbok,
            "pt": profil.pt ?? "",
        ]
        do {
            let plan = try await API.coach(body, som: Plan.self)
            // Startet han en rutine mens coachen tenkte, skal den ikke skrives over
            guard aktiv == nil, !Task.isCancelled else { return }
            var o = Okt(navn: plan.navn, hvorfor: plan.hvorfor, ovelser: plan.ovelser.map(\.somOvelse))
            o.dagsform = form
            aktiv = o
            lagreLokalt()
            Klokke.delt.startPaaKlokka()
            Coach.delt.start(lager: self, apning: plan.apning)
        } catch {
            if Task.isCancelled { return }   // «Avbryt» i dagsform-arket
            visFeil(error, sted: "lag_okt") { Task { await self.lagOkt(form) } }
        }
    }

    /// Gjenta en tidligere økt uten coachen (gratis).
    func gjenta(_ gammel: Okt) {
        start(navn: gammel.navn, hvorfor: "Samme som \(gammel.start.formatted(.dateTime.day().month(.wide)))",
              ovelser: gammel.ovelser, apning: "Vi kjører \(gammel.navn) som sist.")
    }

    var rutiner: [Rutine] { profil.rutiner ?? [] }

    /// Start en ny økt fra en lagret rutine (uten coachen, gratis). Vekt og reps følger det du gjorde sist.
    func start(_ r: Rutine) {
        let ovelser = r.ovelser.map { ov -> Ovelse in
            var ny = ov
            let sist = forrige(ov.navn)
            if let s = sist.last { ny.mal.kg = s.kg; ny.mal.reps = s.reps }
            return ny
        }
        start(navn: r.navn, hvorfor: "Rutinen \(r.navn)", ovelser: ovelser, apning: "Vi kjører rutinen \(r.navn).")
    }

    /// «Lagre som rutine» (øktdetaljen i Fremgang): øvelsene med det du faktisk løftet som mål.
    func lagreSomRutine(_ o: Okt) {
        let ovelser = o.ovelser.map { ov -> Ovelse in
            var mal = ov.mal
            if let s = ov.ferdigeSett.last { mal.kg = s.kg; mal.reps = s.reps }
            mal.sett = max(1, ov.ferdigeSett.isEmpty ? ov.mal.sett : ov.ferdigeSett.count)
            return Ovelse(navn: ov.navn, utstyr: ov.utstyr, muskler: ov.muskler, mal: mal, sett: [], tips: ov.tips, gruppe: ov.gruppe,
                          notat: ov.notat)
        }
        var navn = o.navn
        var n = 2
        while rutiner.contains(where: { $0.navn == navn }) { navn = "\(o.navn) \(n)"; n += 1 }
        let r = Rutine(navn: navn, ovelser: ovelser)
        profil.rutiner = rutiner + [r]
        lagreProfil()
        visAngre("Lagret som rutinen «\(navn)»") { self.slettRutine(r, angre: false) }
    }

    func endreNavn(_ r: Rutine, til navn: String) {
        let n = navn.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, var liste = profil.rutiner, let i = liste.firstIndex(where: { $0.id == r.id }) else { return }
        liste[i].navn = n
        profil.rutiner = liste
        lagreProfil()
    }

    func slettRutine(_ r: Rutine, angre: Bool = true) {
        let for0 = rutiner
        profil.rutiner = rutiner.filter { $0.id != r.id }
        lagreProfil()
        if angre { visAngre("Rutinen «\(r.navn)» er slettet") { self.profil.rutiner = for0; self.lagreProfil() } }
    }

    /// Felles start for Gjenta og rutiner.
    func start(navn: String, hvorfor: String, ovelser: [Ovelse], apning: String) {
        if aktiv != nil { visOkt = true; return }   // en økt pågår allerede: vis den i stedet for å overskrive
        var o = Okt(navn: navn, hvorfor: hvorfor, ovelser: [])
        o.ovelser = ovelser.map { ov in
            let siste = ov.ferdigeSett.last
            var mal = ov.mal
            if let siste { mal.kg = siste.kg; mal.reps = siste.reps }
            return Ovelse(navn: ov.navn, utstyr: ov.utstyr, muskler: ov.muskler, mal: mal,
                          sett: (0..<mal.sett).map { _ in Sett(kg: mal.kg, reps: mal.reps) }, tips: ov.tips, gruppe: ov.gruppe,
                          notat: ov.notat)
        }
        aktiv = o
        lagreLokalt()
        visOkt = true
        Klokke.delt.startPaaKlokka()
        Coach.delt.start(lager: self, apning: "\(apning) Første øvelse er \(o.ovelser.first?.navn ?? "klar").")
    }

    func endreAktiv(_ endre: (inout Okt) -> Void) {
        guard var o = aktiv else { return }
        let ferdigeFor = o.ovelser.flatMap(\.ferdigeSett)
        endre(&o)
        // Endres settene etter «Tilbake til økta», gjelder ikke coachens oppsummering lenger (fe-loft-5)
        if o.oppsummering != nil, o.ovelser.flatMap(\.ferdigeSett) != ferdigeFor { o.oppsummering = nil; o.neste = nil }
        aktiv = o
        lagreLokalt()
    }

    func velgOvelse(_ i: Int) { endreAktiv { $0.aktiv = i } }

    /// Settype for neste sett i øvelsen.
    func settType(_ type: String?) {
        endreAktiv { o in
            guard o.ovelser.indices.contains(o.aktiv),
                  let i = o.ovelser[o.aktiv].sett.firstIndex(where: { !$0.ferdig }) else { return }
            o.ovelser[o.aktiv].sett[i].type = type
        }
    }

    /// RPE for siste ferdige sett i øvelsen (nil fjerner den).
    func settRPE(_ rpe: Double?) {
        endreAktiv { o in
            guard o.ovelser.indices.contains(o.aktiv),
                  let i = o.ovelser[o.aktiv].sett.lastIndex(where: \.ferdig) else { return }
            o.ovelser[o.aktiv].sett[i].rpe = rpe
        }
    }

    /// Notatet på øvelsen som pågår (lagres mens du skriver). Huskes også til neste gang du gjør øvelsen.
    func settNotat(_ tekst: String) {
        endreAktiv { o in
            guard o.ovelser.indices.contains(o.aktiv) else { return }
            // Tomt felt lagres som tom tekst: «tømt med vilje». nil betyr «ikke rørt», og da vises forrige notat (fe-loft-1)
            o.ovelser[o.aktiv].notat = tekst
        }
    }

    /// Siste notat du skrev på en øvelse (fra tidligere økter).
    func sisteNotat(_ navn: String) -> String? {
        // Det nyeste notatet gjelder, også når det er tømt: et gammelt notat (gammel setehøyde) kommer ikke tilbake
        guard let n = okter.lazy.flatMap(\.ovelser).first(where: { $0.navn.lowercased() == navn.lowercased() && $0.notat != nil })?.notat,
              !n.isEmpty else { return nil }
        return n
    }

    func justerNeste(kg: Double? = nil, reps: Int? = nil) {
        endreAktiv { o in
            guard o.ovelser.indices.contains(o.aktiv),
                  let i = o.ovelser[o.aktiv].sett.firstIndex(where: { !$0.ferdig }) else { return }
            if let kg { o.ovelser[o.aktiv].sett[i].kg = max(0, kg) }
            if let reps { o.ovelser[o.aktiv].sett[i].reps = max(1, reps) }
        }
    }

    /// Haker av neste sett i øvelsen (med vekt og reps som står der), sjekker rekord og starter hvilen.
    func fullforSett(kg: Double? = nil, reps: Int? = nil, ovelse: String? = nil) {
        guard var o = aktiv else { return }
        o.slutt = nil           // et nytt sett etter Ferdig: økta pågår igjen
        glemOktAngre()
        if let navn = ovelse, let i = finn(navn, i: o) { o.aktiv = i }
        guard o.ovelser.indices.contains(o.aktiv) else { return }
        var ov = o.ovelser[o.aktiv]
        if ov.nesteSett == nil { ov.sett.append(Sett(kg: ov.sett.last?.kg ?? ov.mal.kg, reps: ov.mal.reps)) }
        let i = ov.sett.firstIndex { !$0.ferdig }!
        if let kg { ov.sett[i].kg = kg }
        if let reps { ov.sett[i].reps = reps }
        ov.sett[i].ferdig = true
        ov.sett[i].tid = Date()
        let s = ov.sett[i]
        let b = beste(ov.navn, unntatt: o.id)
        let iDag = ov.sett.filter(\.ferdig).dropLast()
        if s.type != "oppvarming", b.e1rm > 0, Self.e1rm(s) > b.e1rm, Self.e1rm(s) > (iDag.map(Self.e1rm).max() ?? 0) {
            ov.sett[i].rekord = true
            nyRekord = "\(ov.navn) \(Format.kg(s.kg)) × \(s.reps)"
        }
        // Senere uferdige sett følger vekta han faktisk brukte
        for j in ov.sett.indices where !ov.sett[j].ferdig { ov.sett[j].kg = s.kg }
        o.ovelser[o.aktiv] = ov
        var hvile = ov.mal.hvileSek
        let her = o.aktiv
        if let g = ov.gruppe {
            // Supersett: neste øvelse i gruppa uten hvile; hvilen kommer etter siste øvelse i runden.
            let medlemmer = o.ovelser.indices.filter { o.ovelser[$0].gruppe == g }
            let etter = medlemmer.filter { $0 > her && !o.ovelser[$0].erFerdig }
            if let n = etter.first {
                o.aktiv = n
                hvile = 0
            } else if let forst = medlemmer.first(where: { !o.ovelser[$0].erFerdig }) {
                o.aktiv = forst
            } else if let neste = o.ovelser.firstIndex(where: { !$0.erFerdig }) {
                o.aktiv = neste
            }
        } else if ov.erFerdig, let neste = o.ovelser.firstIndex(where: { !$0.erFerdig }) { o.aktiv = neste }
        aktiv = o
        pulsVedSettSlutt = pulsTopp ?? puls
        pulsTopp = nil
        hvileStart = Date()
        hvileForlenget = false
        hvileSlutt = o.ovelser.allSatisfy(\.erFerdig) || hvile == 0 ? nil : Date().addingTimeInterval(TimeInterval(hvile))
        lagreLokalt()
        lagreAktivNaa()
        Coach.delt.hvileVarslet = false
    }

    /// «Sett ferdig» på telefonen, klokka og låseskjermen: et dobbelttrykk haker ikke av to sett, og angre-boblen tar
    /// settet tilbake (gk 21.12.2026; klokka og låseskjermen manglet sperren, ko-loft-09).
    private var sistSettFerdig = Date.distantPast
    @discardableResult
    func settFerdigFraKnapp(reps: Int? = nil, boble: Bool = true, trykket: Date = Date()) -> Bool {
        // Når det ble trykket, ikke når meldingen kom fram: sett fra klokka uten kontakt kommer alle på én gang, og da ble
        // bare det første hakket av (kontroll 2026-12-22-slutt-apper-7)
        guard abs(trykket.timeIntervalSince(sistSettFerdig)) > 0.8, let for0 = aktiv else { return false }
        sistSettFerdig = trykket
        fullforSett(reps: reps)
        if boble, let s = aktiv?.alleFerdigeSett.filter({ s in !for0.alleFerdigeSett.contains { $0.id == s.id } }).last {
            visOktAngre("Sett ferdig: \(Format.kg(s.kg)) kg × \(s.reps)", for: for0) {
                self.aktiv = for0
                self.hvileSlutt = nil
                self.nyRekord = nil
                self.lagreLokalt()
            }
        }
        return true
    }

    /// Angre-bobler som setter hele økta tilbake, gjelder bare så lenge økta er den samme og ikke har fått nye sett.
    /// Før kunne «Angre» innen seks sekunder ta med seg sett som var sagt til coachen, eller hente fram en økt som alt var lagret.
    private var oktAngre: UUID?
    private func visOktAngre(_ tekst: String, for okt: Okt, _ handling: @escaping @MainActor () -> Void) {
        visAngre(tekst) { if self.aktiv?.id == okt.id, self.aktiv?.slutt == nil { handling() } }
        oktAngre = angre?.id
    }
    private func glemOktAngre() {
        if let id = oktAngre, angre?.id == id { angre = nil }
        oktAngre = nil
    }

    func angreSett() {
        glemOktAngre()
        endreAktiv { o in
            for oi in o.ovelser.indices.reversed() {
                if let si = o.ovelser[oi].sett.lastIndex(where: \.ferdig) {
                    o.ovelser[oi].sett[si].ferdig = false
                    o.ovelser[oi].sett[si].rekord = false
                    o.aktiv = oi
                    return
                }
            }
        }
        hvileSlutt = nil
    }

    func finn(_ navn: String, i o: Okt) -> Int? {
        let n = navn.lowercased()
        if o.aktivOvelse?.navn.lowercased() == n { return o.aktiv }   // samme øvelse to ganger i økta: den han står på
        return o.ovelser.firstIndex { $0.navn.lowercased() == n }
            ?? o.ovelser.firstIndex { $0.navn.lowercased().contains(n) || n.contains($0.navn.lowercased()) }
    }

    /// Endringer coachen gjorde live (fra prat).
    func bruk(_ endringer: [CoachSvar.CoachEndring]) {
        guard var o = aktiv else { return }
        glemOktAngre()
        for e in endringer {
            let i = e.ovelse.flatMap { finn($0, i: o) } ?? o.aktiv
            let gyldig = o.ovelser.indices.contains(i)
            var tekst = e.hvorfor ?? ""
            switch e.type {
            case "vekt":
                guard gyldig, let v = e.verdi else { continue }
                o.ovelser[i].mal.kg = v
                for j in o.ovelser[i].sett.indices where !o.ovelser[i].sett[j].ferdig { o.ovelser[i].sett[j].kg = v }
                if tekst.isEmpty { tekst = "\(o.ovelser[i].navn): \(Format.kg(v)) kg" }
            case "reps":
                guard gyldig, let v = e.verdi else { continue }
                o.ovelser[i].mal.reps = Int(v)
                for j in o.ovelser[i].sett.indices where !o.ovelser[i].sett[j].ferdig { o.ovelser[i].sett[j].reps = Int(v) }
                if tekst.isEmpty { tekst = "\(o.ovelser[i].navn): \(Int(v)) reps" }
            case "sett":
                guard gyldig, let v = e.verdi else { continue }
                let mal = max(o.ovelser[i].ferdigeSett.count, Int(v))
                while o.ovelser[i].sett.count > mal, let j = o.ovelser[i].sett.lastIndex(where: { !$0.ferdig }) { o.ovelser[i].sett.remove(at: j) }
                while o.ovelser[i].sett.count < mal { o.ovelser[i].sett.append(Sett(kg: o.ovelser[i].mal.kg, reps: o.ovelser[i].mal.reps)) }
                o.ovelser[i].mal.sett = mal
                if tekst.isEmpty { tekst = "\(o.ovelser[i].navn): \(mal) sett" }
            case "hvile":
                guard gyldig, let v = e.verdi else { continue }
                o.ovelser[i].mal.hvileSek = Int(v)
                if hvileSlutt != nil, i == o.aktiv { hvileStart = Date(); hvileSlutt = Date().addingTimeInterval(v) }
            case "bytt":
                guard gyldig, let ny = e.ny?.somOvelse else { continue }
                if o.ovelser[i].ferdigeSett.isEmpty { o.ovelser[i] = ny } else {
                    o.ovelser[i].sett.removeAll { !$0.ferdig }
                    o.ovelser.insert(ny, at: i + 1)
                    if o.aktiv == i { o.aktiv = i + 1 }
                }
                if tekst.isEmpty { tekst = "Byttet til \(ny.navn)" }
            case "fjern":
                guard gyldig else { continue }
                let staarPaa = i == o.aktiv ? nil : o.aktivOvelse?.id
                if o.ovelser[i].ferdigeSett.isEmpty { o.ovelser.remove(at: i) } else { o.ovelser[i].sett.removeAll { !$0.ferdig } }
                // Fjernes en annen øvelse enn den han holder på med, blir han stående
                o.aktiv = o.ovelser.firstIndex { $0.id == staarPaa } ?? o.ovelser.firstIndex { !$0.erFerdig } ?? max(0, o.ovelser.count - 1)
            case "legg_til":
                guard let ny = e.ny?.somOvelse else { continue }
                o.ovelser.append(ny)
                if tekst.isEmpty { tekst = "La til \(ny.navn)" }
            case "supersett":
                guard gyldig, let med = e.med, let j = finn(med, i: o), j != i else { continue }
                let g = o.ovelser[i].gruppe ?? o.ovelser[j].gruppe ?? ledigGruppe(o)
                let aktivId = o.aktivOvelse?.id
                let forsteId = o.ovelser[i].id
                var andre = o.ovelser.remove(at: j)
                andre.gruppe = g
                let ii = o.ovelser.firstIndex { $0.id == forsteId }!
                o.ovelser[ii].gruppe = g
                o.ovelser.insert(andre, at: ii + 1)
                o.aktiv = o.ovelser.firstIndex { $0.id == aktivId } ?? ii
                if tekst.isEmpty { tekst = "Supersett: \(o.ovelser[ii].navn) og \(andre.navn)" }
            case "ferdig":
                visOkt = true
                visFerdig = true
            default: continue
            }
            if !tekst.isEmpty { o.endringer.append(Endring(tekst: tekst)) }
        }
        aktiv = o
        lagreLokalt()
    }

    /// Første ledige bokstav for et nytt supersett.
    func ledigGruppe(_ o: Okt) -> String {
        let brukt = Set(o.ovelser.compactMap(\.gruppe))
        return ["A", "B", "C", "D", "E", "F"].first { !brukt.contains($0) } ?? "G"
    }

    /// «Supersett med neste øvelse» (prikkene i økta).
    func supersettMedNeste() {
        endreAktiv { o in
            let i = o.aktiv
            guard o.ovelser.indices.contains(i + 1) else { return }
            let g = o.ovelser[i].gruppe ?? o.ovelser[i + 1].gruppe ?? ledigGruppe(o)
            o.ovelser[i].gruppe = g
            o.ovelser[i + 1].gruppe = g
            o.endringer.append(Endring(tekst: "Supersett: \(o.ovelser[i].navn) og \(o.ovelser[i + 1].navn)"))
        }
    }

    func delOppSupersett() {
        endreAktiv { o in
            guard let g = o.aktivOvelse?.gruppe else { return }
            for i in o.ovelser.indices where o.ovelser[i].gruppe == g { o.ovelser[i].gruppe = nil }
        }
    }

    /// En ny øvelse med vekt og reps fra sist han gjorde den (ellers 3 × 10 uten vekt).
    func nyOvelse(_ navn: String, muskler: [String], utstyr: String?) -> Plan.PlanOvelse {
        let sist = forrige(navn)
        let tidligere = okter.lazy.flatMap(\.ovelser).first { $0.navn.lowercased() == navn.lowercased() }
        return Plan.PlanOvelse(navn: navn, utstyr: utstyr ?? tidligere?.utstyr,
                               muskler: muskler.isEmpty ? (tidligere?.muskler ?? []) : muskler,
                               sett: max(sist.count, tidligere?.mal.sett ?? 3), reps: sist.last?.reps ?? tidligere?.mal.reps ?? 10,
                               kg: sist.last?.kg ?? tidligere?.mal.kg ?? 0, hvileSek: tidligere?.mal.hvileSek ?? 90,
                               tips: tidligere?.tips, gruppe: nil)
    }

    /// «Legg til øvelse» (prikkene og nederst i «Resten av økta»): samme vei som når coachen legger til.
    func leggTilOvelse(_ navn: String, muskler: [String], utstyr: String?) {
        guard let for0 = aktiv else { return }
        bruk([CoachSvar.CoachEndring(type: "legg_til", ovelse: nil, verdi: nil, ny: nyOvelse(navn, muskler: muskler, utstyr: utstyr),
                                     med: nil, hvorfor: "La til \(navn)")])
        endreAktiv { o in if let i = o.ovelser.lastIndex(where: { $0.navn == navn }) { o.aktiv = i } }
        visOktAngre("\(navn) er lagt til", for: for0) { self.aktiv = for0; self.lagreLokalt() }
    }

    /// «Bytt» på øvelsen: samme vei som når coachen bytter (ferdige sett blir stående).
    func byttOvelse(til navn: String, muskler: [String], utstyr: String?) {
        guard let for0 = aktiv, let gammel = for0.aktivOvelse else { return }
        bruk([CoachSvar.CoachEndring(type: "bytt", ovelse: gammel.navn, verdi: nil, ny: nyOvelse(navn, muskler: muskler, utstyr: utstyr),
                                     med: nil, hvorfor: "Byttet \(gammel.navn) med \(navn)")])
        visOktAngre("Byttet til \(navn)", for: for0) { self.aktiv = for0; self.lagreLokalt() }
    }

    func avslutt() {
        guard var o = aktiv else { return }
        forAvslutt = o
        glemOktAngre()
        o.slutt = Regn.slutt(o)
        o.ovelser.removeAll { $0.ferdigeSett.isEmpty }
        for i in o.ovelser.indices { o.ovelser[i].sett.removeAll { !$0.ferdig } }
        aktiv = o
        hvileSlutt = nil
        Coach.delt.stopp()
        LiveAktivitet.avslutt()
        lagreLokalt()
    }

    /// «Tilbake til økta» etter Ferdig: hele økta kommer tilbake, også planlagte øvelser og sett som ikke var gjort.
    func angreAvslutt() {
        if var o = forAvslutt, o.id == aktiv?.id {
            if let naa = aktiv {
                o.humor = naa.humor
                // Coachens oppsummering tas vare på, så neste Ferdig ikke kjøper en ny når ingenting er endret (fe-loft-5).
                // Endres økta etterpå, nullstilles den der settene endres.
                o.oppsummering = naa.oppsummering; o.neste = naa.neste
            }
            o.slutt = nil
            aktiv = o
        } else {
            endreAktiv { $0.slutt = nil }
        }
        forAvslutt = nil
        visFerdig = false
        lagreLokalt()
        Klokke.delt.startPaaKlokka()   // klokka stoppet pulsen ved Ferdig
        Coach.delt.start(lager: self, apning: nil)
    }

    /// Lagrer en ferdig økt (etter Ferdig-kortet).
    func lagreFerdig(folelse: String?, deles: Bool) {
        guard var o = aktiv else { return }
        // Uten ett eneste avhaket sett lagres ikke økta (den ville telt i historikk og score) – med angre (gk 21.12.2026).
        if o.ovelser.allSatisfy({ $0.ferdigeSett.isEmpty }) {
            let tilbake = forAvslutt ?? o
            aktiv = nil; visOkt = false; visFerdig = false; forAvslutt = nil
            lagreLokalt()
            visAngre("Økta hadde ingen avhakede sett og ble ikke lagret") {
                var t = tilbake; t.slutt = nil
                self.aktiv = t; self.visOkt = true; self.lagreLokalt()
            }
            return
        }
        forAvslutt = nil
        o.folelse = folelse
        o.delt = deles
        if o.slutt == nil { o.slutt = Date() }
        // Notatet som ble vist fra forrige gang, men ikke rørt, følger med økta – så det blir med i «Lagre som rutine»
        // og «Gjenta økta» (fe-loft-1)
        for i in o.ovelser.indices where o.ovelser[i].notat == nil { o.ovelser[i].notat = sisteNotat(o.ovelser[i].navn) }
        okter.removeAll { $0.id == o.id }
        okter.insert(o, at: 0)
        // På ventelista før opplastingen starter: lukkes appen før skyen har svart, sendes økta ved neste start –
        // ellers la neste henting skyens gamle utgave over den lokale (ny-loft-2). lastOpp tar den ut når skyen har svart.
        venter.okter.insert(o.id)
        // Uten nett på senteret sendes også delingen og avkryssingen i Gjøreliste senere (ko-loft-05)
        venter.gjoreliste.insert(o.id)
        if deles { venter.deling.insert(o.id) }
        aktiv = nil
        visOkt = false
        visFerdig = false
        lagreLokaltNaa()   // med en gang: økta flyttes fra «pågår» til øktene
        Task {
            await lastOpp(o)
            if deles { await self.del(o) }
            await kryssAvTrening(o)
        }
    }

    /// Gjøreliste: krysser av det åpne gjøremålet «Styrkeøkt med Løft» og legger inn det neste to dager senere.
    /// Gjøreliste lytter på tabellen i sanntid, så det vises med en gang der.
    func kryssAvTrening(_ o: Okt, stille: Bool = false) async {
        guard venter.gjoreliste.contains(o.id), kryssesAv.insert(o.id).inserted else { return }
        defer { kryssesAv.remove(o.id) }
        do {
            struct T: Decodable { var id: String }
            let d = try await API.rest("tasks?select=id&id=like.loft-okt-*&done=is.false&dropped=is.false&order=d.asc&limit=1")
            let iso = ISO8601DateFormatter().string(from: Date())
            let neste = Regn.nesteTrening(etter: o.slutt ?? o.start)
            let dag = DateFormatter()
            dag.locale = Locale(identifier: "en_US_POSIX")
            dag.dateFormat = "yyyy-MM-dd"
            let id = "loft-okt-" + dag.string(from: neste).replacingOccurrences(of: "-", with: "")
            // Er det åpne gjøremålet det som skal legges inn nå (to økter samme dag, eller et nytt forsøk), står det:
            // ble det krysset av, fantes id-en alt, og det kom ikke noe nytt.
            if let t = try API.dekoder.decode([T].self, from: d).first, t.id != id {
                try await API.rest("tasks?id=eq.\(t.id)", metode: "PATCH",
                                   body: ["done": true, "done_at": iso, "gjort_av": "loft"], prefer: "return=minimal")
            }
            let w = "HVA DU GJØR:\n• Åpne Løft og trykk Start\n• Krysses av av seg selv når du lagrer økta, og neste økt legges inn to dager etter"
            try await API.rest("tasks?on_conflict=id", metode: "POST",
                               body: ["id": id, "t": "Styrkeøkt med Løft", "w": w, "p": "hjem", "d": dag.string(from: neste)],
                               prefer: "resolution=ignore-duplicates,return=minimal")
            venter.gjoreliste.remove(o.id)
        } catch {
            if stille { Feillogg.logg("gjoreliste", error.localizedDescription) }
            else { visFeil(error, sted: "gjoreliste") { Task { await self.kryssAvTrening(o) } } }
        }
    }
    private var kryssesAv: Set<UUID> = []

    func forkastAktiv() {
        guard let o = aktiv else { return }
        aktiv = nil
        visOkt = false
        visFerdig = false
        hvileSlutt = nil
        Coach.delt.stopp()
        lagreLokalt()
        visAngre("Økta er forkastet") {
            guard self.aktiv == nil else { return }   // en ny økt er startet imens
            self.aktiv = o
            self.lagreLokalt()
            if o.slutt == nil {
                Klokke.delt.startPaaKlokka()
                Coach.delt.start(lager: self, apning: nil)
            }
        }
    }

    func slett(_ o: Okt) {
        // En retting som venter på å bli lastet opp (1,5 s etter siste endring), sendes ikke etter slettingen: da lå økta
        // i skyen igjen og kom tilbake i Fremgang ved neste henting (kontroll 26.12.2026, slett3-1). Angre laster opp selv.
        opplasting[o.id]?.cancel()
        opplasting[o.id] = nil
        okter.removeAll { $0.id == o.id }
        venter.okter.remove(o.id)
        venter.deling.remove(o.id)
        venter.gjoreliste.remove(o.id)
        venter.slettOkter.insert(o.id)
        lagreLokalt()
        let sletting = Task { await slettISkyen(o.id) }
        visAngre("«\(o.navn)» er slettet") {
            self.venter.slettOkter.remove(o.id)
            self.venter.okter.insert(o.id)
            if o.delt { self.venter.deling.insert(o.id) }
            self.okter.append(o)
            self.okter.sort { $0.start > $1.start }
            self.lagreLokalt()
            Task {
                // Slettingen kan fortsatt være på vei: vent til den er ferdig, så den ikke tar den nye raden
                await sletting.value
                self.venter.slettOkter.remove(o.id)
                self.venter.okter.insert(o.id)
                await self.lastOpp(o)
                if o.delt { await self.del(o) }
            }
        }
    }

    // MARK: Retting av ferdige økter (designgjennomgangen 20.12.2026)

    private var opplasting: [UUID: Task<Void, Never>] = [:]

    private func rettOkt(_ id: UUID, _ endre: (inout Okt) -> Void) {
        guard let i = okter.firstIndex(where: { $0.id == id }) else { return }
        endre(&okter[i])
        if okter[i].delt { venter.deling.insert(id) }   // vennene ser de rettede tallene
        venter.okter.insert(id)   // med en gang, ikke først når opplastingen feiler (ny-loft-2)
        lagreLokalt()
        let o = okter[i]
        // Lastes opp når han har sluttet å skrive et øyeblikk.
        opplasting[id]?.cancel()
        opplasting[id] = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            await lastOpp(o)
            if o.delt { await del(o, stille: true) }
        }
    }

    func rettSett(_ okt: UUID, _ ov: UUID, _ sett: UUID, kg: Double? = nil, reps: Int? = nil) {
        guard kg.map({ $0 >= 0 }) ?? true, reps.map({ $0 >= 1 }) ?? true, kg != nil || reps != nil else { return }
        rettOkt(okt) { o in
            guard let a = o.ovelser.firstIndex(where: { $0.id == ov }),
                  let b = o.ovelser[a].sett.firstIndex(where: { $0.id == sett }) else { return }
            if let kg { o.ovelser[a].sett[b].kg = kg }
            if let reps { o.ovelser[a].sett[b].reps = reps }
        }
    }

    func slettSett(_ okt: UUID, _ ov: UUID, _ sett: UUID) {
        guard let for0 = okter.first(where: { $0.id == okt }) else { return }
        rettOkt(okt) { o in
            guard let a = o.ovelser.firstIndex(where: { $0.id == ov }) else { return }
            o.ovelser[a].sett.removeAll { $0.id == sett }
        }
        visAngre("Settet er slettet") { self.rettOkt(okt) { $0 = for0 } }
    }

    /// Coachens oppsummering. Ligger her og ikke i skjermen: trykket han «Lagre økta» før svaret kom, ble kallet
    /// avbrutt og oppsummeringen borte (ko-loft-10). Nå legges den på den lagrede økta.
    @Published var oppsummeres: Set<UUID> = []
    func hentOppsummering(_ o: Okt) {
        guard !o.alleFerdigeSett.isEmpty, oppsummeres.insert(o.id).inserted else { return }
        Task {
            let s = await oppsummer(o)
            oppsummeres.remove(o.id)
            guard let s else { return }
            func legg(_ x: inout Okt) { x.oppsummering = s.tekst; x.neste = s.neste }
            if let naa = aktiv, naa.id == o.id {
                guard naa.slutt != nil else { return }                          // «Tilbake til økta» imens
                if naa.alleFerdigeSett == o.alleFerdigeSett { endreAktiv(legg) } else { hentOppsummering(naa) }
            } else if let l = okter.first(where: { $0.id == o.id }), l.oppsummering == nil { rettOkt(o.id, legg) }
        }
    }

    private func oppsummer(_ o: Okt) async -> Oppsummering? {
        let forrige = okter.first { $0.navn == o.navn && $0.id != o.id }
        do {
            return try await API.coach(["handling": "oppsummer", "okt": API.json(o),
                                        "forrige": forrige.map { API.json($0) } ?? (NSNull() as Any),
                                        "humorlogg": o.humor.compactMap(\.ord)], som: Oppsummering.self)
        } catch {
            Feillogg.logg("oppsummer", error.localizedDescription)
            return nil
        }
    }

    // MARK: Senteret

    func kjennIgjen(bilde: Data) async -> (Apparat?, String?) {
        do {
            let a = try await API.coach(["handling": "apparat", "bilde": bilde.base64EncodedString(), "senter": profil.senter,
                                         "utstyr": utstyr.map(\.navn)], som: Apparat.self)
            if a.gjenkjent { leggTil(a) }
            return (a, nil)
        } catch {
            visFeil(error, sted: "apparat") { Task { _ = await self.kjennIgjen(bilde: bilde) } }
            return (nil, error.localizedDescription)
        }
    }

    func leggTil(_ a: Apparat) {
        let u = Utstyr(senter: profil.senter, navn: a.navn, merke: a.merke, type: a.type, ovelser: a.ovelser, bruk: a.bruk)
        utstyr.insert(u, at: 0)
        venter.utstyr.insert(u.id)
        lagreLokalt()
        Task { await sendUtstyr(u) }
    }

    /// Lagrer et apparat (nytt eller endret) på telefonen og i databasen. Ingen ny app-versjon trengs for nytt utstyr.
    func lagre(_ u: Utstyr, ny: Bool) {
        var u = u
        u.navn = u.navn.trimmingCharacters(in: .whitespaces)
        u.ovelser = u.ovelser.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !u.navn.isEmpty else { return }
        if let i = utstyr.firstIndex(where: { $0.id == u.id }) { utstyr[i] = u } else { utstyr.insert(u, at: 0) }
        venter.utstyr.insert(u.id)
        lagreLokalt()
        // Sendes når han har sluttet å skrive et øyeblikk (gk 21.12.2026), og venter til neste henting uten nett.
        utstyrJobb[u.id]?.cancel()
        utstyrJobb[u.id] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled, let self, let naa = self.utstyr.first(where: { $0.id == u.id }) else { return }
            await self.sendUtstyr(naa)
        }
    }
    private var utstyrJobb: [UUID: Task<Void, Never>] = [:]

    func slett(_ u: Utstyr) {
        utstyr.removeAll { $0.id == u.id }
        venter.utstyr.remove(u.id)
        venter.slettUtstyr.insert(u.id)
        lagreLokalt()
        let sletting = Task {
            if (try? await API.rest("loft_tor_utstyr?id=eq.\(u.id.uuidString)", metode: "DELETE")) != nil { venter.slettUtstyr.remove(u.id) }
        }
        visAngre("«\(u.navn)» er fjernet") {
            self.venter.slettUtstyr.remove(u.id)
            self.utstyr.insert(u, at: 0)
            self.venter.utstyr.insert(u.id)
            self.lagreLokalt()
            Task { await sletting.value; await self.sendUtstyr(u) }
        }
    }

    // MARK: Venner

    func del(_ o: Okt, stille: Bool = false) async {
        guard venter.deling.contains(o.id) else { return }
        let s: [String: Any] = ["navn": o.navn, "minutter": o.minutter, "kg": o.volum, "sett": o.antallSett, "rekorder": o.rekorder]
        do {
            try await API.rest("trening_delte_okter?on_conflict=eier,app,kilde_id", metode: "POST",
                               body: ["app": "loft-tor", "kilde_id": o.id.uuidString, "sammendrag": s,
                                      "tid": ISO8601DateFormatter().string(from: o.start)],
                               prefer: "resolution=merge-duplicates,return=minimal")
            venter.deling.remove(o.id)
            await hentVenner()
        } catch {
            if stille { Feillogg.logg("del", error.localizedDescription) } else { visFeil(error, sted: "del") { Task { await self.del(o) } } }
        }
    }

    func hentVenner() async {
        do {
            let d = try await API.rest("trening_delte_okter?select=id,eier,app,tid,sammendrag&order=tid.desc&limit=60")
            delte = try API.dekoder.decode([DeltOkt].self, from: d)
            struct K: Decodable { var okt: UUID }
            if let meg = API.minId() {
                let k = try await API.rest("trening_kudos?select=okt&fra=eq.\(meg.uuidString)")
                mineKudos = Set(try API.dekoder.decode([K].self, from: k).map(\.okt))
            }
        } catch { Feillogg.logg("venner", error.localizedDescription) }
    }

    // MARK: Venneliste (Innstillinger → Venner)

    func hentDeling() async {
        do {
            let d = try await API.rest("trening_deling?select=id,deler,ser,status")
            deling = try API.dekoder.decode([Deling].self, from: d)
            struct N: Decodable { var id: UUID; var navn: String }
            let n = try await API.rest("trening_navn?select=id,navn")
            navn = Dictionary(try API.dekoder.decode([N].self, from: n).map { ($0.id, $0.navn) }, uniquingKeysWith: { a, _ in a })
        } catch { visFeil(error, sted: "deling") { Task { await self.hentDeling() } } }
    }

    private var navnJobb: Task<Void, Never>?
    func lagreNavn(_ nytt: String) {
        guard let meg = API.minId() else { return }
        let n = nytt.trimmingCharacters(in: .whitespaces)
        navn[meg] = n
        guard !n.isEmpty else { return }
        // Bare det siste navnet sendes, når han har sluttet å skrive (gk 21.12.2026).
        navnJobb?.cancel()
        navnJobb = Task {
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            do {
                try await API.rest("trening_navn?on_conflict=id", metode: "POST",
                                   body: ["id": meg.uuidString, "navn": n, "oppdatert": ISO8601DateFormatter().string(from: Date())],
                                   prefer: "resolution=merge-duplicates,return=minimal")
            } catch { visFeil(error, sted: "navn") { self.lagreNavn(n) } }
        }
    }

    /// Legg til venn med vennekoden deres: du deler øktene dine med dem, og ber om å få se deres.
    func leggTilVenn(kode: String) async {
        guard let meg = API.minId() else { return }
        guard let venn = UUID(uuidString: kode.trimmingCharacters(in: .whitespacesAndNewlines)), venn != meg else {
            feil = Feilbanner(tjeneste: "Vennekoden", kode: 400, tekst: "Koden ser ikke riktig ut. Be vennen sende den på nytt.", prov: nil)
            return
        }
        do {
            try await API.rest("trening_deling?on_conflict=deler,ser", metode: "POST",
                               body: ["deler": meg.uuidString, "ser": venn.uuidString, "status": "godtatt"],
                               prefer: "resolution=merge-duplicates,return=minimal")
            if !deling.contains(where: { $0.deler == venn && $0.ser == meg }) {
                try await API.rest("trening_deling", metode: "POST",
                                   body: ["deler": venn.uuidString, "ser": meg.uuidString, "status": "forespurt"], prefer: "return=minimal")
            }
            await hentDeling()
            await hentVenner()
        } catch { visFeil(error, sted: "legg-til-venn") { Task { await self.leggTilVenn(kode: kode) } } }
    }

    /// Godta at en venn ser øktene dine.
    func godta(_ d: Deling) {
        if let i = deling.firstIndex(of: d) { deling[i].status = "godtatt" }
        Task {
            do {
                try await API.rest("trening_deling?id=eq.\(d.id.uuidString)", metode: "PATCH", body: ["status": "godtatt"], prefer: "return=minimal")
            } catch { visFeil(error, sted: "godta-venn") { self.godta(d) }; await hentDeling() }
        }
    }

    /// Fjern en venn: de ser ikke lenger øktene dine, og du slutter å se deres. Angre legger radene inn igjen.
    func fjernVenn(_ venn: UUID) {
        guard let meg = API.minId() else { return }
        let gamle = deling.filter { ($0.deler == meg && $0.ser == venn) || ($0.ser == meg && $0.deler == venn) }
        deling.removeAll { gamle.contains($0) }
        delte.removeAll { $0.eier == venn }
        Task {
            do {
                try await API.rest("trening_deling?deler=eq.\(meg.uuidString)&ser=eq.\(venn.uuidString)", metode: "DELETE")
                try await API.rest("trening_deling?ser=eq.\(meg.uuidString)&deler=eq.\(venn.uuidString)", metode: "DELETE")
            } catch { visFeil(error, sted: "fjern-venn") { self.fjernVenn(venn) } }
        }
        visAngre("\(navn[venn] ?? "Vennen") er fjernet") {
            Task {
                for d in gamle where d.deler == meg {
                    try? await API.rest("trening_deling", metode: "POST",
                                        body: ["id": d.id.uuidString, "deler": d.deler.uuidString, "ser": d.ser.uuidString, "status": d.status],
                                        prefer: "return=minimal")
                }
                for d in gamle where d.ser == meg {
                    try? await API.rest("trening_deling", metode: "POST",
                                        body: ["deler": d.deler.uuidString, "ser": d.ser.uuidString, "status": "forespurt"], prefer: "return=minimal")
                }
                await self.hentDeling()
                await self.hentVenner()
            }
        }
    }

    func kudos(_ o: DeltOkt) {
        if mineKudos.contains(o.id) {
            mineKudos.remove(o.id)
            Task { try? await API.rest("trening_kudos?okt=eq.\(o.id.uuidString)&fra=eq.\(API.minId()?.uuidString ?? "")", metode: "DELETE") }
        } else {
            mineKudos.insert(o.id)
            Task {
                do { try await API.rest("trening_kudos", metode: "POST", body: ["okt": o.id.uuidString], prefer: "return=minimal") }
                catch { mineKudos.remove(o.id); visFeil(error, sted: "kudos") { self.kudos(o) } }
            }
        }
    }
}
