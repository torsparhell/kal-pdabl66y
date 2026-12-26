import SwiftUI
import Felles
// balanse-ok: tre «⌘[» i kommentarer og tekst er fjernet sammen med tilbake-knappen
// balanse-ok: ny i denne pushen – tegnene som forsvant, sto i tekst og kommentarer (prøvebygget er grønt)
import AppKit

// «Magasin» – et alternativt design for hovedvinduet på Mac, som Tor kan teste og bytte til med én knapp
// i verktøylinja (Tor 13.12.2026). Ingen venstremeny, mørkeblå topp over hele vinduet, emnene i serif,
// innbokslista til venstre og e-posten til høyre (Tor 23.12.2026, tegnet skisse).
// Lista er den samme som i Klassisk (samme rader, sveip, høyreklikk og dato-skiller I dag / I går /
// Denne uken …) – bare skriften, luften og toppen er annerledes. Postkassene ligger i tittelmenyen
// («Innboks ⌄»), som på iPhone. Klassisk er standard.

enum BrevDesign: String, CaseIterable, Identifiable {
    case klassisk, magasin
    static let nokkel = "brev.mac.design"
    var id: String { rawValue }
    var navn: String { self == .magasin ? "Magasin" : "Klassisk" }
    var symbol: String { self == .magasin ? "newspaper" : "rectangle.split.3x1" }
}

enum Magasin {
    /// Mørkeblå topp (#042C53), lik i lys og mørk modus – Brevs blå, slik Møter har indigo
    static let blekk = Color(red: 0.016, green: 0.173, blue: 0.325)
    /// Lys blå tekst på den mørke toppen (#B5D4F4)
    static let lys = Color(red: 0.710, green: 0.831, blue: 0.957)
    static func serif(_ storrelse: CGFloat, _ vekt: Font.Weight = .regular) -> Font {
        .system(size: storrelse, weight: vekt, design: .serif)
    }
}

private struct BrevMagasinNokkel: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Satt i Magasin-designet, så lista og leseren kan bruke serif og mer luft
    var brevMagasin: Bool {
        get { self[BrevMagasinNokkel.self] }
        set { self[BrevMagasinNokkel.self] = newValue }
    }
}

/// Bryteren i verktøylinja: to knapper side om side, som visningsvalget i Finder (Tor 13.12.2026)
struct DesignBryter: View {
    @AppStorage(BrevDesign.nokkel) private var design = BrevDesign.klassisk.rawValue
    var body: some View {
        Picker("Design", selection: $design) {
            ForEach(BrevDesign.allCases) { d in
                Label(d.navn, systemImage: d.symbol).tag(d.rawValue)
            }
        }
        .pickerStyle(.segmented)
        .labelStyle(.iconOnly)
        .help("Bytt mellom Klassisk og Magasin (⇧⌘M)")
        .accessibilityLabel("Design")
    }
}

/// Hovedvinduet i Magasin: blå topp over hele bredden, lista til venstre og e-posten til høyre
/// (Tor 23.12.2026: «mer helhetlig, og beholder listen over e-poster til venstre»)
struct MagasinVindu: View {
    @ObservedObject private var claudeUtkastListe = ClaudeUtkastStore.shared
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var state: MacState
    @Environment(\.openWindow) private var openWindow
    /// Antall rader i lista, meldt fra MessageListView
    @State private var antall = 0

