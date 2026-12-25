import AppKit
import SwiftUI
import UniformTypeIdentifiers

// «Del til Gjøreliste» på Mac (designvalg 5, Tor 12.12.2026): Gjøreliste står i Del-menyen, som på iPhone.
// Samme kø og samme modell som iPhone-utvidelsen: DelModell (gjoreliste-ios/GjorelisteDel/DelModell.swift) og
// Shared.addDelt (gjoreliste-ios/Shared). Utvidelsen trenger verken nett eller innlogging; Mac-appen lager
// oppgaven gjennom den vanlige køen neste gang den kommer fram (Store.hentDelte).
// Arket ser ut som «Ny oppgave» i Mac-appen (MacNewTaskSheet): tittel, feltet, og Avbryt / Legg til nederst.

private let delAccent = Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    ? NSColor(srgbRed: 0.18, green: 0.59, blue: 0.45, alpha: 1) : NSColor(srgbRed: 0.12, green: 0.42, blue: 0.33, alpha: 1) })

final class DelViewController: NSViewController {
    private let modell = DelModell()
    private var lagret = false

    override func loadView() {
        let skjerm = DelSkjerm(m: modell,
                               avbryt: { [weak self] in self?.avbryt() },
                               leggTil: { [weak self] in self?.leggTil() })
        let vert = NSHostingView(rootView: skjerm)
        vert.frame = NSRect(x: 0, y: 0, width: 440, height: 160)
        view = vert
        preferredContentSize = vert.fittingSize
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        lesInnhold()
    }

    // MARK: Det som ble delt

    private func lesInnhold() {
        let m = modell
        let elementer = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        // Safari legger sidens tittel her; Notater og Mail legger teksten her.
        let medfolgende = elementer.compactMap { $0.attributedContentText?.string ?? $0.attributedTitle?.string }
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        m.settTekst(medfolgende)

        for vedlegg in elementer.flatMap({ $0.attachments ?? [] }) {
            if vedlegg.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                // Som på iPhone: bare filnavnet tas med (i notatet), ikke selve bildet.
                m.bilder.append(vedlegg.suggestedName ?? "Bilde")
            } else if vedlegg.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                vedlegg.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { verdi, _ in
                    let url = (verdi as? URL)
                        ?? (verdi as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                        ?? (verdi as? String).flatMap { URL(string: $0) }
                    DispatchQueue.main.async { m.settLenke(url) }
                }
            } else if vedlegg.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                vedlegg.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { verdi, _ in
                    let tekst = (verdi as? String) ?? (verdi as? Data).flatMap { String(data: $0, encoding: .utf8) }
                    DispatchQueue.main.async { m.settTekst(tekst) }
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
        guard !lagret, let oppgave = modell.oppgave() else { return }
        lagret = true
        Shared.addDelt(oppgave)
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}

/// Arket: som «Ny oppgave» i Mac-appen, med lenken som en grå rad under feltet.
struct DelSkjerm: View {
    @ObservedObject var m: DelModell
    let avbryt: () -> Void
    let leggTil: () -> Void
    @FocusState private var skriver: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Ny oppgave").font(.headline)
            TextField("Noe du må huske?", text: $m.tittel)
                .textFieldStyle(.roundedBorder)
                .font(.title3)
                .focused($skriver)
                .onSubmit { leggTil() }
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
            HStack {
                Button("Avbryt", role: .cancel) { avbryt() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Legg til") { leggTil() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(m.tom)
            }
        }
        .padding(20)
        .frame(width: 440)
        .tint(delAccent)
        .onAppear { skriver = true }
    }
}
