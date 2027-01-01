import AppIntents
import Felles
import SwiftUI

/// Navigasjonen, lik på iPhone og Mac. På Mac ligger modellene i et felt til høyre i vinduet.
struct Rot: View {
    @Bindable var ramme: Ramme
    @Environment(\.scenePhase) private var fase
    private var motor: Motor { ramme.motor }

    /// Inkognito framme, eller titler derfra i oversikten
    private var skjules: Bool { motor.ink != nil || !motor.inkliste.isEmpty || !motor.inklagret.isEmpty }

    // Delt i to, så Swift klarer å typesjekke (prøvebygget 30.12.2026)
    private var stabel: some View {
        #if os(macOS)
        NavigationSplitView(columnVisibility: Binding(get: { ramme.visSide ? .all : .detailOnly }, set: { ramme.visSide = $0 != .detailOnly })) {
            SamtalerSide(ramme: ramme, felt: true).navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
        } detail: {
            sider.inspector(isPresented: $ramme.visModeller) { NavigationStack { ModellerSide(ramme: ramme) }.inspectorColumnWidth(min: 320, ideal: 380, max: 480) }
        }
        #else
        sider
        #endif
    }
    private var sider: some View {
        NavigationStack(path: $ramme.sti) {
            StartSide(ramme: ramme)
                .toolbar { startverktoy }
                .navigationDestination(for: Ramme.Side.self) { side($0) }
        }
    }

    var body: some View {
        stabel
        .modifier(Boblelag(boble: $ramme.boble))
        .modifier(Varselmelding(motor: motor))
        .modifier(Inkdeksel(paa: skjules))
        .preferredColorScheme(motor.valg.modus.colorScheme)
        .onChange(of: motor.inkBorte) { ramme.inkSlettet() }
        .onReceive(NotificationCenter.default.publisher(for: Inngang.ny)) { _ in inn() }
        .onOpenURL { u in if let i = Inngang.fra(u) { ramme.gaa(i) } }
        .onAppear { inn() }
        .onChange(of: fase) { _, ny in if ny == .active { ramme.hentDeling() } }
        .onChange(of: ramme.sti) { gammel, ny in
            // Tilbake fra samtalen til startsiden: der begynner en ny. Den gamle ligger under Samtaler.
            if gammel.contains(.samtale), !ny.contains(.samtale) { ramme.sluttSnakk(); motor.aapne(nil) }
        }
    }
    private struct Inkdeksel: ViewModifier {
        let paa: Bool
        @Environment(\.scenePhase) private var fase
        func body(content: Content) -> some View {
            #if os(iOS)
            // iOS tar et bilde av appen til appveksleren og lagrer det. Inkognito skal ikke være med på det.
            content.overlay { if paa, fase != .active { ZStack { Color(uiColor: .systemBackground); Label("Inkognito", systemImage: "eyeglasses").font(.headline).foregroundStyle(.secondary) }.ignoresSafeArea() } }
            #else
            content
            #endif
        }
    }
    private func inn() {
        if let i = Inngang.venter { Inngang.venter = nil; ramme.gaa(i) }
        else { ramme.hentDeling() }   // delingsarket åpnet appen uten lenke: det som ligger klar, skal gå i gang
    }

    @ViewBuilder private func side(_ s: Ramme.Side) -> some View {
        switch s {
        case .samtale: SamtaleSide(ramme: ramme).id(ramme.byttet)
        case .samtaler: SamtalerSide(ramme: ramme)
        case .modeller: ModellerSide(ramme: ramme)
        case .innstillinger: InnstillingerSide(ramme: ramme)
        case .logg: LoggSide(motor: motor)
        case .varsler: VarslerSide(ramme: ramme)
        case .varslerInk: VarslerInkSide(ramme: ramme)
        case .nettsteder: NettstederSide(ramme: ramme)
        }
    }
    @ToolbarContentBuilder private var startverktoy: some ToolbarContent {
        #if os(macOS)
        // Søk og tidligere samtaler ligger i sidefeltet. Modellpanelet har knappen øverst til høyre.
        SnakkKnapp(ramme: ramme)
        ToolbarItem(placement: .primaryAction) {
            Button("Modeller", systemImage: "sidebar.right") { ramme.trykkModeller() }.keyboardShortcut("m", modifiers: [.command, .shift])
        }
        #else
        ToolbarItemGroup(placement: .soyleTopp) {
            Button("Søk", systemImage: "magnifyingglass") { ramme.sokStraks = true; ramme.gaaTil(.samtaler) }.keyboardShortcut("f")
            Button("Tidligere samtaler", systemImage: "clock.arrow.circlepath") { ramme.gaaTil(.samtaler) }.keyboardShortcut("l")
            Button("Modeller", systemImage: "square.stack.3d.up") { ramme.trykkModeller() }.keyboardShortcut("m", modifiers: [.command, .shift])
        }
        SnakkKnapp(ramme: ramme)
        #endif
    }
}

