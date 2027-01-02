import SwiftUI


struct BudsjettView: View {
    @Lager var store: Store
    @ObservedObject private var pc = PCBudsjett.shared
    @State var valgt: BudsjettKategori?
    @State var visOmMetoden = false
    @State var visInnboks = false
    /// Framtidige måneder viser forventede tall; bryteren nederst gir det vanlige budsjettet
    @State private var visVanlig = false
    @State var fordelt = 0
    @Environment(\.horizontalSizeClass) private var bredde
    @AppStorage("sammenslatteGrupper") var sammenslattRa = "Kredittkortbetalinger"
    /// Hvor langt Tor hadde rullet, så lista åpner der han var (Tor 13.12.2026, gk-budsjett-30)
    @AppStorage("budsjettRullet") private var rullet: Double = 0
    @State private var posisjon = ScrollPosition()
    @State private var rullGjenopprettet = false

    private var sammenslatte: Set<String> { Set(sammenslattRa.split(separator: "|").map(String.init)) }
    private func veksle(_ navn: String) {
        var s = sammenslatte
        if s.contains(navn) { s.remove(navn) } else { s.insert(navn) }
        sammenslattRa = s.sorted().joined(separator: "|")
    }

    /// Vanlige grupper først, kredittkortbetalingene nederst (som en egen, sammenslått del).
    private var grupper: [Gruppe] {
        let alle = (store.oversikt?.grupper ?? []).filter { !($0.kategorier ?? []).isEmpty }
        return alle.filter { $0.navn != "Kredittkortbetalinger" } + alle.filter { $0.navn == "Kredittkortbetalinger" }
    }
    private var framtid: Bool { store.maned > Date().forsteIManed }
    private var tilGjennomgang: Int { store.oversikt?.tilGjennomgang ?? 0 }
    private var utlopt: Bool { !(store.oversikt?.bankerSomMaFornyes ?? []).isEmpty }

