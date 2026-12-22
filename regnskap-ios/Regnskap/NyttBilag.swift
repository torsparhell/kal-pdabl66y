import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import Felles

// Skisse 6 (Tor 12.12.2026): «Nytt bilag» nederst i søylen i Innboks. Ta bilde, velg fra Bilder eller velg en fil.
// Fila lastes opp til Fiken-innboksen med den samme edge-handlingen som resten av appen bruker (`last_opp`),
// og så åpnes den vanlige kjøpssiden (BokforView) for bilaget. Ingenting føres her.
// Flere filer om gangen, valg B (Tor 21.12.2026): velg flere filer eller bilder (Mac: slipp flere). Etter opplastingen
// kjører maskinsjekken (regnskap_koble) med en gang og henter Fiken-innboksen (regnskap_nye_bilag_sjekk); Haiku leser filene og live foreslår kobling. Én fil åpner
// kjøpssiden som før; flere gir en boble med hva sjekken fant, og bilagene står i Innboks med merkene sine.

/// Lag-ny-knappen i Innboks, med alt den trenger (kamera, bildevelger, filvelger og opplastingen)
@MainActor
struct NyttBilagKnapp: ViewModifier {
    @EnvironmentObject var store: Store
    @State private var visKamera = false
    @State private var visBilder = false
    @State private var visFiler = false
    @State private var bildeValg: [PhotosPickerItem] = []
    @State private var lasterOpp = false
    /// Bilaget som nettopp ble lastet opp – åpner kjøpssiden
    @State private var nytt: Bilag?
    /// Tidsavbrudd under opplasting: det er uvisst om fila kom fram. Banner øverst – aldri «er lastet opp» (feiljakt 2026-12-22-fe-regnskap-02)
    @State private var uvisst: String?

