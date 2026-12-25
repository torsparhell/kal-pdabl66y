import UIKit
import UniformTypeIdentifiers
import Security

/// «Del til Brev» (Tor 2.12.2026): bilder, filer, lenker og tekst fra andre apper blir en ny e-post i Brev.
/// Utvidelsen legger det som deles i den delte nøkkelringen (samme gruppe som widgeten) og åpner Brev,
/// som lager skrivevinduet med vedleggene. Ingen app-gruppe trengs.
final class ShareViewController: UIViewController {
    private let label = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        label.text = "Lager e-post i Brev …"
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.textAlignment = .center
        label.numberOfLines = 0
        let stack = UIStackView(arrangedSubviews: [spinner, label])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
        ])
        spinner.startAnimating()
        Task { await behandle() }
    }

    private func behandle() async {
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        var pakke = DelPakke()
        var størrelse = 0
        var utelatt: [String] = []
        for item in items {
            if let tekst = item.attributedContentText?.string, !tekst.isEmpty { pakke.tekst.append(tekst) }
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   !provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier),
                   let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
                    pakke.lenker.append(url.absoluteString)
                    continue
                }
                if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                   !provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier),
                   let tekst = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
                    pakke.tekst.append(tekst)
                    continue
                }
                // Over 20 MB tar ikke e-post imot uansett. Størrelsen sjekkes før fila leses inn, så en stor video
                // ikke får iOS til å stoppe utvidelsen, og det som blir utelatt sies fra om (gj-b12-08)
                switch await Self.fil(from: provider, plass: 20_000_000 - størrelse) {
                case .fil(let fil):
                    størrelse += fil.data.count
                    pakke.filer.append(fil)
                case .forStor(let navn):
                    utelatt.append(navn)
                case .ingen:
                    break
                }
            }
        }
        // Ingenting å legge i en e-post: si fra i stedet for å åpne et tomt utkast (gk-brev-4-24)
        guard !pakke.erTom else {
            ferdig(utelatt.isEmpty ? "Fant ikke noe som kan legges i en e-post."
                   : utelatt.count == 1 ? "\(utelatt[0]) er for stor for e-post." : "Filene er for store for e-post.")
            return
        }
        let id = UUID().uuidString
        let status = DelPakke.lagre(pakke, id: id)
        guard status == errSecSuccess else {
            ferdig("Fikk ikke lagt det klar for Brev (feilkode \(status)). Prøv igjen.")
            return
        }
        if !utelatt.isEmpty {
            spinner.stopAnimating()
            label.text = (utelatt.count == 1 ? "\(utelatt[0]) er for stor for e-post og er ikke med."
                          : "\(utelatt.count) filer er for store for e-post og er ikke med.")
            try? await Task.sleep(for: .seconds(2.5))
        }
        // Fullfør først når iOS har åpnet Brev; avsluttes utvidelsen før det, blir åpningen avbrutt (Tor 8.12.2026)
        åpne(URL(string: "brev://del?id=\(id)")!) { [weak self] ok in
            Task { @MainActor in self?.avslutt(ok) }
        }
        // Svarer ikke iOS, blir ikke delingsarket hengende
        try? await Task.sleep(for: .seconds(3))
        avslutt(false)
    }

    private var avsluttet = false
    private func avslutt(_ ok: Bool) {
        guard !avsluttet else { return }
        avsluttet = true
        if ok { ferdig(nil) } else { åpneSelv() }
    }

    /// Fikk ikke åpnet Brev automatisk: e-posten ligger klar, og Brev henter den neste gang appen åpnes
    private func åpneSelv() {
        spinner.stopAnimating()
        label.text = "E-posten ligger klar.\nÅpne Brev, så kommer den opp."
        Task {
            try? await Task.sleep(for: .seconds(2))
            extensionContext?.completeRequest(returningItems: nil)
        }
    }

    private enum Hentet { case fil(DelPakke.Fil), forStor(String), ingen }

    private static func fil(from provider: NSItemProvider, plass: Int) async -> Hentet {
        let typer = [UTType.image, .movie, .pdf, .data, .item]
        guard let type = typer.first(where: { provider.hasItemConformingToTypeIdentifier($0.identifier) }) else { return .ingen }
        return await withCheckedContinuation { c in
            provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
                guard let url else { c.resume(returning: .ingen); return }
                let navn = provider.suggestedName.map { n in
                    n.contains(".") ? n : n + "." + (url.pathExtension.isEmpty ? "dat" : url.pathExtension)
                } ?? url.lastPathComponent
                let størrelse = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                guard størrelse < plass else { c.resume(returning: .forStor(navn)); return }
                guard let data = try? Data(contentsOf: url) else { c.resume(returning: .ingen); return }
                guard data.count < plass else { c.resume(returning: .forStor(navn)); return }
                let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                c.resume(returning: .fil(DelPakke.Fil(navn: navn, mime: mime, data: data)))
            }
        }
    }

    /// Åpner Brev fra utvidelsen. UIApplication kan ikke kalles direkte i en utvidelse, så den hentes fra
    /// svarkjeden og open(_:options:completionHandler:) kalles med Objective-C-typene metoden faktisk tar
    /// (NSURL, NSDictionary og en blokk). Før ble en Swift-ordbok og -closure sendt inn, og ingenting skjedde.
    private func åpne(_ url: URL, ferdig: @escaping (Bool) -> Void) {
        let sel = NSSelectorFromString("openURL:options:completionHandler:")
        var r: UIResponder? = self
        while let neste = r {
            if neste is UIApplication, neste.responds(to: sel), let imp = neste.method(for: sel) {
                typealias Åpne = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
                let f = unsafeBitCast(imp, to: Åpne.self)
                let svar: @convention(block) (Bool) -> Void = { ok in ferdig(ok) }
                f(neste, sel, url as NSURL, NSDictionary(), svar as AnyObject)
                return
            }
            r = neste.next
        }
        ferdig(false)
    }

    private func ferdig(_ feil: String?) {
        if let feil {
            spinner.stopAnimating()
            label.text = feil
            Task {
                try? await Task.sleep(for: .seconds(2))
                extensionContext?.cancelRequest(withError: NSError(domain: "Brev", code: 1))
            }
        } else {
            extensionContext?.completeRequest(returningItems: nil)
        }
    }
}