    static let listeBredde: CGFloat = 340

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 0) {
                MagasinTopp(postkasse: postkasseNavn, antall: antall)
                    .frame(width: Self.listeBredde)
                if let item = valgt {
                    MagasinEpostTopp(item: item)
                } else {
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Magasin.blekk)
            HStack(spacing: 0) {
                Group {
                    if state.sidebar == .outbox {
                        MacOutboxView()
                    } else if state.sidebar == .oppfolging {
                        MacOppfolgingView()
                    } else {
                        MessageListView()
                    }
                }
                .frame(width: Self.listeBredde)
                Divider()
                ReaderContainer()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.background)
            }
        }
        .onPreferenceChange(MagasinAntallNokkel.self) { antall = $0 }
        .environment(\.brevMagasin, true)
        // Verktøylinja i samme blå, så toppen henger sammen og tittelen kan leses
        .toolbarBackground(Magasin.blekk, for: .windowToolbar)
        .toolbarBackgroundVisibility(.visible, for: .windowToolbar)
        .toolbarColorScheme(.dark, for: .windowToolbar)
        .toolbarTitleMenu { postkasseMeny }
        // Mappene til «Egne mapper» i menyen hentes i bakgrunnen (forslag 20.12.2026)
        .task { for k in accounts.active { state.hentMapper(mail, for: k.id) } }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                // Fra sidemenyen i Klassisk: hent ny e-post, med hjul mens den hentes
                if mail.isLoading {
                    ProgressView().controlSize(.small).help("Henter e-post")
                } else {
                    Button { Task { await mail.refresh() } } label: {
                        Label("Hent ny e-post", systemImage: "arrow.clockwise")
                    }
                    .help("Hent ny e-post (⇧⌘N)")
                }
            }
        }
    }

    /// E-posten som vises til høyre (ingen topp når ingen eller flere er valgt)
    private var valgt: MailItem? {
        let valgte = state.selection.compactMap { mail.item($0) }
        return valgte.count == 1 ? valgte.first : nil
    }

    private var postkasseNavn: String {
        switch state.sidebar {
        case .inbox(let id): return id.flatMap { accounts.account($0)?.label } ?? "Innboks"
        case .pinned: return "Festet"
        case .snoozed: return "Utsatt"
        case .vip: return "VIP"
        case .unread: return "Ulest"
        case .outbox: return "Utboks"
        case .oppfolging: return "Venter på svar"
        case .filter(let id): return settings.filters.first { $0.id == id }?.name ?? "Filter"
        case .folder(let f), .accountFolder(_, let f): return f.title
        case .egenMappe(_, let navn): return navn.split(separator: "/").last.map(String.init) ?? navn
        case nil: return "Innboks"
        }
    }

    /// Det samme som sidemenyen i Klassisk, som tittelmeny («Innboks ⌄») – som ☰ på iPhone
    @ViewBuilder
    private var postkasseMeny: some View {
        velg(.inbox(nil), "Alle innbokser", "tray.2", antall: mail.tallUlesteInnboks(nil))
        velg(.pinned, "Festet", "pin")
        velg(.vip, "VIP", "star")
        velg(.snoozed, "Utsatt (\(mail.tallValgt(i: .snoozed, bareUleste: false)))", "clock")
        velg(.oppfolging, "Venter på svar (\(OppfolgingStore.shared.all.count))", "bell")
        if !mail.utboksliste.isEmpty {
            velg(.outbox, "Utboks", "tray.and.arrow.up", antall: mail.utboksliste.filter { $0.delivered != true }.count)
        }
        if !claudeUtkastListe.treff.isEmpty {
            Button { state.visFraClaude = true } label: {
                Label("Fra Claude (\(claudeUtkastListe.treff.count))", systemImage: "sparkles")
            }
        }
        Button { openWindow(id: "kalender") } label: { Label("Kalender", systemImage: "calendar") }
        if !settings.filters.isEmpty {
            Section("Filtre") {
                ForEach(settings.filters) { f in
                    velg(.filter(f.id), f.name.isEmpty ? "Filter" : f.name, f.icon)
                }
            }
        }
        Section("Mapper") {
            ForEach([SpecialFolder.drafts, .sent, .archive, .junk, .trash], id: \.self) { mappe in
                velg(.folder(mappe), mappe.title, mappe.icon)
            }
        }
        Section("Kontoer") {
            ForEach(accounts.active) { konto in
                Menu {
                    velg(.inbox(konto.id), "Innboks", "tray", antall: mail.tallUlesteInnboks(konto.id))
                    ForEach([SpecialFolder.sent, .drafts, .archive, .junk, .trash], id: \.self) { mappe in
                        velg(.accountFolder(konto.id, mappe), mappe.title, mappe.icon)
                    }
                    // Egne IMAP-mapper, som i sidemenyen i Klassisk (forslag 20.12.2026)
                    let egne = state.egneMapper(konto.id)
                    if !egne.isEmpty {
                        Section("Egne mapper") {
                            ForEach(egne, id: \.self) { navn in
                                velg(.egenMappe(konto.id, navn), navn.split(separator: "/").last.map(String.init) ?? navn, "folder")
                            }
                        }
                    }
                } label: {
                    Label(konto.label, systemImage: "tray")
                }
            }
        }
    }

    private func velg(_ mål: SidebarItem, _ navn: String, _ ikon: String, antall: Int = 0) -> some View {
        Button {
            state.avsluttSøk += 1
            state.selection = []
            state.sidebar = mål
        } label: {
            Label(antall > 0 ? "\(navn) (\(antall))" : navn, systemImage: state.sidebar == mål ? "checkmark" : ikon)
        }
    }
}

/// Venstre del av den blå toppen, over lista: dagen i serif, hvor mange e-poster, og dagens poeng
struct MagasinTopp: View {
    let postkasse: String
    let antall: Int
    @EnvironmentObject var state: MacState
    @ObservedObject private var poeng = PoengStore.shared

    var body: some View {
        let nå = Date()
        HStack(alignment: .bottom, spacing: 12) {
            Text(nå.formatted(.dateTime.day()))
                .font(Magasin.serif(40))
                .monospacedDigit()
            VStack(alignment: .leading, spacing: 1) {
                Text("\(nå.formatted(.dateTime.weekday(.wide))) · \(nå.formatted(.dateTime.month(.wide))) · \(postkasse.lowercased())")
                    .font(.caption)
                    .foregroundStyle(Magasin.lys)
                    .fixedSize(horizontal: false, vertical: true)
                Text(antall == 1 ? "1 e-post" : "\(antall) e-poster")
                    .font(Magasin.serif(18))
                    .contentTransition(.numericText())
                if state.gjoreInnlogget {
                    if let s = poeng.status {
                        Text("+\(s.poeng) poeng i dag")
                            .font(.caption)
                            .foregroundStyle(Magasin.lys)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .help("Samme poeng som i Gjøreliste")
                    }
                } else {
                    // Innloggingen skal synes i hovedvinduet, også uten sidemeny (Tor 2.12.2026)
                    Button { state.visInnlogging = true } label: {
                        KnappEtikett(tekst: "Logg inn i gjørelista", symbol: "person.crop.circle.badge.exclamationmark", hoyde: 16)
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .task { await poeng.oppdater(tving: true) }
    }
}

/// Høyre del av den blå toppen: hvem og hva for e-posten du leser. Emnet kuttes aldri.
struct MagasinEpostTopp: View {
    let item: MailItem

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(item.senderName) · \(DateText.topp(item.date))")
                .font(.caption)
                .foregroundStyle(Magasin.lys)
            Text(item.subject)
                .font(Magasin.serif(22))
                .foregroundStyle(.white)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Lista melder hvor mange rader den har til den blå toppen
struct MagasinAntallNokkel: PreferenceKey {
    static let defaultValue = 0
    static func reduce(value: inout Int, nextValue: () -> Int) { value = max(value, nextValue()) }
}
