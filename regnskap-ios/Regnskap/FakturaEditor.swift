import SwiftUI

/// Utgangspunktet for en ny faktura – tom, for en kunde, eller kopi av en tidligere faktura
struct FakturaMal: Identifiable {
    let id = UUID()
    var kundeId: Int?
    var dagerForfall = 14
    var deresRef = ""
    var varRef = ""
    var tekst = ""
    var linjer: [LinjeUtkast] = [LinjeUtkast()]
    /// Fakturautkast i Fiken (Tor 10.12.2026): da lagres endringene i utkastet av seg selv
    var utkastId: Int?
    var utkastUuid: String?
    var dato: Date?
    /// Vedleggene på utkastet i Fiken (navnelister, kvitteringer) – Tor 15.12.2026
    var vedlegg: [UtkastVedlegg] = []

    init(kundeId: Int? = nil) { self.kundeId = kundeId }

    /// Fra edge regnskap-faktura/utkast_hent
    init(utkast u: J) {
        utkastId = u["id"].i
        utkastUuid = u["uuid"].s
        kundeId = u["kunde_id"].i
        dato = dag(u["dato"].s)
        dagerForfall = u["dager_forfall"].i ?? 14
        deresRef = u["deres_ref"].s ?? ""
        varRef = u["var_ref"].s ?? ""
        tekst = u["tekst"].s ?? ""
        let l = u["linjer"].a.map {
            LinjeUtkast(tekst: $0["tekst"].s ?? "", antall: tallTekst($0["antall"].d), pris: belopTekst($0["enhetspris"].d),
                        mva: MVA(rawValue: $0["mva"].s ?? "") ?? .OUTSIDE, konto: $0["konto"].s, produktId: $0["produkt_id"].i,
                        fikenNr: $0["nr"].i)
        }
        linjer = l.isEmpty ? [LinjeUtkast()] : l
        vedlegg = u["vedlegg"].a.compactMap { v in v["url"].s.map { UtkastVedlegg(navn: v["navn"].s ?? "Vedlegg", url: $0) } }
    }

    init(fra f: Faktura) {
        kundeId = f.kunde_id
        if let u = dag(f.utstedt), let ff = dag(f.forfall) {
            dagerForfall = max(0, Calendar.current.dateComponents([.day], from: u, to: ff).day ?? 14)
        }
        deresRef = f.deres_ref ?? ""
        varRef = f.var_ref ?? ""
        tekst = f.tekst ?? ""
        linjer = f.linjer.isEmpty ? [LinjeUtkast()] : f.linjer.map {
            LinjeUtkast(tekst: $0.tekst ?? "", antall: tallTekst($0.antall), pris: belopTekst($0.enhetspris),
                        mva: MVA(rawValue: $0.mva ?? "") ?? .NONE, konto: $0.konto, produktId: $0.produkt_id)
        }
    }
}

/// Et vedlegg på et fakturautkast i Fiken (downloadUrl fra API-et)
struct UtkastVedlegg: Hashable {
    var navn: String
    var url: String
}

struct LinjeUtkast: Identifiable, Equatable {
    let id = UUID()
    var tekst = ""
    var antall = "1"
    var pris = ""
    var mva = MVA.NONE
    var konto: String?
    var produktId: Int?
    /// Plassen linja har i Fiken-utkastet, så autolagringen beholder rabatt og kommentar (feiljakt 2026-12-13-gk-regnserver-04)
    var fikenNr: Int? = nil

    var sum: Double { (tolkBelop(antall) ?? 0) * (tolkBelop(pris) ?? 0) }
}

/// Ny faktura. «Lag faktura» lager den i Fiken (etter bekreftelse), og så kan den sendes til kunden.
struct FakturaEditor: View {
    @State var mal: FakturaMal
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var lukk

    @State private var kunde: Kontakt?
    @State private var dato = Date()
    @State private var bekreftLag = false
    @State private var bekreftSend = false
    @State private var sender = false
    @State private var feil: String?
    @State private var lagetId: String?
    /// Fakturautkast: autolagring i Fiken
    @State private var lagrer = false
    @State private var lagretNokkel: String?
    @State private var lagreFeil: String?
    /// Grunnlaget for linjene (skjemasvar, leverandørfakturaer, prisen underveis) – bare for utkast som har det
    @State private var grunnlag: [GrunnlagVare] = []

