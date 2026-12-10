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
