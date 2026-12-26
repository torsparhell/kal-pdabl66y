import SwiftUI
import Felles

/// Skriv sakslista selv (Tor 10.12.2026): når møtet ikke har fått saksliste, skriver Tor den løst,
/// og Claude (Edge-funksjonen mote-saksliste, Haiku, noen øre) gjør den om til ordentlige saker.
/// Det Tor skriver, lagres som utkast med en gang, så ingenting forsvinner om han går ut av møtet.
struct SkrivSaksliste: View {
    @Environment(Store.self) private var store
    let moteId: String
    /// Møtet har saker fra før: skjemaet er en liten lenke til det trykkes på
    var harSaker = false
    @State private var tekst = ""
    @State private var apen = false
    @State private var lager = false
    @FocusState private var skriver: Bool

    private var nokkel: String { "mote.sakslisteutkast.\(moteId)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if harSaker && !apen {
                Button("Skriv flere saker selv", systemImage: "square.and.pencil") { apen = true; skriver = true }
                    .buttonStyle(.borderless)
            } else {
                if !harSaker {
                    Label("Ingen saksliste ennå. Skriv den løst her, så rydder Claude den til ordentlige saker.", systemImage: "square.and.pencil")
                        .foregroundStyle(.secondary)
                }
                ZStack(alignment: .topLeading) {
                    if tekst.isEmpty {
                        Text("For eksempel: godkjenne innkalling, leder orienterer om økonomien, valg av tillitsvalgt, eventuelt")
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 5).padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $tekst)
                        .focused($skriver)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 90)
                }
                .padding(8)
                .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.12)))

                // Under hverandre og med brutt tekst når de ikke får plass på raden (stor skrift)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { lagKnapper(bryt: false) }
                    VStack(alignment: .leading, spacing: 10) { lagKnapper(bryt: true) }
                }
            }
        }
        .onAppear { tekst = UserDefaults.standard.string(forKey: nokkel) ?? "" }
        .onChange(of: tekst) { _, ny in
            if ny.isEmpty { UserDefaults.standard.removeObject(forKey: nokkel) }
            else { UserDefaults.standard.set(ny, forKey: nokkel) }
        }
    }

    @ViewBuilder private func lagKnapper(bryt: Bool) -> some View {
                    Button { Task { await lag() } } label: {
                        if lager {
                            KIVenter(tekst: "Claude rydder sakslista", liten: true)
                        } else if bryt {
                            HStack(spacing: 8) {
                                Image(systemName: "sparkles")
                                Text("Lag sakslista av det jeg skrev").fixedSize(horizontal: false, vertical: true)
                            }
                        } else {
                            KnappEtikett(tekst: "Lag sakslista av det jeg skrev", symbol: "sparkles", hoyde: 22)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(lager || tekst.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if harSaker {
                        Button("Lukk uten å lage saker") { apen = false }.buttonStyle(.borderless)
                    }
    }

    private func lag() async {
        guard !lager else { return }   // dobbeltklikk ga to like sakslister (gjennomgang 12.12.2026)
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let body = try? JSONSerialization.data(withJSONObject: ["mote_id": moteId, "tekst": t]) else { return }
        lager = true
        defer { lager = false }
        do {
            _ = try await API.shared.raw("functions/v1/mote-saksliste", body: body, timeout: 60)
            tekst = ""; apen = false
            await store.lastMote(moteId)
            await store.lastMoter(stille: true)
        } catch {
            // Tidsavbrudd: serveren kan ha laget sakene likevel – hent møtet før Tor prøver igjen (gk-mote-1-17)
            await store.lastMote(moteId)
            // Bare ved tidsavbrudd: ved andre feil er sakene kommet fra noe annet, og da skal det Tor skrev stå (ko-mote-22)
            if (error as? URLError)?.code == .timedOut, !(store.saker[moteId] ?? []).isEmpty, !harSaker { tekst = ""; apen = false; return }
            Feilbanner.shared.vis(tjeneste: "Claude (Lag sakslista)", feil: error, sted: "SkrivSaksliste") { Task { await lag() } }
        }
    }
}

/// Notatene til møtet (Tor 10.12.2026): det Tor skriver løst, rydder Claude til hovedpunkter som vises først.
/// Notatene hans ligger urørt under «Mine notater», sammenfoldet når det finnes hovedpunkter.
/// Lagres med en gang (etter 1 s), hovedpunktene lages når han har sluttet å skrive i 20 s eller går ut av møtet.
struct MoteNotater: View {
    @Environment(Store.self) private var store
    let moteId: String
    @State private var notater = ""
    @State private var visNotater = false
    // Tidtakeren, «rydder» og feilen ligger i Store: på iPhone lages visningen på nytt når raden rulles bort (13.12.2026)
    private var rydder: Bool { store.rydderPunkter.contains(moteId) }

    private var mote: Mote? { store.mote(moteId) }
    private var punkter: NotatPunkter? { mote?.notat_punkter }
    private var utdatert: Bool {
        let t = notater.trimmingCharacters(in: .whitespacesAndNewlines)
        return !t.isEmpty && punkter?.fra != t
    }
    private func lagPunkter() async { await store.lagPunkter(moteId) }

    private var overskrift: some View {
        Text(punkter?.punkter.isEmpty == false ? "Hovedpunkter fra notatene dine" : "Notater")
            .font(.system(.title2, design: .serif, weight: .medium))
    }

    @ViewBuilder private var oppdatering: some View {
        if rydder {
            KIVenter(tekst: "Claude rydder notatene", liten: true)
                .font(.callout).foregroundStyle(.secondary)
        } else if utdatert && punkter != nil {
            Button("Oppdater", systemImage: "sparkles") { Task { await lagPunkter() } }
                .buttonStyle(.borderless)
                .accessibilityLabel("Oppdater hovedpunktene")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Knappen går under overskriften når de ikke får plass ved siden av hverandre
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    overskrift.fixedSize()
                    Spacer()
                    oppdatering.fixedSize()
                }
                VStack(alignment: .leading, spacing: 8) {
                    overskrift.fixedSize(horizontal: false, vertical: true)
                    oppdatering
                }
            }

            if let p = punkter?.punkter, !p.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(p.enumerated()), id: \.offset) { _, punkt in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Circle().fill(Color.accentColor).frame(width: 7, height: 7).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                            VStack(alignment: .leading, spacing: 2) {
                                if let sak = punkt.sak, !sak.isEmpty {
                                    Text(sak).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                }
                                Text(punkt.tekst).font(.system(.body, design: .serif)).textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.accentColor.opacity(0.07), in: .rect(cornerRadius: 16))
            }

            // Notatene dine: i bakgrunnen når det finnes hovedpunkter, åpne ellers
            let harPunkter = punkter?.punkter.isEmpty == false
            DisclosureGroup(isExpanded: Binding(get: { !harPunkter || visNotater }, set: { visNotater = $0 })) {
                NotatFelt("Skriv løst mens møtet går. Claude rydder det til hovedpunkter.", tekst: $notater, minLinjer: 8)
                    .padding(12)
                    .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.12)))
                    .padding(.top, 6)
            } label: {
                Text(harPunkter ? "Mine notater (det du skrev)" : "Mine notater").font(.headline)
            }
        }
        .onAppear {
            // Det som ventet på lagring (fra forrige utgave av feltet) lagres først, så feltet viser det Tor skrev sist
            store.lagreNa("mote-\(moteId)")
            notater = mote?.mine_notater ?? ""
        }
        .folgServer(mote?.mine_notater ?? "", tekst: $notater, nokkel: Store.fletteNokkel("mote_moter", moteId, "mine_notater"))
        .onChange(of: notater) { _, ny in
            let id = moteId
            store.lagreSnart("mote-\(id)") { [store] in
                guard ny != store.mote(id)?.mine_notater else { return }
                store.oppdaterMote(id, ["mine_notater": ny])
            }
            // Bare når Tor har skrevet noe – ikke når feltet fylles fordi visningen er laget på nytt eller fra serveren
            if ny != (store.mote(id)?.mine_notater ?? "") { store.lagPunkterSnart(id, om: 20) }
        }
        .onDisappear {
            // Raden kan bare være rullet ut av bildet (iPhone): lagre det som venter nå, så ingenting går tapt
            store.lagreNa("mote-\(moteId)")
            #if os(macOS)
            // Magasin på Mac: visningen forsvinner bare når Tor går ut av møtet – lag punktene om 2 s, som før.
            // På iPhone gjør MoteView det når møtesiden forsvinner.
            store.lagPunkterSnart(moteId, om: 2)
            #endif
        }
    }
}
