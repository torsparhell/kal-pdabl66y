#if os(iOS) || os(macOS)
import AuthenticationServices
import CoreImage.CIFilterBuiltins
import SwiftUI
#if os(iOS)
import UIKit
import UniformTypeIdentifiers
#else
import AppKit
#endif

// Delene av innloggingen som er like i alle appene (skisse godkjent av Tor 29.12.2026): knappen «Bruk passkey», siden der
// koden fra Proton Authenticator skrives, og oppsettet av tofaktor. Appene legger dem inn i sin egen innlogging og
// sender med sin egen farge. Lag aldri en egen kopi i en app. Kallene til Supabase ligger i Supabase.swift.

// MARK: - Bruk passkey

/// Øverst i innloggingen: knappen og teksten under. Avbryter Tor, skjer ingenting.
public struct PasskeyDel: View {
    let farge: Color?
    let tekstfarge: Color?
    let ferdig: @MainActor (SupabaseOkt) async -> Void
    @Environment(\.authorizationController) private var styrer
    @State private var jobber = false
    @State private var feil: String?

    /// `tekstfarge`: teksten på knappen når appens farge er så lys at hvit tekst ikke kan leses (Mat).
    public init(farge: Color? = nil, tekstfarge: Color? = nil, ferdig: @escaping @MainActor (SupabaseOkt) async -> Void) {
        self.farge = farge; self.tekstfarge = tekstfarge; self.ferdig = ferdig
    }

    public var body: some View {
        VStack(spacing: 10) {
            Button { Task { await bruk() } } label: {
                KnappEtikett(tekst: "Bruk passkey", symbol: "person.badge.key.fill", fyll: true)
                    .foregroundStyle(tekstfarge ?? .white)
            }
            .buttonStyle(.borderedProminent)
            .tint(farge)
            .disabled(jobber)
            if let feil { Innloggingsfeil(feil) }
            Text("Eller med passord og kode").font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func bruk() async {
        guard !jobber else { return }
        jobber = true; feil = nil
        defer { jobber = false }
        do {
            guard let okt = try await Passkey.loggInn(styrer) else { return }
            await ferdig(okt)
        } catch {
            guard !Passkey.avbrutt(error) else { return }
            feil = Passkey.tekst(error)
            Feillogg.logg("innlogging.passkey", feil ?? "", detaljer: ["kode": Passkey.kode(error)])
        }
    }
}

/// Oransje, ikke rødt (Tor: rødt stresser)
struct Innloggingsfeil: View {
    let tekst: String
    init(_ tekst: String) { self.tekst = tekst }
    var body: some View {
        Label(tekst, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Snakker med systemets passkey-ark og Supabase
@MainActor
enum Passkey {
    struct IkkeSvar: Error {}

    static func loggInn(_ styrer: AuthorizationController) async throws -> SupabaseOkt? {
        let u = try await Supabase.startPasskeyInnlogging()
        let sporring = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: Supabase.passkeySted)
            .createCredentialAssertionRequest(challenge: u.utfordring)
        sporring.userVerificationPreference = .required
        guard case .passkeyAssertion(let a) = try await styrer.performRequest(sporring) else { throw IkkeSvar() }
        return try await Supabase.fullforPasskeyInnlogging(u.id, id: a.credentialID, klientdata: a.rawClientDataJSON,
                                                           autentisering: a.rawAuthenticatorData, signatur: a.signature, bruker: a.userID)
    }

    static func leggTil(_ styrer: AuthorizationController, tilgang: String) async throws {
        let u = try await Supabase.startPasskeyOppsett(tilgang: tilgang)
        let sporring = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: Supabase.passkeySted)
            .createCredentialRegistrationRequest(challenge: u.utfordring, name: u.navn, userID: u.bruker)
        sporring.userVerificationPreference = .required
        if #available(iOS 17.4, macOS 14.4, *) {
            sporring.excludedCredentials = u.finnes.map { ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0) }
        }
        guard case .passkeyRegistration(let r) = try await styrer.performRequest(sporring),
              let attestering = r.rawAttestationObject else { throw IkkeSvar() }
        try await Supabase.fullforPasskeyOppsett(u.id, tilgang: tilgang, id: r.credentialID, klientdata: r.rawClientDataJSON, attestering: attestering)
    }

    /// Tor lukket arket, eller siden forsvant: ikke en feil
    static func avbrutt(_ e: Error) -> Bool {
        e is CancellationError || (e as? URLError)?.code == .cancelled || (e as? ASAuthorizationError)?.code == .canceled
    }

    static func tekst(_ e: Error) -> String {
        if e is SupabaseFeil || e is URLError { return SupabaseFeil.innloggingstekst(e) }
        return "Passkeyen kunne ikke brukes (feilkode \((e as NSError).code)). Bruk passord og kode."
    }

    /// Bare koden til feilloggen, aldri innholdet i svaret
    static func kode(_ e: Error) -> String {
        if let f = e as? SupabaseFeil, case .http(let k, _) = f { return "HTTP \(k) \(f.navn ?? "")" }
        let n = e as NSError
        return "\(n.domain) \(n.code)"
    }
}

// MARK: - Skriv koden

/// Andre steg i innloggingen. Legges som innhold i appens eget skjema (`Form`) i stedet for e-post og passord.
public struct KodeDel: View {
    @State private var halv: HalvInnlogging
    let farge: Color?
    let tilbake: @MainActor () -> Void
    let ferdig: @MainActor (SupabaseOkt) async -> Void

