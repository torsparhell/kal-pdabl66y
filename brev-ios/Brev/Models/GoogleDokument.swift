import Foundation
import SwiftUI
import PDFKit
import Felles

/// Google-dokumenter (Dokumenter, Regneark, Presentasjoner og filer i Disk) vises som PDF rett i Brev,
/// i stedet for i Googles egen app (Tor 7.12.2026). Dokumentet hentes som kontoen e-posten kom til.
/// Protokoller, sakslister og innkallinger kan sendes videre til Møter med «Åpne i Møter».
/// Brev trenger lesetilgang til Google Disk (`drive.readonly`); kontoer som er logget inn før dette,
/// får knappen «Gi tillatelse» første gang.
enum GoogleDokument {
    enum Feil: LocalizedError, Equatable {
        case tillatelse, ikkeFunnet, ikkeSlåttPå, ikkeInnlogget, server(Int, String)
        var errorDescription: String? {
            switch self {
            case .tillatelse:
                return "Brev må få lov til å lese Google Disk for denne kontoen. Trykk «Gi tillatelse»."
            case .ikkeFunnet:
                return "Kontoen har ikke tilgang til dokumentet, eller det er slettet. Prøv å åpne det i nettleseren."
            case .ikkeSlåttPå:
                return "Google Disk er ikke slått på for Brev. «Google Drive API» må slås på i Google Cloud-prosjektet brev-516113."
            case .ikkeInnlogget:
                return "Brev er ikke logget inn i Gjøreliste-kontoen, så dokumentet kan ikke legges i Møter."
            case .server(let k, _):
                // Serverens tekst står i app_feil, ikke i meldingen (gk-brev-3-08)
                return k == 0 ? "Fikk ikke hentet dokumentet fra Google Disk." : "Google Disk svarte med feil \(k). Prøv igjen om litt."
            }
        }
    }

    /// Et hentet dokument, lagret som PDF (eller originalfila) i tmp
    struct Hentet: Equatable {
        let fil: URL
        let navn: String
        /// Ser ut som en protokoll, saksliste eller innkalling – da vises «Åpne i Møter»
        var erMotepapir: Bool {
            let n = navn.lowercased()
            return ["protokoll", "saksliste", "innkalling", "styremøte", "forretningsutvalg", "referat", "sakspapir"]
                .contains { n.contains($0) }
        }
    }

    /// Lenka som ble trykket, og kontoen dokumentet skal hentes som
    struct Foresporsel: Identifiable, Hashable {
        let url: URL
        let konto: Account
        var id: String { url.absoluteString + konto.id.uuidString }
    }

    // MARK: Gjenkjenning

    /// ID-en til dokumentet i lenka, eller nil hvis det ikke er et Google-dokument
    static func id(_ url: URL) -> String? {
        guard let host = url.host?.lowercased(),
              host == "docs.google.com" || host == "drive.google.com" else { return nil }
        let deler = url.pathComponents
        // /document/d/<id>/edit, /spreadsheets/d/<id>, /presentation/d/<id>, /file/d/<id>/view, /document/u/1/d/<id>
        if let i = deler.firstIndex(of: "d"), i + 1 < deler.count {
            let id = deler[i + 1]
            if id.count > 15, gyldigId(id) { return id }
        }
        // drive.google.com/open?id=<id>, /uc?id=<id>
        if let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
            .first(where: { $0.name == "id" })?.value, id.count > 15, gyldigId(id) { return id }
        return nil
    }

    /// ID-en settes inn i adresser og filstier, så bare tegnene Google bruker slipper gjennom – en laget lenke i en
    /// e-post skal ikke kunne endre adressen appen kaller (gjennomgang 12.12.2026)
    private static func gyldigId(_ id: String) -> Bool {
        id.count <= 200 && id.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_") }
    }

    static func erDokument(_ url: URL) -> Bool { id(url) != nil }

    /// Kontoen dokumentet hentes som: Gmail-kontoen e-posten kom til, ellers første Gmail-konto
    static func konto(for item: Account?, blant alle: [Account]) -> Account? {
        if let item, item.kind == .gmail { return item }
        return alle.first { $0.kind == .gmail && !$0.isPaused }
    }

    // MARK: Henting

    private struct Metadata: Decodable { let name: String?; let mimeType: String? }

