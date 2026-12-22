import SwiftUI
import SwiftMail

/// Fakturaen i åpen e-post (Tor 22.12.2026, tegnet skisse): én flat seksjon med tynn linje over og under, uten farget boks.
/// Rad 1: filene, trykk åpner. Rad 2: «→ Send til Fiken» · «Betal» · ×. Felles for iPhone og Mac.
struct FikenSeksjon: View {
    let item: MailItem
    let files: [MessagePart]
    /// Åpner et vedlegg. nil (Mac): filene står alt i vedleggsraden i vinduet, og vises ikke én gang til her
    var apne: ((MessagePart) -> Void)?

    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var settings: SettingsStore
    @ObservedObject private var regninger = Regninger.delt
    @Environment(\.dynamicTypeSize) private var tekststorrelse
    @State private var sender = false
    /// Svar rett her, der du trykket (Tor 4.12.2026: ingen respons på «Send til Fiken»)
    @State private var feil: String?
    @State private var visAlle = false
    @State private var spørAdresse = false
    @State private var adresse = ""

    /// Skal seksjonen vises for denne e-posten?
    static func vises(_ item: MailItem) -> Bool { Fiken.sentDate(item) != nil || Fiken.looksLikeInvoice(item) }

    private var erLenke: Bool { FikenLenkefaktura.gjelder(item) }
    private var jobber: Bool { sender || mail.senderTilFiken.contains(item.id) }
    private var kanBetales: Bool { BetalIFiken.gjelder(item) }
    private var registrert: Bool { regninger.perMelding[BetalIFiken.mid(item)] != nil }

    /// Det som skiller særtilfellene fra en vanlig faktura
    private var slag: String? {
        if Fiken.erKontingentfordeling(item) { return "Kontingentfordeling: bilag til kontingenten fra forbundet" }
        if Fiken.erUtgiftsdekning(item) { return "Utlegg med kvitteringer" }
        if erLenke { return "Faktura som nettside: PDF-en hentes fra lenka" }
        return nil
    }

