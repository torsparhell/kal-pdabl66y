import SwiftUI

/// Én sak: hva som er nytt, sammendrag, forslag til vedtak, vedtaket, saksframstillingen, standpunkt og notater.
struct SakView: View {
    @Environment(Store.self) private var store
    let sakId: String
    @State private var notater = ""
    /// Arket «Spør om saken» med startspørsmålet. Ett felt (sheet(item:)), så arket alltid får spørsmålet fra knappen
    /// som ble trykket – før kunne «Hjelp meg ta stilling» åpne med forrige verdi (feiljakt gk-mote-13)
    @State private var ki: KIStart?
    @State private var visHele = false
    @State private var velgFil = false
    @State private var skann = false
    @State private var viErHerTrykket = 0
    @State private var tilTid: OpptakLenke?
    @FocusState private var skriver: Bool
    @State private var gang: [Gangsteg] = []
    @State private var opplastingFeilet = false

    private var sak: Sak? { store.sak(sakId) }
    private var vedlegg: [Dokument] { (store.dokumenter[sak?.mote_id ?? ""] ?? []).filter { $0.sak_id == sakId } }
    private var andreDok: [Dokument] {
        gang.filter { $0.sak_id != sakId }.flatMap { g in (store.dokumenter[g.mote_id] ?? []).filter { $0.sak_id == g.sak_id } }
    }