    private static let dato: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "d.M.yyyy"
        return f
    }()

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .soyleBunn) {
                    Menu {
                        #if os(iOS)
                        Button { taBilde() } label: { Label("Ta bilde", systemImage: "camera") }
                        #endif
                        Button { visBilder = true } label: { Label("Velg fra Bilder", systemImage: "photo.on.rectangle") }
                        Button { visFiler = true } label: { Label("Velg filer", systemImage: "folder") }
                    } label: {
                        if lasterOpp { ProgressView() } else { Label("Nytt bilag", systemImage: "camera") }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(lasterOpp)
                    .accessibilityLabel(lasterOpp ? "Laster opp bilaget" : "Nytt bilag")
                }
            }
            .photosPicker(isPresented: $visBilder, selection: $bildeValg, maxSelectionCount: 20, matching: .images)
            .onChange(of: bildeValg) { _, valg in
                guard !valg.isEmpty else { return }
                bildeValg = []
                Task { await lastOpp(valg.map { v -> () async throws -> KvitteringFil in { try await KvitteringFil.bilde(v) } }) }
            }
            .fileImporter(isPresented: $visFiler, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { resultat in
                switch resultat {
                case .success(let urler): Task { await lastOpp(urler.map { u -> () async throws -> KvitteringFil in { try await KvitteringFil.fil(u) } }) }
                case .failure(let error): store.feil = norskFeil(error)
                }
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $visKamera) {
                KameraVelger { bilde in
                    visKamera = false
                    if let bilde { Task { await lastOpp([{ () async throws -> KvitteringFil in try await KvitteringFil.jpeg(bilde) }]) } }
                }
                .ignoresSafeArea()
            }
            #else
            // Mac: slipp PDF-er og bilder hvor som helst i Innboks (flere om gangen)
            .dropDestination(for: URL.self) { filer, _ in
                guard !filer.isEmpty else { return false }
                Task { await lastOpp(filer.map { u -> () async throws -> KvitteringFil in { try await KvitteringFil.fil(u) } }) }
                return true
            }
            #endif
            // Samme kjøpsside som når Tor trykker på et bilag i lista
            .navigationDestination(item: $nytt) { b in BokforView(kilde: Kilde.fiken(b)) }
            .feilBanner($uvisst, sted: "nytt-bilag", provIgjen: { Task { await VentendeBilag.delt.provAlle(store: store, sifra: true) } })
    }

    #if os(iOS)
    private func taBilde() {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            visKamera = true
        } else {
            store.feil = "Kameraet er ikke tilgjengelig på denne enheten."
        }
    }

    #endif

    // MARK: Fila
    // Bilde → JPEG og filvalg står ett sted: KvitteringFil i KvitteringEttersendes.swift (gjennomgang 21.12.2026,
    // gk-regnskap-1-18 – før fantes samme kode i begge filene)

    // MARK: Opplasting

    /// Laster opp til Fiken-innboksen, kjører maskinsjekken og henter Fiken-innboksen, så Haiku leser filene. Én fil: kjøpssiden åpnes som før.
    /// Flere: boblen sier hva sjekken fant.
    /// Hver fil skrives til enheten FØR opplastingen (VentendeBilag) og slettes først når Fiken har tatt imot den – et bilde
    /// tatt uten dekning, eller mens appen legges bort, går aldri tapt (feiljakt 2026-12-22-fl-regnskap-01).
    private func lastOpp(_ hentere: [() async throws -> KvitteringFil]) async {
        guard !lasterOpp, !hentere.isEmpty else { return }
        lasterOpp = true
        defer { lasterOpp = false }
        #if os(iOS)
        // Noen sekunder til å gjøre opplastingen ferdig når Tor legger bort telefonen
        let bakgrunn = UIApplication.shared.beginBackgroundTask(withName: "nytt-bilag")
        defer { UIApplication.shared.endBackgroundTask(bakgrunn) }
        #endif
        let ko = VentendeBilag.delt
        // Logisk navn (Tor 11.12.2026). Flere samme dag får et nummer; Haiku-lesingen (innboks-skann) gir dem navn etter innholdet etterpå.
        let stamme = "Kvittering \(Self.dato.string(from: Date()))"
        let fra = Set(store.data.innboks.map(\.document_id))
        var lastet = 0
        var uvisse: [Int] = []
        var lagret = 0
        var feil: [String] = []
        var mine: [String] = []
        for (n, hent) in hentere.enumerated() {
            let navnStamme = hentere.count == 1 ? stamme : "\(stamme) \(n + 1)"
            var radId: String?
            do {
                let f = try await hent()
                guard f.data.count <= 15_000_000 else { throw API.Feil(errorDescription: "Fila er for stor (over 15 MB).") }
                let navn = "\(navnStamme).\(f.endelse)"
                // Til disk først. Går det ikke (full disk), lastes den opp likevel som før.
                radId = ko.leggTil(f, navn: navn, fra: fra)
                if let radId { mine.append(radId); ko.starter(radId) }
                _ = try await API.funksjon("last_opp", ["navn": navn, "base64": await f.base64(), "type": f.type])
                if let radId { ko.fjern(radId) }
                lastet += 1
            } catch {
                if let radId, VentendeBilag.ikkeSendt(error) {
                    // Uten nett: fila ble ikke sendt. Den står i køen og lastes opp når nettet er tilbake.
                    ko.ferdig(radId, uvisst: false, feil: nil)
                    lagret += 1
                } else if FikenWeb.uklart(error) || (error as? URLError)?.code == .timedOut {
                    // Tidsavbrudd: Fiken kan ha tatt imot fila likevel (feiljakt 13.12.2026). Kopien beholdes til det er avklart.
                    if let radId { ko.ferdig(radId, uvisst: true, feil: nil) }
                    uvisse.append(n + 1)
                } else {
                    // Avvist: kopien beholdes med grunnen, så Tor kan prøve igjen eller slette den selv
                    if let radId { ko.ferdig(radId, uvisst: false, feil: norskFeil(error)) }
                    feil.append("fil \(n + 1): \(norskFeil(error))")
                }
            }
        }
        if lagret > 0 {
            store.melding = lagret == 1 ? "Uten nett. Bilaget er lagret her og lastes opp når nettet er tilbake."
                                        : "Uten nett. \(lagret) bilag er lagret her og lastes opp når nettet er tilbake."
        }
        guard lastet > 0 || !uvisse.isEmpty else {
            if !feil.isEmpty {
                store.feil = "Fikk ikke lastet opp \(hentere.count == 1 ? "bilaget" : "bilagene"): \(feil.joined(separator: "; "))"
            }
            return
        }
        if lastet == 0 { store.melding = hentere.count == 1 ? "Ser etter bilaget i Fiken-innboksen." : "Ser etter bilagene i Fiken-innboksen." }
        else { store.melding = hentere.count == 1 ? "Lastet opp til Fiken-innboksen. Henter bilaget." : "Laster opp \(hentere.count) bilag. Henter dem." }
        let ventet = lastet + uvisse.count
        await store.oppdaterFraFiken()
        var nye = finnAlle(stamme, ikke: fra)
        if nye.count < ventet {
            // Fiken kan bruke noen sekunder på å vise et nytt bilag: ett forsøk til
            await store.oppdaterFraFiken()
            nye = finnAlle(stamme, ikke: fra)
        }
        // Maskinsjekken med en gang, så leser Haiku og live foreslår (alternativ e, 21.12.2026). Feiler den, går sjekkene som vanlig hver time.
        var kiStartet = false
        do {
            let d = try await API.rpc("regnskap_nye_bilag_sjekk")
            kiStartet = ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["ki"] as? String == "startet"
            await store.last()
            nye = finnAlle(stamme, ikke: fra)
        } catch {
            API.loggFeil("Sjekken etter opplasting feilet: \(norskFeil(error))", sted: "nytt-bilag")
        }
        // De uvisse som likevel kom fram, er trygt i Fiken: kopien slettes. Resten blir stående i køen.
        await ko.ryddFunnet(mine, innboks: store.data.innboks)
        let gjenstar = ko.alle.contains { mine.contains($0.id) && $0.uvisst }
        if !feil.isEmpty { store.feil = "Ikke lastet opp: \(feil.joined(separator: "; ")). Kopien ligger øverst i Innboks." }
        // Uvisst etter tidsavbrudd: si det som er sant. «Prøv igjen» ser etter i Fiken-innboksen og laster opp kopien hvis den mangler.
        if !uvisse.isEmpty && (gjenstar || nye.count < ventet) {
            let hva = hentere.count == 1 ? "bilaget" : "fil " + uvisse.map(String.init).joined(separator: ", ")
            uvisst = "Usikkert om \(hva) kom fram til Fiken (tidsavbrudd). Kopien ligger øverst i Innboks."
        }
        if hentere.count == 1 {
            if let ny = nye.first { nytt = ny }
            else if lastet > 0 { store.melding = "Bilaget er lastet opp til Fiken-innboksen. Dra ned i Innboks for å hente det." }
            else { store.melding = nil }
            return
        }
        guard lastet > 0 else { store.melding = nil; return }
        // Flere: kort boble med hva sjekken fant (skissen 21.12.2026)
        let koblet = nye.filter { $0.bank_linje != nil }.count
        let utlegg = nye.filter { $0.bank_linje == nil && $0.uten_betaling != nil }.count
        let resten = nye.count - koblet - utlegg
        var deler: [String] = []
        if koblet > 0 { deler.append("\(koblet) koblet til banklinjer") }
        if utlegg > 0 { deler.append("\(utlegg) utlegg") }
        if resten > 0 { deler.append("\(resten) trenger deg") }
        let ki = kiStartet ? "Leser dem nå." : ""
        store.melding = "\(lastet) bilag lastet opp\n" + (deler.isEmpty ? ki : deler.joined(separator: " · ") + (ki.isEmpty ? "" : "\n" + ki))
    }

    /// De nye bilagene i innboksen: de som ikke var der før opplastingen, med navnet vi ga dem (nyeste først)
    private func finnAlle(_ stamme: String, ikke fra: Set<Int>) -> [Bilag] {
        store.data.innboks
            .filter { b in
                !fra.contains(b.document_id) && ((b.navn ?? "").hasPrefix(stamme) || (b.filnavn ?? "").hasPrefix(stamme))
            }
            .sorted { $0.document_id > $1.document_id }
    }
}

