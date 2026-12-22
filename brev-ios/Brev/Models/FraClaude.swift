import SwiftUI

/// «Fra Claude» (Tor 15.12.2026, godkjent skisse): en egen mappe – en utboks for forslag – med utkastene
/// Claude har laget. KI-knappen i søylen (Mac: verktøylinja) og raden i ☰/postkassemenyen åpner den.
/// Øverst et blått kort med antallet; hvert utkast er et kort med mottaker, emne, hvorfor Claude laget det
/// og vedlegg. Trykk åpner utkastet i skrivevinduet, sveip (Mac: høyreklikk) forkaster det med angre-boble;
/// kladden slettes først når angre-fristen er ute. Felles for iPhone og Mac.
struct FraClaudeView: View {
    @ObservedObject var store = ClaudeUtkastStore.shared
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    /// Åpner utkastet i skrivevinduet
    let apne: (ClaudeUtkastStore.Treff) -> Void

    var body: some View {
        List {
            Section {
                topp
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 4, trailing: 12))
            }
            Section {
                ForEach(store.treff) { t in
                    Button { apne(t) } label: { kort(t) }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 5, leading: 12, bottom: 5, trailing: 12))
                        // Ikke helt sveip: Forkast sletter kladden for godt når angre-fristen er ute (feiljakt 2026-12-16)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) { store.forkast(t, mail: mail) } label: {
                                Label("Forkast", systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button { apne(t) } label: { Label("Åpne", systemImage: "square.and.pencil") }
                            Button(role: .destructive) { store.forkast(t, mail: mail) } label: {
                                Label("Forkast utkastet", systemImage: "trash")
                            }
                        }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable { await store.oppdater(mail: mail, kontoer: accounts.active, tving: true) }
        .task { await store.oppdater(mail: mail, kontoer: accounts.active, tving: true) }
        .overlay {
            if store.treff.isEmpty {
                ContentUnavailableView("Ingen forslag nå", systemImage: "sparkles",
                                       description: Text("Utkast Claude lager til deg, dukker opp her."))
            }
        }
        .overlay(alignment: .bottom) { AngreBoble(angre: $store.angre) }
        // Feilbanner øverst med «Prøv igjen», ikke en boks som må trykkes bort (gk-brev-3-07). Logget i app_feil.
        .overlay(alignment: .top) {
            if let feil = store.forkastFeil {
                Feilbanner(tjeneste: "Fra Claude", kode: "FORKAST", melding: feil,
                           handling: {
                               store.forkastFeil = nil
                               if let t = store.forkastFeiletTreff { store.forkastFeiletTreff = nil; store.forkast(t, mail: mail) }
                           },
                           lukk: { store.forkastFeil = nil; store.forkastFeiletTreff = nil })
            }
        }
    }

    /// Det blå kortet øverst: hvor mange utkast som venter
    private var topp: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Theme.accent)
                Image(systemName: "sparkles").font(.title3.weight(.semibold)).foregroundStyle(.white)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("Fra Claude").font(.title3.weight(.semibold)).foregroundStyle(.white)
                Text(antallTekst).font(.subheadline).foregroundStyle(.white.opacity(0.8))
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [Theme.accent.opacity(0.95), Theme.accent.opacity(0.55)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
    }

    private var antallTekst: String {
        switch store.treff.count {
        case 0: return "Ingen utkast venter"
        case 1: return "1 utkast venter på deg"
        default: return "\(store.treff.count) utkast venter på deg"
        }
    }

    private func kort(_ t: ClaudeUtkastStore.Treff) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Til \(mottaker(t))").font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if let d = ClaudeUtkastStore.dato(t.rad.laget) {
                    Text(d.formatted(.relative(presentation: .named))).font(.caption).foregroundStyle(.secondary)
                }
            }
            Text(t.rad.emne.isEmpty ? "(uten emne)" : t.rad.emne).font(.body)
                .fixedSize(horizontal: false, vertical: true)
            if let grunn = t.rad.grunn, !grunn.isEmpty {
                Label(grunn, systemImage: "lightbulb")
                    .font(.footnote).foregroundStyle(Theme.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                if t.item.hasAttachments {
                    Label("Vedlegg", systemImage: "paperclip")
                }
                Text(t.rad.konto)
            }
            .font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.background.secondary)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.accent.opacity(0.45), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Åpner utkastet")
    }

    private func mottaker(_ t: ClaudeUtkastStore.Treff) -> String {
        let til = MailItem.all(t.item.info.toAddresses)
        if let a = til.first(where: { t.rad.mottakere.contains($0.address.lowercased()) }) ?? til.first {
            if let n = a.name, !n.isEmpty { return "\(n) (\(a.address))" }
            return a.address
        }
        return t.rad.til
    }
}