    /// `ferdig` får den bekreftede økta. Først da skal appen lagre den, bytte konto og synke.
    public init(_ halv: HalvInnlogging, farge: Color? = nil, tilbake: @escaping @MainActor () -> Void,
                ferdig: @escaping @MainActor (SupabaseOkt) async -> Void) {
        _halv = State(initialValue: halv)
        self.farge = farge; self.tilbake = tilbake; self.ferdig = ferdig
    }

    public var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text("Skriv koden").font(.title2.bold())
                Text("Fra Proton Authenticator").foregroundStyle(.secondary)
            }
            KodeFelt { kode in
                // Økta kan ha ligget siden i går: forny den først, og husk den nye til neste forsøk
                if halv.okt.gaarUtSnart {
                    do {
                        halv = HalvInnlogging(okt: try await Supabase.forny(halv.okt), faktor: halv.faktor)
                    } catch let f as SupabaseFeil where f.erUtlopt {
                        // Den lagrede halve økta er brukt opp (fornyet forrige gang siden var åpen): bare passordet hjelper.
                        // Før ga hver kode «feilkode 400» til Tor trykket Tilbake (kodegjennomgang 30.12.2026).
                        tilbake()
                        throw CancellationError()
                    }
                }
                return try await Supabase.bekreft(halv, kode: kode)
            } ferdig: { okt in
                await ferdig(okt)
            }
        }
        Section {
            Button("Tilbake", systemImage: "chevron.left") { tilbake() }
                .tint(farge)
        }
    }
}

/// Seks siffer. Sendes av seg selv ved det siste, også når koden limes inn. Feil kode: feltet tømmes.
struct KodeFelt: View {
    let send: @MainActor (String) async throws -> SupabaseOkt
    let ferdig: @MainActor (SupabaseOkt) async -> Void
    @State private var kode = ""
    @State private var jobber = false
    @State private var feil: String?
    @State private var jobb: Task<Void, Never>?
    @FocusState private var iFeltet: Bool

    init(send: @escaping @MainActor (String) async throws -> SupabaseOkt, ferdig: @escaping @MainActor (SupabaseOkt) async -> Void) {
        self.send = send; self.ferdig = ferdig
    }

    /// Bare sifrene, høyst seks («123 456» limt inn blir «123456»)
    nonisolated static func rens(_ s: String) -> String { String(s.filter { $0.isASCII && $0.isNumber }.prefix(6)) }