// MARK: Siri og Snarveier, likt på iPhone og Mac

struct SporIntent: AppIntent {
    static let title: LocalizedStringResource = "Spør Lokal KI"
    static let description = IntentDescription("Stiller et spørsmål til modellen på PC-en og gir svaret.")
    @Parameter(title: "Spørsmål", requestValueDialog: "Hva vil du spørre om?") var sporsmaal: String
    static var parameterSummary: some ParameterSummary { Summary("Spør Lokal KI om \(\.$sporsmaal)") }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        guard let u = Tilkobling.lagret() else { throw Snarveifeil("Koble til PC-en i Lokal KI først.") }
        let t = Tjeneste(grunn: u, nett: Tjeneste.nyttNett())
        do {
            let s = try await t.tilstand()
            guard let m = s.lastet.first(where: { l in l.type == .tekst && l.erKlar && s.modell(l.id)?.bareInkognito != true }) else { throw Snarveifeil("Ingen modell er lastet. Si «Last inn modell med Lokal KI».") }
            var svar = ""
            for try await b in try t.chat(Chatkall(modell: m.id, meldinger: [Chatmelding("system", "Svar kort på norsk. Svaret leses høyt."), Chatmelding("user", sporsmaal)])) { if case .tekst(let x) = b { svar += x } }
            let ren = Opplesing.renTekst(svar)
            return .result(value: svar, dialog: IntentDialog(stringLiteral: ren))
        } catch let f as Snarveifeil { throw f } catch { throw Snarveifeil(Motorfeil.av(error).tekst) }
    }
}
struct LastInnIntent: AppIntent {
    static let title: LocalizedStringResource = "Last inn modell"
    static let description = IntentDescription("Laster inn en modell på PC-en, så den er klar når du kommer.")
    @Parameter(title: "Modell", requestValueDialog: "Hvilken modell?") var modell: ModellValg
    static var parameterSummary: some ParameterSummary { Summary("Last inn \(\.$modell)") }
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let u = Tilkobling.lagret() else { throw Snarveifeil("Koble til PC-en i Lokal KI først.") }
        let t = Tjeneste(grunn: u, nett: Tjeneste.nyttNett())
        do {
            guard let m = try await t.tilstand().modell(modell.id) else { throw Snarveifeil("Modellen finnes ikke lenger.") }
            guard m.bytt.isEmpty else { throw Snarveifeil("Det er ikke plass uten å laste ut en annen. Gjør det i appen.") }
            try await t.post("last", JSONVerdi.objekt(["id": .tekst(m.id)]))
            return .result(dialog: "Laster inn \(m.navn).")
        } catch let f as Snarveifeil { throw f } catch { throw Snarveifeil(Motorfeil.av(error).tekst) }
    }
}
struct ModellValg: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Modell")
    static let defaultQuery = Sok()
    var id: String
    var navn: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(navn)") }
    struct Sok: EntityQuery {
        func entities(for ider: [String]) async throws -> [ModellValg] { try await suggestedEntities().filter { ider.contains($0.id) } }
        func suggestedEntities() async throws -> [ModellValg] {
            guard let u = Tilkobling.lagret() else { return [] }
            return try await Tjeneste(grunn: u, nett: Tjeneste.nyttNett()).tilstand().modeller.filter { $0.status == .nedlastet && !$0.bareInkognito && $0.type != .bilde }.map { ModellValg(id: $0.id, navn: $0.navn) }
        }
    }
}
struct Snarveifeil: Error, CustomLocalizedStringResourceConvertible {
    let tekst: String
    init(_ t: String) { tekst = t }
    var localizedStringResource: LocalizedStringResource { "\(tekst)" }
}
struct LokalKISnarveier: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SporIntent(), phrases: ["Spør \(.applicationName)"], shortTitle: "Spør", systemImageName: "text.bubble")
        AppShortcut(intent: LastInnIntent(), phrases: ["Last inn modell med \(.applicationName)", "Last inn \(\.$modell) med \(.applicationName)"], shortTitle: "Last inn modell", systemImageName: "square.stack.3d.up")
    }
    static let shortcutTileColor: ShortcutTileColor = .teal
}