    var body: some View {
        let _ = mail.fikenSent
        VStack(alignment: .leading, spacing: 4) {
            if let slag {
                Text(slag).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            filer
            handlinger
            if let feil {
                Label(feil, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .modifier(FlatSeksjon())
        .task(id: item.id) { await mail.sjekkFikenSendt(item, files) }
        #if os(iOS)
        .fikenAdresseSpørsmål(vis: $spørAdresse, adresse: $adresse) {
            settings.fikenAddress = adresse.trimmingCharacters(in: .whitespaces)
            if settings.fikenOn { send() }
        }
        #endif
        .sensoryFeedback(.error, trigger: feil) { _, ny in ny != nil }
        .sensoryFeedback(.success, trigger: Fiken.sentDate(item) != nil) { _, ny in ny }
    }

    // MARK: Rad 1

    @ViewBuilder private var filer: some View {
        if erLenke {
            HStack(spacing: 6) {
                Image(systemName: "link")
                Text(FikenLenkefaktura.filnavn(item)).fixedSize(horizontal: false, vertical: true)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        if let apne, !files.isEmpty {
            if files.count > 3, !visAlle {
                Button { withAnimation(.snappy) { visAlle = true } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "paperclip")
                        Text("\(files.count) vedlegg")
                        Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Viser alle vedleggene")
            } else {
                FikenFiler(files: files, apne: apne)
            }
        }
    }

    // MARK: Rad 2

    private var handlinger: some View {
        // De største tekststørrelsene: under hverandre. Samme visninger, så et åpent ark ikke lukkes
        let stabel = tekststorrelse.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return stabel {
            if let sendt = Fiken.sentDate(item) {
                // Er regningen registrert, sier betalingsstatusen det samme og mer
                if !(kanBetales && registrert) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("Sendt til Fiken \(sendt.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "nb_NO"))))")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)
                    .frame(minHeight: 44)
                }
            } else {
                Button { send() } label: {
                    FikenKnappEtikett(tekst: jobber ? "Sender" : "Send til Fiken", symbol: "arrow.right", fylt: true, venter: jobber)
                }
                .buttonStyle(.plain)
                .disabled(jobber)
                .accessibilityLabel(jobber ? "Sender til Fiken" : "Send til Fiken")
            }
            if kanBetales { BetalIFikenRad(item: item, files: files) }
            if !tekststorrelse.isAccessibilitySize { Spacer(minLength: 0) }
            if Fiken.sentDate(item) == nil {
                Button { mail.dismissFiken(item) } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(jobber)
                .accessibilityLabel("Ikke faktura")
                .help("Ikke faktura")
            }
        }
    }

    /// Sender, og viser hvordan det gikk her i stedet for i innboksen bak
    private func send() {
        guard !jobber else { return }
        feil = nil
        #if os(iOS)
        guard settings.fikenOn else {
            adresse = settings.fikenAddress
            spørAdresse = true
            return
        }
        #endif
        sender = true
        Task {
            await mail.sendToFiken(item)
            sender = false
            // Mangler adressen på Mac, spør hovedvinduet om den
            guard mail.fikenAddressPrompt == nil else { return }
            if Fiken.sentDate(item) == nil {
                feil = mail.actionError ?? "Fakturaen ble ikke sendt."
                mail.actionError = nil
            }
        }
    }
}

/// Filene i seksjonen: binders og navnet i blått, og det som alt er lest i fila under («Faktura … · Ført i Fiken»)
private struct FikenFiler: View {
    let files: [MessagePart]
    let apne: (MessagePart) -> Void
    @ObservedObject private var fakta = VedleggFakta.delt
    @State private var shaer: [Int: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(files.enumerated()), id: \.offset) { nr, fil in
                let navn = VedleggMerke.lesbart(fil.suggestedFilename, type: fil.contentType)
                let info = shaer[nr].flatMap { fakta.linje($0) }
                Button { apne(fil) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "paperclip")
                            Text(navn).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.subheadline)
                        .foregroundStyle(Theme.accent)
                        if let info {
                            Text(info).font(.caption).foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: files.count == 1 ? 44 : 36, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Vedlegg: \(navn)" + (info.map { ". \($0)" } ?? ""))
            }
        }
        .task(id: files.map(\.suggestedFilename)) {
            let deler = files
            shaer = await VedleggFakta.shaer(deler)
            await VedleggFakta.delt.hent(Array(shaer.values))
        }
    }
}

/// Knappene i seksjonen: 40 pt høye, 44 pt trykkflate. Fylt = hovedhandlingen, ellers kantlinje.
struct FikenKnappEtikett: View {
    let tekst: String
    let symbol: String
    var fylt = false
    var venter = false

    var body: some View {
        HStack(spacing: 6) {
            if venter { ProgressView().controlSize(.small).tint(fylt ? .white : nil) } else { Image(systemName: symbol) }
            Text(tekst).fontWeight(.semibold)
        }
        .font(.subheadline)
        .foregroundStyle(fylt ? Color.white : Theme.accent)
        .fixedSize()
        .padding(.horizontal, 14)
        #if os(iOS)
        .frame(minHeight: 40)
        #else
        .frame(minHeight: 28)
        #endif
        .background { if fylt { Capsule().fill(FikenILista.bunn.opacity(venter ? 0.7 : 1)) } }
        .overlay { if !fylt { Capsule().strokeBorder(Theme.accent.opacity(0.5), lineWidth: 1) } }
        #if os(iOS)
        .frame(minHeight: 44)
        #endif
        .contentShape(Rectangle())
    }
}

/// Flat seksjon øverst i e-posten: tynn linje over og under, ingen farge og ingen boks (Tor 22.12.2026)
struct FlatSeksjon: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { Divider() }
            .overlay(alignment: .bottom) { Divider() }
    }
}