    static func hent(_ url: URL, konto: Account) async throws -> Hentet {
        guard let id = id(url) else { throw Feil.ikkeFunnet }
        let token: String
        do { token = try await GoogleAuth.shared.accessToken(for: konto.id) } catch { throw Feil.tillatelse }

        let meta: Metadata = try JSONDecoder().decode(Metadata.self, from: try await kall(
            "https://www.googleapis.com/drive/v3/files/\(id)?fields=name,mimeType&supportsAllDrives=true", token: token))
        let mime = meta.mimeType ?? ""
        let navn = (meta.name?.isEmpty == false ? meta.name! : "Dokument")

        let data: Data
        let ending: String
        if mime.hasPrefix("application/vnd.google-apps.") {
            // Googles egne formater eksporteres som PDF
            data = try await kall("https://www.googleapis.com/drive/v3/files/\(id)/export?mimeType=application/pdf", token: token)
            ending = "pdf"
        } else {
            data = try await kall("https://www.googleapis.com/drive/v3/files/\(id)?alt=media&supportsAllDrives=true", token: token)
            ending = (navn as NSString).pathExtension.isEmpty ? "pdf" : (navn as NSString).pathExtension
        }
        let trygt = navn.replacingOccurrences(of: "[/\\\\:]", with: "-", options: .regularExpression)
        let mappe = FileManager.default.temporaryDirectory.appendingPathComponent("google-\(id)", isDirectory: true)
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        let filnavn = (trygt as NSString).pathExtension.lowercased() == ending.lowercased() ? trygt : trygt + "." + ending
        let fil = mappe.appendingPathComponent(filnavn)
        try data.write(to: fil, options: .atomic)
        return Hentet(fil: fil, navn: navn)
    }

