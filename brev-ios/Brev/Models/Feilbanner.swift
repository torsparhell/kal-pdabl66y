import SwiftUI

/// Feilbanneret øverst (designgjennomgang 20.12.2026, regel 13.12.2026): ikke popup, men et banner som sier
/// hvilken tjeneste som feilet, feilkoden, meldingen, «Prøv igjen» og × – som Feilbanner på Windows.
/// Rolig farge (rav-gult merke), aldri rødt. Feilen er alt lagret i app_feil når den vises.
/// Brukes på iPhone og Mac (fila ligger i Models, som Mac-appen deler).
struct Feilbanner: View {
    let tjeneste: String
    let kode: String
    let melding: String
    /// Teksten på knappen; standard «Prøv igjen»
    var knapp = "Prøv igjen"
    let handling: () -> Void
    let lukk: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color(red: 0.91, green: 0.64, blue: 0.24))
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(tjeneste) · feilkode \(kode)")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(melding)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Button(knapp, action: handling)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
            Button(action: lukk) {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Skjul feilmeldingen")
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

extension View {
    /// Feilbanneret for MailStore.actionError øverst i vinduet, i stedet for popupen «Det gikk ikke».
    func brevFeilbanner(_ mail: MailStore) -> some View {
        overlay(alignment: .top) {
            if let feil = mail.actionError {
                Feilbanner(tjeneste: mail.feilTjeneste, kode: mail.feilKode, melding: feil,
                           handling: { Task { await mail.provIgjenEtterFeil() } },
                           lukk: { withAnimation { mail.actionError = nil } })
            }
        }
        .animation(.easeOut(duration: 0.25), value: mail.actionError)
    }
}
