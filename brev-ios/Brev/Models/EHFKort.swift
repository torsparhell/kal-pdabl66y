import SwiftUI
import Felles
import WebKit
import SwiftMail

/// Kortet i leseren for EHF-varsler fra Fiken som skal videre (Tor 5.12.2026, se Services/FikenEHF.swift).
/// Henter PDF-en fra Fiken med en gang e-posten åpnes, viser nøyaktig hva som sendes (til, emne, tekst, vedlegg),
/// og sender + flytter EHF-en til papirkurven i Fiken først når Tor trykker. Felles for iPhone og Mac.
struct EHFKort: View {
    let item: MailItem
    /// Teksten i varselet (fakturanummeret står der)
    let tekst: () -> String

    @EnvironmentObject var mail: MailStore
    @ObservedObject private var ehf = FikenEHF.delt

    enum Tilstand: Equatable {
        case laster
        case innlogging
        case ikkeFunnet
        case klar(FikenEHFFaktura, Data)
        case sender(FikenEHFFaktura, Data)
        /// Sendt, men ikke bekreftet av serveren ennå (ligger i utboksen)
        case iUtboks(FikenEHFFaktura, String)
        case feil(String)
    }

    @State private var tilstand: Tilstand = .laster
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var loggInn = false
    @State private var visTekst = false
    @State private var slettFeil: String?
    @State private var sletter = false

    private var leverandor: String { FikenEHF.leverandor(i: item) ?? "" }
    private var fakturanr: String? { FikenEHF.fakturanummer(tekst()) }
    private var regel: EHFRegel? { ehf.regel(for: leverandor) }

    var body: some View {
        Group {
            if let regel { kort(regel) } else { Color.clear.frame(height: 0) }
        }
        // Rolig overgang mellom Henter/Logg inn/Klar/Sender/Sendt, så kortet ikke hopper (gk-brev-3-22)
        .animation(reduceMotion ? nil : .snappy, value: tilstand)
        .animation(reduceMotion ? nil : .snappy, value: sletter)
        .task { if !ehf.oppsettLastet { await ehf.lastOppsett() } }
    }

