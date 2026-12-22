import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import SwiftMail
import Felles

// «Kvittering ettersendes» (Tor 15.12.2026, skisse A godkjent, plan i ctx plan-kvittering-ettersendes).
// Sender Tor en faktura med en linje uten kvittering, lager serveren (edge regnskap-faktura «send») en sak per linje
// i regnskap_kvittering_sak. Saken har to steg:
//   1. Finn kvitteringen – legg ved bilde/PDF, den festes til kjøpet i Fiken (edge regnskap «vedlegg_kjop»)
//   2. Send kvitteringen til forbundet – utkast fra kasserer-kontoen med kvitteringen som vedlegg, Send-knapp
// Begge oppdages også automatisk (regnskap_kvittering_sak_sjekk: vedlegg på kjøpet i Fiken, e-post i Sendt hos
// kasserer). Når begge er gjort, lukkes saken og flisen forsvinner. Oransje, aldri rødt.

struct KvitteringSak: Decodable, Identifiable, Hashable {
    let id: Int
    let opprettet: String?
    let faktura_id: Int
    let fakturanr: String?
    let kunde: String?
    let kunde_epost: String?
    let metode: String?
    let fakturert_dato: String?
    let kjop_id: Int?
    let kjop_dato: String?
    let leverandor: String?
    let linjetekst: String
    let belop: Double?
    let kvittering_festet_tid: String?
    let epost_sendt_tid: String?
    let epost_til: String?

    var festet: Bool { kvittering_festet_tid != nil }
    var sendt: Bool { epost_sendt_tid != nil }

    /// Leverandør og beløp, som i skissen («Hotell Bristol · 1 234 kr»)
    var tittel: String {
        let hvem = (leverandor?.isEmpty == false) ? leverandor! : (linjetekst.isEmpty ? "Kjøp" : linjetekst)
        return belop.map { "\(hvem) · \(kr($0))" } ?? hvem
    }

    /// «Lunsj pensjonskurs 12.11 · fakturert NLF som EHF 15.12»
    var undertittel: String {
        var deler: [String] = []
        if !linjetekst.isEmpty, linjetekst != leverandor { deler.append(linjetekst) }
        var f = "fakturert"
        if let k = kunde, !k.isEmpty { f += " \(k)" }
        f += metode == "ehf" ? " som EHF" : metode == "email" ? " på e-post" : ""
        if let d = KvitteringSak.kortDato(fakturert_dato) { f += " \(d)" }
        deler.append(f)
        return deler.joined(separator: " · ")
    }

    var fakturaTekst: String { (fakturanr?.isEmpty == false) ? "faktura \(fakturanr!)" : "fakturaen" }

    static func kortDato(_ iso: String?) -> String? {
        guard let d = Tolker.dato(iso) else { return nil }
        let c = Calendar.current.dateComponents([.day, .month], from: d)
        return "\(c.day ?? 0).\(c.month ?? 0)"
    }
}

/// De åpne sakene. Hentes ved oppstart, når appen kommer fram og etter at en faktura er sendt.
@MainActor
final class KvitteringSaker: ObservableObject {
    static let delt = KvitteringSaker()
    @Published private(set) var saker: [KvitteringSak] = []

    func last() async {
        guard let d = try? await API.rpc("regnskap_kvittering_saker"),
              let s = try? JSONDecoder().decode([KvitteringSak].self, from: d) else { return }
        saker = s
    }

    /// Saker der e-posten til forbundet gjenstår (trenger Google-innloggingen med e-posttilgang)
    var venterPaaEpost: [KvitteringSak] { saker.filter { !$0.sendt } }

    func sett(_ sak: KvitteringSak, steg: String, til: String? = nil) async throws {
        var body: [String: Any] = ["p_id": sak.id, "p_steg": steg]
        if let til { body["p_til"] = til }
        _ = try await API.rpc("regnskap_kvittering_sak_sett", body)
        await last()
    }

    func sak(_ id: Int) -> KvitteringSak? { saker.first { $0.id == id } }
}

// MARK: Flisen på forsiden

/// Flisen «Kvittering ettersendes · N» blant flisene i Superføring (oransje, ikke rød). Åpner den eldste saken.
struct KvitteringFlis: View {
    @ObservedObject var saker = KvitteringSaker.delt
    @ObservedObject var disk = GoogleDisk.delt