    /// Én kategori-rad med sveip og meny (egen funksjon, så kompilatoren klarer typesjekken)
    @ViewBuilder
    private func kategoriRad(_ k: BudsjettKategori) -> some View {
        Button { valgt = k } label: { RegnearkRad(kategori: k) }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 12))
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                if let b = k.mal_behov, b > 0.5 {
                    Button { Task { await store.fordel(k.id, k.fordelt + b); fordelt += 1 } } label: {
                        Label("Fyll målet", systemImage: "target")
                    }.tint(.green)
                } else if k.tilgjengelig < 0 {
                    Button { Task { await store.fordel(k.id, k.fordelt - k.tilgjengelig); fordelt += 1 } } label: {
                        Label("Dekk", systemImage: "bandage")
                    }.tint(.orange)
                }
            }
            .contextMenu {
                if let b = k.mal_behov, b > 0.5 {
                    Button { Task { await store.fordel(k.id, k.fordelt + b) } } label: {
                        Label("Fyll målet (\(Fmt.belop(b)))", systemImage: "target")
                    }
                }
                if k.tilgjengelig < 0 {
                    Button { Task { await store.fordel(k.id, k.fordelt - k.tilgjengelig) } } label: {
                        Label("Dekk overforbruket", systemImage: "bandage")
                    }
                }
                Button { valgt = k } label: { Label("Åpne", systemImage: "square.and.pencil") }
            }
    }

    /// Gruppelinja og kategoriene under den, som vanlige rader
    @ViewBuilder
    private func gruppeRader(_ g: Gruppe) -> some View {
        let lukket = sammenslatte.contains(g.navn)
        GruppeRad(gruppe: g, lukket: lukket) { withAnimation(.snappy) { veksle(g.navn) } }
            .listRowInsets(EdgeInsets(top: 18, leading: 16, bottom: 6, trailing: 12))
            .listRowSeparator(.hidden)
        if !lukket {
            ForEach(g.kategorier ?? []) { k in kategoriRad(k) }
            if g.navn == "Kredittkortbetalinger" {
                Text("Kortkjøp med dekning flyttes hit, klart til kortregningen.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
            }
        }
    }

    @ToolbarContentBuilder
    private var verktoy: some ToolbarContent {
        // Innboksen med systemets merke (badge)
        ToolbarItem(placement: .topBarTrailing) {
            Button { visInnboks = true } label: {
                Image(systemName: utlopt ? "exclamationmark.triangle" : "tray")
            }
            .badge(tilGjennomgang)
            .accessibilityLabel("Til gjennomgang, \(tilGjennomgang)")
            // Søylen tegnet ikke alltid merket når tallet kom etter at siden var åpnet: ny knapp når tallet endres
            .id(tilGjennomgang)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button(role: .destructive) { Task { await store.nullstillMedAngre() } } label: { Label("Nullstill fordelingen", systemImage: "arrow.counterclockwise") }
                Divider()
                Button { visOmMetoden = true } label: { Label("Slik virker budsjettet", systemImage: "questionmark.circle") }
            } label: { Image(systemName: "ellipsis") }
                .accessibilityLabel("Flere valg")
        }
        // «Fordel automatisk» uthevet nederst i søylen, der tommelen hviler (Tor 30.11.2026)
        ToolbarItemGroup(placement: .bottomBar) {
            Spacer()
            // Framtidige måneder er anslag, så der fordeles det ikke ekte penger med et uhell
            if !framtid || visVanlig {
            Menu {
                Button { Task { await store.autoFordel("mal"); fordelt += 1 } } label: { Label("Fyll opp alle mål", systemImage: "target") }
                Button { Task { await store.autoFordel("forrige"); fordelt += 1 } } label: { Label("Som forrige måned", systemImage: "arrow.uturn.backward") }
                Button { Task { await store.autoFordel("brukt_forrige"); fordelt += 1 } } label: { Label("Det som ble brukt forrige måned", systemImage: "cart") }
                Button { Task { await store.fordelSnitt12(); fordelt += 1 } } label: { Label("Snitt siste 12 måneder", systemImage: "chart.line.flattrend.xyaxis") }
            } label: {
                if store.fordeler { ProgressView() } else { Image(systemName: "wand.and.stars") }
            } primaryAction: {
                // Trykk fordeler etter modellen i databasen, langt trykk gir de faste valgene (Tor 23.12.2026)
                Task { await store.fordelSmart(); fordelt += 1 }
            }
            .disabled(store.fordeler)
            .menuStyle(.button)
            .buttonStyle(.glassProminent)
            .accessibilityLabel("Fordel automatisk")
            }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if framtid && !visVanlig {
                    PrognoseListe(maned: store.maned) {
                        Section {
                            Toggle("Vanlig budsjett", isOn: $visVanlig)
                            NavigationLink("Framover") { FramoverView() }
                        }
                    }
                    .id(store.manedIso)
                } else {
                    List {
                        PCParingKort()
                        if pc.iBruk {
                            if !pc.apen && !pc.henter {
                                Section {
                                    VStack(alignment: .leading, spacing: 6) {
                                        LaasOppKnapp()
                                        if !store.ko.isEmpty {
                                            Text(store.ko.count == 1 ? "1 endring venter" : "\(store.ko.count) endringer venter").font(.subheadline)
                                        }
                                    }
                                    .listRowSeparator(.hidden)
                                }
                            }
                        } else if let t = store.frakoblet {
                            // Uten nett: tallene er fra telefonen (30.11.2026). Korte linjer, ikke grå tekstvegg (gk-budsjett-31)
                            Section {
                                Label {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(t == .distantPast ? "**Uten nett**" : "**Uten nett** · tall hentet \(t.formatted(.relative(presentation: .named).locale(Locale(identifier: "nb_NO"))))")
                                        if !store.ko.isEmpty {
                                            Text(store.ko.count == 1 ? "1 endring venter" : "\(store.ko.count) endringer venter")
                                        }
                                    }
                                } icon: { Image(systemName: "wifi.slash").foregroundStyle(.orange) }
                                .font(.subheadline)
                            }
                        }
                        if framtid {
                            Section { Toggle("Vanlig budsjett", isOn: $visVanlig) }
                        }
                        Section {
                            NavigationLink { InntekterView(maned: store.maned) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    KlarTilFordeling(belop: store.oversikt?.klar_til_fordeling)
                                    InntektStatus()
                                }
                            }
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 12))
                                .listRowSeparator(.hidden)
                            if !framtid || visVanlig {
                                PCKIKnapp()
                                    .buttonStyle(.bordered)
                                    .font(.subheadline)
                                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 12))
                                    .listRowSeparator(.hidden)
                            }
                            NavigationLink { FramoverView() } label: { Label("Framover", systemImage: "calendar.badge.clock").font(.subheadline) }
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 12))
                                .listRowSeparator(.hidden)
                            ForEach([store.oversikt?.til_gode, store.oversikt?.skylder].compactMap { $0 }, id: \.kategori_id) { t in
                                if let k = store.alleKategorierIBudsjett.first(where: { $0.id == t.kategori_id }) {
                                    Button { valgt = k } label: {
                                        HStack {
                                            Label(t.navn, systemImage: t.kategori_id == store.oversikt?.skylder_buffer?.kategori_id ? "arrow.uturn.backward.circle" : "person")
                                            Spacer()
                                            Text(Fmt.belop(t.belop)).monospacedDigit().fontWeight(.medium)
                                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                                        }
                                        .font(.subheadline).contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 12))
                                    .listRowSeparator(.hidden)
                                }
                            }
                        }
                        // Alle gruppene ligger i én del med kolonnetitlene som overskrift, så de står fast øverst
                        // når lista rulles (Tor 24.12.2026)
                        Section {
                            ForEach(grupper) { g in gruppeRader(g) }
                        } header: {
                            Kolonnetitler()
                                .background(Color(uiColor: .systemBackground))
                                .listRowInsets(EdgeInsets())
                        }
                        if grupper.isEmpty && !store.laster {
                            ContentUnavailableView("Ingen kategorier", systemImage: "square.grid.2x2",
                                                   description: Text("Legg til kategorier under Kontoer → Innstillinger."))
                        }
                    }
                    .listStyle(.plain)
                    .environment(\.defaultMinListRowHeight, 40)
                    .scrollPosition($posisjon)
                    .onScrollGeometryChange(for: Double.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, ny in
                        if rullGjenopprettet { rullet = max(0, ny) }
                    }
                    // `initial`: med lagrede tall er lista fylt fra første tegning, og da kommer det ingen endring å vente på
                    .onChange(of: grupper.count, initial: true) { _, n in
                        guard !rullGjenopprettet, n > 0 else { return }
                        // Etter at lista er lagt ut. Plassen lagres ikke før den er satt tilbake, ellers ble den nullstilt først.
                        let y = rullet
                        Task { @MainActor in
                            if y > 0 { posisjon.scrollTo(y: y) }
                            rullGjenopprettet = true
                        }
                    }
                }
            }
            .navigationTitle(Fmt.manedNavn(store.maned))
            .navigationBarTitleDisplayMode(.inline)
            .modifier(PCUndertittel())
            .toolbar { verktoy }
            // Måneden er tittelen; trykk på den for å bytte måned (Tor 30.11.2026)
            .toolbarTitleMenu {
                Button { store.byttManed(-1) } label: { Label("Forrige måned", systemImage: "chevron.left") }
                Button { store.byttManed(1) } label: { Label("Neste måned", systemImage: "chevron.right") }
                Button { store.gaTilDenneManed() } label: { Label("Denne måneden", systemImage: "calendar") }
            }
            .sensoryFeedback(.selection, trigger: store.maned)
            .refreshable { store.synkIBakgrunnen() }
            .onChange(of: store.maned) { visVanlig = false }
            // Ytre skjerm: kategorien i et ark. Indre skjerm (bred): i et panel til høyre, som i Apples apper (Tor 30.11.2026)
            .sheet(item: Binding(get: { bredde == .regular ? nil : valgt }, set: { valgt = $0 })) { k in
                KategoriDetalj(kategoriId: k.id)
                    .feilBannerIArk()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
            .inspector(isPresented: Binding(get: { bredde == .regular && valgt != nil }, set: { if !$0 { valgt = nil } })) {
                if let k = valgt {
                    KategoriDetalj(kategoriId: k.id)
                        .id(k.id)
                        .inspectorColumnWidth(min: 300, ideal: 340, max: 420)
                }
            }
            .sheet(isPresented: $visOmMetoden) { OmMetoden() }
            .sheet(isPresented: $visInnboks, onDismiss: { Task { await store.last() } }) {
                NavigationStack {
                    InnboksView()
                        .angreBoble()
                        .feilBannerIArk()
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { visInnboks = false } } }
                }
            }
            // Nullstilling skjer med en gang, og angre-boblen legger beløpene tilbake (designgjennomgangen 20.12.2026;
            // før: «Nullstille fordelingen?»-boks fra design-reviewen 1.12.2026)
            .sensoryFeedback(.success, trigger: fordelt)
            .overlay { if store.laster && store.oversikt == nil { ProgressView() } }
        }
    }
}