    var body: some View {
        HStack {
            TextField("Kode", text: $kode, prompt: Text("000000"))
                .labelsHidden()
                .textContentType(.oneTimeCode)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
                .autocorrectionDisabled()
                .font(.title.monospacedDigit())
                .focused($iFeltet)
                .accessibilityLabel("Sekssifret kode")
            if jobber { ProgressView().controlSize(.small) }
        }
        .onAppear { iFeltet = true }
        .onDisappear { jobb?.cancel() }   // gikk han tilbake mens koden ble sjekket, logges han ikke inn etterpå
        .onChange(of: kode) { _, ny in
            let tall = Self.rens(ny)
            guard tall == ny else { kode = tall; return }
            if !tall.isEmpty { feil = nil }
            if tall.count == 6, !jobber { jobb = Task { await sjekk(tall) } }
        }
        if let feil { Innloggingsfeil(feil) }
    }

    private func sjekk(_ tall: String) async {
        jobber = true
        defer { jobber = false }
        do {
            let okt = try await send(tall)
            guard !Task.isCancelled else { return }
            // Egen oppgave: siden forsvinner når appen blir innlogget, og da skal ikke hentingen etterpå avbrytes
            Task { await ferdig(okt) }
        } catch {
            guard !Task.isCancelled, !Passkey.avbrutt(error) else { return }
            feil = SupabaseFeil.innloggingstekst(error)
            kode = ""
            iFeltet = true
        }
    }
}

// MARK: - Oppsett av tofaktor

/// Siden «Tofaktor» i Gjøreliste (Innstillinger → Kontoer), på iPhone og Mac. Gjøres én gang per konto.
public struct TofaktorSide: View {
    private enum Steg {
        case henter
        case oppsett(TotpOppsett)
        case paa(faktor: String, medKode: Bool, passkeyer: Int)
        case feil(String)
    }
    let farge: Color?
    let konto: String
    let hentOkt: @MainActor () async throws -> SupabaseOkt
    let lagre: @MainActor (SupabaseOkt) -> Void
    @Environment(\.authorizationController) private var styrer
    @State private var steg = Steg.henter
    @State private var startet = false
    @State private var jobber = false
    @State private var kopiert = false
    @State private var feil: String?
    @State private var lagtTil = false

    /// `hentOkt`: kontoens økt, fornyet ved behov. `lagre`: tar vare på den bekreftede økta (den gamle slutter å gjelde).
    public init(konto: String, farge: Color? = nil, hentOkt: @escaping @MainActor () async throws -> SupabaseOkt,
                lagre: @escaping @MainActor (SupabaseOkt) -> Void) {
        self.konto = konto; self.farge = farge; self.hentOkt = hentOkt; self.lagre = lagre
    }