    var body: some View {
        List {
            if let sak {
                // Det Tor bruker saken til står øverst: hele tittelen, standpunktet, notatene og dokumentene
                // (Tor 12.12.2026: «poenget med møterappen er sakslisten og notater i hver sak»). Resten står under som før.
                Section {
                    Text(sak.tittel).font(.title3.bold())
                        .strikethrough(sak.status == "trukket")
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }

                if sak.skalVedtas {
                    Section {
                        StandpunktValg(sak: sak)
                        Button("Hjelp meg ta stilling", systemImage: "sparkles") {
                            ki = KIStart(sporsmal: "Hjelp meg å ta stilling til denne saken: argumenter for og mot, kostnader, sammenheng med tidligere vedtak, hva jeg bør spørre om, og et forslag til standpunkt.")
                        }
                    } header: { Text("Mitt standpunkt") }
                }

                // Din politikk (Tor 14.12.2026): temaene saken handler om, med linja di. Vises bare når saken treffer et tema.
                DinPolitikkSeksjon(sakId: sakId)

                Section {
                    // Fet, kursiv og understrek (Tor 9.12.2026): NotatFelt har egne knapper og «Ferdig» over tastaturet
                    NotatFelt("Notater til saken …", tekst: $notater, minLinjer: 3)
                        .onChange(of: notater) { _, ny in lagreNotat(ny, sak) }
                } header: {
                    // Liten deleknapp til høyre: deler denne ene saken (12.12.2026)
                    HStack {
                        Text("Mine notater")
                        Spacer()
                        DelSakKnapp(sak: sak, notat: notater)
                    }
                }

                Section("Dokumenter til saken") {
                    ForEach(vedlegg) { DokumentRad(dok: $0) }
                    if vedlegg.isEmpty && !andreDok.isEmpty {
                        Text("Ingen egne dokumenter i dette møtet ennå.").foregroundStyle(.secondary)
                    }
                    // Korte knapper på én rad, så de ikke spiser høyde over innholdet (Tor 12.12.2026)
                    HStack(spacing: 20) {
                        Button("Legg til", systemImage: "paperclip") { velgFil = true }
                            .accessibilityLabel("Legg til vedlegg eller egen info")
                        #if os(iOS)
                        if DokumentSkanner.kanSkanne {
                            Button("Skann papir", systemImage: "doc.viewfinder") { skann = true }
                        }
                        #endif
                    }
                    .buttonStyle(.borderless)
                }

                // Nytt i saken: hver linje sier hva det er og hvem, og folder seg ut med sammendrag og original (Tor 10.12.2026)
                if !sak.endringer.isEmpty && sak.status != "aktiv" {
                    Section {
                        ForEach(Array(sak.endringer.enumerated()), id: \.offset) { _, e in
                            EndringRad(endring: e, dok: store.dokument(e.dokument_id))
                        }
                    } header: { Text("Nytt siden sist") }
                }

                if let s = sak.sammendrag {
                    Section("Kort fortalt") { OppdeltTekst(tekst: s) }
                }

                // Forslagene: hvem mener hva, gruppert på tema, med farge for innstillingen (Tor 10.12.2026, skisse A+B)
                if let ov = sak.oversikt, !ov.isEmpty {
                    let original = store.originalForForslag(sak)
                    Section {
                        ForslagTelling(oversikt: ov)
                    } header: { Text("Forslagene") }
                    ForEach(ov) { tema in
                        Section(tema.tema) {
                            ForEach(tema.forslag) { ForslagRad(forslag: $0, original: original) }
                        }
                    }
                }

                // Saken har vært eller skal opp i flere møter (utsatt / sendt videre) (Tor 3.12.2026)
                if !gang.isEmpty {
                    Section {
                        ForEach(gang) { g in
                            if g.sak_id == sakId {
                                GangRad(steg: g, denne: true)
                            } else {
                                NavigationLink { SakView(sakId: g.sak_id) } label: { GangRad(steg: g, denne: false) }
                            }
                        }
                    } header: { Text("Sakens gang") }
                }
                if let f = sak.forslag {
                    Section("Forslag til vedtak") { OppdeltTekst(tekst: f) }
                }
                if let v = sak.vedtak {
                    Section {
                        Label { Text(v).bold().textSelection(.enabled) } icon: {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                    } header: { Text("Vedtak") }
                }
                if let u = sak.utfall, !u.isEmpty {
                    Section("Fra referatet") { Text(u).textSelection(.enabled) }
                }

                // Opptak og referat fra saken (2.12.2026)
                let opptak = OpptakStore.shared.opptak(forSak: sak)
                Section("Opptak og referat") {
                    // Kort referat av saken med tidspunkt (Tor 9.12.2026, skisse B): trykk på tidspunktet åpner transkripsjonen der
                    if let r = sak.referat, let o = opptak.first(where: { r.opptak_id == nil || $0.id == r.opptak_id }) {
                        SakReferatPunkter(referat: r) { t in tilTid = OpptakLenke(moteId: sak.mote_id, opptakId: o.id, sakId: sak.id, tid: t) }
                    }
                    ForEach(opptak) { o in
                        NavigationLink { OpptakView(moteId: sak.mote_id, opptakId: o.id, sakId: sak.id) } label: { OpptakRad(opptak: o) }
                    }
                    #if os(iOS)
                    if opptak.isEmpty {
                        NavigationLink { OpptakView(moteId: sak.mote_id, sakId: sak.id) } label: {
                            Label("Ta opp denne saken", systemImage: "waveform")
                        }
                    }
                    #endif
                }

                if !sak.tekst_md.isEmpty {
                    Section("Saksframstilling") {
                        let lang = sak.tekst_md.count > 1800
                        MarkdownTekst(tekst: lang && !visHele ? String(sak.tekst_md.prefix(1800)) + " …" : sak.tekst_md)
                        if lang {
                            Button(visHele ? "Vis mindre" : "Les hele saken") { withAnimation { visHele.toggle() } }
                        }
                    }
                }

                // Dokumentene fra de andre møtene saken har vært oppe i
                ForEach(gang.filter { $0.sak_id != sakId }) { g in
                    let dk = (store.dokumenter[g.mote_id] ?? []).filter { $0.sak_id == g.sak_id }
                    if !dk.isEmpty {
                        Section {
                            ForEach(dk) { DokumentRad(dok: $0) }
                        } header: { Text("Fra \(g.mote_tittel)") }
                    }
                }
            } else if !store.lasterMote.isEmpty {
                // Saken hentes (åpnet fra Søk eller Ta stilling) – ikke «Fant ikke saken» mens det lastes (funksjonsgjennomgang 12.12.2026)
                HStack { ProgressView(); Text("Henter saken").foregroundStyle(.secondary) }
            } else {
                ContentUnavailableView("Fant ikke saken", systemImage: "questionmark.folder")
            }
        }
        .navigationTitle(sak.map { $0.nr.map { "Sak \($0)" } ?? "Sak" } ?? "Sak")
        .innebygdTittel()
        .scrollDismissesKeyboard(.interactively)
        .folgServer(sak?.mine_notater ?? "", tekst: $notater)
        .task {
            if sak == nil, let m = store.saker.first(where: { $0.value.contains { $0.id == sakId } })?.key { await store.lastMote(m) }
            notater = sak?.mine_notater ?? ""
            if let s = sak, !s.lest { store.oppdaterSak(s, ["lest": true]) }
            gang = await store.sakensGang(sakId)
        }
        .toolbar {
            #if os(iOS)
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Ferdig") { skriver = false }.bold()
            }
            #endif
            ToolbarItemGroup(placement: .nede) {
                if let s = sak, OpptakStore.shared.erAktivt(forMote: s.mote_id) {
                    Button("Vi er her", systemImage: "mappin.and.ellipse") { OpptakStore.shared.viErHer(s); viErHerTrykket += 1 }
                }
                Button("Spør om saken", systemImage: "sparkles") { ki = KIStart(sporsmal: nil) }
            }
        }
        .sensoryFeedback(.success, trigger: viErHerTrykket)
        .navigationDestination(item: $tilTid) { l in OpptakView(moteId: l.moteId, opptakId: l.opptakId, sakId: l.sakId, tid: l.tid) }
        .sheet(item: $ki) { k in
            KIArk(moteId: sak?.mote_id, sakId: sakId, tittel: sak?.tittel ?? "Spør om saken", forslag: [
                "Forklar saken kort og enkelt",
                "Hva har vi vedtatt tidligere i lignende saker?",
                "Hva er nytt i saken siden forrige utsending?",
                "Hvilke spørsmål bør jeg stille i møtet?",
            ], startSporsmal: k.sporsmal).environment(store)
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $skann) {
            DokumentSkanner { skanning in
                skann = false
                guard let skanning, let s = sak else { return }
                Task {
                    if let r = await skanning.lagPDFogTekst() {
                        do { try await store.lastOpp(fil: r.fil, moteId: s.mote_id, sakId: s.id, rolle: "eget", tekst: r.tekst) } catch { opplastingFeilet = true }
                    }
                    await store.lastMote(s.mote_id)
                    await store.ventPaaTolking(s.mote_id)
                }
            }
            .ignoresSafeArea()
        }
        #endif
        // Ekte feilmelding (unntaket for popups, Tor 9.12.2026) – før forsvant opplastingen uten et ord (feiljakt gj-b30-02)
        .alert("Fikk ikke lastet opp dokumentet", isPresented: $opplastingFeilet) {
            Button("Lukk", role: .cancel) {}
        } message: { Text("Sjekk nettet og legg det til på nytt.") }
        .fileImporter(isPresented: $velgFil, allowedContentTypes: [.pdf, .plainText, .data], allowsMultipleSelection: true) { res in
            guard case .success(let filer) = res, let s = sak else { return }
            Task {
                for f in filer {
                    do { try await store.lastOpp(fil: f, moteId: s.mote_id, sakId: s.id, rolle: "eget") } catch { opplastingFeilet = true }
                }
                await store.lastMote(s.mote_id)
                await store.ventPaaTolking(s.mote_id)
            }
        }
    }