// MARK: - Bilag som ikke er lastet opp ennå

/// Bilag som er tatt eller valgt, men ikke bekreftet mottatt i Fiken (feiljakt 2026-12-22-fl-regnskap-01, Tors regel: det
/// han lager skal aldri kunne gå tapt). Fila og en liten beskrivelse ligger i appens mappe «ventende-bilag» til Fiken har
/// svart OK. Køen prøver igjen ved oppstart og når appen kommer fram, og radene står øverst i Innboks til de er oppe.
/// Fører ingenting – laster bare opp til Fiken-innboksen, som «Nytt bilag» ellers gjør.
@MainActor
final class VentendeBilag: ObservableObject {
    static let delt = VentendeBilag()

    struct Rad: Codable, Identifiable, Hashable {
        let id: String
        var navn: String
        var type: String
        var endelse: String
        var laget: Date
        /// Bilagene som lå i Fiken-innboksen da fila ble laget – et bilag med samme navn som IKKE står her, er denne fila
        var fra: [Int]
        /// Opplastingen ble startet uten svar (tidsavbrudd, eller appen ble lukket underveis): se i Fiken før den sendes igjen
        var uvisst: Bool
        /// Fiken avviste fila – grunnen vises på raden
        var feil: String?
    }

    @Published private(set) var alle: [Rad] = []
    /// Radene som lastes opp akkurat nå
    @Published private(set) var laster: Set<String> = []
    /// Slettet med Angre-boblen oppe: skjult til fristen er ute
    @Published private var skjulte: Set<String> = []
    private var jobber = false

