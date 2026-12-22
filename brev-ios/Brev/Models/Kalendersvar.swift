import SwiftUI
import Felles

/// Det som kommer i tillegg i invitasjonskortet (Tor 6.12.2026), delt mellom iPhone og Mac:
/// - svar på en invitasjon du sendte («Kari Nordmann har svart Ja»)
/// - avlyst møte: «Fjern fra kalenderen» når det står der
/// - endret møte etter at du svarte: be om nytt svar
struct InvitasjonsTillegg: View {
    let invitation: Invitation

    @EnvironmentObject var calendar: CalendarStore
    @State private var fjerner = false
    @State private var melding: String?
    @State private var feil: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if invitation.isReply {
                ForEach(Array(invitation.svarene.enumerated()), id: \.offset) { _, s in
                    Label("\(s.navn) har svart \(s.svar.title.lowercased())", systemImage: ikon(s.svar))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(farge(s.svar))
                }
                if invitation.method?.uppercased() == "COUNTER" {
                    Label("Foreslår et nytt tidspunkt (vist over)", systemImage: "clock.arrow.2.circlepath")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
            }
            if invitation.endretEtterSvar && !invitation.isCancelled {
                Label("Møtet er endret etter at du svarte. Svar på nytt, så blir kalenderen oppdatert.",
                      systemImage: "exclamationmark.arrow.circlepath")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if invitation.isCancelled {
                if let melding {
                    Label(melding, systemImage: "calendar.badge.minus")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.green)
                } else if calendar.avlystHendelse(invitation) != nil {
                    Button(role: .destructive) {
                        fjern()
                    } label: {
                        HStack(spacing: 6) {
                            if fjerner { ProgressView().controlSize(.small) }
                            KnappEtikett(tekst: "Fjern fra kalenderen", symbol: "calendar.badge.minus", hoyde: 32)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(fjerner)
                } else {
                    Label("Står ikke i kalenderen din", systemImage: "checkmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            if let feil {
                Label(feil, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
        .sensoryFeedback(.success, trigger: melding)
        .task(id: invitation.uid) {
            if invitation.isCancelled { await calendar.oppdaterFersk(around: invitation.start) }
        }
    }

    private func fjern() {
        fjerner = true
        feil = nil
        Task {
            do {
                let navn = try await calendar.fjernAvlyst(invitation)
                withAnimation(.snappy) { melding = navn.isEmpty ? "Tatt ut av kalenderen" : "Tatt ut av «\(navn)»" }
            } catch {
                feil = "Fikk ikke fjernet møtet: " + MailStore.describe(error)
            }
            fjerner = false
        }
    }

    private func ikon(_ r: Invitation.Response) -> String {
        switch r {
        case .accepted: return "checkmark.circle.fill"
        case .tentative: return "questionmark.circle.fill"
        case .declined: return "xmark.circle.fill"
        }
    }

    private func farge(_ r: Invitation.Response) -> Color {
        switch r {
        case .accepted: return .green
        case .tentative: return .orange
        case .declined: return .secondary   // som MoteSvarLinje: rødt stresser (gk-brev-3-17)
        }
    }
}