    public var body: some View {
        Form {
            switch steg {
            case .henter:
                Section { ProgressView().frame(maxWidth: .infinity) }
            case .oppsett(let o):
                Section("Skann med Proton Authenticator") {
                    QRKode(tekst: o.adresse)
                        .frame(width: 200, height: 200)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("QR-kode for Proton Authenticator")
                    Button { Utklipp.kopier(o.nokkel); kopiert = true } label: {
                        Label(kopiert ? "Nøkkelen er kopiert" : "Kopier nøkkel", systemImage: kopiert ? "checkmark" : "doc.on.doc")
                    }
                    .tint(farge)
                }
                Section {
                    KodeFelt { kode in
                        try await Supabase.bekreft(HalvInnlogging(okt: try await hentOkt(), faktor: o.faktor), kode: kode)
                    } ferdig: { okt in
                        lagre(okt)
                        await hent()
                    }
                } header: {
                    Text("Skriv koden fra Proton")
                } footer: {
                    Text("Etterpå logger du inn på nytt i de andre appene. Det som ikke er sendt der, blir liggende til du er inne.")
                }
            case .paa(let faktor, let medKode, let antall):
                Section {
                    Label("Tofaktor er på", systemImage: "checkmark.shield.fill").foregroundStyle(.green)
                    LabeledContent("Konto", value: konto)
                }
                Section {
                    if antall > 0 { LabeledContent("Lagt til", value: "\(antall)") }
                    if medKode {
                        Button { Task { await leggTil() } } label: { Label("Legg til passkey", systemImage: "person.badge.key.fill") }
                            .tint(farge)
                            .disabled(jobber)
                    } else {
                        // Supabase krever at økta er bekreftet med kode, ikke bare med passkey
                        Text("Skriv koden fra Proton for å legge til en passkey")
                        KodeFelt { kode in
                            try await Supabase.bekreft(HalvInnlogging(okt: try await hentOkt(), faktor: faktor), kode: kode)
                        } ferdig: { okt in
                            lagre(okt)
                            await hent()
                        }
                    }
                    if lagtTil { Label("Passkeyen er lagt til", systemImage: "checkmark").foregroundStyle(.secondary) }
                    if let feil { Innloggingsfeil(feil) }
                } header: {
                    Text("Passkey")
                } footer: {
                    Text("Med passkey logger du inn uten passord og kode.")
                }
            case .feil(let tekst):
                Section {
                    Innloggingsfeil(tekst)
                    Button("Prøv igjen", systemImage: "arrow.clockwise") { Task { await hent() } }.tint(farge)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Tofaktor")
        .task {
            // Bare første gang: et nytt oppsett ville gjort QR-koden han alt har skannet, ugyldig
            guard !startet else { return }
            startet = true
            await hent()
        }
    }

    private func hent() async {
        steg = .henter
        do {
            let okt = try await hentOkt()
            if let f = try await Supabase.bekreftetFaktor(tilgang: okt.access_token) {
                // Er passkey ikke slått på hos Supabase, skal siden likevel vise at tofaktor er på
                let antall = (try? await Supabase.antallPasskeyer(tilgang: okt.access_token)) ?? 0
                steg = .paa(faktor: f, medKode: okt.medKode, passkeyer: antall)
            } else {
                steg = .oppsett(try await Supabase.startOppsett(tilgang: okt.access_token))
            }
        } catch {
            if Passkey.avbrutt(error) { startet = false; return }
            steg = .feil(SupabaseFeil.innloggingstekst(error))
            Feillogg.logg("tofaktor", "Tofaktor kunne ikke hentes", detaljer: ["kode": Passkey.kode(error)])
        }
    }

    private func leggTil() async {
        guard !jobber else { return }
        jobber = true; feil = nil; lagtTil = false
        defer { jobber = false }
        do {
            try await Passkey.leggTil(styrer, tilgang: try await hentOkt().access_token)
            await hent()
            lagtTil = true
        } catch {
            guard !Passkey.avbrutt(error) else { return }
            feil = Passkey.tekst(error)
            Feillogg.logg("tofaktor.passkey", feil ?? "", detaljer: ["kode": Passkey.kode(error)])
        }
    }
}

/// QR-koden tegnes på enheten. Adressen inneholder nøkkelen og sendes aldri noe sted.
private struct QRKode: View {
    let tekst: String
    @State private var bilde: CGImage?

    var body: some View {
        ZStack {
            // Hvit kant rundt, ellers kan den ikke skannes i mørk modus
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white)
            if let bilde { Image(decorative: bilde, scale: 1).interpolation(.none).resizable().scaledToFit().padding(12) }
        }
        .task(id: tekst) { bilde = Self.tegn(tekst) }
    }

    private static func tegn(_ tekst: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(tekst.utf8)
        filter.correctionLevel = "M"
        guard let ut = filter.outputImage else { return nil }
        return CIContext().createCGImage(ut, from: ut.extent)
    }
}

private enum Utklipp {
    /// Nøkkelen blir på denne enheten og forsvinner fra utklippstavla etter to minutter (iPhone).
    static func kopier(_ s: String) {
        #if os(iOS)
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: s]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
        #else
        let p = NSPasteboard.general
        p.clearContents()
        p.setString(s, forType: .string)
        p.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))   // utklippshistorikker hopper over den
        #endif
    }
}
#endif
