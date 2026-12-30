import Felles
import SwiftUI

/// Brev på veggen: uleste i innboksen for Gmail-kontoene, hentet rett fra Google med nøklene på serveren.
@MainActor
final class VeggBrev: ObservableObject {
    static let shared = VeggBrev()

    struct Brev: Identifiable { let id: String; let fra: String; let emne: String; let tid: Date; let utdrag: String; let messageID: String; var konto = ""; var kontonavn = "" }

    @Published private(set) var brev: [Brev] = []
    @Published private(set) var antall = 0
    @Published private(set) var feil: String?
    /// Minst én henting er ferdig
    @Published private(set) var hentet = false

    private struct Liste: Decodable { struct M: Decodable { let id: String }; let messages: [M]?; let resultSizeEstimate: Int? }
    private struct Melding: Decodable {
        struct Del: Decodable { struct H: Decodable { let name: String; let value: String }; let headers: [H]? }
        let internalDate: String?
        let snippet: String?
        let payload: Del?
    }

    private var pågår: Task<Void, Never>?
    private var igjen = false
    /// Avsender, emne og utdrag endrer seg ikke: bare nye e-poster hentes hver gang
    private var kjente: [String: Brev] = [:]

    /// Etter VeggKalender.hent(), som har lagt inn ferske Google-nøkler. Kommer det et signal mens den henter, hentes det en gang til.
    func hent() async {
        if let pågår { igjen = true; await pågår.value; return }
        let ny = Task { repeat { igjen = false; await hentNå() } while igjen; pågår = nil }
        pågår = ny
        await ny.value
    }

    private var signal: Task<Void, Never>?
    /// Serveren sier at noe kom inn i eller forsvant fra en innboks (raden brev_innboks_signal, uten innhold). Gmails liste kan
    /// ligge noen sekunder etter, så står det samme der, spørres det en gang til. Hvert annet minutt hentes det uansett.
    func signalert() {
        guard UIApplication.shared.applicationState != .background else { return }
        signal?.cancel()
        signal = Task {
            let før = brev.map(\.id)
            for ventetid in [0.5, 6] {
                try? await Task.sleep(for: .seconds(ventetid))
                guard !Task.isCancelled else { return }
                await hent()
                if brev.map(\.id) != før { return }
            }
        }
    }

