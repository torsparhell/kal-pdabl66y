import SwiftUI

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
    @State private var feil: String?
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
                        Text("For eksempel: godkjenne innkalling, Fredrik orienterer om situasjonen i Baneservice, valg av tillitsvalgt, eventuelt")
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

                if let feil {
                    Label("Sakslista ble ikke laget: \(feil)", systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.red)
                }
                HStack(spacing: 12) {
                    Button { Task { await lag() } } label: {
                        if lager {
                            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Claude rydder sakslista") }
                        } else {
                            Label("Lag sakslista av det jeg skrev", systemImage: "sparkles")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(lager || tekst.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if harSaker {
                        Button("Lukk uten å lage saker") { apen = false }.buttonStyle(.borderless)
                    }
                }
            }
        }
        .onAppear { tekst = UserDefaults.standard.string(forKey: nokkel) ?? "" }
        .onChange(of: tekst) { _, ny in
            if ny.isEmpty { UserDefaults.standard.removeObject(forKey: nokkel) }
            else { UserDefaults.standard.set(ny, forKey: nokkel) }
        }
    }

    private func lag() async {
        guard !lager else { return }   // dobbeltklikk ga to like sakslister (gjennomgang 12.12.2026)
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let body = try? JSONSerialization.data(withJSONObject: ["mote_id": moteId, "tekst": t]) else { return }
        lager = true; feil = nil
        defer { lager = false }
        do {
            _ = try await API.shared.raw("functions/v1/mote-saksliste", body: body, timeout: 60)
            tekst = ""; apen = false
            await store.lastMote(moteId)
            await store.lastMoter(stille: true)
        } catch {
            feil = error.localizedDescription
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
    @State private var lagre: Task<Void, Never>?
    @State private var rydd: Task<Void, Never>?
    @State private var rydder = false
    @State private var visNotater = false
    @State private var feil: String?

    private var mote: Mote? { store.mote(moteId) }
    private var punkter: NotatPunkter? { mote?.notat_punkter }
    private var utdatert: Bool {
        let t = notater.trimmingCharacters(in: .whitespacesAndNewlines)
        return !t.isEmpty && punkter?.fra != t
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(punkter?.punkter.isEmpty == false ? "Hovedpunkter fra notatene dine" : "Notater")
                    .font(.system(.title2, design: .serif, weight: .medium))
                Spacer()
                if rydder {
                    HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Claude rydder notatene") }
                        .font(.callout).foregroundStyle(.secondary)
                } else if utdatert && punkter != nil {
                    Button("Oppdater hovedpunktene nå", systemImage: "sparkles") { Task { await lagPunkter() } }
                        .buttonStyle(.borderless)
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
                            }
                        }
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.accentColor.opacity(0.07), in: .rect(cornerRadius: 16))
            }
            if let feil {
                Label("Hovedpunktene ble ikke laget: \(feil)", systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.red)
            }

            // Notatene dine: i bakgrunnen når det finnes hovedpunkter, åpne ellers
            let harPunkter = punkter?.punkter.isEmpty == false
            DisclosureGroup(isExpanded: Binding(get: { !harPunkter || visNotater }, set: { visNotater = $0 })) {
                TextField("Skriv løst mens møtet går. Claude rydder det til hovedpunkter.", text: $notater, axis: .vertical)
                    .lineLimit(8...30)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.12)))
                    .padding(.top, 6)
            } label: {
                Text(harPunkter ? "Mine notater (det du skrev)" : "Mine notater").font(.headline)
            }
        }
        .onAppear { notater = mote?.mine_notater ?? "" }
        .folgServer(mote?.mine_notater ?? "", tekst: $notater)
        .onChange(of: notater) { _, ny in
            lagre?.cancel()
            lagre = Task {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, ny != store.mote(moteId)?.mine_notater else { return }
                store.oppdaterMote(moteId, ["mine_notater": ny])
            }
            rydd?.cancel()
            rydd = Task {
                try? await Task.sleep(for: .seconds(20))
                guard !Task.isCancelled else { return }
                await lagPunkter()
            }
        }
        .onDisappear {
            rydd?.cancel()
            if utdatert {
                // Ikke bundet til visningen: lag punktene selv om Tor har gått ut av møtet
                let id = moteId
                Task.detached {
                    try? await Task.sleep(for: .seconds(2))
                    if let body = try? JSONSerialization.data(withJSONObject: ["mote_id": id]) {
                        _ = try? await API.shared.raw("functions/v1/mote-notatpunkter", body: body, timeout: 60)
                    }
                }
            }
        }
    }

    private func lagPunkter() async {
        guard utdatert, !rydder else { return }
        // Notatet må være lagret først, ellers lager Claude punkter av den gamle teksten
        if notater != store.mote(moteId)?.mine_notater {
            store.oppdaterMote(moteId, ["mine_notater": notater])
            try? await Task.sleep(for: .seconds(2))
        }
        guard let body = try? JSONSerialization.data(withJSONObject: ["mote_id": moteId]) else { return }
        rydder = true; feil = nil
        defer { rydder = false }
        do {
            _ = try await API.shared.raw("functions/v1/mote-notatpunkter", body: body, timeout: 60)
            await store.lastMoter(stille: true)
        } catch {
            feil = error.localizedDescription
        }
    }
}
