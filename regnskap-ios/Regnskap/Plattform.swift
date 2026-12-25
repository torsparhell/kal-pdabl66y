import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// Broer mellom iPhone og Mac for skjermene i Regnskap (12.12.2026, da Mac-utgaven kom).
// Skjermene er de samme i begge utgavene. Det som bare finnes på iPhone (søylen, fanelinja) går gjennom disse,
// så det ikke trengs #if rundt om i skjermene. Føringssidens broer ligger i felles/Regnskap/RegnskapPlattform.swift.

// `.soyleTopp` og `.soyleBunn` ligger i felles/Regnskap/RegnskapPlattform.swift fra 13.12.2026, så bilagsvisningen
// (felles/Regnskap/EHFVisning.swift) kan bruke dem i Brev også.

private struct LukkSideNokkel: EnvironmentKey {
    static var defaultValue: (() -> Void)? { nil }
}

extension EnvironmentValues {
    /// Hva «lukk» gjør når en side står rett i Mac-vinduet (Magasin) og ikke er åpnet oppå en annen. Systemets `dismiss` lukker
    /// da hele vinduet (feiljakt 2026-12-22-ko-regnskap-26). nil = systemets egen lukking, som på iPhone.
    var lukkSide: (() -> Void)? {
        get { self[LukkSideNokkel.self] }
        set { self[LukkSideNokkel.self] = newValue }
    }
}

extension View {
    /// Stor tittel på iPhone (Mac har bare én slags)
    @ViewBuilder func tittelStor() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.large)
        #else
        self
        #endif
    }

    /// Grupperte lister med kort på iPhone. Mac bruker systemets vanlige innfelte liste.
    @ViewBuilder func listeGruppert() -> some View {
        #if os(iOS)
        listStyle(.insetGrouped)
        #else
        listStyle(.inset)
        #endif
    }

    /// Fanelinja ut av søylen mens en økt pågår. Mac har sidemeny, så der gjør den ingenting.
    @ViewBuilder func skjulFaner() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .tabBar)
        #else
        self
        #endif
    }
}

extension Image {
    /// Et bilde fra UIKit (iPhone) eller AppKit (Mac)
    init(plattform bilde: PlattformBilde) {
        #if os(iOS)
        self.init(uiImage: bilde)
        #else
        self.init(nsImage: bilde)
        #endif
    }
}

/// Tittel på siden bare når den er oppgitt (bilaget i ruta ved siden av føringen på Mac skal ikke ta over tittelen)
struct TittelHvis: ViewModifier {
    let tittel: String?
    func body(content: Content) -> some View {
        if let tittel {
            content.navigationTitle(tittel).tittelInline()
        } else {
            content
        }
    }
}

extension View {
    /// Størrelsen på et ark på Mac. Der er et ark bare så stort som innholdet, og en nettside eller en liste har
    /// ingen egen størrelse – uten dette ble «Logg inn på Fiken» tomt (Tor 12.12.2026). iPhone: ingen endring.
    @ViewBuilder func arkStorrelse() -> some View {
        #if os(macOS)
        frame(minWidth: 520, idealWidth: 620, minHeight: 480, idealHeight: 620)
        #else
        self
        #endif
    }
}

// MARK: Husk rulleposisjonen når appen bytter (Tor 13.12.2026)
// «Aldri aldri aldri bytt hvor på en side jeg ser når appen åpner.» Kurssiden hoppet like langt ned hver gang
// Tor byttet app og tilbake. Denne finner lista sin rullevisning, lagrer nøyaktig hvor den står når appen går i
// bakgrunnen, og legger den tilbake når appen kommer fram igjen (flere ganger det første sekundet, siden
// navigasjonslinja og data kan legge seg til rette etterpå). Rører ikke lista mens Tor selv ruller.
#if os(iOS)
import UIKit

struct HuskRulling: UIViewRepresentable {
    func makeUIView(context: Context) -> HuskRullingVisning { HuskRullingVisning() }
    func updateUIView(_ uiView: HuskRullingVisning, context: Context) {}
}

final class HuskRullingVisning: UIView {
    private weak var rulle: UIScrollView?
    private var lagret: CGPoint?
    private var observatorer: [NSObjectProtocol] = []

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, observatorer.isEmpty else { return }
        let nc = NotificationCenter.default
        observatorer.append(nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.lagre() }
        })
        observatorer.append(nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.gjenopprett() }
        })
    }

    deinit { observatorer.forEach { NotificationCenter.default.removeObserver($0) } }

    /// Lista ligger ved siden av denne visningen: let et par nivåer opp og ta den største rullevisningen derfra.
    private func finnRulle() -> UIScrollView? {
        if let rulle { return rulle }
        var v: UIView? = superview
        for _ in 0..<4 {
            guard let s = v else { break }
            if let r = Self.storsteRulle(i: s) { rulle = r; return r }
            v = s.superview
        }
        return nil
    }

    private static func storsteRulle(i v: UIView) -> UIScrollView? {
        var best: UIScrollView?
        var ko: [UIView] = [v]
        while !ko.isEmpty {
            let x = ko.removeFirst()
            if let r = x as? UIScrollView, r.bounds.height > (best?.bounds.height ?? 0) { best = r }
            ko.append(contentsOf: x.subviews)
        }
        return best
    }

    private func lagre() {
        guard let r = finnRulle() else { return }
        lagret = r.contentOffset
    }

    private var vakt: NSKeyValueObservation?
    private var vaktTil = Date.distantPast

    /// Legg posisjonen tilbake, og pass på i 1,5 s etterpå: flytter lista seg av seg selv (navigasjonslinja eller
    /// data som legger seg til rette), settes den tilbake – men aldri mens Tor selv ruller. Ingen faste pauser.
    private func gjenopprett() {
        guard let mal = lagret, let r = finnRulle() else { return }
        vaktTil = Date().addingTimeInterval(1.5)
        sett(r, mal)
        vakt = r.observe(\.contentOffset, options: [.new]) { [weak self] r, _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if Date() > self.vaktTil || r.isTracking || r.isDragging || r.isDecelerating {
                    self.vakt = nil; self.lagret = nil; return
                }
                self.sett(r, mal)
            }
        }
    }

    private func sett(_ r: UIScrollView, _ mal: CGPoint) {
        let maks = max(-r.adjustedContentInset.top, r.contentSize.height - r.bounds.height + r.adjustedContentInset.bottom)
        let y = min(max(mal.y, -r.adjustedContentInset.top), maks)
        if abs(r.contentOffset.y - y) > 1 { r.setContentOffset(CGPoint(x: r.contentOffset.x, y: y), animated: false) }
    }
}
#else
struct HuskRulling: View { var body: some View { EmptyView() } }
#endif

