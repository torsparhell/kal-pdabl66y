import Felles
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

    /// Videoer coachen har funnet etter tommel ned (loft_tor_videobytte), går foran videoer.json.
    @Published private(set) var byttet: [String: String] =
        (UserDefaults.standard.dictionary(forKey: "videobytte") as? [String: String]) ?? [:]
    /// Øvelser coachen leter etter ny video til nå.
    @Published private(set) var leter: Set<String> = []

    private func videoNokkel(_ navn: String) -> String {
        let s = Self.slug(navn)
        if let k = kart[s], byttet[k] != nil || videoer[k] != nil { return k }
        return s
    }

    func videoID(for navn: String) -> String? {
        let k = videoNokkel(navn)
        return byttet[k] ?? videoer[k]
    }

    /// Kort video med bare denne øvelsen. youtube.com-lenker åpnes i YouTube-appen når den finnes.
    func videoURL(for navn: String) -> URL? {
        videoID(for: navn).flatMap { URL(string: "https://www.youtube.com/watch?v=" + $0) }
    }

    /// Tors tommel opp (1) / ned (-1) per video-ID. Går til loft_tor_videovurdering, der Claude
    /// en gang i uka bytter ut videoene med tommel ned med nye som ligner dem han liker.
    @Published private(set) var tomler: [String: Int] =
        (UserDefaults.standard.dictionary(forKey: "videotomler") as? [String: Int]) ?? [:]

    func vurder(_ navn: String, _ verdi: Int) {
        guard let id = videoID(for: navn) else { return }
        let ny = tomler[id] == verdi ? 0 : verdi   // trykk igjen = angre
        tomler[id] = ny == 0 ? nil : ny
        UserDefaults.standard.set(tomler, forKey: "videotomler")
        Task {
            do {
                if ny == 0 {
                    try await API.rest("loft_tor_videovurdering?video_id=eq.\(id)", metode: "DELETE")
                } else {
                    try await API.rest("loft_tor_videovurdering?on_conflict=owner,video_id", metode: "POST",
                                       body: ["ovelse": navn, "video_id": id, "tommel": ny, "behandlet": false],
                                       prefer: "resolution=merge-duplicates,return=minimal")
                }
            } catch { Feillogg.logg("videovurdering", error.localizedDescription) }
            if ny == -1 { await finnNy(navn, gammel: id) }
        }
    }

    /// Tommel ned: coachen søker opp en ny video med en gang (noen få øre i Claude-kreditt).
    private func finnNy(_ navn: String, gammel: String) async {
        let k = videoNokkel(navn)
        leter.insert(k); defer { leter.remove(k) }
        struct Svar: Decodable { var videoId: String }   // API.dekoder gjør video_id om til videoId
        do {
            let s = try await API.coach(["handling": "ny_video", "ovelse": navn, "nokkel": k, "gammel": gammel], som: Svar.self, tidsfrist: 120)
            byttet[k] = s.videoId
            UserDefaults.standard.set(byttet, forKey: "videobytte")
        } catch { Feillogg.logg("ny video", error.localizedDescription) }
    }

    func leterEtter(_ navn: String) -> Bool { leter.contains(videoNokkel(navn)) }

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
        if Skjermtest.paa { return Bundle.main.url(forResource: fil, withExtension: "jpg") }
        return URL(string: Self.base + fil + ".jpg")
    }

    func hent() async {
        if Skjermtest.paa {
            struct K: Decodable { var bilder: [String: String] }
            struct V: Decodable { var videoer: [String: String] }
            guard !hentet else { return }
            hentet = true
            if let u = Bundle.main.url(forResource: "kart", withExtension: "json"), let d = try? Data(contentsOf: u),
               let k = try? JSONDecoder().decode(K.self, from: d) { kart = k.bilder }
            if let u = Bundle.main.url(forResource: "videoer", withExtension: "json"), let d = try? Data(contentsOf: u),
               let v = try? JSONDecoder().decode(V.self, from: d) { videoer = v.videoer }
            return
        }
        guard !hentet else { return }
        hentet = true
        struct K: Decodable { var bilder: [String: String] }
        guard let (d, _) = try? await URLSession.shared.data(from: URL(string: Self.base + "kart.json")!),
              let k = try? JSONDecoder().decode(K.self, from: d) else {
            // Uten nett: kartet fra sist gjelder, og det prøves igjen om et minutt – ikke først neste gang appen startes
            Task { try? await Task.sleep(for: .seconds(60)); hentet = false }
            return
        }
        kart = k.bilder
        UserDefaults.standard.set(k.bilder, forKey: "illustrasjonskart")
        struct V: Decodable { var videoer: [String: String] }
        if let (vd, _) = try? await URLSession.shared.data(from: URL(string: Self.base + "videoer.json")!),
           let v = try? JSONDecoder().decode(V.self, from: vd) {
            videoer = v.videoer
            UserDefaults.standard.set(v.videoer, forKey: "ovelsesvideoer")
        }
        struct B: Decodable { var nokkel: String; var video_id: String }
        if let d = try? await API.rest("loft_tor_videobytte?select=nokkel,video_id"),
           let rader = try? JSONDecoder().decode([B].self, from: d) {
            byttet = Dictionary(rader.map { ($0.nokkel, $0.video_id) }, uniquingKeysWith: { a, _ in a })
            UserDefaults.standard.set(byttet, forKey: "videobytte")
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
                    let t = bilder.videoID(for: navn).flatMap { bilder.tomler[$0] } ?? 0
                    HStack(spacing: 12) {
                        Link(destination: url) {
                            KnappEtikett(tekst: "Se video", symbol: "play.rectangle.fill", hoyde: 24)
                        }
                        .buttonStyle(.bordered)
                        Spacer()
                        Button { bilder.vurder(navn, 1) } label: {
                            Image(systemName: t == 1 ? "hand.thumbsup.fill" : "hand.thumbsup")
                        }
                        .accessibilityLabel("Bra video")
                        if bilder.leterEtter(navn) {
                            ProgressView().accessibilityLabel("Leter etter ny video")
                        } else {
                            Button { bilder.vurder(navn, -1) } label: {
                                Image(systemName: t == -1 ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                            }
                            .accessibilityLabel("Dårlig video, finn en ny")
                        }
                    }
                    .buttonStyle(.borderless)
                    .font(.title3)
                    .sensoryFeedback(.selection, trigger: t)
                }
            }
        }
        .task { await bilder.hent() }
    }
}