    private func lagreNotat(_ tekst: String, _ sak: Sak) {
        let id = sakId
        store.lagreSnart("sak-\(id)") { [store] in
            guard tekst != store.sak(id)?.mine_notater else { return }
            store.oppdaterSak(sak, ["mine_notater": tekst])
        }
    }
}

/// Startspørsmålet til «Spør om saken» (nil = bare forslagene)
struct KIStart: Identifiable {
    let id = UUID()
    let sporsmal: String?
}

/// Standpunktet som korte knapper rett på saken (samme valg som på Mac): trykk for å velge, trykk en gang til for å fjerne.
struct StandpunktValg: View {
    @Environment(Store.self) private var store
    let sak: Sak
    private var valgt: Standpunkt? { sak.mitt_standpunkt.flatMap(Standpunkt.init(rawValue:)) }

    var body: some View {
        // Alle fem på én rad når det er plass, ellers bryter de over to rader – teksten kuttes aldri
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                ForEach(Standpunkt.allCases) { s in knapp(s) }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(Array(Standpunkt.allCases.prefix(3))) { s in knapp(s) }
                }
                HStack(spacing: 8) {
                    ForEach(Array(Standpunkt.allCases.dropFirst(3))) { s in knapp(s) }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: sak.mitt_standpunkt)
    }

    @ViewBuilder private func knapp(_ s: Standpunkt) -> some View {
        if valgt == s {
            Button { store.settStandpunkt(sak, nil) } label: { Text(s.kort).fixedSize() }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel(s.navn)
                .accessibilityValue("Valgt")
                .accessibilityHint("Trykk for å fjerne standpunktet")
        } else {
            Button { store.settStandpunkt(sak, s) } label: { Text(s.kort).fixedSize() }
                .buttonStyle(.bordered)
                .accessibilityLabel(s.navn)
        }
    }
}

/// Ett møte i saksgangen: dato og møte, og hva som skjedde der
struct GangRad: View {
    let steg: Gangsteg
    let denne: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: denne ? "smallcircle.filled.circle.fill" : (steg.vedtak != nil ? "checkmark.circle.fill" : "arrow.turn.down.right"))
                .foregroundStyle(denne ? AnyShapeStyle(.tint) : (steg.vedtak != nil ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary)))
                .frame(width: 28, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(steg.mote_tittel).font(.body.weight(denne ? .semibold : .regular))
                    if denne { Text("Denne").font(.caption2.bold()).foregroundStyle(.tint) }
                }
                Text([steg.dato, steg.nr.map { "Sak \($0)" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
                if let t = steg.vedtak ?? steg.utfall, !t.isEmpty {
                    Text(t).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
