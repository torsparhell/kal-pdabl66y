import SwiftUI
import SwiftMail
#if os(macOS)
import QuickLook
#endif
import Felles

/// Linja øverst i en samtale med flere e-poster: «4 vedlegg · 3 i Møter». Trykk folder ut alle vedleggene i
/// samtalen som bobler (filnavn, hvem og når, og om det ligger i møtet), så du slipper å lete fra e-post til
/// e-post (Tor 9.12.2026: valgt skisse – topplinja fra den kompakte, boblene fra A). Felles for iPhone og Mac.
/// Trykk på en boble åpner vedlegget, og du kan bla gjennom alle. Hold inne: «Vis e-posten det kom med».
struct SamtaleVedlegg: View {
    /// E-postene i samtalen, eldste først
    let samtale: [MailItem]
    /// Rull til (og åpne) e-posten et vedlegg kom med
    var visEpost: ((MailItem) -> Void)? = nil

    @EnvironmentObject var mail: MailStore
    @Environment(\.openURL) private var openURL
    @State private var åpen = false
    @State private var filer: [Fil] = []
    @State private var status = MoterVedlegg.Status()
    @State private var legger: Set<String> = []
    /// Vedlegg lagt i møtet herfra: fil-ID → dokument-ID i Møter (til Angre)
    @State private var lagtInn: [String: String] = [:]
    /// Vedlegg som nettopp ble lagt inn og kan angres (i 6 sekunder)
    @State private var kanAngres: Set<String> = []
    @State private var visning: URL?
    @State private var alleURL: [URL] = []
    /// Feilen vises i feilbanneret over vedleggene, ikke som popup (designgjennomgang 20.12.2026)
    @State private var feil: VedleggFeil?

    struct VedleggFeil {
        let tekst: String
        let kode: String
        let provIgjen: () async -> Void
    }

    private static func kode(_ error: Error) -> String {
        if let f = error as? MoterVedlegg.Feil {
            switch f {
            case .ikkeInnlogget: return "INNLOGGING"
            case .server(let k, _): return "HTTP \(k)"
            }
        }
        if let u = error as? URLError { return "URL \(u.code.rawValue)" }
        return "\(type(of: error)) \((error as NSError).code)"
    }

    struct Fil: Identifiable {
        let id: String
        let navn: String
        let item: MailItem
        let part: MessagePart
    }

    /// Antallet vises med en gang, ut fra strukturen serveren oppga (før e-postene er hentet)
    private var antall: Int { max(filer.count, MailItem.vedleggNavn(i: samtale).count) }

    private func iMøtet(_ fil: Fil) -> Bool {
        lagtInn[fil.id] != nil || status.filer[fil.navn.lowercased()] != nil
    }

