import SwiftUI

/// Øvelsesbilder i Hevy-stil (grå 3D-figur, musklene som jobber i oransje), laget av Tor i Gemini 15.12.2026.
/// Bildene og koblingen navn → bilde (kart.json) ligger i repoet under trening/bilder/loft-tor/, utenfor appen:
/// nye bilder og nye koblinger krever aldri ny app-versjon.
@MainActor
final class Illustrasjoner: ObservableObject {
    static let delt = Illustrasjoner()
    static let base = "https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/trening/bilder/loft-tor/"

    @Published private(set) var kart: [String: String] = [:]
    /// Bildefil (eller slug) → YouTube-ID, fra videoer.json i samme mappe.
    @Published private(set) var videoer: [String: String] = [:]
    private var hentet = false

    init() {
        if let d = UserDefaults.standard.dictionary(forKey: "illustrasjonskart") as? [String: String] { kart = d }
        if let d = UserDefaults.standard.dictionary(forKey: "ovelsesvideoer") as? [String: String] { videoer = d }
    }

    /// Kort video med bare denne øvelsen. youtube.com-lenker åpnes i YouTube-appen når den finnes.
    func videoURL(for navn: String) -> URL? {
        let s = Self.slug(navn)
        guard let id = videoer[kart[s] ?? s] ?? videoer[s] else { return nil }
        return URL(string: "https://www.youtube.com/watch?v=" + id)
    }

    /// Samme regel som Elisabeths Løft: små bokstaver, æ→ae, ø→o, å→a, alt annet blir «-».
    static func slug(_ navn: String) -> String {
        var s = navn.lowercased().replacingOccurrences(of: "æ", with: "ae").replacingOccurrences(of: "ø", with: "o").replacingOccurrences(of: "å", with: "a")
        s = s.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? String($0) : "-" }.joined()
        while s.contains("--") { s = s.replacingOccurrences(of: "--", with: "-") }
        return s.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    func url(for navn: String) -> URL? {
        let s = Self.slug(navn)
        guard let fil = kart[s] else { return nil }   // bare eksakte koblinger: et feil bilde er verre enn intet
        return URL(string: Self.base + fil + ".jpg")
    }

    func hent() async {
        guard !hentet else { return }
        hentet = true
        struct K: Decodable { var bilder: [String: String] }
        guard let (d, _) = try? await URLSession.shared.data(from: URL(string: Self.base + "kart.json")!),
              let k = try? JSONDecoder().decode(K.self, from: d) else { return }
        kart = k.bilder
        UserDefaults.standard.set(k.bilder, forKey: "illustrasjonskart")
        struct V: Decodable { var videoer: [String: String] }
        if let (vd, _) = try? await URLSession.shared.data(from: URL(string: Self.base + "videoer.json")!),
           let v = try? JSONDecoder().decode(V.self, from: vd) {
            videoer = v.videoer
            UserDefaults.standard.set(v.videoer, forKey: "ovelsesvideoer")
        }
    }
}

/// Bildet av en øvelse på hvit flis. Uten bilde: et nøytralt symbol (ingen tom flate).
struct Ovelsesbilde: View {
    var navn: String
    var hoyde: CGFloat = 150
    @ObservedObject private var bilder = Illustrasjoner.delt

    var body: some View {
        Group {
            if let url = bilder.url(for: navn) {
                AsyncImage(url: url, transaction: Transaction(animation: .easeInOut)) { fase in
                    switch fase {
                    case .success(let bilde): bilde.resizable().scaledToFit()
                    case .failure: reserve
                    default: ProgressView()
                    }
                }
                .padding(hoyde > 60 ? 6 : 2)
                .frame(maxWidth: hoyde > 60 ? .infinity : hoyde)
                .frame(height: hoyde)
                .background(Color.white, in: RoundedRectangle(cornerRadius: hoyde > 60 ? 16 : 8, style: .continuous))
            } else if hoyde > 60 {
                EmptyView()
            } else {
                reserve.frame(width: hoyde, height: hoyde)
            }
        }
        .task { await bilder.hent() }
        .accessibilityLabel("Bilde av \(navn)")
    }

    private var reserve: some View {
        Image(systemName: "figure.strengthtraining.traditional")
            .font(.title3)
            .foregroundStyle(Farge.dempet)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Farge.kort2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// «Se video»: åpner en kort YouTube-video med bare øvelsen. Vises bare når det finnes en.
struct VideoKnapp: View {
    var navn: String
    /// Liten: bare symbolet (i lister).
    var liten = false
    @ObservedObject private var bilder = Illustrasjoner.delt

    var body: some View {
        Group {
            if let url = bilder.videoURL(for: navn) {
                if liten {
                    Link(destination: url) { Image(systemName: "play.rectangle.fill") }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Se video av \(navn)")
                } else {
                    Link(destination: url) {
                        Label("Se video", systemImage: "play.rectangle.fill")
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .task { await bilder.hent() }
    }
}
