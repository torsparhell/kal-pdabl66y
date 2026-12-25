import SwiftUI

// Oppfølging av ubetalte fakturaer (0.8): finn betalingen, send påminnelse eller krediter.
// Ingenting sendes eller føres uten at Tor trykker og bekrefter. En påminnelse kan alltid testes på Tor selv først.

// MARK: - Banklinjer som kan være betalingen

struct LinjeTreff {
    let linje: Banklinje
    let hvorfor: String
}

extension SuperforingModell {
    /// En innbetaling i Superføring som kan være betalingen av fakturaen (samme beløp, etter fakturadato)
    func innbetaling(for u: Utestaende) -> LinjeTreff? {
        let rest = u.igjen
        guard rest > 0 else { return nil }
        let navn = (u.kunde ?? "").lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count >= 4 }
        let kid = (u.kid ?? "").filter(\.isNumber)
        var beste: (LinjeTreff, Int)?
        for l in linjer where !l.ignorert && l.belop > 0 && abs(l.kroner - rest) < 0.005 && l.dato >= (u.utstedt ?? "") {
            let tekst = (l.tittel + " " + l.tekst + " " + (l.mottaker ?? "")).lowercased()
            var poeng = 1
            var grunner = ["Samme beløp"]
            if let d = detaljer[l.id], let h = d["aktivtForslag"]["handel"]["id"].i, h == u.sale_id {
                poeng += 4; grunner.append("Fiken foreslår denne fakturaen")
            }
            if kid.count >= 4, tekst.filter(\.isNumber).contains(kid) { poeng += 3; grunner.append("samme KID") }
            if navn.contains(where: { tekst.contains($0) }) { poeng += 2; grunner.append("samme navn") }
            if beste == nil || poeng > beste!.1 { beste = (LinjeTreff(linje: l, hvorfor: grunner.joined(separator: ", ")), poeng) }
        }
        return beste?.0
    }

    /// En utbetaling i Superføring som kan være betalingen av et registrert kjøp
    func betaling(for k: ABetale) -> LinjeTreff? {
        guard let belop = k.belop, belop > 0 else { return nil }
        let navn = (k.leverandor ?? "").lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count >= 4 }
        var beste: (LinjeTreff, Int)?
        for l in linjer where !l.ignorert && l.belop < 0 && abs(-l.kroner - belop) < 0.005 && l.dato >= (k.dato ?? "") {
            let tekst = (l.tittel + " " + l.tekst + " " + (l.mottaker ?? "")).lowercased()
            var poeng = 1
            var grunner = ["Samme beløp"]
            if let d = detaljer[l.id], let h = d["aktivtForslag"]["handel"]["id"].i, h == k.purchase_id {
                poeng += 4; grunner.append("Fiken foreslår dette kjøpet")
            }
            if navn.contains(where: { tekst.contains($0) }) { poeng += 2; grunner.append("samme navn") }
            if beste == nil || poeng > beste!.1 { beste = (LinjeTreff(linje: l, hvorfor: grunner.joined(separator: ", ")), poeng) }
        }
        return beste?.0
    }
}

// MARK: - Påminnelser sendt fra appen

/// Husker på telefonen når en påminnelse ble sendt, så det vises med en gang (Fiken viser det etter neste henting)
enum Paminnelser {
    private static let nokkel = "paminnelser"
    static func lagre(_ fakturaId: Int) {
        var d = UserDefaults.standard.dictionary(forKey: nokkel) as? [String: String] ?? [:]
        d[String(fakturaId)] = isoTekst(Date())
        UserDefaults.standard.set(d, forKey: nokkel)
    }
    /// Siste påminnelse: fra appen, eller en ny sending i Fiken etter den første
    static func siste(_ u: Utestaende) -> String? {
        let lokal = (UserDefaults.standard.dictionary(forKey: nokkel) as? [String: String])?[String(u.invoice_id)]
        let fiken = (u.sendt ?? []).count > 1 ? u.sendt?.last : nil
        return [lokal, fiken].compactMap { $0 }.max()
    }
}

// MARK: - Én ubetalt faktura

