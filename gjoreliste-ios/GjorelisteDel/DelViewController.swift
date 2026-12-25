import UIKit
import SwiftUI
import UniformTypeIdentifiers

// «Del til Gjøreliste» (skisse 8, valgt av Tor 12.12.2026).
// Et lite ark fra systemets Del-ark, likt «Ny oppgave» i appen: tittelen er fylt ut med sidens tittel eller teksten,
// under står lenken som én grå rad, og «Avbryt» / «Legg til» ligger i navigasjonslinja.
// Utvidelsen trenger verken nett eller innlogging: oppgaven legges i en kø i app-gruppa (Shared.addDelt),
// og appen lager den gjennom den vanlige køen neste gang den åpnes (Store.hentDelte).

private let delAccent = Color(UIColor { $0.userInterfaceStyle == .dark
    ? UIColor(red: 0.18, green: 0.59, blue: 0.45, alpha: 1) : UIColor(red: 0.12, green: 0.42, blue: 0.33, alpha: 1) })

// DelModell (det arket viser, og oppgaven som lages) ligger i DelModell.swift – delt med Mac-utvidelsen.

final class DelViewController: UIViewController {
    private let modell = DelModell()
    private var lagret = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        let skjerm = DelSkjerm(m: modell,
                               avbryt: { [weak self] in self?.avbryt() },
                               leggTil: { [weak self] in self?.leggTil() })
        let vert = UIHostingController(rootView: skjerm)
        addChild(vert)
        vert.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(vert.view)
        NSLayoutConstraint.activate([
            vert.view.topAnchor.constraint(equalTo: view.topAnchor),
            vert.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            vert.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            vert.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        vert.didMove(toParent: self)
        lesInnhold()
    }

    // MARK: Det som ble delt

    /// Lenker og tekst som ennå leses ut fra appen som delte (loadItem er asynkront). «Legg til» venter på dem,
    /// ellers ble oppgaven laget uten lenke når Tor trykket fort (gk-gjoreliste-1-17).
    private let lesing = DispatchGroup()

    private func lesInnhold() {
        let m = modell
        let lesing = self.lesing
        let elementer = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        // Safari legger sidens tittel her; Brev og Notater legger teksten her.
        let medfolgende = elementer.compactMap { $0.attributedContentText?.string ?? $0.attributedTitle?.string }
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        m.settTekst(medfolgende)

        for vedlegg in elementer.flatMap({ $0.attachments ?? [] }) {
            if vedlegg.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                // Første versjon: bare filnavnet tas med (i notatet), ikke selve bildet.
                m.bilder.append(vedlegg.suggestedName ?? "Bilde")
            } else if vedlegg.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                lesing.enter()
                vedlegg.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { verdi, _ in
                    let url = (verdi as? URL) ?? (verdi as? String).flatMap { URL(string: $0) }
                    DispatchQueue.main.async { m.settLenke(url); lesing.leave() }
                }
            } else if vedlegg.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                lesing.enter()
                vedlegg.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { verdi, _ in
                    let tekst = verdi as? String
                    DispatchQueue.main.async { m.settTekst(tekst); lesing.leave() }
                }
            }
        }
    }

    // MARK: Knappene

    private func avbryt() {
        extensionContext?.cancelRequest(withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
    }

    private func leggTil() {
        // To raske trykk skal ikke gi to oppgaver
        guard !lagret else { return }
        lagret = true
        // Venter på at lenken er lest ut (høyst 2 sekunder), så den kommer med (gk-gjoreliste-1-17)
        DispatchQueue.global(qos: .userInitiated).async { [lesing] in
            _ = lesing.wait(timeout: .now() + 2)
            DispatchQueue.main.async { self.lagre() }
        }
    }

    private func lagre() {
        guard let oppgave = modell.oppgave() else { lagret = false; return }
        Shared.addDelt(oppgave)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}

/// Arket: som «Ny oppgave» i appen (NewTaskSheet), med lenken som en grå rad under tittelen.
struct DelSkjerm: View {
    @ObservedObject var m: DelModell
    let avbryt: () -> Void
    let leggTil: () -> Void
    @FocusState private var skriver: Bool

    var body: some View {
        NavigationStack {
            Form {
                TextField("Noe du må huske?", text: $m.tittel, axis: .vertical)
                    .focused($skriver)
                    .onChange(of: m.tittel) { _, ny in
                        // Retur legger til, som i «Ny oppgave» (tittelen er én linje som kan bryte over flere)
                        if ny.contains("\n") {
                            m.tittel = ny.replacingOccurrences(of: "\n", with: "")
                            leggTil()
                        }
                    }
                if let d = m.domene {
                    Label(d, systemImage: "globe")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Lenke til \(d)")
                }
                if !m.bilder.isEmpty {
                    Label(m.bilder.joined(separator: ", "), systemImage: "photo")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Bilde: \(m.bilder.joined(separator: ", "))")
                }
            }
            .navigationTitle("Ny oppgave")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { avbryt() } }
                ToolbarItem(placement: .confirmationAction) { Button("Legg til") { leggTil() }.disabled(m.tom) }
            }
        }
        .tint(delAccent)
        // Ingenting å fylle ut med (for eksempel et bilde): tastaturet opp, så Tor kan skrive med en gang
        .onAppear { if m.tom { skriver = true } }
    }
}
