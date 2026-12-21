import SwiftUI

// Regnskap for Mac (Tor 12.12.2026, skisse godkjent: «ja la oss starte»).
// De samme fem delene som fanene på iPhone, som sidemeny. Skjermene er de samme som på iPhone
// (regnskap-ios/Regnskap og felles/Regnskap) – her ligger bare det som er Macens eget: vinduet, sidemenyen,
// hurtigtastene og oppsettet med lista, føringen og bilaget side om side.

/// Sidemenyen og innholdet. Brukes av `Hovedvisning`, som har bakgrunnsjobbene og boblene felles med iPhone.
struct MacHoved: View {
    /// Merkene regnes ut i `Hovedvisning`, så tallene er de samme som på fanene på iPhone
    let merker: [Store.Fane: Int]

    @EnvironmentObject var store: Store
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var disk: GoogleDisk
    @State private var visFiken = false
    /// Innstillinger-menyen (⌘,) åpner samme side som tannhjulet (gk-regnskap-3-07)
    @ObservedObject private var innstillinger = MacInnstillinger.felles

    private struct Del: Identifiable {
        let fane: Store.Fane
        let navn: String
        let symbol: String
        var id: Store.Fane { fane }
    }

    private static let deler: [Del] = [
        Del(fane: .superforing, navn: "Superføring", symbol: "bolt.shield.fill"),
        Del(fane: .fiken, navn: "Regnskap", symbol: "building.columns"),
        Del(fane: .innboks, navn: "Innboks", symbol: "tray"),
        Del(fane: .salg, navn: "Salg", symbol: "doc.text"),
        Del(fane: .oversikt, navn: "Oppfølging", symbol: "chart.bar.doc.horizontal"),
    ]

    private var valgt: Binding<Store.Fane?> {
        Binding(get: { store.fane }, set: { if let ny = $0 { store.fane = ny } })
    }

    /// Sidemenyen skjules mens en Superføring-økt er åpen (Tor 17.12.2026, skisse A)
    @ObservedObject private var okt = MacOkt.felles
    @State private var kolonner: NavigationSplitViewVisibility = .all

    @AppStorage("regnskap-mac-design") private var design = MacDesign.klassisk.rawValue

    var body: some View {
        Group {
            // Magasin er et alternativt design som testes en uke (Tor 13.12.2026). Bryteren står i verktøylinja i begge.
            if design == MacDesign.magasin.rawValue {
                MagasinHoved(merker: merker)
            } else {
                klassisk
            }
        }
        .sheet(isPresented: $innstillinger.vis) { InnstillingerView().arkStorrelse() }
    }