    private func hentNå() async {
        var alle: [Brev] = []
        var sum = 0
        var ny: String?
        // Signal fra serveren henter uten kalenderens runde først: nøklene må være ferske her også
        await VeggKalender.shared.fornyUtløpte()
        for konto in VeggKalender.shared.kontoer.accounts {
            do {
                let token = try await GoogleAuth.shared.accessToken(for: konto.id)
                let l: Liste = try await get("messages?labelIds=INBOX&labelIds=UNREAD&maxResults=50", token)
                sum += l.messages?.count ?? 0
                for m in (l.messages ?? []).prefix(10) {
                    if let b = kjente[m.id] { alle.append(b); continue }
                    let d: Melding = try await get("messages/\(m.id)?format=metadata&metadataHeaders=From&metadataHeaders=Subject&metadataHeaders=Message-ID", token)
                    let hode = { (n: String) in d.payload?.headers?.first { $0.name.lowercased() == n }?.value ?? "" }
                    let fra = hode("from").components(separatedBy: " <").first?.replacingOccurrences(of: "\"", with: "") ?? ""
                    alle.append(Brev(id: m.id, fra: fra, emne: hode("subject"),
                                     tid: Date(timeIntervalSince1970: (Double(d.internalDate ?? "") ?? 0) / 1000),
                                     utdrag: Self.lesbar(d.snippet ?? ""), messageID: hode("message-id"), konto: konto.id.uuidString, kontonavn: konto.label))
                }
            } catch {
                // Avbrutt (veggen er byttet): den nye veggen henter selv
                if erAvbrutt(error) || Task.isCancelled { return }
                ny = "\(konto.label): \(ErrorText.describe(error))"
            }
        }
        // Uten nett står de forrige e-postene, i stedet for at lista tømmes
        if ny == nil || !alle.isEmpty {
            brev = alle.sorted { $0.tid > $1.tid }
            kjente = Dictionary(alle.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            antall = sum
        }
        // Hentes hvert andre minutt: logg bare når feilen er ny, ellers ble det hundrevis av like rader på en natt uten nett
        if let ny, ny != feil { Feillogg.logg("vegg.brev", ny) }
        feil = ny
        // Uten kontoer vet vi ikke om det er noe nytt ennå
        if !VeggKalender.shared.kontoer.accounts.isEmpty { hentet = true }
    }

    private struct Del: Decodable {
        struct H: Decodable { let name: String; let value: String }
        struct K: Decodable { let data: String? }
        let mimeType: String?; let headers: [H]?; let body: K?; let parts: [Del]?
        func finn(_ t: String) -> String? {
            if mimeType == t, let d = body?.data { return d }
            return parts?.lazy.compactMap { $0.finn(t) }.first
        }
    }
    private struct Hel: Decodable { let internalDate: String?; let snippet: String?; let payload: Del? }
    private static func base64(_ t: String?) -> String? {
        guard let t else { return nil }
        var b = t.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        b += String(repeating: "=", count: (4 - b.count % 4) % 4)
        return Data(base64Encoded: b).map { String(decoding: $0, as: UTF8.self) }
    }
    private static func utenHTML(_ html: String) -> String {
        let rent = html.replacingOccurrences(of: #"(?is)<(style|script|head)\b.*?</\1>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)<br\s*/?>|</p>|</div>|</tr>|</h\d>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        return rent.components(separatedBy: "\n").map(lesbar).joined(separator: "\n").replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
    }

    /// Én e-post med teksten, til React Native. Lagres aldri.
    func hentEn(_ id: String, konto: String) async throws -> [String: Any] {
        if VeggKalender.shared.kontoer.accounts.isEmpty { await VeggKalender.shared.hent() }
        guard let k = VeggKalender.shared.kontoer.accounts.first(where: { $0.id.uuidString.lowercased() == konto.lowercased() }) else { throw APIError.http(404, "Fant ikke kontoen") }
        await VeggKalender.shared.fornyUtløpte()
        let e: Hel = try await get("messages/\(id)?format=full", try await GoogleAuth.shared.accessToken(for: k.id))
        var tekst = (Self.base64(e.payload?.finn("text/plain")) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if tekst.isEmpty, let html = Self.base64(e.payload?.finn("text/html")) { tekst = Self.utenHTML(html).trimmingCharacters(in: .whitespacesAndNewlines) }
        let hode = { (n: String) in e.payload?.headers?.first { $0.name.lowercased() == n }?.value ?? "" }
        var o: [String: Any] = ["id": id, "konto": konto, "emne": hode("subject"), "utdrag": Self.lesbar(e.snippet ?? ""), "tekst": String(tekst.prefix(20_000))]
        o["fra"] = hode("from").components(separatedBy: " <").first?.replacingOccurrences(of: "\"", with: "") ?? ""
        o["tid"] = Double(e.internalDate ?? "") ?? 0
        o["lenke"] = RNTillatt.adresse("brev", ["sted": "epost", "felt": ["mid": hode("message-id")]])?.absoluteString ?? ""
        return o
    }

    /// Gmails utdrag har HTML-tegnkoder («&#39;», «&amp;») og usynlige fylltegn fra nyhetsbrev
    static func lesbar(_ tekst: String) -> String {
        let navn: [String: String] = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " "]
        var ut = ""
        var rest = Substring(tekst)
        while let start = rest.firstIndex(of: "&") {
            ut += rest[..<start]
            let etter = rest[rest.index(after: start)...]
            if let slutt = etter.prefix(10).firstIndex(of: ";") {
                let kode = String(etter[..<slutt])
                var tegn = navn[kode]
                if tegn == nil, kode.hasPrefix("#") {
                    let tall = kode.dropFirst()
                    let verdi = tall.lowercased().hasPrefix("x") ? UInt32(tall.dropFirst(), radix: 16) : UInt32(tall)
                    tegn = verdi.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                }
                if let tegn {
                    ut += tegn
                    rest = etter[etter.index(after: slutt)...]
                    continue
                }
            }
            ut += "&"
            rest = etter
        }
        ut += rest
        let usynlige: Set<Unicode.Scalar> = ["\u{034F}", "\u{00AD}", "\u{200B}", "\u{200C}", "\u{FEFF}"]
        let renset = String(String.UnicodeScalarView(ut.unicodeScalars.filter { !usynlige.contains($0) }))
        return renset.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    private func get<T: Decodable>(_ sti: String, _ token: String) async throws -> T {
        var req = URLRequest(url: URL(string: "https://gmail.googleapis.com/gmail/v1/users/me/" + sti)!)
        req.timeoutInterval = 20
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let kode = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard kode == 200 else { throw APIError.http(kode, "Gmail svarte med feil") }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

/// Innholdet i Brev-flisa. Låst tegnes bare grå streker: e-posten finnes ikke på skjermen.
struct VeggBrevInnhold: View {
    @ObservedObject private var vegg = VeggBrev.shared
    @ObservedObject private var naerhet = Naerhet.shared
    /// Valget i flisas innstillinger
    let ønsket: Int
    @Environment(\.openURL) private var openURL
    @State private var manglerBrev = false
    @Environment(\.flisBlekk) private var blekk
    @Environment(\.flisLåst) private var låst

    var body: some View {
        if vegg.brev.isEmpty, vegg.hentet, vegg.feil == nil {
            Text("Ingen uleste e-poster.").font(.title3).foregroundStyle(.secondary)
        } else if naerhet.nær || låst == .alltid {
            liste.dynamicTypeSize(.large)
        } else {
            Button { naerhet.medFinger() } label: {
                VStack(alignment: .leading, spacing: 10) {
                    if låst == .litt {
                        Text(vegg.antall == 1 ? "1 ulest" : "\(vegg.antall) uleste").font(.title2.weight(.bold)).foregroundStyle(blekk)
                    }
                    ForEach(0..<min(vegg.antall, 3), id: \.self) { _ in
                        HStack(spacing: 10) {
                            Circle().frame(width: 30, height: 30)
                            VStack(alignment: .leading, spacing: 6) {
                                Capsule().frame(width: 100, height: 10)
                                Capsule().frame(maxWidth: 220).frame(height: 8)
                            }
                        }
                    }
                }
                .foregroundStyle(Color.secondary.opacity(0.25))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("E-posten er skjult. \(naerhet.låsOppTekst)")
        }
        if manglerBrev { Text("Brev er ikke installert på denne skjermen.").font(.callout).foregroundStyle(.orange) }
        if let f = vegg.feil {
            Text(f).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            Button {
                Task { await VeggKalender.shared.hent(); await vegg.hent() }
            } label: { KnappEtikett(tekst: "Prøv igjen", symbol: "arrow.clockwise") }
                .buttonStyle(.bordered).tint(blekk)
        }
    }

    /// Så mange som valgt og som får plass, aldri halve rader. Det som er til overs går til utdrag fra
    /// innholdet, øverst først. Ingen «og N til» (Tor 27.12.2026).
    private var liste: some View {
        let alle = min(vegg.brev.count, ønsket)
        let valg: [(n: Int, linjer: Int, med: Int)] = (0...alle).reversed().flatMap { n -> [(n: Int, linjer: Int, med: Int)] in
            let to = n <= 4 && n > 0 ? [(n: n, linjer: 2, med: n)] : []
            return to + (0...n).reversed().map { (n: n, linjer: 1, med: $0) }
        }
        return ViewThatFits(in: .vertical) {
            ForEach(Array(valg.enumerated()), id: \.offset) { _, v in
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(vegg.brev.prefix(v.n).enumerated()), id: \.element.id) { i, b in
                        Button { åpne(b) } label: { rad(b, utdrag: i < v.med ? v.linjer : 0).contentShape(.rect) }
                            .buttonStyle(.plain)
                            .accessibilityHint("Åpner e-posten i Brev")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Den samme lenka som «Åpne e-posten» i Almanakk og Gjøreliste
    private func åpne(_ b: VeggBrev.Brev) {
        var c = URLComponents()
        c.scheme = "brev"
        c.host = "epost"
        c.queryItems = [URLQueryItem(name: "mid", value: b.messageID)]
        guard !b.messageID.isEmpty, let url = c.url else { return }
        openURL(url) { åpnet in manglerBrev = !åpnet }
    }

    private func rad(_ b: VeggBrev.Brev, utdrag: Int) -> some View {
        let farger: [Color] = [.blue, .pink, .green, .purple, .orange, .teal]
        let nr = b.fra.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return HStack(alignment: .top, spacing: 10) {
            Text(String(b.fra.prefix(1)).uppercased())
                .font(.subheadline.weight(.bold)).foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(farger[nr % farger.count].gradient, in: .circle)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(b.fra).font(.subheadline.weight(.semibold)).lineLimit(1) // kutt-ok: forhåndsvisning av e-post
                    Spacer(minLength: 4)
                    Text(Calendar.current.isDateInToday(b.tid) ? b.tid.formatted(date: .omitted, time: .shortened)
                         : b.tid.formatted(.dateTime.day().month(.abbreviated).locale(Dato.norsk)))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text(b.emne).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) // kutt-ok: forhåndsvisning av e-post
                if utdrag > 0, !b.utdrag.isEmpty {
                    Text(b.utdrag).font(.footnote).foregroundStyle(.secondary).opacity(0.85)
                        .lineLimit(utdrag) // kutt-ok: forhåndsvisning av e-post, som i Mail
                }
            }
        }
    }
}
