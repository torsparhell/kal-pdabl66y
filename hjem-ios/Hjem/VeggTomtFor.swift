import SwiftUI

/// Flisa «Tomt for noe?» (Tor 31.12.2026): store knapper for det som går tomt. Ett trykk legger varen på den felles
/// handlelista og viser hake, ett trykk til tar den bort. Haken følger lista, så den er riktig på alle skjermene, og går
/// bort når varen er krysset av i butikken. Varene velges bak blyanten og ligger i flisas `poster`.
///
/// En fysisk knapp senere (ikke laget): den trenger ikke flisa eller appen. Serveren legger den samme raden rett i
/// `hjem_liste` (`liste` = «handle», `tekst` = «Kaffe», `laget_av` = «Knapp»), bare når det ikke alt står en åpen rad med
/// samme tekst, uansett store og små bokstaver (samme regel som `HandleLager.leggTil`). Haken kommer da av seg selv her.
enum TomtFor {
    static let standard = ["Toalettpapir", "Håndsåpe", "Tannkrem", "Kaffe", "Melk", "Egg", "Oppvaskmiddel", "Tørkerull"]

    static func symbol(_ vare: String) -> String {
        let v = vare.lowercased()
        let kjente: [(String, String)] = [
            ("toalettpapir", "toilet.fill"), ("dopapir", "toilet.fill"), ("håndsåpe", "hands.and.sparkles.fill"),
            ("oppvask", "bubbles.and.sparkles.fill"), ("vaskemiddel", "washer.fill"), ("tannkrem", "mouth.fill"),
            ("kaffe", "cup.and.saucer.fill"), ("melk", "waterbottle.fill"), ("egg", "oval.portrait.fill"),
            ("tørk", "scroll.fill"), ("brød", "fork.knife"), ("katt", "cat.fill"), ("batteri", "battery.100percent"),
            ("pære", "lightbulb.fill"), ("søppel", "trash.fill"), ("pose", "bag.fill"),
        ]
        return kjente.first { v.contains($0.0) }?.1 ?? "cart.fill"
    }
}

struct TomtForFlis: View {
    let flis: VeggFlis
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.flisBlekk) private var blekk
    @State private var trykk = 0

    private var varer: [String] { flis.poster ?? TomtFor.standard }
    private var kolonner: Int { flis.b >= 3 ? 6 : flis.b == 2 ? 4 : 2 }

    var body: some View {
        Flis(tittel: "Tomt for noe?", ikon: "basket.fill", farge: .green, farger: VeggFarge.handle) {
            if varer.isEmpty {
                Text("Legg til varer bak blyanten.").font(.title3).foregroundStyle(.secondary)
            } else {
                // Bare hele rader: får ikke alle plass, står «og N til»
                ViewThatFits(in: .vertical) {
                    ForEach((1...((varer.count + kolonner - 1) / kolonner)).reversed(), id: \.self) { rader in
                        rutenett(min(varer.count, rader * kolonner))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .dynamicTypeSize(.large ... .xLarge)
        .sensoryFeedback(.selection, trigger: trykk)
    }

    private func rutenett(_ n: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: kolonner), spacing: 8) {
                ForEach(varer.prefix(n), id: \.self) { knapp($0) }
            }
            if n < varer.count { Text("og \(varer.count - n) til").font(.footnote).foregroundStyle(.secondary) }
        }
    }

    private func knapp(_ vare: String) -> some View {
        let på = lager.varer.contains { $0.tekst.lowercased() == vare.lowercased() }
        return Button {
            trykk += 1
            // Haken er lista slik den er nå: trykk på en hake tar varen bort igjen, med Angre i boblen
            if let v = lager.varer.first(where: { $0.tekst.lowercased() == vare.lowercased() }) { lager.slett(v) }
            else { lager.leggTil(vare) }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: på ? "checkmark.circle.fill" : TomtFor.symbol(vare))
                    .font(.title2)
                    .contentTransition(.symbolEffect(.replace))
                Text(vare).font(.headline).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(på ? Color.white : blekk)
            .padding(.horizontal, 4).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity)
            .background(på ? AnyShapeStyle(Color(red: 0.10, green: 0.52, blue: 0.27)) : AnyShapeStyle(blekk.opacity(0.12)),
                        in: .rect(cornerRadius: 14))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(på ? "\(vare) står på handlelista" : "Legg \(vare) på handlelista")
        .accessibilityHint(på ? "Trykk for å ta den bort" : "")
        .accessibilityAddTraits(på ? .isSelected : [])
    }
}

/// Bak blyanten: varene i flisa. Alt lagres med en gang, og det sist fjernede kan hentes tilbake.
struct TomtForValg: View {
    @Binding var varer: [String]
    @State private var ny = ""
    @State private var fjernet: (vare: String, plass: Int)?

    var body: some View {
        Section("Varer i flisa") {
            ForEach(varer, id: \.self) { v in
                HStack {
                    Label(v, systemImage: TomtFor.symbol(v))
                    Spacer()
                    Button { fjern(v) } label: {
                        Image(systemName: "minus.circle").font(.title3).frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Fjern \(v)")
                }
            }
            .onMove { varer.move(fromOffsets: $0, toOffset: $1) }
            if let f = fjernet {
                Button("Angre: \(f.vare)", systemImage: "arrow.uturn.backward") {
                    varer.insert(f.vare, at: min(f.plass, varer.count))
                    fjernet = nil
                }
            }
        }
        Section {
            HStack {
                // Lukkes siden med noe skrevet i feltet, blir det med
                TextField("Ny vare", text: $ny).onSubmit(leggTil).onDisappear(perform: leggTil)
                Button("Legg til", systemImage: "plus", action: leggTil)
                    .buttonStyle(.borderless)
                    .disabled(ny.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func leggTil() {
        let t = ny.trimmingCharacters(in: .whitespacesAndNewlines)
        ny = ""
        guard !t.isEmpty, !varer.contains(where: { $0.lowercased() == t.lowercased() }) else { return }
        varer.append(t)
        if fjernet?.vare.lowercased() == t.lowercased() { fjernet = nil }
    }

    private func fjern(_ v: String) {
        guard let i = varer.firstIndex(of: v) else { return }
        fjernet = (v, i)
        varer.remove(at: i)
    }
}
