import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Endre navnet på en kontakt og velg hvor det nye navnet skal synkes (Tor 5.12.2026).
/// Åpnes fra adresseforslagene og boblene i skrivevinduet, fra navnene i leseren og fra
/// signaturvarselet. Samme ark på iPhone og Mac.
struct EndreNavnArk: View {
    let adresse: String
    /// Navnet som står i e-posten / forslaget nå
    var navnNå: String?
    /// Navnet i signaturen, hvis det er funnet (foreslås)
    var signaturNavn: String?
    /// Fylles inn i feltet når arket åpnes (f.eks. navnet i signaturen)
    var forslag: String?

    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var mail: MailStore
    @Environment(\.dismiss) private var dismiss

    @State private var navn = ""
    @State private var hadde = false
    @State private var tilBrev = true
    @State private var tilKontakter = NavnSynk.tilKontakter
    @State private var tilGoogle: Set<String> = []
    @State private var lagrer = false
    /// Eldre navn for adresser som går på omgang (Tor 10.12.2026): navnet før `tidligereTil`.
    /// nil = adressen har ikke skiftet person, og delen vises ikke.
    @State private var tidligereTil: Date?
    @State private var tidligereNavn = ""
    /// Det eldre navnet som lå lagret fra før (byttes ut når du lagrer)
    @State private var lagretTidligere: NameBook.Tidligere?
    @State private var funn: Navneskifte.Funn?
    /// Hvordan det gikk per mål (nøkkel: «brev», «kontakter» eller konto-ID)
    @State private var resultat: [String: Utfall] = [:]

    private enum Utfall: Equatable { case ok, feil(String), tillatelse }

