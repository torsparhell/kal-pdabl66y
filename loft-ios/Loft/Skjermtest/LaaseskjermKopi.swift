// Kopi av LoftWidgets.swift (bare i grenen skjermbilder/loft-ios), så låseskjermen kan fotograferes.
import AppIntents
import SwiftUI

private let oransje = Color(red: 1, green: 0.478, blue: 0.102)
private let mint = Color(red: 0.204, green: 0.878, blue: 0.631)
private let lilla = Color(red: 0.608, green: 0.549, blue: 1)

private func kg(_ v: Double) -> String {
    v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
}

struct Laaseskjerm: View {
    var s: OktAktivitet.ContentState
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Løft", systemImage: "dumbbell.fill").foregroundStyle(oransje)
                Spacer()
                Text("\(s.ovelse) · sett \(s.sett) av \(s.av)").font(.caption).foregroundStyle(.secondary)
            }
            .font(.caption)
            HStack(alignment: .firstTextBaseline) {
                if let h = s.hvileSlutt, h > .now {
                    Text("Hvile ")
                    Text(timerInterval: Date.now...h, countsDown: true).monospacedDigit().foregroundStyle(mint)
                } else {
                    Text("\(kg(s.kg)) kg × \(s.reps)").foregroundStyle(oransje)
                }
                Spacer()
                if let p = s.puls { Label("\(p)", systemImage: "heart.fill").font(.subheadline).foregroundStyle(mint) }
            }
            .font(.title2.weight(.semibold))
            Knapper(s: s)
            if let sang = s.sang {
                HStack(spacing: 10) {
                    Image(systemName: "music.note").foregroundStyle(.secondary)
                    Text(sang).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(intent: SpotifyIntent("forrige")) { Image(systemName: "backward.fill") }
                    Button(intent: SpotifyIntent("pause")) { Image(systemName: "playpause.fill") }
                    Button(intent: SpotifyIntent("neste")) { Image(systemName: "forward.fill") }
                }
                .buttonStyle(.plain)
                .font(.caption)
            }
        }
        .padding(14)
    }
}

struct Knapper: View {
    var s: OktAktivitet.ContentState
    var body: some View {
        HStack(spacing: 8) {
            if let h = s.hvileSlutt, h > .now {
                Button(intent: HvilePlussIntent()) { Text("+15 s").frame(maxWidth: .infinity) }
                Button(intent: CoachIntent()) {
                    HStack(spacing: 4) { Image(systemName: s.coachLytter ? "waveform" : "mic.slash"); Text(s.coachLytter ? "Lytter" : "Coach av") }.fixedSize().frame(maxWidth: .infinity)
                }
                .tint(lilla)
                Button(intent: KlarIntent()) { Text("Klar").frame(maxWidth: .infinity) }.tint(oransje)
            } else {
                Button(intent: CoachIntent()) {
                    HStack(spacing: 4) { Image(systemName: s.coachLytter ? "waveform" : "mic.slash"); Text(s.coachLytter ? "Lytter" : "Coach av") }.fixedSize().frame(maxWidth: .infinity)
                }
                .tint(lilla)
                Button(intent: SettFerdigIntent()) { HStack(spacing: 4) { Image(systemName: "checkmark"); Text("Sett ferdig") }.fixedSize().frame(maxWidth: .infinity) }.tint(oransje)
            }
        }
        .buttonStyle(.bordered)
        .font(.subheadline)
    }
}