    private var klassisk: some View {
        NavigationSplitView(columnVisibility: $kolonner) {
            List(selection: valgt) {
                ForEach(Self.deler) { d in
                    Label(d.navn, systemImage: d.symbol)
                        .badge(merker[d.fane] ?? 0)
                        .tag(d.fane)
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
            // Innloggingene står fast nederst i sidemenyen (Tor 2.12.2026: innlogging skal synes, særlig på Mac)
            .safeAreaInset(edge: .bottom, spacing: 0) { innlogginger }
        } detail: {
            switch store.fane {
            case .superforing: SuperforingView()
            case .fiken: MacRegnskap()
            case .innboks: InnboksView()
            case .salg: SalgView()
            case .oversikt: OversiktView()
            }
        }
        // Skjemaene som på iPhone: grupperte seksjoner, ikke Macens to kolonner med etiketter
        .formStyle(.grouped)
        // Knappene i verktøylinja med tekst, ikke bare symbol (TORS-SMAK punkt 4: hovedhandlingen skal synes)
        .labelStyle(.titleAndIcon)
        .toolbar { ToolbarItem(placement: .primaryAction) { DesignBryter() } }
        .sheet(isPresented: $visFiken) { FikenInnlogging {}.arkStorrelse() }
        .onChange(of: okt.aktiv) { _, aktiv in
            withAnimation(.snappy) { kolonner = aktiv ? .detailOnly : .all }
        }
    }

    /// Hvem som er logget inn. Mangler en innlogging, står knappen her til den er på plass.
    private var innlogginger: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            if web.innlogget == false {
                Button("Logg inn i Fiken", systemImage: "person.crop.circle.badge.exclamationmark") { visFiken = true }
                    .buttonStyle(.borderedProminent)
                Text("Uten Fiken-innloggingen kommer ikke banklinjene og bilagene.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Label(web.innlogget == true ? "Fiken: innlogget" : "Fiken: sjekker", systemImage: web.innlogget == true ? "checkmark.circle" : "clock")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if disk.innlogget {
                Label("Google: innlogget", systemImage: "checkmark.circle")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                // Feiler innloggingen, kommer feilen i banneret øverst med Prøv igjen (gk-regnskap-3-09)
                Button("Logg inn med Google", systemImage: "person.crop.circle.badge.exclamationmark") {
                    Task { await disk.loggInnMedBanner() }
                }
                Text("Uten Google kjenner ikke appen kursene i kalenderen og arkene på Disk.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Delen «Regnskap» på Mac: banklinjene blir stående til venstre, og linja du velger åpnes til høyre
/// (med bilaget ved siden av, se `MacBilagRute`). Lista og føringssiden er de samme som på iPhone.
struct MacRegnskap: View {
    @EnvironmentObject var m: SuperforingModell
    /// Linja som er åpen. En sti, så «lukk» på føringssiden bare tømmer høyre side (og ikke lukker vinduet).
    @State private var sti: [Banklinje] = []

    var body: some View {
        HSplitView {
            NavigationStack {
                Banklinjeliste(tittel: "Regnskap") { sti = [$0] }
            }
            .frame(minWidth: 260, idealWidth: 320, maxWidth: 440)

            NavigationStack(path: $sti) {
                ContentUnavailableView("Velg en banklinje", systemImage: "building.columns",
                                       description: Text("Linja åpnes her, med bilaget ved siden av."))
                    .navigationDestination(for: Banklinje.self) { l in
                        BanklinjeView(linje: l).id(l.id)
                    }
            }
            // 610, ikke 600: føringen (360) + bilaget (240) + skillelinja i BanklinjeView må få plass, ellers ber
            // innholdet om mer enn ruta har og skyver sidemenyen ut av vinduet (Tor 20.12.2026)
            .frame(minWidth: 610, maxWidth: .infinity, maxHeight: .infinity)
        }
        // Er linja ført eller borte fra lista, tømmes høyre side
        .onChange(of: m.samlet.map(\.id)) { _, ider in
            if let apen = sti.first, !ider.contains(apen.id) { sti = [] }
        }
    }
}

/// Det valgte bilaget åpent ved siden av føringen (skissen 12.12.2026). Har linja flere bilag, velges det i menyen øverst.
struct MacBilagRute: View {
    let bilag: [J]
    @State private var nr = 0

    var body: some View {
        if bilag.isEmpty {
            ContentUnavailableView("Ingen bilag valgt", systemImage: "doc",
                                   description: Text("Velg et bilag i føringen, så vises det her."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let i = min(nr, bilag.count - 1)
            let b = bilag[i]
            VStack(spacing: 0) {
                if bilag.count > 1 {
                    Picker("Bilag", selection: $nr) {
                        ForEach(bilag.indices, id: \.self) { n in
                            Text("\(n + 1) av \(bilag.count): \(Bilagsnavn.tittel(bilag[n]))").tag(n)
                        }
                    }
                    .labelsHidden()
                    .padding(8)
                    Divider()
                }
                FikenBilagVisning(sti: b["fil"]["url"].s ?? "", navn: Bilagsnavn.tittel(b), iRute: true)
                    .id("\(b["id"].i ?? 0)-\(b["fil"]["url"].s ?? "")")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