    /// Radene Innboks viser, eldste først
    var rader: [Rad] { alle.filter { !skjulte.contains($0.id) } }

    private static var mappe: URL {
        let m = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ventende-bilag", isDirectory: true)
        try? FileManager.default.createDirectory(at: m, withIntermediateDirectories: true)
        return m
    }
    private static func filUrl(_ r: Rad) -> URL { mappe.appendingPathComponent("\(r.id).\(r.endelse)") }
    private static func infoUrl(_ id: String) -> URL { mappe.appendingPathComponent("\(id).json") }

    private init() {
        let filer = (try? FileManager.default.contentsOfDirectory(at: Self.mappe, includingPropertiesForKeys: nil)) ?? []
        let dekoder = JSONDecoder()
        var lest: [Rad] = []
        for f in filer where f.pathExtension == "json" {
            guard let d = try? Data(contentsOf: f), let r = try? dekoder.decode(Rad.self, from: d),
                  FileManager.default.fileExists(atPath: Self.filUrl(r).path) else { continue }
            lest.append(r)
        }
        alle = lest.sorted { $0.laget < $1.laget }
    }

    /// Uten nett ble ingenting sendt: fila kan trygt lastes opp på nytt uten å se etter den i Fiken først
    nonisolated static func ikkeSendt(_ e: Error) -> Bool {
        guard let u = e as? URLError else { return false }
        let koder: [URLError.Code] = [.notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
                                      .dataNotAllowed, .internationalRoamingOff]
        return koder.contains(u.code)
    }

    /// Skriver fila til enheten. Svarer med radens id, eller nil når den ikke lot seg lagre.
    func leggTil(_ f: KvitteringFil, navn: String, fra: Set<Int>) -> String? {
        let r = Rad(id: UUID().uuidString, navn: navn, type: f.type, endelse: f.endelse, laget: Date(), fra: Array(fra), uvisst: false, feil: nil)
        do {
            try f.data.write(to: Self.filUrl(r), options: [.atomic])
            try JSONEncoder().encode(r).write(to: Self.infoUrl(r.id), options: [.atomic])
        } catch {
            try? FileManager.default.removeItem(at: Self.filUrl(r))
            API.loggFeil("Fikk ikke lagret bilaget på enheten før opplasting: \(norskFeil(error))", sted: "nytt-bilag")
            return nil
        }
        alle.append(r)
        return r.id
    }

    private func skriv(_ r: Rad) {
        try? JSONEncoder().encode(r).write(to: Self.infoUrl(r.id), options: [.atomic])
    }