    private static func kall(_ adresse: String, token: String) async throws -> Data {
        var r = URLRequest(url: URL(string: adresse)!)
        r.timeoutInterval = 60
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: r)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard !(200..<300).contains(status) else { return data }
        let tekst = String(data: data, encoding: .utf8) ?? ""
        if tekst.contains("accessNotConfigured") || tekst.contains("SERVICE_DISABLED") { throw Feil.ikkeSlåttPå }
        if status == 401 || (status == 403 && (tekst.contains("insufficient") || tekst.contains("SCOPE"))) { throw Feil.tillatelse }
        if status == 404 || status == 403 { throw Feil.ikkeFunnet }
        Feillogg.logg("google-disk", "HTTP \(status)", detaljer: ["svar": String(tekst.prefix(400))])
        throw Feil.server(status, tekst)
    }

    /// Logger inn kontoen på nytt, så Google spør om lesetilgang til Disk
    static func giTillatelse(_ konto: Account) async throws {
        let r = try await GoogleAuth.signIn(hint: konto.email)
        Keychain.setPassword(r.refreshToken, for: konto.id)
        await GoogleAuth.shared.remember(r, for: konto.id)
    }

    // MARK: Møter

    private struct DokRad: Decodable { let id: String }
    private struct MoteRad: Decodable { let id: String }

    /// Lenka som åpner dokumentet i Møter. Har innboks-kjøringen allerede lest protokollen inn i et møte
    /// (mote_moter.kilde eller mote_dokumenter.kilde har dokument-ID-en), åpnes det møtet rett, uten ny
    /// opplasting og uten KI-kostnad (Tor 7.12.2026). Ellers lastes PDF-en opp som i «Del → Møter».
    static func moterLenke(_ hentet: Hentet, kilde: URL) async throws -> URL {
        if let docId = id(kilde), let tilgang = await GjorelisteInnlogging.tilgang() {
            func finn<T: Decodable>(_ sti: String) async -> [T] {
                var r = URLRequest(url: URL(string: Secrets.supabaseURL + sti)!)
                r.timeoutInterval = 20
                r.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
                r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
                guard let (data, svar) = try? await URLSession.shared.data(for: r),
                      (svar as? HTTPURLResponse)?.statusCode == 200 else { return [] }
                return (try? JSONDecoder().decode([T].self, from: data)) ?? []
            }
            let mønster = "kilde=ilike.*\(docId)*"
            if let m: MoteRad = (await finn("/rest/v1/mote_moter?select=id&\(mønster)&order=start.desc&limit=1")).first {
                return URL(string: "moter://mote/\(m.id)")!
            }
            if let d: DokRad = (await finn("/rest/v1/mote_dokumenter?select=id&\(mønster)&limit=1")).first {
                return moterLenke(dokument: d.id)
            }
        }
        return moterLenke(dokument: try await leggIMoter(hentet, kilde: kilde))
    }

    /// Legger dokumentet i Møter (samme vei som «Del → Møter»: lagres, og Claude finner møtet og sakene)
    /// og gir tilbake dokument-ID-en. Ligger dokumentet der fra før, brukes det som finnes.
    static func leggIMoter(_ hentet: Hentet, kilde: URL) async throws -> String {
        guard let tilgang = await GjorelisteInnlogging.tilgang() else { throw Feil.ikkeInnlogget }
        let base = Secrets.supabaseURL
        func forespørsel(_ sti: String, metode: String = "GET", type: String = "application/json") -> URLRequest {
            var r = URLRequest(url: URL(string: base + sti)!)
            r.httpMethod = metode
            r.timeoutInterval = 120
            r.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
            r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
            r.setValue(type, forHTTPHeaderField: "Content-Type")
            return r
        }
        func sjekk(_ svar: (Data, URLResponse)) throws -> Data {
            let status = (svar.1 as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else {
                let tekst = String(data: svar.0, encoding: .utf8) ?? ""
                Feillogg.logg("google-disk", "HTTP \(status)", detaljer: ["svar": String(tekst.prefix(400))])
                throw Feil.server(status, tekst)
            }
            return svar.0
        }

        // Finnes fra før?
        let kildeKodet = kilde.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let funnet = try sjekk(try await URLSession.shared.data(for: forespørsel("/rest/v1/mote_dokumenter?select=id&kilde=eq.\(kildeKodet)&limit=1")))
        if let rad = try? JSONDecoder().decode([DokRad].self, from: funnet).first { return rad.id }

        let data = try Data(contentsOf: hentet.fil)
        let filnavn = hentet.fil.lastPathComponent
        let mime = hentet.fil.pathExtension.lowercased() == "pdf" ? "application/pdf" : "application/octet-stream"
        let trygt = filnavn.replacingOccurrences(of: "[^A-Za-z0-9._ -]", with: "_", options: .regularExpression)
        let sti = "\(Calendar.current.component(.year, from: .now))/\(UUID().uuidString.lowercased())/\(trygt)"
        var opplasting = forespørsel("/storage/v1/object/mote/" + (sti.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? sti),
                                     metode: "POST", type: mime)
        opplasting.httpBody = data
        _ = try sjekk(try await URLSession.shared.data(for: opplasting))

        let id = UUID().uuidString.lowercased()
        let iso = ISO8601DateFormatter().string(from: .now)
        let rad: [String: Any] = ["id": id, "filnavn": filnavn, "mime": mime, "sti": sti, "storrelse": data.count,
                                  "rolle": "innkalling", "status": "ny", "mottatt": iso, "kilde": kilde.absoluteString]
        var inn = forespørsel("/rest/v1/mote_dokumenter", metode: "POST")
        inn.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        inn.httpBody = try JSONSerialization.data(withJSONObject: rad)
        _ = try sjekk(try await URLSession.shared.data(for: inn))

        // Claude leser dokumentet og finner møtet med en gang, som når du deler en fil til Møter
        var tolk = forespørsel("/functions/v1/mote/tolk", metode: "POST")
        tolk.httpBody = try JSONSerialization.data(withJSONObject: ["dokument_id": id, "api": true])
        _ = try? await URLSession.shared.data(for: tolk)
        return id
    }

    /// Lenka som åpner dokumentet i Møter-appen
    static func moterLenke(dokument id: String) -> URL { URL(string: "moter://dokument/\(id)")! }
}

// MARK: - Visning

/// Arket som viser dokumentet: henter det, viser PDF-en, og har Del, Møter (egen knapp) og Åpne i nettleseren (i ⋯).
struct GoogleDokumentVisning: View {
    let foresporsel: GoogleDokument.Foresporsel
    /// Åpner lenka i nettleseren i Brev (Safari-arket på iPhone, nettleservinduet på Mac)
    let apneINettleser: (URL) -> Void
    @Environment(\.dismiss) private var lukk
    @Environment(\.openURL) private var openURL
    @State private var hentet: GoogleDokument.Hentet?
    @State private var feil: GoogleDokument.Feil?
    @State private var annenFeil: String?
    /// Det som feilet, til «Prøv igjen» i feilbanneret
    @State private var provIgjen: (() async -> Void)?
    @State private var legger = false

