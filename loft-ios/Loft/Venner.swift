import Felles
import SwiftUI

/// Venner: økter folk har valgt å dele med deg (og dine egne delte), med kudos.
/// Ingen ser noe før eieren selv har slått på deling (trening_deling skrives bare av den som deler).
struct Venner: View {
    @EnvironmentObject var lager: Lager

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if lager.delte.allSatisfy({ $0.eier == API.minId() }) {
                        Kort {
                            VStack(spacing: 6) {
                                Image(systemName: "person.2").font(.title2).foregroundStyle(Farge.dempet)
                                Text("Ingen deler med deg ennå")
                                Text("Når noen slår på deling i sin app, kommer øktene deres her, og du kan gi kudos.")
                                    .font(.caption).foregroundStyle(Farge.dempet).multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                    }
                    ForEach(lager.delte) { o in kort(o) }
                }
                .padding(16)
            }
            .background(Farge.bakgrunn)
            .huskerRullested("venner")
            .refreshable { await lager.hentVenner() }
            .navigationTitle("Venner")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink { VenneListe() } label: { Label("Venneliste", systemImage: "person.2.badge.gearshape") }
                        .badge(lager.forespurt.count)
                }
                ToolbarItem(placement: .bottomBar) {
                    ShareLink(item: "Jeg logger treningen i Løft. Legg meg til som venn, så kan vi gi hverandre kudos. Vennekoden min: \(API.minId()?.uuidString ?? "")") {
                        Label("Inviter", systemImage: "person.badge.plus")
                    }
                }
            }
            .task { await lager.hentVenner(); await lager.hentDeling() }
        }
    }

    private func kort(_ o: DeltOkt) -> some View {
        let meg = o.eier == API.minId()
        let gitt = lager.mineKudos.contains(o.id)
        // Hvem det er, ikke bare «Venn» (gk 21.12.2026): forbokstaven i ringen og navnet i overskriften.
        let hvem = meg ? "Du" : (lager.navn[o.eier].flatMap { $0.isEmpty ? nil : $0 } ?? "Venn")
        return Kort {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(meg ? "Du" : String(hvem.prefix(1)).uppercased()).font(.caption.weight(.semibold))
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)   // ringen er fast: «Du» skal aldri bli prikker
                        .frame(width: 32, height: 32).background(Farge.kort2, in: Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(hvem) · \(o.sammendrag.navn ?? "Økt") · \(o.sammendrag.minutter ?? 0) min").font(.subheadline.weight(.semibold))
                        Text(o.tid.formatted(.relative(presentation: .named))).font(.caption).foregroundStyle(Farge.dempet)
                    }
                    Spacer()
                    if let r = o.sammendrag.rekorder, r > 0 { Pille(tekst: "\(r)", symbol: "trophy", farge: Farge.rekordBunn, tekstfarge: Farge.rekord) }
                }
                Text(Format.tonn(o.sammendrag.kg ?? 0))
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(Farge.paaHandling)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Farge.handling, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                HStack {
                    Text(meg ? "Synlig for venner du har godtatt" : "\(o.sammendrag.sett ?? 0) sett").font(.caption).foregroundStyle(Farge.dempet)
                    Spacer()
                    if !meg {
                        Button { lager.kudos(o) } label: {
                            KnappEtikett(tekst: gitt ? "Kudos gitt" : "Kudos", symbol: gitt ? "heart.fill" : "heart", hoyde: 24)
                        }
                        .font(.subheadline)
                        .buttonStyle(.bordered)
                        .tint(Farge.rekord)
                        .sensoryFeedback(.impact, trigger: gitt)
                    }
                }
            }
        }
    }
}
