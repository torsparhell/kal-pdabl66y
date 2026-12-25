import SwiftUI
import Felles

// FELLES KALENDER (felles/Kalender) – forslag om å oppdatere en hendelse med nye detaljer fra en e-post (Tor 7.12.2026).
//
// Tor fikk en e-post med sted og program for en samling som alt sto i kalenderen. Han vil at Brev
// og Almanakk foreslår å oppdatere hendelsen når han åpner en slik e-post – aldri av seg selv (Tor 7.12.2026:
// «foreslå å gjøre de endringene når jeg åpner slike e-poster, ikke gjør det automatisk»). Skisse A: kort øverst i
// e-posten med det som endres (gammelt overstreket) og Oppdater / Ikke nå. Almanakk viser samme kort i hendelseskortet.
//
// Alt regnes ut på enheten (gratis). Påminnelser røres aldri (Tor 7.12.2026). Forslaget lagres i Supabase-tabellen
// `kalender_endringsforslag`, så Almanakk (og Brev på den andre enheten) ser det også.

/// Én ting som endres i hendelsen
struct Hendelsesendring: Codable, Hashable, Identifiable, Sendable {
    enum Felt: String, Codable, Sendable { case tittel, sted, tid, notat }
    var felt: Felt
    /// Det som står nå (tomt når feltet er tomt)
    var gammel: String
    /// Det som foreslås. For notat: teksten som legges til nederst i notatet.
    var ny: String
    /// Ny start og slutt (bare for `tid`)
    var nyStart: Date? = nil
    var nySlutt: Date? = nil
    /// Tor kan slå av og på hver linje før han trykker Oppdater
    var valgt: Bool = true

    var id: String { felt.rawValue }

    var navn: String {
        switch felt {
        case .tittel: return "Tittel"
        case .sted: return "Sted"
        case .tid: return "Tid"
        case .notat: return "Notat"
        }
    }
}

/// Forslaget for én hendelse fra én e-post
struct Endringsforslag: Codable, Hashable, Identifiable, Sendable {
    /// Hendelsen (Googles id) og kalenderen (Googles id, f.eks. e-postadressen) – likt på alle enhetene
    var eventID: String
    var kalenderID: String
    var hendelseTittel: String
    var start: Date
    var endringer: [Hendelsesendring]
    var emne: String
    var fra: String
    /// E-posten i Brev (for «Åpne e-posten»)
    var itemID: String?
    var messageID: String?

    var id: String { nokkel }
    /// Samme hendelse og samme e-post gir samme forslag
    var nokkel: String { eventID + "|" + (messageID?.isEmpty == false ? messageID! : (itemID ?? emne)) }

    /// Til `.id(…)` på kortet: nytt kort når e-posten er ferdig lastet og flere linjer kommer til
    var visningsID: String { nokkel + "|" + endringer.map(\.id).joined(separator: ",") }

    /// brev://epost?id=…&mid=… – åpner e-posten i Brev
    var epostLenke: URL? {
        guard itemID != nil || messageID != nil else { return nil }
        var c = URLComponents()
        c.scheme = "brev"
        c.host = "epost"
        c.queryItems = [URLQueryItem(name: "id", value: itemID ?? ""), URLQueryItem(name: "mid", value: messageID ?? "")]
        return c.url
    }
}

// MARK: - Regne ut forslaget (på enheten, gratis)