    var body: some View {
        let s = saker.saker
        FlisRamme(symbol: "doc.badge.clock", farge: .orange, tittel: "Kvittering ettersendes",
                  antall: s.count, fylt: false, hint: "Åpner den eldste saken") {
            if !saker.venterPaaEpost.isEmpty && !disk.klarTilEpost {
                Text("Logg inn med Google for å sende e-posten").foregroundStyle(.orange)
            } else if let f = s.first {
                Text(s.count == 1 ? f.tittel : "\(f.tittel) først").foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: Saken

struct KvitteringSakView: View {
    let sakId: Int
    @EnvironmentObject var store: Store
    @ObservedObject private var saker = KvitteringSaker.delt
    @ObservedObject private var disk = GoogleDisk.delt
    @Environment(\.dismiss) private var systemLukk
    @Environment(\.lukkSide) private var lukkSide
    private func lukk() { if let lukkSide { lukkSide() } else { systemLukk() } }

    @State private var visBilder = false
    @State private var visFiler = false
    @State private var visKamera = false
    @State private var bildeValg: PhotosPickerItem?
    @State private var lasterOpp = false
    @State private var visUtkast = false
    @State private var feil: String?
    /// Siste kjente utgave, så siden ikke blir tom i øyeblikket saken lukkes
    @State private var sist: KvitteringSak?

    private var sak: KvitteringSak? { saker.sak(sakId) ?? sist }

    var body: some View {
        List {
            if let sak {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(sak.tittel).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        Text(sak.undertittel).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 2)
                }

                Section {
                    if sak.festet {
                        ferdigRad("Kvitteringen er funnet og festet til kjøpet")
                    } else if sak.kjop_id == nil {
                        Text("Fant ikke kjøpet bak linja. Fest kvitteringen på kjøpet i Fiken – saken ser det av seg selv.")
                            .foregroundStyle(.secondary)
                    } else {
                        leggVedMeny
                    }
                } header: {
                    Text("1 · Finn kvitteringen")
                } footer: {
                    if !sak.festet, sak.kjop_id != nil {
                        Text("Festes til kjøpet\(sak.kjop_dato.flatMap { KvitteringSak.kortDato($0) }.map { " \($0)" } ?? "") i Fiken. Ligger den i Fiken-innboksen, fester «Fest på ført kjøp» den også.")
                    }
                }

                Section {
                    if sak.sendt {
                        ferdigRad(sak.epost_til.map { "Sendt til \($0)" } ?? "Kvitteringen er sendt til forbundet")
                    } else if !sak.festet {
                        Text("Klar når kvitteringen er festet.").foregroundStyle(.secondary)
                    } else {
                        if !disk.klarTilEpost {
                            Button {
                                Task { do { try await disk.loggInn() } catch { feil = norskFeil(error) } }
                            } label: {
                                Label("Logg inn med Google (kasserer)", systemImage: "person.crop.circle.badge.checkmark")
                            }
                        }
                        Button { visUtkast = true } label: {
                            Label("Se utkastet", systemImage: "envelope")
                        }
                        .disabled(!disk.klarTilEpost)
                    }
                } header: {
                    Text("2 · Send kvitteringen til forbundet")
                } footer: {
                    if !sak.sendt, sak.festet, !disk.klarTilEpost {
                        Text("Appen sender fra kasserer-kontoen. Logg inn én gang til, så får den lov til å sende e-post.")
                    }
                }

            } else {
                ContentUnavailableView("Ferdig", systemImage: "checkmark.circle",
                                       description: Text("Kvitteringen er festet og sendt."))
                    .listRowBackground(Color.clear)
            }
        }
        .listeGruppert()
        // Feilen som banner øverst (gjennomgang 21.12.2026). Prøv igjen henter saken på nytt – laster ikke opp fila igjen.
        .feilBanner($feil, sted: "kvittering ettersendes") { Task { await saker.last() } }
        .navigationTitle("Kvittering ettersendes")
        .tittelInline()
        .onAppear { if let s = saker.sak(sakId) { sist = s } }
        .onChange(of: saker.saker) { _, _ in if let s = saker.sak(sakId) { sist = s } }
        .oppdaterbar { await saker.last() }
        .sheet(isPresented: $visUtkast) {
            if let sak {
                NavigationStack { KvitteringEpostView(sak: sak) { sendtTil in
                    visUtkast = false
                    store.melding = "Kvitteringen er sendt til \(sendtTil)"
                    // Begge stegene gjort: saken er lukket, tilbake til forsiden
                    if sak.festet { lukk() }
                } }
                .arkStorrelse()
            }
        }
        .photosPicker(isPresented: $visBilder, selection: $bildeValg, matching: .images)
        .onChange(of: bildeValg) { _, valg in
            guard let valg else { return }
            bildeValg = nil
            Task { await lastOpp { try await KvitteringFil.bilde(valg) } }
        }
        .fileImporter(isPresented: $visFiler, allowedContentTypes: [.pdf, .image]) { resultat in
            switch resultat {
            case .success(let url): Task { await lastOpp { try await KvitteringFil.fil(url) } }
            case .failure(let error): feil = norskFeil(error)
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $visKamera) {
            KameraVelger { bilde in
                visKamera = false
                if let bilde { Task { await lastOpp { try await KvitteringFil.jpeg(bilde) } } }
            }
            .ignoresSafeArea()
        }
        #else
        .dropDestination(for: URL.self) { filer, _ in
            guard let url = filer.first, sak?.festet == false, sak?.kjop_id != nil else { return false }
            Task { await lastOpp { try await KvitteringFil.fil(url) } }
            return true
        }
        #endif
    }

    private func ferdigRad(_ tekst: String) -> some View {
        Label {
            Text(tekst).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        }
    }

    @ViewBuilder private var leggVedMeny: some View {
        Menu {
            #if os(iOS)
            Button { visKamera = true } label: { Label("Ta bilde", systemImage: "camera") }
            #endif
            Button { visBilder = true } label: { Label("Velg fra Bilder", systemImage: "photo.on.rectangle") }
            Button { visFiler = true } label: { Label("Velg fil", systemImage: "folder") }
        } label: {
            HStack {
                Label("Legg ved bilde eller PDF", systemImage: "paperclip")
                Spacer()
                if lasterOpp { ProgressView() }
            }
        }
        .disabled(lasterOpp)
    }

    /// Fester fila til kjøpet i Fiken og merker steget som gjort
    private func lastOpp(_ hent: () async throws -> KvitteringFil) async {
        guard let sak, let kjop = sak.kjop_id, !lasterOpp else { return }
        lasterOpp = true
        defer { lasterOpp = false }
        feil = nil
        do {
            let f = try await hent()
            guard f.data.count <= 15_000_000 else { throw API.Feil(errorDescription: "Fila er for stor (over 15 MB).") }
            let navn = KvitteringFil.logiskNavn(sak, endelse: f.endelse)
            _ = try await API.funksjon("vedlegg_kjop", ["kjop_id": kjop, "base64": await f.base64(),
                                                        "navn": navn.fikenTrygg, "type": f.type])
            // Fila er festet: feiler bare merkingen, skal et nytt forsøk ikke laste opp fila en gang til (feiljakt 2026-12-16).
            // Ikke stille (gjennomgang 21.12.2026): lagres i app_feil. Saken ser vedlegget på kjøpet selv ved neste sjekk.
            do { try await saker.sett(sak, steg: "festet") }
            catch { API.loggFeil("Kvittering ettersendes: festet til kjøp \(kjop), men Supabase merket ikke saken: \(norskFeil(error))", sted: "kvittering ettersendes") }
            store.melding = "Kvitteringen er festet til kjøpet i Fiken"
        } catch {
            feil = FikenWeb.uklart(error)
                ? "Fiken svarte ikke i tide, så kvitteringen kan være festet likevel (\(norskFeil(error))). Sjekk kjøpet i Fiken før du prøver igjen."
                : norskFeil(error)
        }
    }
}

/// Fila Tor legger ved: bilde blir JPEG, PDF går som den er (Fiken godtar PDF, PNG, JPG og GIF).
/// Brukes også av «Nytt bilag» i Innboks (NyttBilag.swift) – én kopi av filvalget (gjennomgang 21.12.2026).
struct KvitteringFil {
    let data: Data
    let type: String
    let endelse: String

    // Kodingen til JPEG og base64 går utenfor hovedtråden (ytelse 2026-12-22-yt-regnskap-24: et kamerabilde låste skjermen
    // i 0,2–0,5 s). Den som kaller, venter på svaret og viser hjulet som før.
    static func jpeg(_ bilde: PlattformBilde) async throws -> KvitteringFil {
        try await Task.detached(priority: .userInitiated) { try lagJpeg(bilde) }.value
    }

    private static func lagJpeg(_ bilde: PlattformBilde) throws -> KvitteringFil {
        guard let data = bilde.jpegData(compressionQuality: 0.85) else { throw API.Feil(errorDescription: "Fikk ikke lagret bildet") }
        return KvitteringFil(data: data, type: "image/jpeg", endelse: "jpg")
    }

    func base64() async -> String {
        let d = data
        return await Task.detached(priority: .userInitiated) { d.base64EncodedString() }.value
    }

    static func bilde(_ valg: PhotosPickerItem) async throws -> KvitteringFil {
        guard let data = try await valg.loadTransferable(type: Data.self) else { throw API.Feil(errorDescription: "Fikk ikke tak i bildet") }
        let jpeg = await Task.detached(priority: .userInitiated) {
            PlattformBilde(data: data)?.jpegData(compressionQuality: 0.85) ?? data
        }.value
        return KvitteringFil(data: jpeg, type: "image/jpeg", endelse: "jpg")
    }

    static func fil(_ url: URL) async throws -> KvitteringFil {
        try await Task.detached(priority: .userInitiated) { try lesFil(url) }.value
    }

    private static func lesFil(_ url: URL) throws -> KvitteringFil {
        let apnet = url.startAccessingSecurityScopedResource()
        defer { if apnet { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        if url.pathExtension.lowercased() == "pdf" || data.starts(with: [0x25, 0x50, 0x44, 0x46]) {
            return KvitteringFil(data: data, type: "application/pdf", endelse: "pdf")
        }
        guard let bilde = PlattformBilde(data: data) else { throw API.Feil(errorDescription: "Velg en PDF eller et bilde.") }
        return try lagJpeg(bilde)
    }

    /// Logisk navn (Tor 11.12.2026): «Kvittering Hotell Bristol Lunsj pensjonskurs 12.11.pdf»
    static func logiskNavn(_ sak: KvitteringSak, endelse: String) -> String {
        var deler = ["Kvittering"]
        if let l = sak.leverandor, !l.isEmpty { deler.append(l) }
        if !sak.linjetekst.isEmpty, sak.linjetekst != sak.leverandor { deler.append(sak.linjetekst) }
        if deler.count == 1, let d = KvitteringSak.kortDato(sak.kjop_dato) { deler.append(d) }
        let navn = deler.joined(separator: " ")
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: ".")
        return "\(navn).\(endelse)"
    }
}

// MARK: Utkastet

/// E-posten til forbundet: fra kasserer-kontoen, til fakturaadressen i Fiken, kvitteringen som vedlegg. Send i søylen.
struct KvitteringEpostView: View {
    let sak: KvitteringSak
    let sendt: (String) -> Void
    @ObservedObject private var disk = GoogleDisk.delt
    @Environment(\.dismiss) private var lukk

    @State private var til = ""
    @State private var emne = ""
    @State private var tekst = ""
    @State private var filer: [Vedlegg] = []
    @State private var henter = true
    @State private var sender = false
    @State private var feil: String?
    @State private var startet = false

    struct Vedlegg: Identifiable, Hashable {
        let url: String
        let navn: String
        var id: String { url }
    }

    private var kanSende: Bool {
        !sender && !henter && !filer.isEmpty && disk.klarTilEpost
            && til.contains("@") && !emne.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Fra", value: disk.epost ?? "Ikke logget inn")
                TextField("Til", text: $til)
                    .tastatur(.epost)
                TextField("Emne", text: $emne, axis: .vertical)
            }
            Section {
                TextEditor(text: $tekst)
                    .frame(minHeight: 140)
            }
            Section {
                if henter {
                    HStack { ProgressView(); Text("Henter kvitteringen fra kjøpet").foregroundStyle(.secondary) }
                } else if filer.isEmpty {
                    Text("Fant ingen kvittering på kjøpet i Fiken ennå. Prøv igjen om litt – Fiken kan bruke noen minutter.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(filer) { f in
                        NavigationLink {
                            FilVisning(navn: f.navn, fikenUrl: f.url)
                        } label: {
                            Label(f.navn, systemImage: f.navn.lowercased().hasSuffix(".pdf") ? "doc.richtext" : "photo")
                        }
                    }
                }
            } header: {
                Text("Vedlegg")
            }
        }
        // Feilen som banner øverst (gjennomgang 21.12.2026). Prøv igjen henter vedlegget på nytt – sender aldri e-posten igjen.
        .feilBanner($feil, sted: "kvittering-epost") { Task { await hentFiler() } }
        .navigationTitle("Kvittering til forbundet")
        .tittelInline()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Avbryt", systemImage: "xmark") { lukk() }
            }
            ToolbarItem(placement: .soyleTopp) {
                Button { Task { await send() } } label: {
                    if sender { ProgressView() } else { Label("Send", systemImage: "paperplane.fill") }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!kanSende)
            }
        }
        .task {
            guard !startet else { return }
            startet = true
            fyllUt()
            await hentFiler()
        }
    }

