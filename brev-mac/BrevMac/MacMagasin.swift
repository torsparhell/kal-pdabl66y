import SwiftUI
import Felles
// balanse-ok: «⌘[» står i tekststrenger og kommentarer
import AppKit

// «Magasin» – et alternativt design for hovedvinduet på Mac, som Tor kan teste og bytte til med én knapp
// i verktøylinja (Tor 13.12.2026, tegnet skisse v3). Bygger på Magasin i Møter Mac: ingen venstremeny,
// mørkeblå topp med dagen i serif, emnene i serif, og åpnet e-post fyller vinduet (⌘[ tilbake).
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

/// Hovedvinduet i Magasin: lista over hele bredden, eller e-posten du åpnet
struct MagasinVindu: View {
    @ObservedObject private var claudeUtkastListe = ClaudeUtkastStore.shared
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var state: MacState
    @Environment(\.openWindow) private var openWindow
    /// E-posten som er åpnet og fyller vinduet. ⌘-/⇧-klikk velger flere uten å åpne.
    @State private var åpen: String?

    var body: some View {
        Group {
            if state.sidebar == .outbox {
                MacOutboxView()
            } else if state.sidebar == .oppfolging {
                MacOppfolgingView()
            } else if let åpen, state.selection == [åpen] {
                ReaderContainer()
                    .toolbar {
                        ToolbarItem(placement: .navigation) {
                            Button { state.selection = [] } label: {
                                Label(postkasseNavn, systemImage: "chevron.left")
                                    .labelStyle(.titleAndIcon)
                            }
                            .keyboardShortcut("[", modifiers: .command)
                            .help("Tilbake til lista (⌘[)")
                        }
                    }
            } else {
                MessageListView()
            }
        }
        .environment(\.brevMagasin, true)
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
        .onChange(of: state.selection, initial: true) { _, ider in
            let flere = NSEvent.modifierFlags.contains(.command) || NSEvent.modifierFlags.contains(.shift)
            if ider.count == 1, !flere || åpen != nil { åpen = ider.first } else { åpen = nil }
        }
        .onChange(of: state.sidebar) { _, _ in åpen = nil }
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
        if !mail.outbox.isEmpty {
            velg(.outbox, "Utboks", "tray.and.arrow.up", antall: mail.outbox.filter { $0.delivered != true }.count)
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

/// Den mørkeblå toppen over lista: dagen i serif, hvor mange e-poster, og dagens poeng
struct MagasinTopp: View {
    let postkasse: String
    let antall: Int
    @EnvironmentObject var state: MacState
    @ObservedObject private var poeng = PoengStore.shared

    var body: some View {
        let nå = Date()
        HStack(alignment: .bottom, spacing: 16) {
            Text(nå.formatted(.dateTime.day()))
                .font(Magasin.serif(56))
                .monospacedDigit()
            VStack(alignment: .leading, spacing: 2) {
                Text("\(nå.formatted(.dateTime.weekday(.wide))) · \(nå.formatted(.dateTime.month(.wide))) · \(postkasse.lowercased())")
                    .font(.caption)
                    .tracking(1)
                    .foregroundStyle(Magasin.lys)
                Text(antall == 1 ? "1 e-post" : "\(antall) e-poster")
                    .font(Magasin.serif(24))
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 8)
            if state.gjoreInnlogget {
                if let s = poeng.status {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("+\(s.poeng)").font(Magasin.serif(26)).monospacedDigit()
                            .contentTransition(.numericText())
                        Text("poeng i dag").font(.caption).foregroundStyle(Magasin.lys)
                    }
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
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Magasin.blekk)
        .task { await poeng.oppdater(tving: true) }
    }
}

/// Plassen til toppen over lista i Magasin (egen modifier, så lista ikke blir for stor for kompilatoren)
struct MagasinToppPlass: ViewModifier {
    let vis: Bool
    let postkasse: String
    let antall: Int
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: 0) {
            if vis { MagasinTopp(postkasse: postkasse, antall: antall) }
        }
    }
}
