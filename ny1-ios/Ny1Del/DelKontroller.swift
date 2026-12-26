import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// «Send til Lokal KI» i delingsarket. Legger det som deles i den delte nøkkelringen og åpner appen.
final class DelKontroller: UIViewController {
    private let innhold = Delt()

    override func viewDidLoad() {
        super.viewDidLoad()
        let v = UIHostingController(rootView: DelVisning(delt: innhold, avbryt: { [weak self] in self?.lukk() }, send: { [weak self] in self?.send($0) }))
        addChild(v)
        v.view.frame = view.bounds
        v.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(v.view)
        v.didMove(toParent: self)
        Task { await innhold.les(extensionContext?.inputItems as? [NSExtensionItem] ?? []) }
    }
    private func lukk() { extensionContext?.completeRequest(returningItems: nil) }
    private func send(_ instruks: String) {
        guard DelPakke(tekst: innhold.tekst, instruks: instruks, filer: innhold.filer).lagre() else { innhold.feil = "Fikk ikke lagt det klar. Prøv igjen."; return }
        aapne(Inngang.del.url) { [weak self] ok in
            Task { @MainActor in
                if !ok {
                    self?.innhold.feil = "Ligger klar. Åpne Lokal KI, så går det i gang."
                    try? await Task.sleep(for: .seconds(2))
                }
                self?.lukk()
            }
        }
    }
    /// En utvidelse kan ikke kalle UIApplication direkte, så den hentes fra svarkjeden (samme måte som «Del til Brev»)
    private func aapne(_ url: URL, ferdig: @escaping (Bool) -> Void) {
        let sel = NSSelectorFromString("openURL:options:completionHandler:")
        var r: UIResponder? = self
        while let n = r {
            if n is UIApplication, n.responds(to: sel), let imp = n.method(for: sel) {
                typealias F = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
                let svar: @convention(block) (Bool) -> Void = { ferdig($0) }
                unsafeBitCast(imp, to: F.self)(n, sel, url as NSURL, NSDictionary(), svar as AnyObject)
                return
            }
            r = n.next
        }
        ferdig(false)
    }
}

@MainActor @Observable
final class Delt {
    var tekst = ""
    var filer: [DelPakke.Fil] = []
    var leser = true
    var feil: String?

    func les(_ ting: [NSExtensionItem]) async {
        for t in ting {
            for p in t.attachments ?? [] {
                if p.hasItemConformingToTypeIdentifier(UTType.url.identifier), !p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                    if let u = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL { legg(u.absoluteString) }
                } else if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier), !p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                    if let s = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String { legg(s) }
                } else if let f = await Self.fil(p) {
                    if f.data.count > 15_000_000 { feil = "\(f.navn) er for stor og er ikke med." } else { filer.append(f) }
                }
            }
            if tekst.isEmpty, filer.isEmpty, let s = t.attributedContentText?.string { legg(s) }
        }
        leser = false
        if tekst.isEmpty, filer.isEmpty, feil == nil { feil = "Fant ikke noe å sende." }
    }
    private func legg(_ s: String) { tekst += (tekst.isEmpty ? "" : "\n\n") + s }
    private nonisolated static func fil(_ p: NSItemProvider) async -> DelPakke.Fil? {
        guard let t = [UTType.image, .pdf, .text, .data].first(where: { p.hasItemConformingToTypeIdentifier($0.identifier) }) else { return nil }
        return await withCheckedContinuation { k in
            p.loadFileRepresentation(forTypeIdentifier: t.identifier) { u, _ in
                guard let u, let d = try? Data(contentsOf: u, options: .mappedIfSafe) else { return k.resume(returning: nil) }
                k.resume(returning: DelPakke.Fil(navn: u.lastPathComponent, type: u.pathExtension, data: Data(d)))
            }
        }
    }
}

struct DelVisning: View {
    let delt: Delt
    let avbryt: () -> Void
    let send: (String) -> Void
    @State private var fritekst = ""
    var body: some View {
        NavigationStack {
            Form {
                Section("Dette sendes") {
                    if !delt.tekst.isEmpty { Text(delt.tekst).font(.subheadline).lineLimit(4) }
                    ForEach(delt.filer.indices, id: \.self) { i in Label(delt.filer[i].navn, systemImage: "doc") }
                    if let f = delt.feil { Text(f).font(.footnote).foregroundStyle(.orange) }
                }
                Section {
                    ForEach(Jobb.deling) { j in Button { send(j.instruks) } label: { Label(j.navn, systemImage: j.symbol) } }
                }
                .disabled(!klar)
                Section {
                    TextField("Spør om noe annet", text: $fritekst, axis: .vertical).lineLimit(1...5)
                    Button("Send spørsmålet", systemImage: "arrow.up") { send(fritekst) }.disabled(!klar || fritekst.allSatisfy(\.isWhitespace))
                }
            }
            .navigationTitle("Send til Lokal KI").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Avbryt", systemImage: "xmark", action: avbryt) } }
        }
        .tint(Color("AccentColor"))
    }
    private var klar: Bool { !delt.leser && (!delt.tekst.isEmpty || !delt.filer.isEmpty) }
}