    private func fyllUt() {
        til = sak.kunde_epost ?? ""
        let hva = sak.linjetekst.isEmpty ? (sak.leverandor ?? "kjøpet") : sak.linjetekst
        emne = "Kvittering \(hva) – \(sak.fakturaTekst)"
        let dato = KvitteringSak.kortDato(sak.fakturert_dato).map { " \($0)" } ?? ""
        tekst = """
        Hei!

        Vedlagt er kvitteringen for «\(hva)»\(sak.belop.map { " (\(kr($0)))" } ?? "") på \(sak.fakturaTekst), som ble sendt\(dato) uten kvittering.

        Hilsen
        Tor Sparhell
        Kasserer, Lokomotivpersonalets Forening Oslo
        """
    }

    private func hentFiler() async {
        guard let kjop = sak.kjop_id else { henter = false; return }
        henter = true
        defer { henter = false }
        do {
            let svar = try await API.faktura("kvittering_filer", ["kjop_id": kjop])
            let alle = svar["vedlegg"].a.compactMap { v -> Vedlegg? in
                guard let url = v["url"].s else { return nil }
                return Vedlegg(url: url, navn: v["pent_navn"].s ?? v["navn"].s ?? "Kvittering")
            }
            // Ett vedlegg: gi det det logiske navnet. Flere: behold navnene fra Fiken (KI-sjekkens pene navn først).
            if alle.count == 1, let f = alle.first {
                let endelse = (f.navn as NSString).pathExtension.isEmpty ? "pdf" : (f.navn as NSString).pathExtension.lowercased()
                filer = [Vedlegg(url: f.url, navn: KvitteringFil.logiskNavn(sak, endelse: endelse))]
            } else {
                filer = alle
            }
        } catch where erAvbrutt(error) {   // Tor gikk videre: ingen feil
        } catch {
            feil = "Fiken-vedleggene ble ikke hentet: \(norskFeil(error))"
        }
    }

