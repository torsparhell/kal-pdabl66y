import SwiftUI

/// Alt som skal bokføres: bilagene i Fiken-innboksen og vedlegg i kasserer-e-posten som ikke er sendt videre.
/// Hver rad viser hvilken leverandør appen tror det er, ut fra navn, filnavn og avsender.
struct InnboksView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var kb: KlareBilagModell
    /// Felles bilagsvisning (Tor 13.12.2026): dato, beløp, status og navn fra serveren
    @ObservedObject private var bilagInfo = BilagInfoLager.delt
    @ObservedObject private var ventende = VentendeBilag.delt
    @State private var sok = ""
    @State private var sender: Int?
    /// Ferdig utregnede gjett (fylles i bakgrunnen, så rullingen ikke hakker)
    @State private var gjettVist: [String: String] = [:]
    /// Bilaget som får nytt navn (bare i Regnskap, Tor 10.12.2026)
    @State private var nyttNavnFor: Bilag?
    @State private var nyttNavn = ""

    private struct EpostRad: Identifiable, Hashable {
        let epost: Epost
        let vedlegg: EpostVedlegg
        var id: Int { vedlegg.id }
    }

    /// Bilag appen har funnet et ført kjøp eller en banklinje til, ligger på flisene i Superføring, ikke her
    /// (Tor 9.12.2026: «da må du jo ta den ut av Innboks og putte den i rett flis»)
    private func paFlis(_ b: Bilag) -> Bool {
        b.fest_kjop != nil || kb.klare.contains { $0.id == b.document_id }
    }
    private var paFlisAntall: Int { store.data.innboks.filter { !store.iSoknad($0) && paFlis($0) }.count }

    /// Filene i en søknad om utgiftsdekning vises inne i søknaden, ikke som egne bilag (0.25)
    private var bilag: [Bilag] {
        let alle = store.data.innboks.filter { !store.iSoknad($0) && !paFlis($0) }
        guard !sok.isEmpty else { return alle }
        return alle.filter { b in
            // Søket leter i alt som står på raden – også forklaringen og kilden (hvem det kom fra)
            let felt: [String?] = [b.lokaltNavn, b.navn, b.beskrivelse, b.filnavn, b.forklaring]
            let deler: [String] = felt.compactMap { $0 } + (b.kilde_info?.linjer ?? [])
            return deler.joined(separator: " ").localizedCaseInsensitiveContains(sok)
        }
    }
    private var epostrader: [EpostRad] {
        let alle = store.data.epost.filter { !store.iSoknad(epost: $0) }.flatMap { e in e.ubehandlede.map { EpostRad(epost: e, vedlegg: $0) } }
        return sok.isEmpty ? alle : alle.filter {
            [$0.epost.avsender, $0.epost.fra_navn, $0.epost.fra, $0.epost.emne, $0.vedlegg.filnavn].compactMap { $0 }.joined(separator: " ").localizedCaseInsensitiveContains(sok)
        }
    }

    /// Tor 7.12.2026: vis hvor tallet på merket kommer fra, så han slipper å rulle ned
    private var soknader: [Soknad] {
        sok.isEmpty ? store.soknader : store.soknader.filter {
            ([$0.person, $0.emne].compactMap { $0 } + $0.filnavn).joined(separator: " ").localizedCaseInsensitiveContains(sok)
        }
    }

    private var undertittel: String {
        let fiken = store.data.innboks.filter { !store.iSoknad($0) && !paFlis($0) }.count
        let epost = store.data.epost.filter { !store.iSoknad(epost: $0) }.reduce(0) { $0 + $1.ubehandlede.count }
        let s = store.soknader.count
        if fiken + epost + s == 0 { return "" }
        return (s > 0 ? "\(s) søknad\(s == 1 ? "" : "er") · " : "") + "\(fiken) i Fiken · \(epost) fra e-post"
    }

    var body: some View {
        NavigationStack {
            List {
                // Bilag som er tatt, men ikke oppe i Fiken ennå (uten nett, tidsavbrudd) – kopien ligger på enheten (22.12.2026)
                if !ventende.rader.isEmpty {
                    Section {
                        ForEach(ventende.rader) { r in VentendeBilagRad(rad: r) }
                    } header: {
                        Text("Ikke lastet opp ennå (\(ventende.rader.count))")
                    } footer: {
                        Text("Kopien ligger på denne enheten til Fiken har tatt imot bilaget.")
                    }
                }
                if bilag.isEmpty && epostrader.isEmpty && soknader.isEmpty && ventende.rader.isEmpty {
                    ContentUnavailableView(sok.isEmpty ? "Innboksen er tom" : "Ingen treff", systemImage: "tray")
                        .listRowBackground(Color.clear)
                }
                // Utlegg med kvitteringer som Brev sendte til Fiken – ett kjøp per søknad (Tor 7.12.2026)
                if !soknader.isEmpty {
                    Section {
                        ForEach(soknader) { s in
                            NavigationLink { SoknadView(soknad: s) } label: { SoknadRad(soknad: s) }
                        }
                    } header: {
                        Text("Søknader om utgiftsdekning (\(soknader.count))")
                    } footer: {
                        Text("Skjema og kvitteringer fra samme e-post blir ett kjøp med alle vedleggene, og én utbetaling.")
                    }
                }
                if !bilag.isEmpty || paFlisAntall > 0 {
                    Section {
                        ForEach(bilag) { b in
                            fikenRad(b)
                        }
                    } header: {
                        Text("Fiken-innboksen (\(bilag.count))")
                    } footer: {
                        if paFlisAntall > 0 {
                            Text("\(paFlisAntall) bilag til ligger på flisene i Superføring – appen har funnet kjøpet eller banklinja de hører til.")
                        }
                    }
                }
                if !epostrader.isEmpty {
                    Section {
                        ForEach(epostrader) { r in
                            epostRad(r)
                        }
                    } header: {
                        Text("Fra e-post (\(epostrader.count))")
                    } footer: {
                        Text("Vedlegg i kasserer-e-posten de siste 120 dagene.")
                    }
                }
            }
            .navigationTitle("Innboks")
            .toolbar { InnstillingerKnapp() }   // forslag 20.12.2026: tannhjul på alle fanene
            .navigationSubtitle(store.laster ? "Oppdaterer" : undertittel)
            .navigationDestination(for: Kilde.self) { BokforView(kilde: $0) }
            .searchable(text: $sok)
            .modifier(EndreBilagsnavn(vis: Binding(get: { nyttNavnFor != nil }, set: { if !$0 { nyttNavnFor = nil } }),
                                      navn: $nyttNavn,
                                      tilbake: nyttNavnFor.flatMap { bilagInfo.navn["innboks:\($0.document_id)"] != nil ? "Bruk navnet fra Fiken" : nil },
                                      merknad: "Navnet i Fiken-innboksen endres ikke.",
                                      lagre: { lagreNavn($0) }))
            .oppdaterbar { await store.oppdaterNa() }
            .task(id: store.sistHentet) { await beregnGjett() }
            // Skisse 6 (Tor 12.12.2026): «Nytt bilag» nederst i søylen – bilde eller fil rett til Fiken-innboksen
            .modifier(NyttBilagKnapp())
        }
    }

    // Skisse 1 (Tor 12.12.2026): synlige knapper på radene. De kaller de samme funksjonene som sveip og langt trykk.

    /// Bilag i Fiken-innboksen: trykk åpner kjøpssiden, prikkene til høyre har «Endre navn» og «Slett»
    @ViewBuilder
    private func fikenRad(_ b: Bilag) -> some View {
        NavigationLink(value: Kilde.fiken(b)) {
            // Felles bilagsrad (Tor 13.12.2026). Skisse A (15.12.2026): prikkene står på linja under navnet, ikke i egen kolonne.
            BilagRad(b: BilagVis.fra(b, lager: bilagInfo), meny: AnyView(
                Menu {
                    Button { endreNavn(b) } label: { Label("Endre navn", systemImage: "pencil") }
                    Button(role: .destructive) { slettFraFiken(b) } label: {
                        Label("Slett fra Fiken-innboksen", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 44, height: 30)
                        .contentShape(Rectangle())
                }
                // Tar sitt eget trykk, så raden ikke åpnes når Tor trykker på prikkene
                .buttonStyle(.borderless)
                .accessibilityLabel("Flere valg")
            ))
        }
        // Tor 9.12.2026: alle bilag i Fiken-innboksen kan slettes (f.eks. en privat Foodora-kvittering),
        // ikke bare egne svar uten vedlegg. Angre-boblen står i 6,5 s før Fiken faktisk sletter.
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { slettFraFiken(b) } label: {
                Label("Slett fra Fiken", systemImage: "trash")
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { endreNavn(b) } label: { Label("Endre navn", systemImage: "pencil") }
                .tint(.accentColor)
        }
        .contextMenu {
            Button { endreNavn(b) } label: { Label("Endre navn", systemImage: "pencil") }
            Button(role: .destructive) { slettFraFiken(b) } label: {
                Label("Slett fra Fiken-innboksen", systemImage: "trash")
            }
        }
    }

    /// Vedlegg fra e-posten: trykk åpner kjøpssiden, under står «Til Fiken» og «Ikke bilag»
    @ViewBuilder
    private func epostRad(_ r: EpostRad) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink(value: Kilde.epost(r.epost, r.vedlegg)) {
                HStack(alignment: .top) {
                    BilagRad(b: BilagVis.fra(epost: r.epost, vedlegg: r.vedlegg, lager: bilagInfo))
                    if sender == r.vedlegg.id { ProgressView() }
                }
            }
            // Tor 16.12.2026: vedlegg den daglige gjennomgangen ikke har vurdert ennå vises likevel, merket, så ingen faktura blir borte
            if r.vedlegg.vurdert == false {
                Label("Ikke vurdert ennå", systemImage: "questionmark.circle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.leading, 60)
            }
            // Knapper med egen stil tar sitt eget trykk i en listerad (samme mønster som «Viderefakturer»/«Oslo dekker» på kurssiden)
            HStack(spacing: 10) {
                Button { Task { await tilFiken(r.vedlegg) } } label: {
                    HStack(spacing: 6) { Image(systemName: "tray.and.arrow.down"); Text("Til Fiken") }.fixedSize()
                }
                .buttonStyle(.borderedProminent)
                .disabled(sender != nil)
                Button { ignorer(r.vedlegg) } label: {
                    HStack(spacing: 6) { Image(systemName: "checkmark"); Text("Ikke bilag") }.fixedSize()
                }
                .buttonStyle(.bordered)
                .disabled(sender == r.vedlegg.id)
            }
            .controlSize(.small)
            .padding(.leading, 60)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { Task { await tilFiken(r.vedlegg) } } label: {
                Label("Til Fiken", systemImage: "tray.and.arrow.down")
            }
            .tint(.accentColor)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button { ignorer(r.vedlegg) } label: { Label("Ferdig", systemImage: "checkmark") }
                .tint(.gray)
        }
        .contextMenu {
            Button { Task { await tilFiken(r.vedlegg) } } label: {
                Label("Send til Fiken-innboksen", systemImage: "tray.and.arrow.down")
            }
            Button { ignorer(r.vedlegg) } label: { Label("Ikke et bilag – fjern", systemImage: "checkmark") }
        }
    }

    /// Hvilken leverandør appen tror det er, ut fra det vi vet uten å åpne filen.
    /// Bare oppslag her: selve gjenkjenningen kjøres i bakgrunnen (beregnGjett), ellers hakker rullingen
    /// fordi hver ny rad kjørte mønstergjenkjenningen på hovedtråden (Tor 5.12.2026: «lagger å scrolle»).
    private func gjett(_ deler: String?...) -> String? {
        let tekst = deler.compactMap { $0 }.joined(separator: "\n")
        guard let lagret = gjettVist[tekst] ?? store.gjettLager[tekst] else { return nil }
        return lagret.isEmpty ? nil : lagret
    }

    /// Regner ut alle radenes gjett én gang per datasett, utenfor hovedtråden
    private func beregnGjett() async {
        let data = store.data
        let lager = store.gjettLager
        let kontonavn: [String: String] = Dictionary(data.kontoer.compactMap { k in k.navn.map { (k.kode, $0) } }, uniquingKeysWith: { a, _ in a })
        var tekster: [String] = data.innboks.map { [$0.navn, $0.beskrivelse, $0.filnavn].compactMap { $0 }.joined(separator: "\n") }
        for e in data.epost {
            for v in e.ubehandlede {
                tekster.append([e.fra_navn, e.fra, e.emne, v.filnavn, v.tekst].compactMap { $0 }.joined(separator: "\n"))
            }
        }
        let mangler = tekster.filter { lager[$0] == nil }
        guard !mangler.isEmpty else { gjettVist = lager; return }
        let nye = await Task.detached(priority: .userInitiated) { () -> [String: String] in
            var ut: [String: String] = [:]
            for tekst in mangler where ut[tekst] == nil {
                let f = Tolker.forslag(tekst: tekst, data: data)
                var t = ""
                if let navn = f.leverandornavn, f.sikkerhet >= 0.45 {
                    t = navn
                    if let k = f.konto { t += " · \(kontonavn[k] ?? k)" }
                }
                ut[tekst] = t
            }
            return ut
        }.value
        store.gjettLager.merge(nye) { _, ny in ny }
        gjettVist = store.gjettLager
    }

    private func tilFiken(_ v: EpostVedlegg) async {
        // b33-11: ikke send samme (eller et annet) vedlegg mens et sendes, ellers kan det havne to ganger i Fiken
        guard sender == nil else { return }
        sender = v.id
        defer { sender = nil }
        do {
            _ = try await API.handling("send_til_innboks", ["vedlegg_id": v.id])
            store.melding = "Sendt til Fiken-innboksen."
            await store.last()
        } catch {
            store.feil = norskFeil(error)
        }
    }

    /// Tor 9.12.2026: svarer han i en tråd som alt er sendt til Fiken, og bilagsadressen blir med på kopi, lager Fiken
    /// en PDF av e-postteksten. Databasen kjenner dem igjen (fiken.er_svarstoy) og gir dem en forklaring som starter
    /// slik. Appen sletter dem ikke selv («Gi heller beskjed i Regnskap så jeg kan review») – Tor sveiper.
    private func erSvarUtenVedlegg(_ b: Bilag) -> Bool {
        b.forklaring?.hasPrefix("Ditt eget svar uten vedlegg") == true
    }

    /// Fjernes fra lista med en gang; selve slettingen i Fiken venter til angre-boblen er borte,
    /// siden en sletting i Fiken ikke kan angres.
    private func slettFraFiken(_ b: Bilag) {
        guard let i = store.data.innboks.firstIndex(of: b) else { return }
        store.data.innboks.remove(at: i)
        let s = store
        // Slettingen henger på boblen (feiljakt 12.12, K5): den kjøres når boblen går ut eller erstattes, aldri etter Angre
        store.vis(.init(tekst: "Slettet fra Fiken-innboksen", handling: {
            await MainActor.run {
                // Kan alt være lagt tilbake av en ny lasting i angrefristen – da ville Angre gitt to like rader
                if !s.data.innboks.contains(where: { $0.document_id == b.document_id }) {
                    withAnimation(.spring) { s.data.innboks.insert(b, at: min(i, s.data.innboks.count)) }
                }
            }
        }, utfor: {
            do {
                _ = try await API.funksjon("slett_innboks", ["document_id": b.document_id])
                // En ny lasting i angrefristen kan ha lagt raden tilbake: ta den bort igjen nå som den er slettet
                await MainActor.run { s.data.innboks.removeAll { $0.document_id == b.document_id } }
            }
            catch { await MainActor.run { s.feil = "Fikk ikke slettet «\(b.tittel)» fra Fiken: \(norskFeil(error))" }; await s.last() }
        }))
    }

    private func endreNavn(_ b: Bilag) {
        nyttNavn = BilagVis.fra(b, lager: bilagInfo).tittel
        nyttNavnFor = b
    }

    /// Lagres på serveren (Tor 13.12.2026): gjelder på alle enheter og i KI-sjekken, ikke bare på telefonen
    private func lagreNavn(_ navn: String) {
        guard let b = nyttNavnFor else { return }
        nyttNavnFor = nil
        let s = store
        Task {
            do { try await BilagInfoLager.delt.settNavn("innboks:\(b.document_id)", navn) }
            catch { s.feil = "Fikk ikke lagret navnet: \(norskFeil(error))" }
        }
    }

    private func ignorer(_ v: EpostVedlegg) {
        if let i = store.data.epost.firstIndex(where: { ($0.vedlegg ?? []).contains(v) }),
           let j = store.data.epost[i].vedlegg?.firstIndex(of: v) {
            store.data.epost[i].vedlegg?[j].sendt = "ignorert"
        }
        let s = store
        // b33-10: én lagring som angre venter på, så angre aldri kommer fram før lagringen; feil vises
        let lagring = Task { try await API.ignorer(vedlegg: v.id) }
        Task {
            do { try await lagring.value }
            catch { s.feil = "Fikk ikke fjernet «\(v.filnavn ?? "vedlegget")»: \(norskFeil(error))"; await s.last() }
        }
        store.vis(.init(tekst: "Fjernet fra innboksen") {
            _ = try? await lagring.value
            try? await API.ignorer(vedlegg: v.id, angre: true)
            await s.last()
        })
    }
}

struct Rad: View {
    let tittel: String
    var under: String?
    var dato: String?
    var ikon: String
    var jobber = false
    /// Forklaringen på innboksbilag vises i sin helhet, aldri med «…» (Tor 8.12.2026)
    var underLinjer: Int? = nil

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: ikon).foregroundStyle(.secondary).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(tittel)
                    Spacer()
                    if jobber { ProgressView() } else if let dato { Text(dato).font(.footnote).foregroundStyle(.secondary) }
                }
                if let under, !under.isEmpty {
                    Text(under).font(.subheadline).foregroundStyle(.secondary).lineLimit(underLinjer)
                }
            }
        }
    }
}