struct FakturaOppfolgingView: View {
    let u: Utestaende
    /// Fakturaen fra salgshistorikken, når den åpnes fra Salg (viser linjene og «Ny lik denne»)
    var faktura: Faktura? = nil
    @EnvironmentObject var store: Store
    @EnvironmentObject var m: SuperforingModell
    @EnvironmentObject var web: FikenWeb
    @Environment(\.dismiss) private var dismiss
    @State private var paminnelse = false
    @State private var krediter = false
    @State private var jobber = false

    var body: some View {
        List {
            Section {
                VStack(spacing: 4) {
                    Text(kr(u.igjen)).font(.largeTitle.weight(.bold)).monospacedDigit()
                    Text(u.kunde ?? "").font(.headline)
                    Text(statusTekst).font(.subheadline).foregroundStyle(u.forfalt ? .orange : .secondary)
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .listRowBackground(Color.clear)
            }

            if let t = m.innbetaling(for: u) {
                Section {
                    NavigationLink(value: t.linje) { BanklinjeTreff(linje: t.linje) }
                } header: {
                    Text("Kanskje betalt allerede")
                } footer: {
                    Text("\(t.hvorfor). Banklinja er ikke ført, derfor står fakturaen som ubetalt. Trykk for å koble den i Superføring.")
                }
            } else if web.innlogget != true {
                Section {
                    Text("Logg inn på Fiken i Superføring, så ser appen etter innbetalingen i banken.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            Section("Fakturaen") {
                LabeledContent("Nummer", value: u.fakturanr.map(String.init) ?? "")
                if !u.gjelder.isEmpty { LabeledContent("Gjelder", value: u.gjelder) }
                LabeledContent("Utstedt", value: datoTekst(u.utstedt))
                LabeledContent("Forfall", value: datoTekst(u.forfall))
                if let b = u.belop, abs(b - u.igjen) > 0.005 {
                    LabeledContent("Fakturert") { Text(kr(b)).monospacedDigit() }
                    LabeledContent("Igjen") { Text(kr(u.igjen)).monospacedDigit() }
                }
                if let kid = u.kid, !kid.isEmpty {
                    LabeledContent("KID", value: kid).contextMenu { Button("Kopier KID", systemImage: "doc.on.doc") { UIPasteboard.general.string = kid } }
                }
                if let sendt = u.sendt, !sendt.isEmpty { LabeledContent("Sendt", value: sendt.map(kortDato).joined(separator: ", ")) }
                ForEach(u.bilag ?? [], id: \.sti) { f in
                    NavigationLink {
                        FikenBilagVisning(sti: f.sti, navn: f.navn ?? "Faktura")
                    } label: {
                        Label("Vis fakturaen", systemImage: "doc.text.magnifyingglass")
                    }
                }
            }

            if let f = faktura, !f.linjer.isEmpty {
                Section("Linjer") {
                    ForEach(Array(f.linjer.enumerated()), id: \.offset) { _, l in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(l.tekst ?? "")
                                Spacer()
                                Text(kr(l.netto)).monospacedDigit()
                            }
                            Text("\(tallTekst(l.antall)) × \(kr(l.enhetspris)) · \(MVA.navn(l.mva))\(l.konto.map { " · konto \($0)" } ?? "")")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("Kunden") {
                if let e = u.epost, !e.isEmpty { LabeledContent("E-post", value: e) }
                if let t = u.tidligere, t.antall > 0 {
                    Text(tidligereTekst(t))
                } else {
                    Text("Første faktura til denne kunden.").foregroundStyle(.secondary)
                }
            }

            Section {
                Button("Send påminnelse", systemImage: "paperplane") { paminnelse = true }
            } footer: {
                Text("Sendes på nytt fra Fiken med en kort melding.\nDu kan sende en test til deg selv først.")
            }

            Section {
                Button("Krediter fakturaen", role: .destructive) { krediter = true }.disabled(jobber)
            } footer: {
                Text("**Bare hvis den ikke skal betales:** feil beløp, feil kunde, avlyst.\nFiken lager en kreditnota.")
            }
        }
        .navigationTitle("Faktura \(u.fakturanr.map(String.init) ?? "")")
        .tittelInline()
        .toolbar {
            ToolbarItem(placement: .soyleTopp) {
                Button("Send påminnelse", systemImage: "paperplane") { paminnelse = true }
                    .buttonStyle(.borderedProminent)
            }
        }
        .sheet(isPresented: $paminnelse) { PaminnelseView(u: u).arkStorrelse() }
        .confirmationDialog("Kreditere faktura \(u.fakturanr.map(String.init) ?? "")?", isPresented: $krediter, titleVisibility: .visible) {
            Button("Krediter \(kr(u.belop))", role: .destructive) { Task { await gjorKreditering() } }
        } message: {
            Text("Kreditnota for hele fakturaen, datert i dag.\nKan ikke angres i appen.")
        }
        .overlay { if jobber { ProgressView().controlSize(.large) } }
        .sensoryFeedback(.success, trigger: store.melding)
    }

    private var statusTekst: String {
        if !u.forfalt { return "Forfaller \(datoTekst(u.forfall))" }
        let d = u.dager_forfalt ?? 0
        var s = "Forfalt \(kortDato(u.forfall)) · \(d) \(d == 1 ? "dag" : "dager") siden"
        if let p = Paminnelser.siste(u) { s += "\nPåminnelse sendt \(kortDato(p))" }
        return s
    }

    private func tidligereTekst(_ t: Utestaende.Tidligere) -> String {
        var s = "Har betalt \(t.betalt) av \(t.antall) tidligere \(t.antall == 1 ? "faktura" : "fakturaer")"
        if let d = t.snitt_dager {
            let n = Int(d.rounded())
            if n == 0 { s += ", i snitt på forfall" }
            else if n > 0 { s += ", i snitt \(medTall(n, "dag", "dager")) etter forfall" }
            else { s += ", i snitt \(medTall(-n, "dag", "dager")) før forfall" }
        }
        return s + "."
    }

    private func gjorKreditering() async {
        guard !jobber else { return }
        jobber = true
        defer { jobber = false }
        do {
            _ = try await API.handling("krediter", ["faktura_id": u.invoice_id,
                                                    "tekst": "Kreditnota for faktura \(u.fakturanr.map(String.init) ?? "")"])
            store.melding = "Faktura \(u.fakturanr.map(String.init) ?? "") er kreditert"
            // Lukk med en gang – oppdateringen går i bakgrunnen (feiljakt gj-b35-02: overlegget snurret 8+ s)
            Task { await store.oppdaterNa() }
            dismiss()
        } catch {
            // Tidsavbrudd/serverfeil: kreditnotaen kan være laget – nytt trykk ville kreditert to ganger
            store.feil = FikenWeb.uklart(error) ? "Uvisst om fakturaen ble kreditert. Sjekk kreditnotaer i Fiken før du prøver igjen." : norskFeil(error)
        }
    }
}

// MARK: - Påminnelse

struct PaminnelseView: View {
    let u: Utestaende
    @EnvironmentObject var store: Store
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var sm: SuperforingModell
    @Environment(\.dismiss) private var dismiss
    @State private var til = ""
    @State private var melding = ""
    @State private var testTil = UserDefaults.standard.string(forKey: "testEpost") ?? ""
    @State private var bekreft = false
    @State private var jobber = false
    @State private var testSendt = false
    @State private var feil: String?

    private var nr: String { u.fakturanr.map(String.init) ?? "" }

    /// Viser om en påminnelse alt er sendt, så Tor ser det når han åpner arket igjen (Tor 15.12.2026: «gikk den gjennom?»)
    private var sendtTekst: String? {
        guard let s = Paminnelser.siste(u) else { return nil }
        return "Påminnelse sendt \(datoTekst(s))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("E-post", text: $til)
                        .tastatur(.epost).textContentType(.emailAddress)
                } header: { Text("Til") } footer: {
                    if let s = sendtTekst { Label(s, systemImage: "checkmark.circle").foregroundStyle(.green) }
                }

                Section {
                    TextEditor(text: $melding).frame(minHeight: 190)
                } header: {
                    Text("Melding")
                } footer: {
                    Text(web.innlogget == true ? "Fiken lager en betalingspåminnelse med 14 dagers ny frist og uten gebyr, og sender den som e-post med meldingen din." : "Påminnelsen lages med Fiken-innloggingen. Logg inn i Superføring først.")
                }

                Section {
                    TextField("Din e-post", text: $testTil)
                        .tastatur(.epost)
                    Button(testSendt ? "Test sendt – send igjen" : "Send test til meg", systemImage: "paperplane") {
                        Task { await sendTest() }
                    }
                    .disabled(testTil.isEmpty || jobber || web.innlogget != true)
                } header: {
                    Text("Test")
                } footer: {
                    Text(web.innlogget == true ? "Testen er Fikens forhåndsvisning: den regnes ikke som sendt til kunden."
                                               : "Testen bruker Fiken-innloggingen. Logg inn i Superføring først.")
                }

            }
            // Feil vises som banner øverst (ikke rød tekst nederst i skjemaet der den ikke synes) og lagres i app_feil
            // (Tor 13.12 og 15.12.2026)
            .overlay(alignment: .top) {
                if let feil {
                    FeilBanner(tekst: feil) {
                        // Uvisst om den ble sendt: Prøv igjen skal ikke sende en gang til uten at Tor har sjekket Fiken
                        // (feiljakt 2026-12-16 – kunden kunne få påminnelsen to ganger)
                        let uvisst = feil.hasPrefix("Uvisst")
                        self.feil = nil
                        if !uvisst { bekreft = true }
                    } lukk: { self.feil = nil }
                    .padding(.horizontal, 12).padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: feil)
            .onChange(of: feil) { _, ny in if let ny { API.loggFeil("Påminnelse faktura \(nr): \(ny)", sted: "paminnelse") } }
            .navigationTitle("Påminnelse")
            .navigationSubtitle("Faktura \(nr) · \(kr(u.igjen)) · \(u.kunde ?? "")")
            .tittelInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    // Tor 15.12.2026: trykket Send og «ingenting skjedde». Bekreftelsen hang på skjemaet, og på iOS 26 kan den
                    // da bli borte; nå henger den på selve knappen (vises som boble fra knappen).
                    Button("Send", systemImage: "paperplane") { bekreft = true }
                        .disabled(til.isEmpty || melding.isEmpty || jobber || web.innlogget != true)
                        .confirmationDialog("Sende påminnelse til \(til)?", isPresented: $bekreft, titleVisibility: .visible) {
                            Button("Send betalingspåminnelsen til \(til)") { Task { await send() } }
                        } message: {
                            Text("Fiken lager en betalingspåminnelse for faktura \(nr) på \(kr(u.igjen)) og sender den med meldingen din.")
                        }
                }
            }
            .overlay { if jobber { ProgressView().controlSize(.large) } }
            .sensoryFeedback(.success, trigger: testSendt)
            .onAppear {
                if til.isEmpty { til = u.epost ?? "" }
                if melding.isEmpty { melding = standardMelding }
                // Testadressen er den Tor sist sendte en test til (husket på enheten, se testTil over). Det gjettede Fiken-kallet
                // «/data/bruker» som sto her, finnes ikke hos Fiken og ga alltid tomt svar (feiljakt 2026-12-22-holdt-regnskap-1).
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var standardMelding: String {
        var s = "Hei!\n\nVi har ikke registrert betaling for faktura \(nr) på \(kr(u.igjen)), som forfalt \(datoTekst(u.forfall)). Fakturaen ligger ved."
        if let kid = u.kid, !kid.isEmpty { s += " Husk KID \(kid) når du betaler." }
        s += " Har du allerede betalt, kan du se bort fra denne påminnelsen.\n\nHilsen\nTor Sparhell\nkasserer, Lokomotivpersonalets Forening Oslo"
        return s
    }

    private func sendTest() async {
        jobber = true
        defer { jobber = false }
        feil = nil
        do {
            let sendSom = await FikenSendSom.epost(web)
            try await web.post("faktura/\(nr)?cmd=sendForhandsvisningAvForretningsdokument", [
                "tilNavn": "Tor Sparhell", "tilEpost": testTil, "medVedlegg": true, "slaSammenVedlegg": false,
                "sendSom": sendSom, "beskjed": melding, "hvilkeVedlegg": [Int](), "sendOgsaaSms": false,
            ])
            UserDefaults.standard.set(testTil, forKey: "testEpost")
            testSendt.toggle()
        } catch {
            feil = norskFeil(error)
        }
    }

    private func send() async {
        guard !jobber else { return }
        jobber = true
        defer { jobber = false }
        feil = nil
        do {
            // Fikens egen betalingspåminnelse (Tor 14.12.2026, «på rett måte»): samme som «Lag en påminnelse eller purring»
            // i Fiken. Den blir et eget dokument på fakturaen, så Fiken slutter å vise den som ubehandlet forfalt.
            // Før ble fakturaen bare sendt på nytt med en melding via API-et. Kallene er kartlagt i ctx dok-fiken-web.
            let id = try await betalingspaminnelse()
            let sendSom = await FikenSendSom.epost(web)
            _ = try await web.post("faktura/\(nr)?cmd=sendForretningsdokument", [
                "tilNavn": u.kunde ?? "", "tilEpost": til, "medVedlegg": true, "slaSammenVedlegg": false,
                "sendSom": sendSom, "beskjed": melding, "hvilkeVedlegg": [Int](), "sendOgsaaSms": false,
                "type": "Betalingspåminnelse_\(id)",
            ])
            Paminnelser.lagre(u.invoice_id)
            // Lista leser påminnelsen fra UserDefaults, som SwiftUI ikke følger med på – tegn radene på nytt
            // så den oransje «ingen påminnelse» forsvinner med en gang (Tor 14.12.2026)
            sm.objectWillChange.send()
            store.melding = "Betalingspåminnelse sendt til \(til)"
            Task { await store.oppdaterNa() }
            dismiss()
        } catch {
            feil = FikenWeb.uklart(error) ? "Uvisst om påminnelsen ble sendt. Sjekk Utsendelser på fakturaen i Fiken før du sender igjen." : norskFeil(error)
        }
    }

    /// Id-en til betalingspåminnelsen i Fiken. Bruker en som er laget i dag og ikke sendt (et forsøk som feilet etter at
    /// den ble laget), ellers lages en ny med 14 dagers frist og uten gebyr (gebyr er ikke lov på en betalingspåminnelse).
    private func betalingspaminnelse() async throws -> Int {
        let info = try await web.get("faktura?fakturaId=\(u.invoice_id)&cmd=fakturaPurringInfo")
        let iDag = isoTekst(Date()).prefix(10)
        if let gammel = info["purringer"].a.last(where: { $0["type"].s == "BETALINGSPÅMINNELSE" && ($0["dato"].s ?? "").hasPrefix(iDag) }),
           let id = gammel["id"].i, !(Paminnelser.siste(u) ?? "").hasPrefix(iDag) {
            return id
        }
        guard info["nestePurringer"].a.contains(where: { $0["purringstype"].s == "BETALINGSPÅMINNELSE" }) else {
            throw NSError(domain: "Fiken", code: 1, userInfo: [NSLocalizedDescriptionKey:
                info["beskjed"].s.flatMap { $0.isEmpty ? nil : $0 } ?? "Fiken tilbyr ikke betalingspåminnelse på denne fakturaen nå. Se Veiviser for forfalt faktura i Fiken."])
        }
        let ny = try await web.post("faktura?cmd=opprettPurring", [
            "faktura": u.invoice_id, "purregebyr": 0, "nyFrist": true, "dagerTilForfall": 14, "purringstype": "BETALINGSPÅMINNELSE",
        ])
        guard let id = ny["purringer"].a.filter({ $0["type"].s == "BETALINGSPÅMINNELSE" }).compactMap({ $0["id"].i }).max() else {
            throw NSError(domain: "Fiken", code: 2, userInfo: [NSLocalizedDescriptionKey: "Fiken laget påminnelsen, men svarte uten id. Sjekk fakturaen i Fiken før du sender igjen."])
        }
        return id
    }
}

/// Verdien Fiken vil ha i «sendSom» for e-post (Tor 15.12.2026: påminnelsen feilet med «Bad JSON … path: sendSom»).
/// «EPOST» finnes ikke i Fiken – e-post er foretakets e-postinnstilling, i dag «SPORBAR_WEB» (sporbar lenke + PDF).
/// Hentes fra Fiken slik Fikens egen sendeside gjør, med SPORBAR_WEB som reserve.
enum FikenSendSom {
    @MainActor static func epost(_ web: FikenWeb) async -> String {
        let type = (try? await web.get("foretak/epostInnstillinger"))?["foretak"]["type"].s ?? ""
        if type.isEmpty || type == "SPORBAR" { return "SPORBAR_WEB" }
        return type
    }
}