    var body: some View {
        if antall > 0 {
            VStack(alignment: .leading, spacing: 8) {
                if let f = feil {
                    Feilbanner(tjeneste: "Møter", kode: f.kode, melding: f.tekst,
                               handling: { feil = nil; Task { await f.provIgjen() } },
                               lukk: { withAnimation { feil = nil } })
                        .padding(.horizontal, -12)
                }
                Button {
                    withAnimation(.snappy) { åpen.toggle() }
                } label: {
                    topplinje
                }
                .buttonStyle(.plain)
                .accessibilityHint(åpen ? "Folder sammen vedleggene" : "Viser alle vedleggene i samtalen")

                if åpen {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 8) {
                            ForEach(filer) { fil in boble(fil) }
                            if let møte = status.møte {
                                møteBoble(møte)
                            }
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .task(id: samtale.map(\.id)) { await hent() }
            #if os(iOS)
            .vedleggsvisning($visning, alle: alleURL)
            #else
            .quickLookPreview($visning, in: alleURL)
            #endif
            .animation(.snappy, value: feil?.tekst)
        }
    }

    // MARK: Visning

    private var topplinje: some View {
        let iMøter = filer.filter(iMøtet).count
        return HStack(spacing: 6) {
            Image(systemName: "paperclip")
            Text(antall == 1 ? "1 vedlegg" : "\(antall) vedlegg")
            if status.møte != nil {
                Text("·").foregroundStyle(.secondary)
                Image(systemName: iMøter == antall ? "checkmark.circle.fill" : "checkmark.circle")
                    .foregroundStyle(iMøter == antall ? Color.green : Color.secondary)
                Text("\(iMøter) i Møter")
            }
            Spacer(minLength: 4)
            Image(systemName: åpen ? "chevron.up" : "chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
    }

    private func boble(_ fil: Fil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Button { åpne(fil) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Image(systemName: Self.ikon(fil.navn))
                        .font(.title3)
                        .foregroundStyle(Self.farge(fil.navn))
                    // Filnavnet uten endelse (ikonet viser typen), helt ut over flere linjer
                    Text((fil.navn as NSString).deletingPathExtension)
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(Self.fornavn(fil.item.senderName)) · \(Self.dato(fil.item.date))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Åpne \(fil.navn) fra \(fil.item.senderName)")

            møteStatus(fil)
        }
        .padding(8)
        .frame(width: 128, alignment: .topLeading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contextMenu {
            Button { åpne(fil) } label: { Label("Åpne vedlegget", systemImage: "doc.text.magnifyingglass") }
            if let visEpost {
                Button { visEpost(fil.item) } label: { Label("Vis e-posten det kom med", systemImage: "envelope") }
            }
        }
    }

    @ViewBuilder
    private func møteStatus(_ fil: Fil) -> some View {
        if legger.contains(fil.id) {
            HStack(spacing: 4) {
                ProgressView().controlSize(.mini)
                Text("Legger i møtet")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        } else if kanAngres.contains(fil.id), let dok = lagtInn[fil.id] {
            HStack(spacing: 6) {
                Label("Lagt inn", systemImage: "checkmark").foregroundStyle(.green)
                Button("Angre") { Task { await angre(fil, dok) } }
                    .fontWeight(.semibold)
            }
            .font(.caption)
            .frame(minHeight: 28)
        } else if iMøtet(fil) {
            Label("I møtet", systemImage: "checkmark")
                .font(.caption)
                .foregroundStyle(.green)
        } else if let møte = status.møte {
            Button { Task { await leggIMøtet(fil, møte) } } label: {
                Label("Legg i møtet", systemImage: "plus")
                    .font(.caption.weight(.semibold))
                    .frame(minHeight: 28, alignment: .leading)
            }
            .buttonStyle(.borderless)
            .tint(.accentColor)
            .accessibilityLabel("Legg \(fil.navn) i \(møte.tittel)")
        }
    }

    /// Siste boble: møtet vedleggene hører til, åpnes i Møter
    private func møteBoble(_ møte: MoterVedlegg.Møte) -> some View {
        Button { openURL(URL(string: "moter://mote/\(møte.id)")!) } label: {
            VStack(alignment: .leading, spacing: 3) {
                Image(systemName: "person.3")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                Text(møte.kortTittel)
                    .font(.footnote)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Åpne i Møter")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }
            .padding(8)
            .frame(width: 128, alignment: .topLeading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Henting

    /// Henter e-postene med vedlegg (fra telefonen hvis de er lagret) og spør Møter hva som alt ligger der
    private func hent() async {
        var funnet: [Fil] = []
        var sett = Set<String>()
        for item in samtale where item.hasAttachments {
            guard let message = try? await mail.message(for: item) else { continue }
            for part in message.attachments where !Self.erKalender(part) {
                let navn = (part.suggestedFilename as NSString).lastPathComponent
                guard !navn.isEmpty else { continue }
                funnet.append(Fil(id: item.id + "|" + navn, navn: navn, item: item, part: part))
            }
        }
        // Samme filnavn flere ganger i samtalen (rettet utgave sendt på nytt): den nyeste vinner.
        // Før vant den eldste, så «Legg i møtet» la inn den gamle utgaven.
        funnet = Array(funnet.reversed().filter { sett.insert($0.navn.lowercased()).inserted }.reversed())
        filer = funnet
        let mids = samtale.compactMap { $0.info.messageId?.description }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "<>")) }
        status = await MoterVedlegg.status(navn: funnet.map(\.navn), messageIDs: mids)
    }

    /// Skriver alle vedleggene til tmp (så du kan bla mellom dem) og åpner det du trykket på
    /// Dekoding og skriving skjer utenfor hovedtråden, og alt legges i én fast mappe som tømmes hver gang –
    /// før ble alle vedleggene skrevet på hovedtråden, og mappene (navn av hashValue) ble aldri ryddet (gk-brev-3-15)
    private func åpne(_ fil: Fil) {
        BodyDisk.keep(fil.item.id)
        let deler = filer.map { (id: $0.id, navn: $0.navn, part: $0.part) }
        let valgtID = fil.id
        Task {
            let (urler, valgt) = await Task.detached(priority: .userInitiated) { () -> ([URL], URL?) in
                let rot = FileManager.default.temporaryDirectory.appendingPathComponent("samtale-vedlegg", isDirectory: true)
                try? FileManager.default.removeItem(at: rot)
                var urler: [URL] = []
                var valgt: URL?
                for (i, f) in deler.enumerated() {
                    guard let data = f.part.decodedData() else { continue }
                    let mappe = rot.appendingPathComponent("\(i)", isDirectory: true)
                    try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
                    var navn = (f.navn as NSString).lastPathComponent
                    if navn.isEmpty || navn == "." || navn == ".." { navn = "Vedlegg" }
                    let url = mappe.appendingPathComponent(navn)
                    guard (try? data.write(to: url, options: .atomic)) != nil else { continue }
                    urler.append(url)
                    if f.id == valgtID { valgt = url }
                }
                return (urler, valgt)
            }.value
            alleURL = urler
            visning = valgt
        }
    }

    private func leggIMøtet(_ fil: Fil, _ møte: MoterVedlegg.Møte) async {
        guard let data = fil.part.decodedData() else {
            let tekst = "Fant ikke innholdet i vedlegget «\(fil.navn)»."
            Feillogg.logg("Legg vedlegg i møtet", tekst, detaljer: ["fil": fil.navn, "kode": "VEDLEGG-TOMT"])
            feil = VedleggFeil(tekst: tekst, kode: "VEDLEGG-TOMT", provIgjen: { await hent() })
            return
        }
        withAnimation(.snappy) { _ = legger.insert(fil.id) }
        defer { withAnimation(.snappy) { _ = legger.remove(fil.id) } }
        do {
            let dok = try await MoterVedlegg.leggInn(data: data, filnavn: fil.navn, mime: fil.part.contentType,
                                                    møteID: møte.id, item: fil.item)
            withAnimation(.snappy) {
                lagtInn[fil.id] = dok
                kanAngres.insert(fil.id)
            }
            Task {
                try? await Task.sleep(for: .seconds(6))
                withAnimation(.snappy) { _ = kanAngres.remove(fil.id) }
            }
        } catch {
            Feillogg.logg("Legg vedlegg i møtet", error.localizedDescription,
                          detaljer: ["fil": fil.navn, "mote": møte.id, "kode": Self.kode(error)])
            feil = VedleggFeil(tekst: "Fikk ikke lagt vedlegget i møtet: " + error.localizedDescription,
                               kode: Self.kode(error), provIgjen: { await leggIMøtet(fil, møte) })
        }
    }

    private func angre(_ fil: Fil, _ dok: String) async {
        withAnimation(.snappy) {
            kanAngres.remove(fil.id)
            lagtInn[fil.id] = nil
        }
        do { try await MoterVedlegg.fjern(dokument: dok) }
        catch {
            Feillogg.logg("Angre vedlegg i møtet", error.localizedDescription, detaljer: ["dokument": dok, "kode": Self.kode(error)])
            withAnimation(.snappy) { lagtInn[fil.id] = dok }
            feil = VedleggFeil(tekst: "Fikk ikke tatt vedlegget ut av møtet igjen: " + error.localizedDescription,
                               kode: Self.kode(error), provIgjen: { await angre(fil, dok) })
        }
    }

    // MARK: Hjelpere

    static func erKalender(_ part: MessagePart) -> Bool {
        part.contentType.lowercased().hasPrefix("text/calendar") || part.suggestedFilename.lowercased().hasSuffix(".ics")
    }

    static func ikon(_ navn: String) -> String {
        switch (navn as NSString).pathExtension.lowercased() {
        case "pdf": return "doc.richtext"
        case "doc", "docx", "odt", "rtf", "pages": return "doc.text"
        case "xls", "xlsx", "csv", "numbers", "ods": return "tablecells"
        case "ppt", "pptx", "key": return "rectangle.on.rectangle"
        case "jpg", "jpeg", "png", "heic", "gif", "webp": return "photo"
        case "zip": return "doc.zipper"
        default: return "doc"
        }
    }

    static func farge(_ navn: String) -> Color {
        switch (navn as NSString).pathExtension.lowercased() {
        case "pdf": return .red
        case "doc", "docx", "odt", "rtf", "pages": return .blue
        case "xls", "xlsx", "csv", "numbers", "ods": return .green
        case "ppt", "pptx", "key": return .orange
        default: return .secondary
        }
    }

    static func fornavn(_ navn: String) -> String {
        let rent = navn.trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
        if rent.contains("@") { return String(rent.split(separator: "@").first ?? "") }
        return String(rent.split(separator: " ").first ?? Substring(rent))
    }

    static func dato(_ d: Date) -> String {
        if Calendar.current.isDateInToday(d) { return d.formatted(date: .omitted, time: .shortened) }
        return d.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "nb_NO")))
    }
}

// MARK: - Møter

/// Oppslag mot Møter: hvilke vedlegg ligger alt i et møte (samme filnavn), og hvilket møte samtalen hører til
/// (e-postene i den er lagt i møtet). SQL-funksjonen brev_vedlegg_i_moter i Supabase.
enum MoterVedlegg {
    struct Møte: Equatable {
        let id: String
        let tittel: String
        /// Uten tillegg i parentes, f.eks. «Fylkesstyremøte 10. desember 2026»
        var kortTittel: String {
            tittel.replacingOccurrences(of: "\\s*\\([^)]*\\)", with: "", options: .regularExpression)
        }
    }

    struct Status {
        /// Filnavn med små bokstaver → møtet det ligger i
        var filer: [String: Møte] = [:]
        /// Møtet samtalen hører til
        var møte: Møte?
    }

    private struct Rad: Decodable {
        let filnavn: String?
        let mote_id: String
        let tittel: String
        let start: String?
    }

    enum Feil: LocalizedError {
        case ikkeInnlogget, server(Int, String)
        var errorDescription: String? {
            switch self {
            case .ikkeInnlogget: return "Brev er ikke logget inn i Gjøreliste-kontoen, så vedlegget kan ikke legges i Møter."
            // Serverens tekst står i app_feil (detaljene i Feillogg-kallet), ikke i meldingen (gk-brev-3-09)
            case .server(let kode, _): return "Møter-serveren svarte med feil \(kode). Prøv igjen om litt."
            }
        }
    }

    private static func forespørsel(_ sti: String, tilgang: String, metode: String = "POST") -> URLRequest {
        var r = URLRequest(url: URL(string: Secrets.supabaseURL + sti)!)
        r.httpMethod = metode
        r.timeoutInterval = 120
        r.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return r
    }

    private static func sjekk(_ svar: (Data, URLResponse)) throws -> Data {
        let kode = (svar.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else {
            let tekst = String(data: svar.0, encoding: .utf8) ?? ""
            Feillogg.logg("moter-vedlegg", "HTTP \(kode)", detaljer: ["svar": String(tekst.prefix(400))])
            throw Feil.server(kode, tekst)
        }
        return svar.0
    }

    static func status(navn: [String], messageIDs: [String]) async -> Status {
        guard !navn.isEmpty || !messageIDs.isEmpty, let tilgang = await GjorelisteInnlogging.tilgang() else { return Status() }
        var r = forespørsel("/rest/v1/rpc/brev_vedlegg_i_moter", tilgang: tilgang)
        r.timeoutInterval = 20
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["navn": navn, "mids": messageIDs])
        guard let data = try? sjekk(try await URLSession.shared.data(for: r)),
              let rader = try? JSONDecoder().decode([Rad].self, from: data) else { return Status() }
        var ut = Status()
        for rad in rader {
            let møte = Møte(id: rad.mote_id, tittel: rad.tittel)
            if let f = rad.filnavn { ut.filer[f.lowercased()] = møte } else if ut.møte == nil { ut.møte = møte }
        }
        // Ingen av e-postene er lagt i et møte, men vedlegg er det: samtalen hører til det møtet
        if ut.møte == nil { ut.møte = rader.first.map { Møte(id: $0.mote_id, tittel: $0.tittel) } }
        return ut
    }

    /// Legger vedlegget i møtet (samme vei som Møter-appen: /mote/last-opp). Teksten hentes ut på serveren, og
    /// Claude-kjøringene leser det i køen (ingen API-kostnad). Gir dokument-ID-en tilbake.
    static func leggInn(data: Data, filnavn: String, mime: String, møteID: String, item: MailItem) async throws -> String {
        guard let tilgang = await GjorelisteInnlogging.tilgang() else { throw Feil.ikkeInnlogget }
        var r = forespørsel("/functions/v1/mote/last-opp", tilgang: tilgang)
        let mid = item.info.messageId?.description ?? ""
        r.httpBody = try JSONSerialization.data(withJSONObject: [
            "filnavn": filnavn, "mime": mime, "base64": data.base64EncodedString(), "mote_id": møteID,
            "rolle": "vedlegg", "kilde": "e-post i Brev, Message-ID " + mid, "avsender": item.senderName,
            "mottatt": ISO8601DateFormatter().string(from: item.date),
        ])
        let svar = try sjekk(try await URLSession.shared.data(for: r))
        struct Svar: Decodable { let dokument_id: String }
        return try JSONDecoder().decode(Svar.self, from: svar).dokument_id
    }

    /// Angre: tar dokumentet ut av møtet igjen
    static func fjern(dokument id: String) async throws {
        guard let tilgang = await GjorelisteInnlogging.tilgang() else { throw Feil.ikkeInnlogget }
        var r = forespørsel("/rest/v1/mote_dokumenter?id=eq.\(id)", tilgang: tilgang, metode: "DELETE")
        r.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        _ = try sjekk(try await URLSession.shared.data(for: r))
    }
}