    /// Opplastingen starter: merkes uvisst på disk FØR kallet, så en app som lukkes midt i ikke sender fila blindt en gang til
    func starter(_ id: String) {
        laster.insert(id)
        guard let i = alle.firstIndex(where: { $0.id == id }) else { return }
        alle[i].uvisst = true
        alle[i].feil = nil
        skriv(alle[i])
    }

    /// Opplastingen endte uten at Fiken bekreftet: raden blir stående
    func ferdig(_ id: String, uvisst: Bool, feil: String?) {
        laster.remove(id)
        guard let i = alle.firstIndex(where: { $0.id == id }) else { return }
        alle[i].uvisst = uvisst
        alle[i].feil = feil
        skriv(alle[i])
    }

    /// Fiken har tatt imot fila (eller Tor har slettet kopien): fila og beskrivelsen fjernes
    func fjern(_ id: String) {
        laster.remove(id)
        skjulte.remove(id)
        guard let i = alle.firstIndex(where: { $0.id == id }) else { return }
        try? FileManager.default.removeItem(at: Self.filUrl(alle[i]))
        try? FileManager.default.removeItem(at: Self.infoUrl(id))
        alle.remove(at: i)
    }

    fileprivate func angreSlett(_ id: String) { skjulte.remove(id) }

    /// Bilagene i Fiken-innboksen som KAN være fila: samme navn som vi ga den, og ikke der da fila ble laget.
    private func mulige(_ r: Rad, i innboks: [Bilag]) -> [Bilag] {
        let stamme = String(r.navn.dropLast(r.endelse.count + 1))
        let kjente = Set(r.fra)
        return innboks.filter { b in
            guard !kjente.contains(b.document_id) else { return false }
            return b.filnavn == r.navn || b.filnavn == stamme || b.navn == r.navn || b.navn == stamme
        }
    }

    /// Uvisse rader som likevel kom fram, er trygt i Fiken: kopien slettes – men bare når innholdet i Fiken er byte for byte
    /// likt kopien. Navnet er bare datoen («Kvittering 22.12.2026.jpg»), så to bilder tatt samme dag heter det samme: kom det
    /// ene fram, ble før kopien av begge slettet, og den andre kvitteringen var borte (feiljakt 2026-12-22-ko-regnskap-4).
    /// Svarer med radene som ikke lot seg sjekke (Fiken svarte ikke) – de skal verken slettes eller sendes på nytt nå.
    @discardableResult
    func ryddFunnet(_ ider: [String], innboks: [Bilag]) async -> Set<String> {
        var usjekket: Set<String> = []
        for r in alle where ider.contains(r.id) && r.uvisst && !laster.contains(r.id) {
            let like = mulige(r, i: innboks)
            guard !like.isEmpty else { continue }
            let url = Self.filUrl(r)
            guard let min = await Task.detached(operation: { try? Data(contentsOf: url) }).value else { continue }
            for b in like {
                guard let fil = try? await API.fil(bilag: b.document_id) else { usjekket.insert(r.id); continue }
                guard fil.0 == min else { continue }
                usjekket.remove(r.id)
                // Kan ha blitt startet på nytt eller slettet mens vi hentet fila
                if !laster.contains(r.id) { fjern(r.id) }
                break
            }
        }
        return usjekket
    }

    /// Slett kopien (Tor trykket Slett på raden). Angre i boblen; fila fjernes først når fristen er ute.
    func slett(_ r: Rad, store: Store) {
        skjulte.insert(r.id)
        let id = r.id
        store.vis(Store.Angre(tekst: "Slettet «\(r.navn)»", handling: { await VentendeBilag.delt.angreSlett(id) },
                              utfor: { await VentendeBilag.delt.fjern(id) }))
    }

    private func aktuelle(_ bare: String?) -> [Rad] {
        alle.filter { !laster.contains($0.id) && !skjulte.contains($0.id) && (bare == nil || $0.id == bare) }
    }