/// Kolonnetitlene ligger fast øverst, som i et regneark.
struct Kolonnetitler: View {
    var body: some View {
        HStack(spacing: 0) {
            Text("KATEGORI").frame(maxWidth: .infinity, alignment: .leading)
            Text("FORDELT").frame(width: Kolonne.bredde, alignment: .trailing)
            Text("BRUKT").frame(width: Kolonne.bredde, alignment: .trailing)
            Text("TILGJENGELIG").padding(.trailing, Kolonne.merke).frame(width: Kolonne.tilgjengelig, alignment: .trailing)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        // Ikke Divider: oppå en vannrett rad tegnes den loddrett, midt i «FORDELT»
        .overlay(alignment: .bottom) { Rectangle().fill(Color(uiColor: .separator)).frame(height: 0.5) }
        .textCase(nil)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityHidden(true)
    }
}

/// Faste kolonnebredder med plass til sju siffer og minus, likt i overskrift, gruppe og rad (Tor 24.12.2026)
enum Kolonne {
    static let bredde: CGFloat = 84
    static let tilgjengelig: CGFloat = 100
    /// Lufta på hver side av tallet i det fargede merket
    static let merke: CGFloat = 7
    /// Større skrift enn dette får ikke plass i kolonnene, og tallene la seg oppå hverandre (Tor 25.12.2026)
    static let storsteSkrift = DynamicTypeSize.xLarge
}

/// Grupperaden: fet, med summer i hver kolonne. Trykk for å slå sammen eller åpne.
struct GruppeRad: View {
    let gruppe: Gruppe
    let lukket: Bool
    let veksle: () -> Void
    private var kat: [BudsjettKategori] { gruppe.kategorier ?? [] }
    var body: some View {
        Button(action: veksle) {
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .rotationEffect(.degrees(lukket ? 0 : 90))
                        .foregroundStyle(.secondary)
                    Text(gruppe.navn == "Kredittkortbetalinger" ? "Kredittkort" : gruppe.navn)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(Fmt.kolonne(kat.reduce(0) { $0 + $1.fordelt })).fixedSize().frame(width: Kolonne.bredde, alignment: .trailing)
                Text(Fmt.kolonne(kat.reduce(0) { $0 + $1.aktivitet })).fixedSize().frame(width: Kolonne.bredde, alignment: .trailing)
                Text(Fmt.kolonne(kat.reduce(0) { $0 + $1.tilgjengelig })).fixedSize().padding(.trailing, Kolonne.merke).frame(width: Kolonne.tilgjengelig, alignment: .trailing)
            }
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...Kolonne.storsteSkrift)
        .accessibilityLabel("\(gruppe.navn), \(lukket ? "lukket" : "åpen")")
    }
}