    private func kort(_ regel: EHFRegel) -> some View {
            VStack(alignment: .leading, spacing: 10) {
                Label("EHF fra \(leverandor)", systemImage: "doc.richtext")
                    .font(.subheadline.weight(.semibold))
                innhold(regel)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 0.5)
            }
            .task(id: item.id) { await hent() }
            .sheet(isPresented: $loggInn) {
                FikenInnloggingArk {
                    loggInn = false
                    FikenEHF.delt.nullstill()
                    Task { await hent() }
                }
            }
    }

    @ViewBuilder
    private func innhold(_ regel: EHFRegel) -> some View {
        let mottaker = regel.mottaker_navn.map { "\($0) (\(regel.mottaker))" } ?? regel.mottaker
        if let s = ehf.sendtFor(fakturanr: fakturanr, leverandor: leverandor) {
            sendtVisning(s)
        } else {
            switch tilstand {
            case .laster:
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Henter PDF-en fra Fiken").font(.footnote).foregroundStyle(.secondary)
                }
            case .innlogging:
                Text("Brev må være logget inn på Fiken for å hente PDF-en. Bruk e-post og passord (Google-innlogging virker ikke inne i apper).")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { loggInn = true } label: {
                    KnappEtikett(tekst: "Logg inn på Fiken", symbol: "person.crop.circle.badge.checkmark", hoyde: 30, fyll: true)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
            case .ikkeFunnet:
                Label("Fant ikke EHF-en blant de ubehandlede i Fiken. Den er kanskje alt behandlet eller slettet.", systemImage: "questionmark.circle")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Prøv igjen") { Task { await hent() } }.buttonStyle(.bordered).buttonBorderShape(.capsule)
            case .feil(let melding):
                Label(melding, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Prøv igjen") { Task { await hent() } }.buttonStyle(.bordered).buttonBorderShape(.capsule)
            case .klar(let f, let pdf), .sender(let f, let pdf):
                let sender = { if case .sender = tilstand { return true }; return false }()
                forslag(f, pdf: pdf, regel: regel, mottaker: mottaker, sender: sender)
            case .iUtboks(let f, let melding):
                Label(melding, systemImage: "tray.and.arrow.up")
                    .font(.footnote).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Ikke send på nytt. Når e-posten er sendt fra utboksen, kan du slette EHF-en i Fiken her.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { Task { await slettEtterpaa(f, til: regel.mottaker) } } label: {
                    KnappEtikett(tekst: sletter ? "Sletter" : "Slett EHF-en i Fiken", symbol: "trash", hoyde: 22)
                }
                .buttonStyle(.bordered).buttonBorderShape(.capsule)
                .disabled(sletter)
            }
        }
    }

    @ViewBuilder
    private func forslag(_ f: FikenEHFFaktura, pdf: Data, regel: EHFRegel, mottaker: String, sender: Bool) -> some View {
        // Ikke grå tekstvegg (gk-brev-3-20): beløpet fett, innholdet i vanlig tekstfarge, bare etikettene grå
        VStack(alignment: .leading, spacing: 4) {
            Text("kr \(FikenEHF.belop(f.belop))").font(.subheadline.weight(.semibold))
                + Text((f.forfall.map { " · forfall " + FikenEHF.dato($0) } ?? "") + (regel.gjelder.map { " · " + $0 } ?? ""))
                    .font(.subheadline)
            (Text("Til ").foregroundStyle(.secondary) + Text(mottaker)).font(.footnote)
            (Text("Emne ").foregroundStyle(.secondary) + Text(FikenEHF.emne(f))).font(.footnote)
            Label("\(f.filnavn) (\(ByteCountFormatter.string(fromByteCount: Int64(pdf.count), countStyle: .file)))", systemImage: "paperclip")
                .font(.footnote)
                .foregroundStyle(Color.accentColor)
        }
        DisclosureGroup(isExpanded: $visTekst) {
            Text(FikenEHF.tekst(f))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
        } label: {
            Text("Teksten som sendes").font(.footnote)
        }
        Button { Task { await send(f, pdf: pdf, regel: regel) } } label: {
            KnappEtikett(tekst: sender ? "Sender" : "Send PDF og slett EHF-en", symbol: "paperplane", hoyde: 30, fyll: true)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .disabled(sender)
        Text("EHF-en går i papirkurven i Fiken (kan hentes tilbake).")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func sendtVisning(_ s: EHFSendt) -> some View {
        let tid = s.dato.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? ""
        Label("PDF sendt til \(s.sendt_til) \(tid)", systemImage: "checkmark.circle.fill")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.green)
            .fixedSize(horizontal: false, vertical: true)
        if s.slettet {
            Text("EHF-en er flyttet til papirkurven i Fiken.").font(.footnote).foregroundStyle(.secondary)
        } else {
            Text("EHF-en ligger fortsatt i Fiken.").font(.footnote).foregroundStyle(.orange)
            if case .klar(let f, _) = tilstand {
                Button { Task { await slettEtterpaa(f, til: s.sendt_til) } } label: {
                    KnappEtikett(tekst: sletter ? "Sletter" : "Slett EHF-en i Fiken", symbol: "trash", hoyde: 22)
                }
                .buttonStyle(.bordered).buttonBorderShape(.capsule)
                .disabled(sletter)
            }
            if let slettFeil {
                Text(slettFeil).font(.footnote).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Handlinger

    private func hent() async {
        if !ehf.oppsettLastet { await ehf.lastOppsett() }
        if let s = ehf.sendtFor(fakturanr: fakturanr, leverandor: leverandor), s.slettet { return }
        tilstand = .laster
        do {
            guard let f = try await ehf.finn(leverandor: leverandor, fakturanr: fakturanr) else {
                tilstand = .ikkeFunnet
                return
            }
            // Ligger den alt i utboksen (ikke sendt ennå), skal Send ikke komme tilbake – ellers går fakturaen ut to ganger
            if mail.outbox.contains(where: { $0.subject == FikenEHF.emne(f) && $0.delivered != true }) {
                tilstand = .iUtboks(f, "E-posten ligger i utboksen og sendes når nettet er tilbake.")
                return
            }
            // Sendt fra utboksen etter at kortet sist ble vist: merk den som sendt (EHF-en ligger fortsatt i Fiken
            // og kan slettes herfra). Før kom «Send PDF» tilbake, og mottakeren kunne få fakturaen to ganger.
            if let regel, (UserDefaults.standard.stringArray(forKey: "brev.ehf.levert") ?? []).contains(FikenEHF.emne(f)) {
                await ehf.merkSendt(f, til: regel.mottaker, slettet: false)
            }
            tilstand = .klar(f, try await ehf.pdf(f))
        } catch FikenEHF.Feil.ikkeInnlogget {
            tilstand = .innlogging
        } catch where KalenderFeil.avbrutt(error) {   // Tor gikk videre: ikke en feil
        } catch {
            tilstand = .feil(MailStore.describe(error))
        }
    }

    private func send(_ f: FikenEHFFaktura, pdf: Data, regel: EHFRegel) async {
        if case .sender = tilstand { return }   // dobbelttrykk
        tilstand = .sender(f, pdf)
        let til = EmailAddress(name: regel.mottaker_navn, address: regel.mottaker)
        let ok = await mail.sendEHF(fra: item, til: til, emne: FikenEHF.emne(f), tekst: FikenEHF.tekst(f), pdf: pdf, filnavn: f.filnavn)
        guard ok else {
            FikenEHF.venterIUtboks(f, til: regel.mottaker)
            tilstand = .iUtboks(f, mail.actionError ?? "E-posten er ikke sendt ennå.")
            mail.actionError = nil
            return
        }
        var slettet = false
        var merknad: String?
        do { try await ehf.slett(f); slettet = true } catch { merknad = MailStore.describe(error); slettFeil = "Fikk ikke slettet EHF-en: " + MailStore.describe(error) }
        await ehf.merkSendt(f, til: regel.mottaker, slettet: slettet, merknad: merknad)
        tilstand = .klar(f, pdf)
    }

    private func slettEtterpaa(_ f: FikenEHFFaktura, til: String) async {
        sletter = true
        defer { sletter = false }
        do {
            try await ehf.slett(f)
            slettFeil = nil
            await ehf.merkSendt(f, til: til, slettet: true)
        } catch FikenEHF.Feil.ikkeInnlogget {
            loggInn = true
        } catch {
            slettFeil = "Fikk ikke slettet EHF-en: " + MailStore.describe(error)
        }
    }
}

// MARK: Hytteregninger videre til hyttekomiteen

/// Regning eller bilag som gjelder Lillebu eller Granholtet (Tor 21.12.2026): Claude Haiku foreslår å sende den videre
/// til hyttekomiteen, Tor avgjør. Samme kort og samme sending som EHF videre (ikke en egen side), men vedleggene kommer
/// fra e-posten og det er ingen EHF å slette i Fiken. Er Haiku usikker, står «Send til Fiken» også.
struct HytteKort: View {
    let item: MailItem
    let hytte: String
    /// Vedleggene i e-posten (regningen) – sendes med
    let filer: [MessagePart]
    /// Teksten i e-posten (sendes med under en kort linje)
    let tekst: () -> String

    @EnvironmentObject var mail: MailStore
    @ObservedObject private var ehf = FikenEHF.delt
    @State private var sender = false
    @State private var feil: String?
    @AppStorage(HytteSendt.lager) private var sendtListe = ""

    private var nøkkel: String { Fiken.key(item) }
    private var mottaker: HytteMottaker? { ehf.hytter.first { $0.hytte == hytte } }
    /// Ligger i utboksen og sendes av seg selv (dårlig nett): ingen knapp, ellers ble den sendt to ganger (fe-brev-02)
    private var iUtboks: Bool { mail.outbox.contains { $0.headers?[HytteSendt.overskrift] == nøkkel && $0.delivered != true } }
    private var erSendt: Bool { sendtListe.split(separator: "\n").contains { $0 == nøkkel } }

    var body: some View {
        Group {
            if let m = mottaker { kort(m) } else { Color.clear.frame(height: 0) }
        }
        .task { if !ehf.oppsettLastet { await ehf.lastOppsett() } }
        // Sendt fra den andre enheten? Da står «Sendt til» her også
        .task(id: nøkkel) { if !erSendt { await HytteSendt.hentFraServeren(nøkkel) } }
    }

    private func kort(_ m: HytteMottaker) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Gjelder \(m.navn)", systemImage: "house")
                .font(.subheadline.weight(.semibold))
            if iUtboks {
                Label("Ligger i utboksen. Sendes til \(m.mottaker_navn ?? m.mottaker) når nettet er tilbake.", systemImage: "clock")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if erSendt {
                Label("Sendt til \(m.mottaker_navn ?? m.mottaker)", systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.green)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Til: \(m.mottaker_navn.map { "\($0) (\(m.mottaker))" } ?? m.mottaker)")
                    ForEach(Array(filer.enumerated()), id: \.offset) { _, f in
                        Label(VedleggMerke.lesbart(f.suggestedFilename, type: f.contentType), systemImage: "paperclip")
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .font(.footnote)
                Button { Task { await send(m) } } label: {
                    KnappEtikett(tekst: sender ? "Sender" : "Send til \(m.navn.components(separatedBy: " ").first ?? m.navn)",
                                 symbol: "paperplane", hoyde: 30, fyll: true)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .disabled(sender)
                if let feil {
                    Label(feil, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 0.5)
        }
    }

    private func send(_ m: HytteMottaker) async {
        guard !sender, !erSendt, !iUtboks else { return }
        sender = true
        defer { sender = false }
        // Sendt (eller lagt i utboksen) fra den andre enheten siden kortet ble tegnet? Da sendes den ikke en gang til
        if await HytteSendt.hentFraServeren(nøkkel) { return }
        let emne = "Vs: " + Emne.rent(item.subject)
        let tekst = "Hei, denne gjelder \(m.navn).\n\n---------- Videresendt ----------\nFra: \(item.senderName) <\(item.senderAddress)>\nEmne: \(item.subject)\n\n" + tekst()
        let vedlegg = filer.compactMap { f in
            f.decodedData().map { Attachment(filename: f.suggestedFilename, mimeType: f.contentType, data: $0) }
        }
        let ok = await mail.sendVidere(fra: item, til: EmailAddress(name: m.mottaker_navn, address: m.mottaker),
                                       emne: emne, tekst: tekst, vedlegg: vedlegg, merke: "hytte", hytteKilde: nøkkel)
        // Merket «sendt» settes av MailStore idet e-posten legges i utboksen, og tas bort igjen hvis den slettes
        // derfra uten å være sendt (fe-brev-02) – ikke her, bare når sendingen lykkes med en gang
        if ok {
            feil = nil
        } else if mail.outbox.contains(where: { $0.headers?[HytteSendt.overskrift] == nøkkel }) {
            // Ligger i utboksen: kortet sier det selv
            feil = nil
            mail.actionError = nil
        } else {
            feil = mail.actionError ?? "E-posten er ikke sendt ennå."
            mail.actionError = nil
        }
    }
}

/// Hvilke hytteregninger som er sendt videre (fe-brev-02, 22.12.2026). Merket settes idet e-posten legges i utboksen,
/// og lagres både på enheten og i databasen (brev_fiken_sendt, nøkkel «hytte|<Message-ID>») så iPhone og Mac ser det
/// samme – som «Send til Fiken» (Fiken.markSent). Før sto merket bare på enheten som fikk sendt med en gang.
enum HytteSendt {
    /// Samme lager som kortet leser med @AppStorage: én nøkkel per linje
    static let lager = "brev.hytte.sendt"
    /// Overskriften i e-posten i utboksen som sier hvilken regning den gjelder
    static let overskrift = "X-Brev-Hytte-Kilde"

    private static func liste() -> [String] {
        (UserDefaults.standard.string(forKey: lager) ?? "").split(separator: "\n").map(String.init)
    }
    private static func lagre(_ l: [String]) {
        UserDefaults.standard.set(l.suffix(500).joined(separator: "\n"), forKey: lager)
    }

    static func merk(_ nøkkel: String, tilServer: Bool = true) {
        var l = liste()
        if !l.contains(nøkkel) { l.append(nøkkel); lagre(l) }
        guard tilServer else { return }
        Task {
            do {
                try await PushAPI.rpc("brev_fiken_sendt_merk", ["p_nokkel": "hytte|" + nøkkel])
            } catch PushAPI.Feil.ikkeInnlogget {
                // Uten gjøreliste-kontoen finnes det ingen server å si fra til
            } catch {
                try? await Task.sleep(for: .seconds(2))
                do {
                    try await PushAPI.rpc("brev_fiken_sendt_merk", ["p_nokkel": "hytte|" + nøkkel])
                } catch {
                    Feillogg.logg("hytte-sendt", "Fikk ikke lagret «sendt til hyttekomiteen» på serveren", feil: error)
                }
            }
        }
    }

    /// E-posten ble slettet fra utboksen uten å være sendt: knappen skal tilbake
    static func fjern(_ nøkkel: String) {
        lagre(liste().filter { $0 != nøkkel })
        Task {
            do {
                try await PushAPI.rpc("brev_hytte_sendt_fjern", ["p_nokkel": "hytte|" + nøkkel])
            } catch PushAPI.Feil.ikkeInnlogget {
            } catch {
                Feillogg.logg("hytte-sendt", "Fikk ikke tatt bort «sendt til hyttekomiteen» på serveren", feil: error)
            }
        }
    }

    /// true = den andre enheten har alt sendt (eller lagt den i utboksen). Uten svar fra serveren: false.
    @discardableResult
    static func hentFraServeren(_ nøkkel: String) async -> Bool {
        guard let d = try? await PushAPI.rpc("brev_fiken_sendt_sjekk", ["p_nokkel": "hytte|" + nøkkel, "p_sha256": [String]()]),
              (try? JSONDecoder().decode(Double.self, from: d)) != nil else { return false }
        merk(nøkkel, tilServer: false)
        return true
    }
}

// MARK: «Gå til EHF-oversikten» øverst

/// Fiken har lenka nederst i hvert EHF-varsel; i Brev står den som knapp øverst og åpnes i nettleseren
/// i Brev (Tor 11.12.2026). Lenka nederst fjernes av Historikk.ryddJS (punkt 8). Felles for iPhone og Mac.
struct EHFOversiktKnapp: View {
    /// iPhone: Safari-arket i Brev, Mac: nettleservinduet i Brev
    let apne: (URL) -> Void

    static let lenke = URL(string: "https://fiken.no/foretak/lokomotivpersonalets-forening-oslo/ehf/")!   // = FikenEHF.foretak

    var body: some View {
        Button { apne(Self.lenke) } label: {
            KnappEtikett(tekst: "Gå til EHF-oversikten", symbol: "doc.text.magnifyingglass", hoyde: 30)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Innlogging på Fiken i Brev

/// Fikens egen innloggingsside. Lukkes av seg selv når Fiken har sluppet deg inn.
struct FikenInnloggingArk: View {
    var ferdig: () -> Void
    @Environment(\.dismiss) private var lukk

    var body: some View {
        NavigationStack {
            FikenInnloggingSide(inne: ferdig)
                .navigationTitle("Logg inn på Fiken")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                .ignoresSafeArea(edges: .bottom)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 640)
        #endif
    }
}

#if os(iOS)
private struct FikenInnloggingSide: UIViewRepresentable {
    var inne: () -> Void
    func makeUIView(context: Context) -> WKWebView { context.coordinator.lag() }
    func updateUIView(_ w: WKWebView, context: Context) {}
    func makeCoordinator() -> Vakt { Vakt(inne) }
}
#else
private struct FikenInnloggingSide: NSViewRepresentable {
    var inne: () -> Void
    func makeNSView(context: Context) -> WKWebView { context.coordinator.lag() }
    func updateNSView(_ w: WKWebView, context: Context) {}
    func makeCoordinator() -> Vakt { Vakt(inne) }
}
#endif

/// Følger med på adressen: er vi inne i foreningen i Fiken (ikke på innloggingssiden), er innloggingen ferdig.
private final class Vakt: NSObject, WKNavigationDelegate {
    let inne: () -> Void
    var adresse: NSKeyValueObservation?
    var ferdig = false
    init(_ inne: @escaping () -> Void) { self.inne = inne }

    func lag() -> WKWebView {
        let k = WKWebViewConfiguration()
        k.websiteDataStore = .default()   // samme lagring som FikenEHF bruker
        let w = WKWebView(frame: .zero, configuration: k)
        w.navigationDelegate = self
        adresse = w.observe(\.url, options: [.new]) { [weak self] w, _ in
            DispatchQueue.main.async { self?.vurder(w.url) }
        }
        w.load(URLRequest(url: URL(string: "https://fiken.no/logg-inn/")!, timeoutInterval: 20))
        return w
    }

    func vurder(_ url: URL?) {
        guard !ferdig, let url, url.host?.contains("fiken.no") == true,
              url.path.contains("/foretak/"), !url.path.contains("logg-inn") else { return }
        ferdig = true
        inne()
    }

    func webView(_ w: WKWebView, didFinish navigation: WKNavigation!) { vurder(w.url) }
}