    var body: some View {
        NavigationStack {
            innhold
                .navigationTitle(hentet?.navn ?? "Google-dokument")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Ferdig") { lukk() } }
                    if let hentet {
                        ToolbarItem(placement: .primaryAction) {
                            ShareLink(item: hentet.fil) { Label("Del", systemImage: "square.and.arrow.up") }
                        }
                    }
                    // «Åpne i Møter» som egen knapp ved ⋯, ikke inne i menyen (Tor 12.12.2026, designvalg fra feiljakten)
                    if let hentet, hentet.erMotepapir {
                        ToolbarItem(placement: .primaryAction) {
                            Button { Task { await leggIMoter(hentet) } } label: {
                                if legger {
                                    ProgressView()
                                } else {
                                    Label("Møter", systemImage: "person.3")
                                }
                            }
                            .disabled(legger)
                            .accessibilityLabel("Åpne i Møter")
                            .help("Åpne i Møter")
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button { apne() } label: { Label("Åpne i nettleseren", systemImage: "safari") }
                        } label: {
                            Label("Flere valg", systemImage: "ellipsis.circle")
                        }
                    }
                }
        }
        // Feilbanner øverst med feilkode, Prøv igjen og ×, lagret i app_feil – ikke en kapsel nederst (gk-brev-3-08)
        .overlay(alignment: .top) {
            if let annenFeil {
                Feilbanner(tjeneste: "Google Disk", kode: "DISK", melding: annenFeil,
                           handling: {
                               self.annenFeil = nil
                               if let p = provIgjen { Task { await p() } }
                           },
                           lukk: { self.annenFeil = nil })
            }
        }
        .onChange(of: annenFeil) { _, f in if let f { Feillogg.logg("google-dokument", f) } }
        .task(id: foresporsel) { await hent() }
        #if os(macOS)
        .frame(minWidth: 720, minHeight: 640)
        #endif
    }

    @ViewBuilder private var innhold: some View {
        if let hentet, hentet.fil.pathExtension.lowercased() != "pdf" {
            ContentUnavailableView {
                Label(hentet.navn, systemImage: "doc")
            } description: {
                Text("Fila er ikke en PDF og kan ikke vises her. Bruk Del for å åpne den i en annen app.")
            } actions: {
                ShareLink(item: hentet.fil) { Label("Del", systemImage: "square.and.arrow.up") }
                    .buttonStyle(.borderedProminent)
            }
        } else if let hentet {
            PDFVisning(fil: hentet.fil)
                .ignoresSafeArea(edges: .bottom)

        } else if let feil {
            ContentUnavailableView {
                Label("Kunne ikke vise dokumentet", systemImage: "doc.questionmark")
            } description: {
                Text(feil.errorDescription ?? "")
            } actions: {
                if feil == .tillatelse {
                    Button("Gi tillatelse") {
                        Task {
                            do {
                                try await GoogleDokument.giTillatelse(foresporsel.konto)
                                self.feil = nil
                                await hent()
                            } catch GoogleAuthError.cancelled {
                            } catch { provIgjen = nil; annenFeil = MailStore.describe(error) }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button("Åpne i nettleseren") { apne() }
            }
        } else {
            ProgressView("Henter dokumentet")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func hent() async {
        do {
            hentet = try await GoogleDokument.hent(foresporsel.url, konto: foresporsel.konto)
        } catch let f as GoogleDokument.Feil {
            feil = f
        } catch where KalenderFeil.avbrutt(error) {   // Tor gikk videre: ikke en feil
        } catch {
            Feillogg.logg("google-dokument", MailStore.describe(error))
            feil = .server(0, MailStore.describe(error))
        }
    }

    private func apne() {
        lukk()
        let url = Nettleser.forKonto(foresporsel.url, konto: foresporsel.konto)
        DispatchQueue.main.async { apneINettleser(url) }
    }

    private func leggIMoter(_ hentet: GoogleDokument.Hentet) async {
        legger = true
        defer { legger = false }
        do {
            openURL(try await GoogleDokument.moterLenke(hentet, kilde: foresporsel.url))
        } catch {
            provIgjen = { await leggIMoter(hentet) }
            annenFeil = MailStore.describe(error)
        }
    }
}

/// PDFKit-visningen (samme som i Bøker og Filer): rull, zoom og søk
#if os(iOS)
private struct PDFVisning: UIViewRepresentable {
    let fil: URL
    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.document = PDFDocument(url: fil)
        return v
    }
    func updateUIView(_ v: PDFView, context: Context) {
        if v.document?.documentURL != fil { v.document = PDFDocument(url: fil) }
    }
}
#else
private struct PDFVisning: NSViewRepresentable {
    let fil: URL
    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.document = PDFDocument(url: fil)
        return v
    }
    func updateNSView(_ v: PDFView, context: Context) {
        if v.document?.documentURL != fil { v.document = PDFDocument(url: fil) }
    }
}
#endif