enum Endringer {
    /// Det e-posten sier om hendelsen som ikke står i kalenderen ennå. Tom liste = ingenting å foreslå.
    /// - forslagTittel/start/slutt/heleDagen/sted: det Brev fant i e-posten (samme forslag som «Legg i kalender»)
    /// - tekst: e-posten som ren tekst (programmet hentes fra linjene med klokkeslett)
    static func finn(i e: CalEvent, forslagTittel: String, start: Date, slutt: Date, heleDagen: Bool, sted: String,
                     tekst: String, emne: String, fra: String) -> [Hendelsesendring] {
        var ut: [Hendelsesendring] = []

        // Tittel: bare når navnene er helt ulike, og slått av som standard – Tors egne navn er som regel best
        let navn = forslagTittel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !navn.isEmpty, likhet(navn, e.title) == 0, !e.title.lowercased().contains(navn.lowercased()) {
            ut.append(Hendelsesendring(felt: .tittel, gammel: e.title, ny: e.title + " – " + navn, valgt: false))
        }

        // Sted: når e-posten har et sted og kalenderen ikke har det (eller et annet)
        let nyttSted = sted.trimmingCharacters(in: .whitespacesAndNewlines)
        let gammeltSted = (e.location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if nyttSted.count >= 3, !gammeltSted.lowercased().contains(nyttSted.lowercased()),
           !nyttSted.lowercased().contains(gammeltSted.lowercased()) || gammeltSted.isEmpty {
            ut.append(Hendelsesendring(felt: .sted, gammel: gammeltSted, ny: nyttSted))
        }

        // Tid: annen start (minst et kvarter). Lengden på hendelsen beholdes. Bare valgt på forhånd når navnet
        // stemmer – ellers kan klokkeslettet i e-posten være noe annet den dagen (f.eks. middagen).
        if !heleDagen, !e.allDay, abs(start.timeIntervalSince(e.start)) >= 15 * 60,
           CalendarMath.cal.isDate(start, inSameDayAs: e.start) {
            let varighet = max(e.end.timeIntervalSince(e.start), 15 * 60)
            let nySlutt = start.addingTimeInterval(varighet)
            ut.append(Hendelsesendring(felt: .tid, gammel: tidTekst(e.start, e.end), ny: tidTekst(start, nySlutt),
                                       nyStart: start, nySlutt: nySlutt, valgt: likhet(navn, e.title) >= 2))
        }

        // Notat: programmet (linjene med klokkeslett) som ikke står i notatet fra før
        let notat = (e.notes ?? "").lowercased()
        let linjer = program(tekst).filter { !notat.contains($0.lowercased()) }
        if !linjer.isEmpty {
            let kilde = "Fra e-post «\(emne)»" + (fra.isEmpty ? "" : " – \(fra)") + ":"
            ut.append(Hendelsesendring(felt: .notat, gammel: "", ny: ([kilde] + linjer.map { "• " + $0 }).joined(separator: "\n")))
        }
        return ut
    }

    /// Linjene i e-posten som har et klokkeslett (programmet), uten sitert historikk og signatur. Høyst 6.
    static func program(_ tekst: String) -> [String] {
        let klokke = try? NSRegularExpression(pattern: #"(\b(kl\.?|klokka|klokken)\s*\d{1,2}\b)|(\b([01]?\d|2[0-3])[.:][0-5]\d\b)"#,
                                              options: [.caseInsensitive])
        var linjer: [String] = []
        var forrige = ""
        for rå in tekst.components(separatedBy: .newlines) {
            var l = rå.trimmingCharacters(in: .whitespaces)
            // Sitert historikk og «… skrev:» betyr at e-posten er slutt
            if l.hasPrefix(">") || l.range(of: #"(skrev|wrote)\s*:?\s*$"#, options: .regularExpression) != nil
                || l.hasPrefix("-----") || l.hasPrefix("Fra:") || l.hasPrefix("From:")
                || (l.range(of: #"\b(skrev|wrote)\b"#, options: .regularExpression) != nil
                    && l.range(of: #"\b(19|20)\d\d\b"#, options: .regularExpression) != nil) { break }
            l = l.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "_", with: " ")
                .replacingOccurrences(of: #"<https?://[^>]*>"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            guard !l.isEmpty else { forrige = ""; continue }
            // Linjer som er brutt midt i en setning: slå sammen med forrige
            if let første = l.first, første.isLowercase, !forrige.isEmpty, let i = linjer.indices.last, linjer[i] == forrige {
                linjer[i] = forrige + " " + l
                forrige = linjer[i]
                continue
            }
            linjer.append(l)
            forrige = l
        }
        let ns = { (s: String) in NSRange(location: 0, length: (s as NSString).length) }
        var ut: [String] = []
        for l in linjer where klokke?.firstMatch(in: l, range: ns(l)) != nil {
            // Ikke telefonnummer, datoer i signaturer eller lenker
            if l.lowercased().hasPrefix("tlf") || l.lowercased().hasPrefix("mobil") || l.contains("://") { continue }
            let kort = kortet(l)
            if !ut.contains(where: { likhet($0, kort) == 3 }) { ut.append(kort) }
            if ut.count == 6 { break }
        }
        return ut
    }

    /// Lange programlinjer kortes ved et ordskille. Uten «…»: teksten havner i selve notatet i Google-kalenderen (gk-felles-1-13)
    static func kortet(_ l: String, maks: Int = 160) -> String {
        guard l.count > maks else { return l }
        let start = String(l.prefix(maks))
        guard let i = start.lastIndex(of: " "), start.distance(from: start.startIndex, to: i) > maks / 2 else { return start }
        return String(start[..<i]).trimmingCharacters(in: CharacterSet(charactersIn: " ,;:–-"))
    }

    static func tidTekst(_ fra: Date, _ til: Date) -> String {
        KalFmt.nb("HH:mm").string(from: fra) + "–" + KalFmt.nb("HH:mm").string(from: til)
    }

    /// 3 = samme navn, 2 = det ene inneholder det andre eller de fleste ordene er like, 0 = ulike
    static func likhet(_ a: String, _ b: String) -> Int {
        func ord(_ s: String) -> [String] {
            s.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "nb_NO"))
                .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count > 1 }
        }
        let wa = ord(a), wb = ord(b)
        guard !wa.isEmpty, !wb.isEmpty else { return 0 }
        let ja = wa.joined(separator: " "), jb = wb.joined(separator: " ")
        if ja == jb { return 3 }
        if (ja.count >= 4 && jb.contains(ja)) || (jb.count >= 4 && ja.contains(jb)) { return 2 }
        let sa = Set(wa), sb = Set(wb)
        return Double(sa.intersection(sb).count) / Double(min(sa.count, sb.count)) >= 0.6 ? 2 : 0
    }
}

// MARK: - Oppdatere hendelsen

extension CalendarStore {
    /// Gjør endringene Tor har valgt. Sender bare feltene som endres (PATCH), så påminnelser, gjester og
    /// vedlegg står som før. Gir tilbake navnet på kalenderen.
    func oppdater(_ e: CalEvent, med endringer: [Hendelsesendring]) async throws -> String {
        guard let target = calendar(e.calendarKey) else { throw CalendarAPIError.server("fant ikke kalenderen") }
        guard kanEndres(e) else { throw CalendarAPIError.server("«\(target.name)» kan ikke endres herfra") }
        var felt: [String: Any] = [:]
        for d in endringer where d.valgt {
            switch d.felt {
            case .tittel: felt["summary"] = d.ny
            case .sted: felt["location"] = d.ny
            case .notat:
                let gammel = (e.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                felt["description"] = gammel.isEmpty ? d.ny : gammel + "\n\n" + d.ny
            case .tid:
                // Klokkeslettet fra forslaget, på dagen hendelsen står på nå – før ble en hendelse som var flyttet
                // til en annen dag, flyttet tilbake. Heldagshendelser røres ikke (gjennomgang 12.12.2026).
                guard let s = d.nyStart, !e.allDay else { continue }
                let cal = CalendarMath.cal
                let kl = cal.dateComponents([.hour, .minute], from: s)
                guard let start = cal.date(bySettingHour: kl.hour ?? 0, minute: kl.minute ?? 0, second: 0, of: e.start) else { continue }
                let slutt = start.addingTimeInterval(max(e.end.timeIntervalSince(e.start), 15 * 60))
                let iso = ISO8601DateFormatter()
                felt["start"] = ["dateTime": iso.string(from: start), "timeZone": TimeZone.current.identifier, "date": NSNull()]
                felt["end"] = ["dateTime": iso.string(from: slutt), "timeZone": TimeZone.current.identifier, "date": NSNull()]
            }
        }
        guard !felt.isEmpty else { return target.name }
        let ny = try await GoogleCalendarAPI.patch(e.eventID, in: target, fields: felt, send: false)
        allEvents[e.id] = nil
        settLagret(ny)
        rebuild()
        return target.name
    }

    /// Hendelsen forslaget gjelder, hvis den er hentet
    func hendelse(for f: Endringsforslag) -> CalEvent? {
        allEvents.values.first { $0.eventID == f.eventID && (calendar($0.calendarKey)?.calendarID ?? "") == f.kalenderID }
            ?? allEvents.values.first { $0.eventID == f.eventID }
    }
}

// MARK: - Lagring i Supabase (så Almanakk ser forslaget)

enum EndringsforslagLager {
    private struct Rad: Codable {
        let nokkel: String
        let event_id: String
        let kalender_id: String
        let hendelse_tittel: String
        let start: Date
        let endringer: [Hendelsesendring]
        let emne: String?
        let fra: String?
        let item_id: String?
        let message_id: String?
    }

    private static let enc: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }()
    private static let dec: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter()
            for o: ISO8601DateFormatter.Options in [[.withInternetDateTime, .withFractionalSeconds], [.withInternetDateTime]] {
                f.formatOptions = o
                if let d = f.date(from: s) { return d }
            }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: s))
        }
        return d
    }()

    private static func foresporsel(_ sti: String, metode: String = "GET", kropp: Data? = nil, prefer: String? = nil) async -> URLRequest? {
        guard let tilgang = await KalenderApp.supabaseTilgang(),
              let url = URL(string: Supabase.url.absoluteString + "/rest/v1/kalender_endringsforslag" + sti) else { return nil }
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = metode
        r.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { r.setValue(prefer, forHTTPHeaderField: "Prefer") }
        r.httpBody = kropp
        return r
    }

    /// Sant når Supabase svarte 2xx (før ble svaret ikke sjekket, og et forslag kom tilbake uten forklaring –
    /// gjennomgang 21.12.2026)
    @MainActor
    private static func sendt(_ r: URLRequest, sted: String) async -> Bool {
        do {
            let (_, svar) = try await URLSession.shared.data(for: r)
            let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(kode) { return true }
            KalenderFeil.logg(sted, "Supabase svarte HTTP \(kode)", detaljer: ["kode": "HTTP \(kode)"])
        } catch {
            KalenderFeil.logg(sted, KalenderApp.beskriv(error), detaljer: ["feil": String(describing: error)])
        }
        return false
    }

    /// Lagrer forslaget én gang (finnes det fra før, røres det ikke – Tor kan ha svart på det)
    @discardableResult
    static func lagre(_ f: Endringsforslag) async -> Bool {
        let rad = Rad(nokkel: f.nokkel, event_id: f.eventID, kalender_id: f.kalenderID, hendelse_tittel: f.hendelseTittel,
                      start: f.start, endringer: f.endringer, emne: f.emne, fra: f.fra, item_id: f.itemID, message_id: f.messageID)
        guard let data = try? enc.encode([rad]),
              let r = await foresporsel("?on_conflict=nokkel", metode: "POST", kropp: data,
                                        prefer: "resolution=ignore-duplicates,return=minimal") else { return false }
        return await sendt(r, sted: "endringsforslag-lagre")
    }

    /// Tor trykket Oppdater («oppdatert») eller Ikke nå («avvist»)
    @discardableResult
    static func svar(_ f: Endringsforslag, status: String) async -> Bool {
        guard let nokkel = f.nokkel.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let data = try? JSONSerialization.data(withJSONObject: ["status": status, "endret": ISO8601DateFormatter().string(from: Date())]),
              let r = await foresporsel("?nokkel=eq." + nokkel, metode: "PATCH", kropp: data, prefer: "return=minimal") else { return false }
        return await sendt(r, sted: "endringsforslag-svar")
    }

    /// Er forslaget alt besvart (på en annen enhet eller i den andre appen)?
    static func besvart(_ f: Endringsforslag) async -> Bool {
        guard let nokkel = f.nokkel.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let r = await foresporsel("?select=status&nokkel=eq." + nokkel),
              let (data, _) = try? await URLSession.shared.data(for: r),
              let rader = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return false }
        return rader.contains { ($0["status"] as? String) != "ny" }
    }

    /// Ubesvarte forslag for en hendelse (hendelseskortet i Almanakk og Brevs kalender)
    static func apne(for eventID: String) async -> [Endringsforslag] {
        guard let id = eventID.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let r = await foresporsel("?select=*&status=eq.ny&event_id=eq." + id + "&order=opprettet.desc"),
              let (data, svar) = try? await URLSession.shared.data(for: r),
              (svar as? HTTPURLResponse)?.statusCode == 200,
              let rader = try? dec.decode([Rad].self, from: data) else { return [] }
        return rader.map {
            Endringsforslag(eventID: $0.event_id, kalenderID: $0.kalender_id, hendelseTittel: $0.hendelse_tittel, start: $0.start,
                            endringer: $0.endringer, emne: $0.emne ?? "", fra: $0.fra ?? "", itemID: $0.item_id, messageID: $0.message_id)
        }
    }
}

