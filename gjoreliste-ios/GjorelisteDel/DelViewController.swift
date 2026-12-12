import UIKit
import SwiftUI
import UniformTypeIdentifiers

// «Del til Gjøreliste» (skisse 8, valgt av Tor 12.12.2026).
// Et lite ark fra systemets Del-ark, likt «Ny oppgave» i appen: tittelen er fylt ut med sidens tittel eller teksten,
// under står lenken som én grå rad, og «Avbryt» / «Legg til» ligger i navigasjonslinja.
// Utvidelsen trenger verken nett eller innlogging: oppgaven legges i en kø i app-gruppa (Shared.addDelt),
// og appen lager den gjennom den vanlige køen neste gang den åpnes (Store.hentDelte).

private let delAccent = Color(red: 0.12, green: 0.42, blue: 0.33)

/// Det arket viser. Fylles fra det som ble delt.
final class DelModell: ObservableObject {
    @Published var tittel = ""
    @Published var lenke: URL? = nil
    @Published var bilder: [String] = []
    /// Hele teksten når den er lengre enn tittelen (legges i notatet).
    var helTekst: String? = nil

    var domene: String? {
        guard let h = lenke?.host else { return nil }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
    var tom: Bool { tittel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Foreslår en tittel hvis feltet er tomt (eller bare har domenet som nødløsning).
    func foresla(_ s: String?) {
        guard let s, tom || tittel == domene else { return }
        let ren = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if !ren.isEmpty { tittel = ren }
    }

    /// Tekst som fulgte med: første linje blir tittelen, hele teksten går i notatet hvis den er lengre.
    func settTekst(_ s: String?) {
        guard let s else { return }
        let ren = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ren.isEmpty else { return }
        // Teksten er bare en lenke (for eksempel en kopiert adresse)
        if lenke == nil, !ren.contains(" "), !ren.contains("\n"),
           let u = URL(string: ren), u.scheme == "http" || u.scheme == "https" {
            settLenke(u)
            return
        }
        let linjer = ren.components(separatedBy: .newlines)
        let forsteLinje = linjer.first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ren
        let forslag = forsteLinje.trimmingCharacters(in: .whitespaces)
        if helTekst == nil, ren != forslag { helTekst = ren }
        foresla(forslag)
    }

    func settLenke(_ url: URL?) {
        guard let url, lenke == nil else { return }
        guard url.scheme == "http" || url.scheme == "https" else { return }
        let hadde = tom
        lenke = url
        // Ingen tittel fulgte med: bruk domenet, så feltet ikke står tomt
        if hadde, let d = domene { tittel = d }
    }
}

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

    private func lesInnhold() {
        let m = modell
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
                vedlegg.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { verdi, _ in
                    let url = (verdi as? URL) ?? (verdi as? String).flatMap { URL(string: $0) }
                    DispatchQueue.main.async { m.settLenke(url) }
                }
            } else if vedlegg.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                vedlegg.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { verdi, _ in
                    let tekst = verdi as? String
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
        guard !lagret else { return }
        let m = modell
        let tittel = m.tittel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tittel.isEmpty else { return }
        var notat: [String] = []
        if let hel = m.helTekst, hel != tittel { notat.append(hel) }
        if !m.bilder.isEmpty { notat.append("Bilde: " + m.bilder.joined(separator: ", ")) }
        let ms = Int(Date().timeIntervalSince1970 * 1000)
        let id = "d" + String(ms, radix: 36) + String(Int.random(in: 0..<1296), radix: 36)
        lagret = true
        Shared.addDelt(DeltOppgave(id: id, t: tittel,
                                   url: m.lenke?.absoluteString, domene: m.domene,
                                   notat: notat.isEmpty ? nil : notat.joined(separator: "\n\n"),
                                   at: DelViewController.naa()))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    /// «12.12 kl. 13:30», som de andre kildene i «Hvor kommer dette fra».
    private static func naa() -> String {
        let k = Calendar.current.dateComponents([.day, .month, .hour, .minute], from: Date())
        return String(format: "%d.%d kl. %02d:%02d", k.day ?? 1, k.month ?? 1, k.hour ?? 0, k.minute ?? 0)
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