    private var googleKontoer: [Account] { accounts.active.filter(\.usesGoogleLogin) }
    private var renset: String { navn.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var ingenMål: Bool { !tilBrev && !tilKontakter && tilGoogle.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                // Tydelig hvilken adresse navnet endres for – ikke bare liten grå tekst (Tor 7.12.2026)
                Section {
                    LabeledContent("E-post") {
                        Text(adresse)
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                    }
                } header: {
                    Text("Endrer navnet for")
                }

                Section {
                    TextField(navnNå ?? "Navn", text: $navn)
                        #if os(iOS)
                        .textContentType(.name)
                        #endif
                        .submitLabel(.done)
                        .onSubmit { Task { await lagre() } }
                } header: {
                    Text("Navn")
                }

                if tidligereTil != nil {
                    tidligereDel
                }

                if navnNå != nil || signaturNavn != nil {
                    Section {
                        if let navnNå {
                            LabeledContent("Navn nå", value: navnNå)
                        }
                        if let signaturNavn {
                            HStack(spacing: 20) {
                                LabeledContent("I signaturen", value: signaturNavn)
                                if renset != signaturNavn {
                                    Button("Bruk") { navn = signaturNavn }
                                        .buttonStyle(.borderless)
                                }
                            }
                        }
                    } footer: {
                        Text("Navnet i e-posten er det avsenderen (eller adresseboka deres) har skrevet, så det kan være feil.")
                    }
                }

                Section {
                    mål("Brev på iPhone og Mac", ikon: "envelope", nøkkel: "brev", på: $tilBrev)
                    mål("Kontakter (iCloud)", ikon: "person.crop.circle", nøkkel: "kontakter", på: $tilKontakter)
                    ForEach(googleKontoer) { konto in
                        let id = konto.id.uuidString
                        mål("Google-kontakter · \(konto.label)", ikon: "g.circle", nøkkel: id,
                            på: Binding(get: { tilGoogle.contains(id) },
                                        set: { if $0 { tilGoogle.insert(id) } else { tilGoogle.remove(id) } }))
                        if resultat[id] == .tillatelse {
                            Button {
                                Task { await giTillatelse(konto) }
                            } label: {
                                Label("Gi tillatelse til å endre kontakter", systemImage: "key")
                            }
                        }
                    }
                } header: {
                    Text("Synk navnet til")
                } footer: {
                    Text("Valgene huskes til neste gang. Finnes ikke kontakten, lages den.")
                }

                if hadde {
                    Section {
                        Button("Bruk navnet i e-posten igjen i Brev", role: .destructive) {
                            // Angre-boble etterpå: navnet ditt og de eldre navnene settes tilbake (gk-brev-3-11)
                            let navn = NameBook.name(for: adresse)
                            let eldre = NameBook.tidligere(for: adresse)
                            let a = adresse
                            NameBook.set(nil, for: adresse)
                            mail.kladdAngre = Angring(tekst: "Navnet ditt på \(a) er fjernet", fjernet: [], tilbake: {
                                NameBook.set(navn, for: a)
                                if !eldre.isEmpty { NameBook.settTidligere(eldre, for: a) }
                            })
                            dismiss()
                        }
                    }
                }
            }
            #if os(macOS)
            .formStyle(.grouped)
            .frame(minWidth: 440, minHeight: 420)
            #endif
            .navigationTitle("Endre navn")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if lagrer {
                        ProgressView()
                    } else {
                        Button("Lagre") { Task { await lagre() } }
                            .disabled(renset.isEmpty || ingenMål)
                    }
                }
            }
            .onAppear {
                let eget = NameBook.name(for: adresse)
                hadde = eget != nil
                navn = forslag ?? eget ?? navnNå ?? ""
                let lagret = NavnSynk.tilGoogle
                tilGoogle = lagret.map { $0.intersection(googleKontoer.map(\.id.uuidString)) }
                    ?? Set(googleKontoer.map(\.id.uuidString))
                if let siste = NameBook.tidligere(for: adresse).last {
                    lagretTidligere = siste
                    tidligereTil = siste.til
                    tidligereNavn = siste.navn
                }
            }
            .task { await finnNavneskifte() }
        }
    }

    // MARK: Eldre navn

    /// «Navnet har skiftet person»: fra hvilken dato det nye navnet gjelder, og navnet før (skisse 10.12.2026)
    @ViewBuilder
    private var tidligereDel: some View {
        Section {
            DatePicker("Nytt navn gjelder fra",
                       selection: Binding(get: { tidligereTil ?? Date() }, set: { tidligereTil = $0 }),
                       displayedComponents: .date)
            VStack(alignment: .leading, spacing: 2) {
                Text("Navn før \(kortDato(tidligereTil ?? Date()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Navn på eldre e-post", text: $tidligereNavn)
                    #if os(iOS)
                    .textContentType(.name)
                    #endif
            }
        } header: {
            Text("Navnet har skiftet person")
        } footer: {
            if let funn {
                Text("Brev fant navnet i e-postene: \(funn.gammelPerson) fram til \(kortDato(funn.sisteGamle)). Tøm navnet hvis alle e-postene skal ha det nye.")
            } else {
                Text("Eldre e-post får navnet over. Tøm det hvis alle e-postene skal ha det nye.")
            }
        }
    }

    private func kortDato(_ d: Date) -> String {
        d.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "nb_NO")))
    }

    /// Ser i e-postene fra adressen om navnet har skiftet person, og foreslår det eldre navnet
    private func finnNavneskifte() async {
        guard let store = MailStore.aktiv else { return }
        let liste = await store.navnIEpostene(fra: adresse)
        guard let f = Navneskifte.finn(liste) else { return }
        // Et lagret eldre navn for et tidligere skifte står seg; bare et nyere skifte foreslås
        if let lagretTidligere, lagretTidligere.til >= f.fra.addingTimeInterval(-86_400) { funn = f; return }
        funn = f
        tidligereTil = f.fra
        let ditt = renset.isEmpty ? (NameBook.name(for: adresse) ?? navnNå ?? "") : renset
        tidligereNavn = Navneskifte.forslag(f, dittNavn: ditt)
        lagretTidligere = nil
    }

    /// Lagrer det eldre navnet i Brev (iPhone og Mac). Tomt navn fjerner det.
    private func lagreTidligere() {
        guard let til = tidligereTil else { return }
        var liste = NameBook.tidligere(for: adresse)
        if let lagretTidligere { liste.removeAll { $0 == lagretTidligere } }
        let navn = tidligereNavn.trimmingCharacters(in: .whitespacesAndNewlines)
        if !navn.isEmpty {
            liste.removeAll { abs($0.til.timeIntervalSince(til)) < 1 }
            liste.append(.init(til: til, navn: navn))
        }
        guard liste != NameBook.tidligere(for: adresse) else { return }
        NameBook.settTidligere(liste, for: adresse)
    }

    private func mål(_ tittel: String, ikon: String, nøkkel: String, på: Binding<Bool>) -> some View {
        Toggle(isOn: på) {
            VStack(alignment: .leading, spacing: 2) {
                Label(tittel, systemImage: ikon)
                switch resultat[nøkkel] {
                case .ok?:
                    Text("Lagret").font(.caption).foregroundStyle(.green)
                case .feil(let tekst)?:
                    Text(tekst).font(.caption).foregroundStyle(.orange)
                case .tillatelse?:
                    Text("Google må gi Brev lov til å endre kontakter").font(.caption).foregroundStyle(.orange)
                case nil:
                    EmptyView()
                }
            }
        }
    }

    // MARK: Lagre

    private func lagre() async {
        let nytt = renset
        guard !nytt.isEmpty, !ingenMål, !lagrer else { return }
        lagrer = true
        defer { lagrer = false }
        NavnSynk.tilKontakter = tilKontakter
        NavnSynk.tilGoogle = tilGoogle
        resultat = [:]

        if tilBrev {
            NameBook.set(nytt, for: adresse)
            resultat["brev"] = .ok
        }
        lagreTidligere()
        if tilKontakter {
            do { try await NavnSynk.kontakter(navn: nytt, adresse: adresse); resultat["kontakter"] = .ok }
            catch { resultat["kontakter"] = .feil(MailStore.describe(error)) }
        }
        for konto in googleKontoer where tilGoogle.contains(konto.id.uuidString) {
            await google(konto, nytt)
        }
        if tilKontakter || !tilGoogle.isEmpty {
            ContactDirectory.shared.oppdaterNavn(nytt, for: adresse)
        }

        // Mangler Google-tillatelsen: be om den med en gang i stedet for å la arket stå åpent (Tor 7.12.2026)
        for konto in googleKontoer where resultat[konto.id.uuidString] == .tillatelse {
            await giTillatelse(konto, lukk: false)
        }

        // Lukk når lagringen er ferdig. Bare ekte feil holder arket åpent, så de synes;
        // avbrutt Google-tillatelse gjør ikke det – navnet er lagret i Brev og Kontakter (Tor 7.12.2026)
        let feil = resultat.values.contains { if case .feil = $0 { return true } else { return false } }
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(feil ? .warning : .success)
        #endif
        if !feil { dismiss() }
    }

    private func google(_ konto: Account, _ nytt: String) async {
        let id = konto.id.uuidString
        do {
            try await NavnSynk.google(konto.id, navn: nytt, adresse: adresse)
            resultat[id] = .ok
        } catch NavnSynk.Feil.tillatelse {
            resultat[id] = .tillatelse
        } catch {
            resultat[id] = .feil(MailStore.describe(error))
        }
    }

    /// Ny Google-innlogging med lov til å endre kontakter, så prøves det igjen
    private func giTillatelse(_ konto: Account, lukk: Bool = true) async {
        do {
            let r = try await GoogleAuth.signIn(hint: konto.email)
            Keychain.setPassword(r.refreshToken, for: konto.id)
            await GoogleAuth.shared.remember(r, for: konto.id)
            let nytt = renset
            guard !nytt.isEmpty else { return }
            await google(konto, nytt)
            if lukk, resultat.values.allSatisfy({ $0 == .ok }) { dismiss() }
        } catch GoogleAuthError.cancelled {
        } catch {
            resultat[konto.id.uuidString] = .feil(MailStore.describe(error))
        }
    }
}