    private func send() async {
        guard kanSende else { return }
        sender = true
        defer { sender = false }
        feil = nil
        let mottaker = til.trimmingCharacters(in: .whitespaces)
        // Satt når selve sendingen er startet: feiler den da med tidsavbrudd, kan e-posten være sendt likevel
        var iSending = false
        do {
            let avsender = try disk.epostsender()
            var vedlegg: [Attachment] = []
            for f in filer {
                let (data, type) = try await API.fikenFil(url: f.url)
                let mime = type.isEmpty ? (f.navn.lowercased().hasSuffix(".pdf") ? "application/pdf" : "image/jpeg") : type
                vedlegg.append(Attachment(filename: f.navn, mimeType: mime, data: data))
            }
            let email = Email(
                sender: EmailAddress(name: "Lokomotivpersonalets Forening Oslo", address: disk.epost ?? ""),
                recipients: [EmailAddress(name: nil, address: mottaker)],
                subject: emne.trimmingCharacters(in: .whitespacesAndNewlines),
                textBody: tekst,
                attachments: vedlegg
            )
            // Kan være sendt fra den andre enheten mens utkastet sto åpent her (feiljakt 2026-12-22-ko-regnskap-45)
            await KvitteringSaker.delt.last()
            guard let fersk = KvitteringSaker.delt.sak(sak.id), !fersk.sendt else {
                feil = "Kvitteringen er alt sendt til forbundet. Ingenting ble sendt nå."
                return
            }
            iSending = true
            try await avsender.send(email)
            // E-posten ER sendt. Feiler bare merkingen, må det ikke se ut som om den ikke gikk – da sendte Tor den to
            // ganger (gjennomgang 21.12.2026, gk-regnskap-1-10). Saken finner e-posten i Sendt selv; feilen lagres.
            do { try await KvitteringSaker.delt.sett(sak, steg: "sendt", til: mottaker) }
            catch { API.loggFeil("Kvittering ettersendes: e-posten til \(mottaker) er sendt, men Supabase merket ikke saken: \(norskFeil(error))", sted: "kvittering-epost") }
            sendt(mottaker)
        } catch {
            // Tidsavbrudd under selve sendingen: kan være sendt (samme sjekk som vedlegg-steget over). Feilen lagres via banneret.
            feil = iSending && FikenWeb.uklart(error)
                ? "Gmail svarte ikke i tide, så e-posten kan være sendt likevel (\(norskFeil(error))). Se i Sendt i kasserer-kontoen før du sender igjen."
                : iSending ? "Gmail: e-posten ble ikke sendt (\(norskFeil(error)))." : "E-posten ble ikke sendt: \(norskFeil(error))"
        }
    }
}