    /// Laster opp alt som venter. Uvisse rader: ser først i Fiken-innboksen, og laster bare opp det som mangler.
    /// sifra: Tor trykket selv (Prøv igjen) – da sier boblen også fra når ingenting kunne lastes opp.
    func provAlle(store: Store, sifra: Bool = false, bare: String? = nil) async {
        guard !jobber, store.innlogget, !aktuelle(bare).isEmpty else { return }
        jobber = true
        defer { jobber = false }
        #if os(iOS)
        let bakgrunn = UIApplication.shared.beginBackgroundTask(withName: "ventende-bilag")
        defer { UIApplication.shared.endBackgroundTask(bakgrunn) }
        #endif
        var usjekket: Set<String> = []
        if aktuelle(bare).contains(where: { $0.uvisst }) {
            await store.oppdaterFraFiken()
            usjekket = await ryddFunnet(aktuelle(bare).map(\.id), innboks: store.data.innboks)
        }
        var oppe = 0
        var utenNett = false
        for r in aktuelle(bare) where !usjekket.contains(r.id) {
            guard let data = try? Data(contentsOf: Self.filUrl(r)) else { continue }
            starter(r.id)
            do {
                _ = try await API.funksjon("last_opp", ["navn": r.navn, "base64": data.base64EncodedString(), "type": r.type])
                fjern(r.id)
                oppe += 1
            } catch {
                if Self.ikkeSendt(error) {
                    // Var det uvisst fra før, er det fortsatt det: neste gang må det ses etter i Fiken før den sendes igjen
                    ferdig(r.id, uvisst: r.uvisst, feil: nil)
                    utenNett = true
                    break
                } else if FikenWeb.uklart(error) || (error as? URLError)?.code == .timedOut {
                    ferdig(r.id, uvisst: true, feil: nil)
                } else {
                    ferdig(r.id, uvisst: false, feil: norskFeil(error))
                }
            }
        }
        if oppe > 0 {
            store.melding = oppe == 1 ? "Bilaget som ventet er lastet opp til Fiken-innboksen." : "\(oppe) bilag som ventet er lastet opp til Fiken-innboksen."
            await store.oppdaterFraFiken()
            _ = try? await API.rpc("regnskap_nye_bilag_sjekk")
        } else if sifra {
            if utenNett { store.melding = "Fortsatt uten nett. Bilaget ligger trygt her." }
            else if aktuelle(bare).isEmpty { store.melding = "Bilaget lå alt i Fiken-innboksen." }
        }
    }
}

/// Raden øverst i Innboks for et bilag som ikke er oppe i Fiken ennå
struct VentendeBilagRad: View {
    let rad: VentendeBilag.Rad
    @EnvironmentObject var store: Store
    @ObservedObject private var ko = VentendeBilag.delt

    private var status: String {
        if ko.laster.contains(rad.id) { return "Laster opp" }
        if let f = rad.feil { return f }
        return rad.uvisst ? "Usikkert om det kom fram til Fiken" : "Venter på nett"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "icloud.slash").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rad.navn).fixedSize(horizontal: false, vertical: true)
                    Text(status).font(.footnote).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                Button { Task { await ko.provAlle(store: store, sifra: true, bare: rad.id) } } label: {
                    KnappEtikett(tekst: "Prøv igjen", symbol: "arrow.clockwise", hoyde: 30)
                }
                .buttonStyle(.bordered)
                Button { ko.slett(rad, store: store) } label: {
                    KnappEtikett(tekst: "Slett", symbol: "trash", hoyde: 30)
                }
                .buttonStyle(.bordered)
            }
            .disabled(ko.laster.contains(rad.id))
        }
        .padding(.vertical, 2)
    }
}

#if os(iOS)
/// Systemets kamera (SwiftUI har ikke noe eget). Gir bildet, eller nil når Tor avbryter.
struct KameraVelger: UIViewControllerRepresentable {
    let ferdig: (UIImage?) -> Void

    func makeCoordinator() -> Mottaker { Mottaker(ferdig: ferdig) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let k = UIImagePickerController()
        k.sourceType = .camera
        k.delegate = context.coordinator
        return k
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Mottaker: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let ferdig: (UIImage?) -> Void
        init(ferdig: @escaping (UIImage?) -> Void) { self.ferdig = ferdig }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            ferdig(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            ferdig(nil)
        }
    }
}
#endif
