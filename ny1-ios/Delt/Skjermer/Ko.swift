import SwiftUI

/// Meldingene som venter til svaret er ferdig: stiplet grønn ramme, med «Send nå» og krysset synlig
struct KoListe: View {
    let ramme: Ramme
    let samtale: String
    let vis: (Vedlegg) -> Void
    private var motor: Motor { ramme.motor }

    var body: some View {
        ForEach(motor.ko[samtale] ?? []) { k in kort(k) }
    }

    private func kort(_ k: Koet) -> some View {
        VStack(alignment: .trailing, spacing: 6) {
            ForEach(k.utkast.vedlegg.indices, id: \.self) { i in
                Button { vis(k.utkast.vedlegg[i]) } label: { Vedleggsbrikke(vedlegg: k.utkast.vedlegg[i]) }.buttonStyle(.plain)
            }
            if !k.utkast.tekst.isEmpty { Text(k.utkast.tekst).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
            HStack(spacing: 4) {
                Label("Venter", systemImage: "clock").font(.footnote.weight(.semibold)).foregroundStyle(.tint)
                Spacer(minLength: 8)
                Liten("Send nå", "arrow.up") { sendNaa(k) }
                Button { fjern(k) } label: { Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Ta bort meldingen som venter").help("Ta bort")
            }
        }
        .padding(.leading, 14).padding(.trailing, 6).padding(.top, 9)
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
        .frame(maxWidth: 560)
        .padding(.leading, 36).frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func sendNaa(_ k: Koet) {
        if motor.koSendNaa(k.id, i: samtale) { return }
        ramme.boble = Boble(tekst: !motor.koblet ? "Sendes når PC-en svarer" : "Sendes når en modell er klar")
    }
    private func fjern(_ k: Koet) {
        guard let angre = motor.koFjern(k.id, i: samtale) else { return }
        ramme.boble = Boble(tekst: "Meldingen er tatt bort", angre: angre)
    }
}