// MARK: - Kortet (skisse A, Tor 7.12.2026) – samme kort i Brev og Almanakk, iPhone og Mac

struct EndringsforslagKort: View {
    @State var forslag: Endringsforslag
    let hendelse: CalEvent
    /// I hendelseskortet (Almanakk): starter lukket med «Ny info i e-post fra …», «Se endringer» og «Åpne e-posten»
    var iHendelseskortet = false
    /// Etter Oppdater eller Ikke nå (Brev tar bort forslaget i e-posten)
    var ferdig: () -> Void = {}

    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.openURL) private var openURL
    @State private var apen = false
    @State private var jobber = false
    @State private var resultat: String?
    @State private var feil: String?
    @State private var lagretOK = 0
    /// Tor trykket «Sett»: svaret er sendt, og «Angre» står en liten stund før kortet forsvinner
    @State private var kvittert = false
    @State private var kvitteringSendt: Task<Void, Never>?

    private static let oransje = Color.orange

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: iHendelseskortet ? "envelope.badge" : "calendar.badge.clock")
                    .foregroundStyle(Self.oransje)
                    .font(.title3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    if iHendelseskortet {
                        Text("Ny info i e-post fra \(forslag.fra.isEmpty ? "noen" : forslag.fra)")
                            .font(.subheadline.weight(.semibold))
                        Text("«\(forslag.emne)» · " + forslag.endringer.map { $0.navn.lowercased() }.joined(separator: ", "))
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Nye detaljer om «\(hendelse.title)»")
                            .font(.subheadline.weight(.semibold))
                        Text(KalFmt.nb("EEEE d. MMMM").string(from: hendelse.start).capitalizedFirst
                             + (calendar.calendar(hendelse.calendarKey).map { " · " + $0.name } ?? ""))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                // Kvittere ut uten å åpne (Tor 23.12: «jeg må kunne "kvittere" ut disse»)
                if iHendelseskortet, resultat == nil, !kvittert {
                    Button { kvitter() } label: { KnappEtikett(tekst: "Sett", symbol: "checkmark", hoyde: 16) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(jobber)
                }
            }

            if kvittert {
                HStack(spacing: 8) {
                    Label("Kvittert ut", systemImage: "checkmark.circle.fill")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button("Angre") { angreKvittering() }
                        .buttonStyle(.borderless)
                }
            } else if let resultat {
                Label(resultat, systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.green)
            } else if iHendelseskortet && !apen {
                HStack(spacing: 8) {
                    Button("Se endringer") { withAnimation(.snappy) { apen = true } }
                        .buttonStyle(.borderedProminent)
                    if let lenke = forslag.epostLenke {
                        Button("Åpne e-posten") { openURL(lenke) }
                            .buttonStyle(.bordered)
                    }
                }
                .controlSize(.small)
            } else {
                ForEach($forslag.endringer) { $d in rad($d) }
                if let feil {
                    Label(feil, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                }
                HStack(spacing: 8) {
                    Button {
                        Task { await oppdater() }
                    } label: {
                        if jobber { ProgressView().controlSize(.small) } else { Text("Oppdater") }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(jobber)
                    Button("Ikke nå") {
                        Task {
                            if !(await EndringsforslagLager.svar(forslag, status: "avvist")) { svarFeilet() }
                        }
                        ferdig()
                    }
                    .buttonStyle(.bordered)
                    .disabled(jobber)
                    if iHendelseskortet, let lenke = forslag.epostLenke {
                        Spacer(minLength: 0)
                        Button("Åpne e-posten") { openURL(lenke) }
                            .buttonStyle(.borderless)
                    }
                }
                .controlSize(.small)
            }
        }
        .padding(12)
        .background(Self.oransje.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Self.oransje.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        .sensoryFeedback(.success, trigger: lagretOK)
    }

    /// Én linje: trykk slår den av og på. Gammelt overstreket, nytt under.
    private func rad(_ d: Binding<Hendelsesendring>) -> some View {
        let e = d.wrappedValue
        return Button {
            d.wrappedValue.valgt.toggle()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: e.valgt ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(e.valgt ? Color.accentColor : .secondary)
                Text(e.navn)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, alignment: .leading)
                VStack(alignment: .leading, spacing: 1) {
                    if !e.gammel.isEmpty, e.felt != .notat {
                        Text(e.gammel).strikethrough().foregroundStyle(.secondary).font(.caption)
                    }
                    Text(e.felt == .notat ? "+ " + e.ny : e.ny)
                        .font(.callout)
                        .foregroundStyle(e.valgt ? .primary : .secondary)
                        .lineLimit(e.felt == .notat ? 8 : nil)   // notatet er en forhåndsvisning; tittel, sted og tid vises helt
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(minHeight: 32)
        .accessibilityLabel("\(e.navn): \(e.ny)")
        .accessibilityValue(e.valgt ? "tas med" : "tas ikke med")
    }

    private func kvitter() {
        withAnimation(.snappy) { kvittert = true }
        let sendt = Task {
            if !(await EndringsforslagLager.svar(forslag, status: "avvist")) { svarFeilet() }
        }
        kvitteringSendt = sendt
        Task {
            await sendt.value
            try? await Task.sleep(for: .seconds(5))
            if kvittert { ferdig() }
        }
    }

    private func angreKvittering() {
        withAnimation(.snappy) { kvittert = false }
        Task {
            await kvitteringSendt?.value   // ellers kan «avvist» komme fram etter «ny»
            if !(await EndringsforslagLager.svar(forslag, status: "ny")) {
                calendar.meldFeil("Angringen ble ikke lagret, så forslaget blir borte neste gang.",
                                  tjeneste: "Supabase", sted: "endringsforslag-angre")
            }
        }
    }

    /// Svaret kom ikke fram til Supabase: forslaget kan dukke opp igjen, og det skal Tor få vite
    private func svarFeilet() {
        calendar.meldFeil("Svaret på endringsforslaget ble ikke lagret, så forslaget kan komme tilbake.",
                          tjeneste: "Supabase", sted: "endringsforslag-svar")
    }

    private func oppdater() async {
        let valgte = forslag.endringer.filter(\.valgt)
        guard !valgte.isEmpty else { feil = "Velg minst én linje, eller trykk Ikke nå."; return }
        jobber = true
        feil = nil
        defer { jobber = false }
        do {
            // Bruk hendelsen slik den er nå (notatet kan være endret siden)
            let navn = try await calendar.oppdater(calendar.event(hendelse.id) ?? hendelse, med: valgte)
            resultat = "Oppdatert i «\(navn)»"
            lagretOK += 1
            if !(await EndringsforslagLager.svar(forslag, status: "oppdatert")) { svarFeilet() }
            try? await Task.sleep(for: .seconds(1.6))
            ferdig()
        } catch {
            calendar.meldFeil("Endringen kom ikke i kalenderen: " + KalenderApp.beskriv(error), feil: error,
                              sted: "endringsforslag")
        }
    }
}

/// Ubesvarte forslag per hendelse (hentes når hendelseskortet åpnes)
@MainActor
final class EndringsforslagListe: ObservableObject {
    static let shared = EndringsforslagListe()
    @Published private(set) var perHendelse: [String: [Endringsforslag]] = [:]

    func hent(for eventID: String) async {
        let liste = await EndringsforslagLager.apne(for: eventID)
        guard perHendelse[eventID] ?? [] != liste else { return }
        withAnimation(.snappy) { perHendelse[eventID] = liste }   // glir inn, popper ikke (gk-felles-1-18)
    }

    func fjern(_ f: Endringsforslag) {
        perHendelse[f.eventID]?.removeAll { $0.nokkel == f.nokkel }
    }
}

/// Forslagene for én hendelse, i hendelseskortet (Almanakk, og kalenderen i Brev) – iPhone og Mac.
/// Viser ingenting (og tar ingen plass) når det ikke er noen. Hendelseskortet kaller
/// `EndringsforslagListe.shared.hent(for:)` i sin `.task`.
struct EndringsforslagIHendelsen: View {
    let event: CalEvent
    /// Luft over kortet (iPhone-kortet har ikke mellomrom mellom delene)
    var topp: CGFloat = 0
    @ObservedObject private var liste = EndringsforslagListe.shared
    @EnvironmentObject private var calendar: CalendarStore

    var body: some View {
        // Ikke i andres jobbkalendere eller kalendere Tor bare kan lese: der kan forslaget ikke brukes
        if calendar.kanEndres(event), let forslag = liste.perHendelse[event.eventID], !forslag.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(forslag) { f in
                    EndringsforslagKort(forslag: f, hendelse: event, iHendelseskortet: true) {
                        withAnimation(.snappy) { liste.fjern(f) }
                    }
                    .id(f.visningsID)
                }
            }
            .padding(.top, topp)
        }
    }
}
