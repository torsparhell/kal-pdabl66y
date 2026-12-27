import SwiftUI

/// Brev på veggen: uleste i innboksen for Gmail-kontoene, hentet rett fra Google med nøklene på serveren.
@MainActor
final class VeggBrev: ObservableObject {
    static let shared = VeggBrev()

    struct Brev: Identifiable { let id: String; let fra: String; let emne: String; let tid: Date; let utdrag: String }

    @Published private(set) var brev: [Brev] = []
    @Published private(set) var antall = 0
    @Published private(set) var feil: String?

    private struct Liste: Decodable { struct M: Decodable { let id: String }; let messages: [M]?; let resultSizeEstimate: Int? }
    private struct Melding: Decodable {
        struct Del: Decodable { struct H: Decodable { let name: String; let value: String }; let headers: [H]? }
        let internalDate: String?
        let snippet: String?
        let payload: Del?
    }

    /// Etter VeggKalender.hent(), som har lagt inn ferske Google-nøkler.
    func hent() async {
        var alle: [Brev] = []
        var sum = 0
        var ny: String?
        for konto in VeggKalender.shared.kontoer.accounts {
            do {
                let token = try await GoogleAuth.shared.accessToken(for: konto.id)
                let l: Liste = try await get("messages?labelIds=INBOX&labelIds=UNREAD&maxResults=50", token)
                sum += l.messages?.count ?? 0
                for m in (l.messages ?? []).prefix(10) {
                    let d: Melding = try await get("messages/\(m.id)?format=metadata&metadataHeaders=From&metadataHeaders=Subject", token)
                    let hode = { (n: String) in d.payload?.headers?.first { $0.name.lowercased() == n }?.value ?? "" }
                    let fra = hode("from").components(separatedBy: " <").first?.replacingOccurrences(of: "\"", with: "") ?? ""
                    alle.append(Brev(id: m.id, fra: fra, emne: hode("subject"),
                                     tid: Date(timeIntervalSince1970: (Double(d.internalDate ?? "") ?? 0) / 1000),
                                     utdrag: Self.lesbar(d.snippet ?? "")))
                }
            } catch {
                ny = "\(konto.label): \(ErrorText.describe(error))"
            }
        }
        brev = alle.sorted { $0.tid > $1.tid }
        antall = sum
        feil = ny
        if let ny { Feillogg.logg("vegg.brev", ny) }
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
    @ObservedObject private var oppsett = Vegg.shared

    /// Valget i flisas innstillinger
    private var ønsket: Int { oppsett.fliser.first { $0.type == .brev }?.antall ?? 5 }

    var body: some View {
        if naerhet.nær {
            liste.dynamicTypeSize(.large)
        } else {
            Button { naerhet.medFinger() } label: {
                VStack(alignment: .leading, spacing: 10) {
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
            .accessibilityLabel("E-posten er skjult. Lås opp med fingeren")
        }
        if let f = vegg.feil { Text(f).font(.callout).foregroundStyle(.orange) }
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
                        rad(b, utdrag: i < v.med ? v.linjer : 0)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