/// Én kategori som en rad i et regneark: navn, fordelt, brukt og tilgjengelig (farget som i YNAB).
struct RegnearkRad: View {
    let kategori: BudsjettKategori
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(kategori.navn).font(.subheadline)
                if let f = kategori.malFremdrift {
                    ProgressView(value: f)
                        .tint(f >= 1 ? Color.green : Color.yellow)
                        .scaleEffect(x: 1, y: 0.6, anchor: .leading)
                        .frame(maxWidth: 120)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Fmt.kolonne(kategori.fordelt))
                .fixedSize()
                .frame(width: Kolonne.bredde, alignment: .trailing)
                .foregroundStyle(abs(kategori.fordelt) < 0.5 ? Color.secondary.opacity(0.6) : Color.primary)
            Text(Fmt.kolonne(kategori.aktivitet))
                .fixedSize()
                .frame(width: Kolonne.bredde, alignment: .trailing)
                .foregroundStyle(abs(kategori.aktivitet) < 0.5 ? Color.secondary.opacity(0.6) : Color.secondary)
            HStack {
                Spacer(minLength: 0)
                Text(Fmt.kolonne(kategori.tilgjengelig))
                    .fontWeight(.semibold)
                    .fixedSize()
                    .foregroundStyle(kategori.status == .null ? Color.secondary : (kategori.status == .underfinansiert ? Color.primary : Color.white))
                    .padding(.horizontal, Kolonne.merke)
                    .padding(.vertical, 2)
                    .background(kategori.status == .null ? Color.secondary.opacity(0.12) : kategori.status.farge.opacity(kategori.status == .underfinansiert ? 0.55 : 0.9),
                                in: Capsule())
            }
            .frame(width: Kolonne.tilgjengelig, alignment: .trailing)
        }
        .font(.subheadline)
        .monospacedDigit()
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .dynamicTypeSize(...Kolonne.storsteSkrift)
        .accessibilityElement(children: .combine)
    }
}

