// Skisse 2: alle globale brytere. Lagres i det du trykker. Det som bare gjelder ett nettsted, ligger i menyen
// i Safari og under Nettsteder.
import SwiftUI

struct VerktoySkjerm: View {
    @EnvironmentObject var lager: Lager

    var body: some View {
        RoListe {
            Section("Les roligere") {
                bryter("Mørk modus", "moon", $lager.innst.morkPaa, merknad: "Følger systemet")
                bryter("Avvis kapselspørsmål", "hand.raised", $lager.innst.kapsler)
                bryter("Nyhetsbrev og mas", "envelope.badge.shield.half.filled", $lager.innst.mas)
                bryter("Innloggingsbokser", "person.crop.circle.badge.xmark", $lager.innst.innlogging)
                bryter("Plagsom reklame og animasjoner", "rectangle.slash", $lager.innst.reklame)
            }
            Section("Fokus") {
                bryter("Hopp over sponsorinnslag", "forward.end", $lager.innst.sponsor, merknad: "YouTube i Safari")
                if lager.innst.sponsor {
                    bryter("Hopp over intro", "backward.end", $lager.innst.sponsorIntro)
                    bryter("Hopp over avslutning", "flag.checkered", $lager.innst.sponsorSlutt)
                    bryter("Hopp over egenreklame", "megaphone", $lager.innst.sponsorEgen)
                    bryter("Hopp over «lik og abonner»", "hand.thumbsup", $lager.innst.sponsorMas)
                }
                bryter("Skjul Shorts og Reels", "play.rectangle.on.rectangle", $lager.innst.kortvideo)
                bryter("Stopp endeløs rulling", "arrow.down.to.line", $lager.innst.rulling)
            }
#if os(iOS)
            Section("Indre skjerm") {
                NavigationLink {
                    IndreSkjerm()
                } label: {
                    LabeledContent {
                        Text(IndreVisning.navn(lager.innst.indre))
                    } label: {
                        Label("Visning", systemImage: "rectangle.split.2x1")
                    }
                }
            }
#endif
        }
        .navigationTitle("Verktøy")
        .refreshable { lager.hentPaaNytt() }
    }

    private func bryter(_ tittel: String, _ ikon: String, _ verdi: Binding<Bool>, merknad: String? = nil) -> some View {
        Toggle(isOn: verdi) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tittel).fixedSize(horizontal: false, vertical: true)
                    if let merknad { Text(merknad).font(.footnote).foregroundStyle(.secondary) }
                }
            } icon: {
                Image(systemName: ikon)
            }
        }
        .sensoryFeedback(.selection, trigger: verdi.wrappedValue)
    }
}
