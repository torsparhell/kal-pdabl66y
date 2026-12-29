import Foundation
import SwiftUI
import Felles

/// Innlogging i gjørelista (Supabase) med Tors vanlige e-post og passord, som de andre appene (01.12.2026).
/// Erstatter den felles nøkkelen BREV_TOKEN som var bakt inn i appen. Hver enhet (iPhone, Mac) logger inn én gang;
/// innloggingen lagres bare i nøkkelringen på denne enheten (ikke synket, fordi Supabase bytter nøkkel ved hver fornying).
enum GjorelisteInnlogging {
    /// Selve innloggingen ligger i felles/Sources/Felles/Supabase.swift (3.12.2026); oppføringen i nøkkelringen er den samme som før
    static let lagret = LagretInnlogging(tjeneste: "no.sparhell.brev.gjoreliste", konto: "gjoreliste-okt")

    static var innloggetSom: String? { lagret.innloggetSom }

    /// nil: ferdig innlogget. Ellers mangler koden fra Proton, og ingenting er lagret ennå (`lagret.lagre` tar økta etterpå).
    static func loggInn(epost: String, passord: String) async throws -> HalvInnlogging? {
        try await lagret.loggInn(epost: epost, passord: passord)
    }

    static func loggUt() { lagret.loggUt() }

    /// Gyldig tilgangsnøkkel, fornyet ved behov. nil = ikke logget inn.
    static func tilgang() async -> String? { await lagret.tilgang() }
}

/// Skjema for innlogging i gjørelista (Innstillinger → Gjøremål på iPhone, Innstillinger → Generelt på Mac)
struct GjorelisteInnloggingView: View {
    var tittel = "Gjøreliste"
    @State private var epost = ""
    @State private var passord = ""
    @State private var feil: String?
    @State private var jobber = false
    @State private var som = GjorelisteInnlogging.innloggetSom
    /// Riktig passord, men koden fra Proton mangler – også når kontoen har fått tofaktor siden sist (29.12.2026)
    @State private var halv = GjorelisteInnlogging.lagret.ventende

    var body: some View {
        Form {
            if let som {
                Section {
                    LabeledContent("Logget inn som", value: som)
                    Button("Logg ut", role: .destructive) { GjorelisteInnlogging.loggUt(); self.som = nil }
                } footer: {
                    Text("Brev lager gjøremål og henter forslag med innloggingen din. Den ligger bare i nøkkelringen på denne enheten.")
                }
            } else if let halv {
                KodeDel(halv, tilbake: { self.halv = nil }) { inne($0) }
            } else {
                Section {
                    PasskeyDel { inne($0) }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                Section {
                    TextField("E-post", text: $epost)
                        .textContentType(.username)
                        #if os(iOS)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                    SecureField("Passord", text: $passord)
                        .textContentType(.password)
                    Button {
                        Task {
                            jobber = true; feil = nil
                            do {
                                halv = try await GjorelisteInnlogging.loggInn(epost: epost, passord: passord)
                                if halv == nil { som = GjorelisteInnlogging.innloggetSom ?? epost }
                                passord = ""
                            }
                            catch {
                                feil = "Fikk ikke logget inn: " + MailStore.describe(error)
                                Feillogg.logg("gjoreliste-innlogging", feil ?? "", detaljer: ["feil": String(describing: error)])
                            }
                            jobber = false
                        }
                    } label: {
                        if jobber { ProgressView() } else { Text("Logg inn") }
                    }
                    .disabled(jobber || epost.isEmpty || passord.isEmpty)
                    if let feil {
                        // Oransje, ikke rødt (Tor: rødt stresser), og lagret i app_feil (gk-brev-1-05)
                        Label(feil, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } footer: {
                    Text("Uten innlogging kan du ikke lage gjøremål fra e-post, og regler og filtre synkes ikke. Samme e-post og passord som i Gjøreliste. Gjøres én gang på hver enhet.")
                }
            }
        }
        .navigationTitle(tittel)
    }

    /// Ferdig innlogget: først nå lagres økta
    private func inne(_ okt: SupabaseOkt) {
        GjorelisteInnlogging.lagret.lagre(okt)
        halv = nil; feil = nil; passord = ""
        som = GjorelisteInnlogging.innloggetSom
    }
}