struct KlarTilFordeling: View {
    /// nil før de første tallene er hentet: da vises ikke noe beløp
    let belop: Double?
    // En rolig linje under tittelen, ikke et helfarget felt (Tor 30.11.2026)
    var body: some View {
        let belop = self.belop ?? 0
        let farge: Color = belop < -0.5 ? .orange : (belop > 0.5 ? .green : .secondary)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(farge).frame(width: 8, height: 8).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            Text(belop < -0.5 ? "Fordelt for mye" : "Klar til fordeling")
                .font(.subheadline.weight(.medium))
            if self.belop != nil {
                Text(Fmt.belop(belop))
                    .font(.headline)
                    .monospacedDigit()
                    .fixedSize()
                    .foregroundStyle(farge)
                    .contentTransition(.numericText(value: belop))
            }
            Spacer()
        }
        .accessibilityElement(children: .combine)
    }
}

struct OmMetoden: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Budsjettet bygger på de fire reglene fra You Need A Budget. Du budsjetterer bare penger du faktisk har, og bestemmer hva hver krone skal brukes til før du bruker den.")
                }
                Section("1. Gi hver krone en jobb") {
                    Text("Når lønna kommer, havner den i «Klar til fordeling». Fordel alt ut på kategoriene til det står 0 kr igjen. Penger du ikke trenger nå, får jobben buffer eller sparing.")
                }
                Section("2. Planlegg for de sanne utgiftene") {
                    Text("Jul, ferie, tannlege og årsavgifter kommer ikke som overraskelser. Gi kategoriene et mål («spar 6 000 kr innen desember»), så viser appen hva du må sette av hver måned.")
                }
                Section("3. Tilpass deg når livet skjer") {
                    Text("Brukte du mer enn planlagt? Flytt penger fra en annen kategori. Det er ikke å feile, det er å budsjettere. Trykk på en oransje kategori og velg «Dekk overforbruket».")
                }
                Section("4. La pengene eldes") {
                    Text("Pengealderen viser hvor mange dager det går fra en krone kommer inn til den brukes. Målet er å leve på forrige måneds lønn, ca. 30 dager.")
                }
                Section("Kredittkort") {
                    Text("Når du handler med kort fra en kategori som har penger, flyttes beløpet automatisk til kortets betalingskategori. Da står pengene klare når fakturaen kommer. Handler du uten dekning, blir det oransje: det er ny gjeld.")
                }
            }
            .navigationTitle("Slik virker budsjettet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } } }
        }
    }
}