// MARK: Oppdater (Tor 16.12.2026: «legg til refresh-knapper der jeg på iOS kan trekke ned for å refreshe»)
// iPhone: dra ned for å oppdatere, som før. Mac: samme handling på en ↻-knapp i verktøylinja, og ⌘R
// (menyen «Gå til → Oppdater») kjører oppdateringen til siden som vises. Bruk alltid denne i stedet for
// .refreshable, så Mac-utgaven får knappen der iPhone kan dra ned.

struct OppdaterSidenNokkel: FocusedValueKey {
    typealias Value = OppdaterHandling
}

/// Oppdateringen til siden som vises, så ⌘R på Mac kan kjøre den
struct OppdaterHandling {
    let kjor: @Sendable () async -> Void
}

extension FocusedValues {
    var oppdaterSiden: OppdaterHandling? {
        get { self[OppdaterSidenNokkel.self] }
        set { self[OppdaterSidenNokkel.self] = newValue }
    }
}

extension View {
    /// Dra ned for å oppdatere på iPhone, ↻-knapp og ⌘R på Mac
    func oppdaterbar(_ handling: @escaping @Sendable () async -> Void) -> some View {
        modifier(Oppdaterbar(handling: handling))
    }
}

struct Oppdaterbar: ViewModifier {
    let handling: @Sendable () async -> Void
    #if os(macOS)
    @State private var oppdaterer = false
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        content.refreshable { await handling() }
        #else
        content
            .refreshable { await handling() }
            .focusedSceneValue(\.oppdaterSiden, OppdaterHandling(kjor: handling))
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button {
                        guard !oppdaterer else { return }
                        oppdaterer = true
                        Task {
                            await handling()
                            oppdaterer = false
                        }
                    } label: {
                        if oppdaterer {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Oppdater", systemImage: "arrow.clockwise")
                        }
                    }
                    .help("Hent på nytt fra Fiken (⌘R)")
                    .disabled(oppdaterer)
                }
            }
        #endif
    }
}


// Animasjoner som respekterer «Reduser bevegelse» (kodegjennomgangen 21.12.2026): fjær blir en rolig toning.
extension Animation {
    static var reduserBevegelse: Bool {
        #if os(iOS)
        UIAccessibility.isReduceMotionEnabled
        #else
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #endif
    }
    static var fjaer: Animation { reduserBevegelse ? .easeInOut(duration: 0.2) : .spring }
    static var fjaerRaskt: Animation { reduserBevegelse ? .easeInOut(duration: 0.2) : .snappy }
}

/// Tekstfelt der lang tekst brytes over flere linjer i stedet for å gjemmes bak kanten, men der returtasten fortsatt er
/// «Ferdig»: linjeskiftet tas ut, tastaturet lukkes og `ferdig` kjøres (feiljakt 2026-12-25-skjerm-regnskap-*-kuttes).
struct BrytendeFelt: View {
    let navn: String
    @Binding var tekst: String
    var ferdig: () -> Void = {}
    @FocusState private var iFeltet: Bool

    var body: some View {
        // Tittelen som ledetekst, ikke etikett (Mac satte den foran feltet). Høyden følger teksten, også inne i en
        // rads etikett, der navnet ellers ble klemt nesten bort (25.12.2026)
        TextField("", text: $tekst, prompt: Text(navn), axis: .vertical)
            .labelsHidden()
            .accessibilityLabel(navn)
            .fixedSize(horizontal: false, vertical: true)
            .focused($iFeltet)
            .submitLabel(.done)
            .onSubmit { ferdig() }
            .onChange(of: tekst) { gammel, ny in
                guard let svar = Self.utenLinjeskift(gammel, ny) else { return }
                tekst = svar.tekst
                if svar.retur { iFeltet = false; ferdig() }
            }
    }

    /// nil når teksten ikke har linjeskift. `retur`: ett linjeskift er skrevet (returtasten) – limt inn tekst får mellomrom.
    nonisolated static func utenLinjeskift(_ gammel: String, _ ny: String) -> (tekst: String, retur: Bool)? {
        guard ny.contains(where: \.isNewline) else { return nil }
        let uten = ny.filter { !$0.isNewline }
        if uten == gammel { return (gammel, true) }
        return (ny.split(whereSeparator: \.isNewline).joined(separator: " "), false)
    }
}