    private var erUtkast: Bool { mal.utkastId != nil }
    /// Alt som skal lagres – endres den, lagres utkastet
    private var lagreNokkel: String {
        ([String(kunde?.id ?? 0), isoTekst(dato), String(mal.dagerForfall), mal.deresRef, mal.varRef, mal.tekst]
         + mal.linjer.map { "\($0.tekst)|\($0.antall)|\($0.pris)|\($0.mva.rawValue)|\($0.konto ?? "")|\($0.produktId ?? 0)" })
            .joined(separator: "¦")
    }

    init(mal: FakturaMal) {
        _mal = State(initialValue: mal)
        _dato = State(initialValue: mal.dato ?? Date())
    }

    private var sum: Double { mal.linjer.reduce(0) { $0 + $1.sum } }
    private var klar: Bool { kunde != nil && !mal.linjer.isEmpty && mal.linjer.allSatisfy { !$0.tekst.isEmpty && $0.sum != 0 && ($0.konto != nil || $0.produktId != nil) } }

    /// Forrige faktura til samme kunde – vises som hjelp
    private var forrige: Faktura? { store.data.salg.first { $0.kunde_id == kunde?.id } }

    var body: some View {
        NavigationStack {
            Form {
                // Feil øverst, der Tor ser dem (før lå de nederst i skjemaet, utenfor skjermen – Tor 15.12.2026)
                if let feil { Section { Text(feil).foregroundStyle(.red) } }
                if let lagreFeil { Section { Text("Ble ikke lagret i Fiken: \(lagreFeil)").foregroundStyle(.red) } }
                if let id = lagetId {
                    Section {
                        Label("Faktura laget i Fiken", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        Button("Send til \(kunde?.epost ?? kunde?.navn ?? "kunden") …", systemImage: "paperplane") { bekreftSend = true }
                            .disabled(sender)
                        Button("Ikke send nå") { lukk() }
                    } footer: {
                        Text("Faktura-id \(id). Fiken velger EHF eller e-post ut fra kunden.")
                    }
                }

                Section {
                    NavigationLink {
                        KontaktVelger(tittel: "Kunde", kontakter: store.kunder, valgt: $kunde, leverandor: false)
                    } label: {
                        LabeledContent("Kunde", value: kunde?.navn ?? "Velg")
                    }
                    DatePicker("Fakturadato", selection: $dato, displayedComponents: .date)
                    Stepper("Forfall om \(mal.dagerForfall) dager", value: $mal.dagerForfall, in: 0...90)
                    TextField("Deres referanse", text: $mal.deresRef)
                    TextField("Vår referanse", text: $mal.varRef)
                } footer: {
                    if let f = forrige {
                        Text("Sist fakturert \(datoTekst(f.utstedt)): \(kr(f.belop))\(f.deres_ref.map { ", deres ref. \($0)" } ?? "").")
                    }
                }

                ForEach($mal.linjer) { $l in
                    Section {
                        TextField("Beskrivelse", text: $l.tekst, axis: .vertical)
                        LabeledContent("Antall") {
                            TextField("", text: $l.antall, prompt: Text("1")).tastatur(.desimal).multilineTextAlignment(.trailing).monospacedDigit()
                        }
                        LabeledContent("Pris per stk. eks. mva") {
                            TextField("", text: $l.pris, prompt: Text("0,00")).tastatur(.desimal).multilineTextAlignment(.trailing).monospacedDigit()
                        }
                        Picker("MVA", selection: $l.mva) { ForEach(MVA.allCases) { Text($0.navn).tag($0) } }
                        Picker("Inntektskonto", selection: $l.konto) {
                            Text(l.produktId != nil ? "Fra produktet" : "Velg").tag(String?.none)
                            ForEach(store.inntektskontoer) { Text($0.visning).tag(String?.some($0.kode)) }
                        }
                        if mal.linjer.count > 1 {
                            Button("Fjern linjen", role: .destructive) { mal.linjer.removeAll { $0.id == l.id } }
                        }
                    } footer: {
                        Text("Sum \(kr(l.sum))").monospacedDigit()
                    }
                }

                Section {
                    Button("Legg til linje", systemImage: "plus") { mal.linjer.append(LinjeUtkast()) }
                }

                GrunnlagSeksjon(kundeNavn: kunde?.navn ?? "", linjer: mal.linjer, varer: grunnlag)

                Section("Fakturatekst") {
                    TextField("Vises på fakturaen", text: $mal.tekst, axis: .vertical)
                }

                // Vedleggene som følger fakturaen (Tor 15.12.2026: «Hvor er bilaget du laget?»)
                if !mal.vedlegg.isEmpty {
                    Section("Vedlegg") {
                        ForEach(mal.vedlegg, id: \.url) { v in
                            NavigationLink {
                                FilVisning(navn: v.navn, fikenUrl: v.url)
                            } label: {
                                Label(v.navn, systemImage: "doc.text")
                            }
                        }
                    }
                }

            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(erUtkast ? "Fakturautkast" : "Ny faktura")
            .tittelInline()
            .navigationSubtitle(erUtkast
                ? "Totalt \(kr(sum)) · \(lagrer ? "lagrer" : (lagretNokkel == nil || lagretNokkel == lagreNokkel ? "lagret i Fiken" : "endret"))"
                : "Totalt \(kr(sum)) eks. mva")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Lukk") { lukk() } }
                if lagetId == nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { bekreftLag = true } label: {
                            if sender { ProgressView() } else { Label("Lag faktura", systemImage: "checkmark") }
                        }
                        .disabled(!klar || sender)
                    }
                }
            }
            .confirmationDialog("Lage fakturaen i Fiken?", isPresented: $bekreftLag, titleVisibility: .visible) {
                Button("Lag faktura på \(kr(sum))") { Task { await lag() } }
                Button("Avbryt", role: .cancel) {}
            } message: {
                Text("\(kunde?.navn ?? "") får fakturanummer i Fiken. Den sendes ikke før du velger det.")
            }
            .confirmationDialog("Sende fakturaen?", isPresented: $bekreftSend, titleVisibility: .visible) {
                Button("Send til \(kunde?.navn ?? "kunden")") { Task { await send() } }
                Button("Avbryt", role: .cancel) {}
            } message: {
                Text("Fakturaen sendes fra Fiken. Det kan ikke angres.")
            }
        }
        .interactiveDismissDisabled(sender)
        .onChange(of: feil) { _, ny in if let ny { API.loggFeil(ny, sted: "fakturautkast") } }
        .onChange(of: lagreFeil) { _, ny in if let ny { API.loggFeil("Lagring av utkast: \(ny)", sted: "fakturautkast") } }
        .onAppear {
            if kunde == nil, let id = mal.kundeId { kunde = store.data.kontakter.first { $0.id == id } }
        }
        .task(id: kunde?.id ?? mal.kundeId) {
            guard erUtkast, let id = kunde?.id ?? mal.kundeId else { grunnlag = []; return }
            grunnlag = await GrunnlagVare.last(kundeId: id)
        }
        // Autolagring av utkastet (Tor 7.12.2026: det han endrer skal aldri gå tapt)
        .task(id: lagreNokkel) {
            guard erUtkast, lagetId == nil else { return }
            // Første gang: utgangspunktet slik det kom fra Fiken (ikke lagre det på nytt)
            guard let forrige = lagretNokkel else { lagretNokkel = lagreNokkel; return }
            guard forrige != lagreNokkel else { return }
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled, lagetId == nil, !sender else { return }
            await lagreUtkast()
        }
        .onDisappear {
            if erUtkast, lagetId == nil, lagretNokkel != nil, lagretNokkel != lagreNokkel { Task { await lagreUtkast() } }
        }
    }

    private var utkastBody: [String: Any] {
        var body: [String: Any] = [
            "utkast_id": mal.utkastId ?? 0, "uuid": mal.utkastUuid ?? "", "kunde_id": kunde?.id ?? mal.kundeId ?? 0,
            "dato": isoTekst(dato), "dager_forfall": mal.dagerForfall, "tekst": mal.tekst,
            "deres_ref": mal.deresRef, "var_ref": mal.varRef,
        ]
        body["linjer"] = mal.linjer.map { l -> [String: Any] in
            var x: [String: Any] = ["tekst": l.tekst, "antall": tolkBelop(l.antall) ?? 1, "enhetspris": tolkBelop(l.pris) ?? 0, "mva": l.mva.rawValue]
            if let k = l.konto { x["konto"] = k }
            if let p = l.produktId { x["produkt_id"] = p }
            x["nr"] = l.fikenNr ?? -1  // -1: ny linje i appen
            return x
        }
        return body
    }

    /// Lagrer utkastet i Fiken. Halvferdige linjer (uten tekst eller beløp) venter til de er fylt ut.
    private func lagreUtkast() async {
        guard erUtkast, !lagrer else { return }
        guard mal.linjer.allSatisfy({ !$0.tekst.isEmpty && tolkBelop($0.antall) != nil && tolkBelop($0.pris) != nil }) else { return }
        lagrer = true
        defer { lagrer = false }
        // Endret Tor noe mens lagringen gikk, lagres det også – før ble den endringen liggende til neste tastetrykk
        // (feiljakt 13.12.2026). Høyst tre runder, så en evig endring ikke holder lagringen i gang.
        for _ in 0..<3 {
            let nokkel = lagreNokkel
            do {
                let svar = try await API.faktura("utkast_lagre", utkastBody, timeout: 45)
                if let u = svar["uuid"].s { mal.utkastUuid = u }
                lagretNokkel = nokkel
                lagreFeil = nil
            } catch {
                lagreFeil = norskFeil(error)
                return
            }
            guard lagreNokkel != nokkel, lagetId == nil, !sender,
                  mal.linjer.allSatisfy({ !$0.tekst.isEmpty && tolkBelop($0.antall) != nil && tolkBelop($0.pris) != nil }) else { return }
        }
    }

    private func lag() async {
        if erUtkast { await lagFraUtkast(); return }
        sender = true
        defer { sender = false }
        feil = nil
        guard let kunde else { return }
        let linjer: [[String: Any]] = mal.linjer.map { l in
            var x: [String: Any] = ["tekst": l.tekst, "antall": tolkBelop(l.antall) ?? 1, "enhetspris": tolkBelop(l.pris) ?? 0,
                                    "mva": l.mva.rawValue]
            if let k = l.konto { x["konto"] = k }
            if let p = l.produktId { x["produkt_id"] = p }
            return x
        }
        var body: [String: Any] = ["kunde_id": kunde.id, "dato": isoTekst(dato), "dager_forfall": mal.dagerForfall, "linjer": linjer]
        if !mal.deresRef.isEmpty { body["deres_ref"] = mal.deresRef }
        if !mal.varRef.isEmpty { body["var_ref"] = mal.varRef }
        if !mal.tekst.isEmpty { body["fakturatekst"] = mal.tekst }
        do {
            let svar = try await API.handling("lag_faktura", body)
            withAnimation { lagetId = svar.faktura_id ?? "?" }
            await store.last()
        } catch {
            feil = FikenWeb.uklart(error) ? "Uvisst om fakturaen ble laget. Sjekk i Fiken før du prøver igjen." : norskFeil(error)
        }
    }

    /// Utkastet lagres først, så blir det faktura (samme vei som kurssiden: opprett_fra_utkast)
    private func lagFraUtkast() async {
        // Sperren settes før ventingen, så et nytt trykk ikke starter et løp til
        guard !sender else { return }
        sender = true
        defer { sender = false }
        // Vent på en autolagring som pågår, og lagre så siste endring – ellers lages fakturaen av det gamle utkastet
        var runder = 0
        while lagrer && runder < 450 { try? await Task.sleep(for: .milliseconds(100)); runder += 1 }
        // Lagre alltid før fakturaen lages, også uten endringer: utkast laget utenfor appen kan mangle fakturadato
        // og bankkonto, og da avviste Fiken dem uten at Tor så hvorfor (Tor 15.12.2026: «bare spinner den litt»)
        lagretNokkel = nil
        await lagreUtkast()
        guard lagreFeil == nil else { return }
        guard lagretNokkel == lagreNokkel else {
            feil = "Siste endring er ikke lagret i Fiken. Fyll ut tekst, antall og pris på alle linjene, og prøv igjen."
            return
        }
        guard let id = mal.utkastId, let uuid = mal.utkastUuid else { return }
        feil = nil
        do {
            let svar = try await API.faktura("opprett_fra_utkast", ["utkast_id": id, "uuid": uuid])
            withAnimation { lagetId = svar["faktura_id"].i.map(String.init) ?? "?" }
            await store.last()
        } catch {
            feil = FikenWeb.uklart(error) ? "Uvisst om fakturaen ble laget. Sjekk i Fiken før du prøver igjen." : norskFeil(error)
        }
    }

    private func send() async {
        guard let id = lagetId, !sender else { return }
        guard id != "?" else { feil = "Fiken ga ikke fakturanummeret tilbake. Åpne fakturaen i Fiken og send den derfra."; return }
        sender = true
        defer { sender = false }
        do {
            _ = try await API.handling("send_faktura", ["faktura_id": id])
            store.melding = "Fakturaen er sendt."
            lukk()
        } catch {
            feil = FikenWeb.uklart(error) ? "Uvisst om fakturaen ble sendt. Sjekk Utsendelser på fakturaen i Fiken før du prøver igjen." : norskFeil(error)
        }
    }
}
