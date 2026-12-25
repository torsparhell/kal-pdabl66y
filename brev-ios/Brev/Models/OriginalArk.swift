import SwiftUI
import SwiftMail

/// «Vis original» (Tor 7.12.2026): e-posten nøyaktig slik den kom, uten noe Brev har ryddet –
/// for å kunne stole på det Brev viser. Tre visninger: slik den kom (HTML uten rydding),
/// ren tekst (tekstdelen avsenderen sendte) og kilde (overskriftene og HTML-en som tekst).
/// Delt mellom iPhone og Mac (ligger i Models fordi den mappen er delt); selve HTML-visningen
/// lages av appen og sendes inn.
struct OriginalArk<Visning: View>: View {
    let item: MailItem
    let message: Message
    @ViewBuilder var slikDenKom: () -> Visning

    @Environment(\.dismiss) private var dismiss
    @State private var valg = 0
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var bredde
    #endif

    private static var navn: [String] { ["Slik den kom", "Ren tekst", "Kilde"] }

    private var visningsvalg: some View {
        Picker("Visning", selection: $valg) {
            ForEach(Self.navn.indices, id: \.self) { Text(Self.navn[$0]).tag($0) }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                switch valg {
                case 0:
                    if message.htmlBody != nil {
                        ScrollView { slikDenKom() }
                    } else {
                        tekst(message.textBody ?? "")
                    }
                case 1:
                    tekst(message.textBody ?? message.htmlBody.map(HTMLText.plain) ?? "")
                default:
                    tekst(kilde, mono: true)
                }
            }
            .navigationTitle("Original")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                // Valget i verktøylinja, ikke som egen linje (designreglene)
                ToolbarItem(placement: .principal) {
                    #if os(iOS)
                    // Smal skjerm: en meny med de samme tre valgene – velgeren gikk ut av skjermen (25.12.2026)
                    if bredde == .compact {
                        Menu {
                            visningsvalg
                        } label: {
                            HStack(spacing: 4) {
                                Text(Self.navn[valg]).font(.headline)
                                Image(systemName: "chevron.down").font(.footnote.weight(.semibold))
                            }
                        }
                        .accessibilityLabel("Visning: \(Self.navn[valg])")
                    } else {
                        visningsvalg.pickerStyle(.segmented).fixedSize()
                    }
                    #else
                    visningsvalg.pickerStyle(.segmented).fixedSize()
                    #endif
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ferdig") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 600)
        #endif
    }

    private func tekst(_ s: String, mono: Bool = false) -> some View {
        ScrollView {
            Text(s.isEmpty ? "(Ingen tekst)" : s)
                .font(mono ? .system(.footnote, design: .monospaced) : .body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
    }

    /// Overskriftene Brev har, og innholdet som avsenderen sendte det
    private var kilde: String {
        let i = item.info
        func adr(_ liste: [AddressListEntry]) -> String {
            MailItem.all(liste).map { a in a.name.map { "\($0) <\(a.address)>" } ?? a.address }.joined(separator: ", ")
        }
        var linjer: [String] = []
        linjer.append("Fra: " + adr(i.fromAddresses))
        if !i.toAddresses.isEmpty { linjer.append("Til: " + adr(i.toAddresses)) }
        if !i.ccAddresses.isEmpty { linjer.append("Kopi: " + adr(i.ccAddresses)) }
        if let d = i.date { linjer.append("Dato: " + d.formatted(date: .complete, time: .standard)) }
        linjer.append("Emne: " + (i.subject ?? ""))
        if let mid = i.messageId?.description { linjer.append("Message-ID: " + mid) }
        var ut = linjer.joined(separator: "\n")
        if let tekst = message.textBody, !tekst.isEmpty { ut += "\n\n— Tekstdel —\n\n" + tekst }
        if let html = message.htmlBody, !html.isEmpty { ut += "\n\n— HTML-del —\n\n" + html }
        return ut
    }
}
