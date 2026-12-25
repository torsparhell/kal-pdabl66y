import SwiftUI

/// Salg: hvem foreningen har fakturert, for hva, hvordan og til hvilken pris – og ny faktura ut fra en gammel.
/// Søket leter også i fakturalinjene («lønnskurs», «Jernbanekonferansen»).
struct SalgView: View {
    @EnvironmentObject var store: Store
    @State private var sok = ""
    @State private var velgKunde = false
    @State private var sendFaktura: SendFakturaKilde?
    @ObservedObject private var usendte = UsendteFakturaer.delt
    @ObservedObject private var utkast = Fakturautkastene.delt
    @State private var aapentUtkast: FakturaMal?
    @State private var henterUtkast: Int?
    @State private var butikkSide: ButikkValg?
    @EnvironmentObject var sm: SuperforingModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var disk: GoogleDisk

    struct Kunde: Identifiable, Hashable {
        let id: String
        let navn: String
        let kundeId: Int?
        let fakturaer: [Faktura]
        var sum: Double { fakturaer.reduce(0) { $0 + ($1.belop ?? 0) } }
        var siste: Faktura? { fakturaer.first }
    }

    static func kunder(_ salg: [Faktura]) -> [Kunde] {
        Dictionary(grouping: salg) { $0.kunde_id.map { String($0) } ?? ($0.kunde ?? "?") }
            .map { k, f in Kunde(id: k, navn: f.first?.kunde ?? "Ukjent", kundeId: f.first?.kunde_id, fakturaer: f) }
            .sorted { ($0.siste?.utstedt ?? "") > ($1.siste?.utstedt ?? "") }
    }

    /// Fakturaer der kunde, tekst, referanser eller en linje matcher søket
    private var treff: [Faktura] {
        store.data.salg.filter { f in
            ([f.kunde, f.tekst, f.deres_ref, f.var_ref, f.ordre_ref, f.nr.map { String($0) }] + f.linjer.map(\.tekst))
                .compactMap { $0 }.contains { $0.localizedCaseInsensitiveContains(sok) }
        }
    }

    /// «Lue × 10» – antall bare når det er mer enn 1, uten desimaler når det er et helt tall
    static func innholdTekst(_ l: Fakturautkastene.Innhold) -> String {
        guard l.antall != 1 else { return l.tekst }
        let a = l.antall.rounded() == l.antall ? String(Int(l.antall)) : String(format: "%.1f", l.antall).replacingOccurrences(of: ".", with: ",")
        return "\(l.tekst) × \(a)"
    }

    var body: some View {
        NavigationStack {
            List {
                if sok.isEmpty {
                    // 1.24 (Tor 11.12.2026): kurs, viderefakturering og fakturautkast på samme side, i egne kort –
                    // ikke lenger en undermeny «Kurs og viderefakturering». Samme seksjoner som Kurs-siden.
                    KursSeksjoner(butikkSide: $butikkSide, visFerdige: false)
                    // Gruppene regnes én gang per tegning – ikke én gang til for hver gruppe i bunnteksten (21.12.2026)
                    let grupper = utkastGrupper
                    // 0.71 (Tor 10.12.2026): fakturautkastene i Fiken – trykk for å endre antall og pris.
                    // 0.92 (Tor 11.12.2026, skisse A): utkast laget fra viderefaktureringen (kurs) står bare i
                    // «Kurs og viderefakturering». Resten gruppert etter fakturateksten, én rad per kunde med kort navn.
                    ForEach(grupper, id: \.tekst) { g in
                        Section {
                            // Laget i Fiken, men ikke sendt: blir stående i gruppa si med Send-knapp (Tor 16.12.2026, skisse A –
                            // før forsvant de ned i en grå liste «Opprettet, ikke sendt» som var for lite synlig)
                            ForEach(g.sendes) { f in usendtRad(f) }
                            ForEach(g.rader) { u in
                                // Skisse 1 (Tor 12.12.2026, funn gj-15): «Slett utkastet» bak prikkene til høyre, ikke bare sveip.
                                // To knapper i samme rad: begge har egen stil, så hver tar sitt eget trykk.
                                HStack(spacing: 4) {
                                    Button { Task { await apne(u) } } label: {
                                        // Som kurskortene (Tor 14.12.2026, skisse godkjent): ikon, kunde og sum, blå «I utkast, ikke sendt»
                                        // og brikker med det som faktureres
                                        HStack(alignment: .top, spacing: 12) {
                                            Ikonboks(symbol: "doc.text.fill", farge: .accentColor)
                                            VStack(alignment: .leading, spacing: 3) {
                                                HStack(alignment: .firstTextBaseline) {
                                                    Text(Fakturautkastene.kortNavn(u.kunde)).font(.headline).foregroundStyle(Color(.label))
                                                        .fixedSize(horizontal: false, vertical: true)
                                                    Spacer(minLength: 8)
                                                    if henterUtkast == u.id { ProgressView() }
                                                    Text(kr(u.sum)).font(.headline).monospacedDigit().foregroundStyle(.tint).fixedSize()
                                                }
                                                Text("I utkast, ikke sendt")
                                                    .font(.footnote.weight(.medium)).foregroundStyle(.blue)
                                                if u.innhold.isEmpty {
                                                    Text("\(u.linjer) \(u.linjer == 1 ? "linje" : "linjer")")
                                                        .font(.footnote).foregroundStyle(Color(.secondaryLabel))
                                                } else {
                                                    MerkeFlyt(mellomrom: 4) {
                                                        ForEach(Array(u.innhold.enumerated()), id: \.offset) { _, l in
                                                            Text(Self.innholdTekst(l))
                                                                .font(.caption.weight(.medium)).foregroundStyle(.blue)
                                                                .padding(.horizontal, 7).padding(.vertical, 3)
                                                                .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                                                .fixedSize(horizontal: false, vertical: true)
                                                        }
                                                    }
                                                    .padding(.top, 3)
                                                }
                                            }
                                        }
                                        .padding(.vertical, 2)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    Menu {
                                        Button("Slett utkastet", systemImage: "trash", role: .destructive) { slett(u) }
                                    } label: {
                                        Image(systemName: "ellipsis")
                                            .frame(width: 44, height: 44)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("Flere valg")
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button("Slett utkastet", systemImage: "trash", role: .destructive) { slett(u) }
                                }
                            }
                        } header: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(g.tittel) · \(Self.antallTekst(laget: g.sendes.count, utkast: g.rader.count))")
                                    .font(.headline).foregroundStyle(Color(.label))
                                if !g.tekst.isEmpty && g.tekst != g.tittel {
                                    Text(g.tekst).font(.subheadline).foregroundStyle(Color(.secondaryLabel))
                                }
                            }
                            .textCase(nil)
                        } footer: {
                            if g.tekst == grupper.last?.tekst {
                                Text("Trykk for å endre antall og pris.")
                            }
                        }
                    }
                    // Historikken nederst, ikke midt mellom kursene og utkastene (Tor 14.12.2026)
                    FerdigeKursLenke()
                    // Tor 11.12.2026: «Ikke betalt» er fjernet herfra – ubetalte fakturaer følges opp i Oppfølging.
                    // Salg har bare fokus på å lage nye fakturaer.
                } else if treff.isEmpty {
                    // Søk uten treff: si det, i stedet for en tom seksjon «0 fakturaer»
                    ContentUnavailableView.search(text: sok).listRowBackground(Color.clear)
                } else {
                    Section(medTall(treff.count, "faktura", "fakturaer")) {
                        ForEach(treff) { f in NavigationLink(value: f) { FakturaRad(f: f, visKunde: true, sok: sok) } }
                    }
                }
            }
            .background(HuskRulling())  // samme sted i lista når appen kommer tilbake (Tor 13.12.2026, gjennomgang 21.12.2026)
            // Feil fra kurs-hentingen som banner øverst, ikke rød rad i lista (gjennomgang 21.12.2026)
            .feilBanner($kursModell.feil, sted: "salg") { Task { await kursModell.last(web: web, disk: disk, data: store.data) } }
            .navigationTitle("Salg")
            .toolbar { InnstillingerKnapp() }   // forslag 20.12.2026: tannhjul på alle fanene
            .navigationDestination(for: Kunde.self) { KundeView(kunde: $0) }
            .navigationDestination(for: Faktura.self) { FakturaSide(f: $0) }
            .navigationDestination(for: Utestaende.self) { FakturaOppfolgingView(u: $0) }
            .navigationDestination(for: Banklinje.self) { BanklinjeView(linje: $0) }
            .navigationDestination(isPresented: $velgKunde) { NyFakturaView() }
            .searchable(text: $sok, prompt: "Kunde, tekst eller fakturalinje")
            .oppdaterbar {
                // Utkastene og de usendte fakturaene bygger ikke på resten: hentes samtidig (yt-regnskap-25)
                async let utkastene: Void = utkast.last()
                async let ikkeSendt: Void = usendte.last()
                await store.oppdaterNa()
                await kursModell.last(web: web, disk: disk, data: store.data)
                await utkastene; await ikkeSendt
            }
            .navigationDestination(item: $butikkSide) { b in
                KvitteringButikkView(navn: b.navn)
                    .environmentObject(kursModell).environmentObject(sm).environmentObject(web).environmentObject(store).environmentObject(disk)
            }
            .onChange(of: store.sistHentet) { if !kursModell.laster { Task { await kursModell.finnBilag(data: store.data) } } }
            .environmentObject(kursModell)
            .toolbar {
                ToolbarItem(placement: .soyleBunn) {
                    Button("Ny faktura", systemImage: "plus") { velgKunde = true }
                        .buttonStyle(.borderedProminent)
                }
            }
            .sheet(item: $sendFaktura) { k in
                SendFakturaView(kilde: k) { Task { await usendte.last(); await store.oppdaterFraFiken() } }.arkStorrelse()
            }
            .sheet(item: $aapentUtkast, onDismiss: { Task { await utkast.last(); await usendte.last() } }) { FakturaEditor(mal: $0).arkStorrelse() }
            .task { await utkast.last(); await usendte.last() }
        }
    }

    @ObservedObject private var kursModell = KursModell.delt

    struct UtkastGruppe { let tekst: String; let tittel: String; let rader: [Fakturautkastene.Rad]; var sendes: [UsendteFakturaer.Rad] = [] }

    /// «2 ikke sendt, 5 utkast» i gruppeoverskriften
    static func antallTekst(laget: Int, utkast: Int) -> String {
        [laget > 0 ? "\(laget) ikke sendt" : nil, utkast > 0 ? "\(utkast) utkast" : nil].compactMap { $0 }.joined(separator: ", ")
    }

    /// En faktura som er laget i Fiken, men ikke sendt: samme rad som utkastene, oransje linje og Send-knapp.
    /// Raden og knappen åpner den samme sendesiden (EHF eller e-post, mottaker).
    @ViewBuilder private func usendtRad(_ f: UsendteFakturaer.Rad) -> some View {
        Button { sendFaktura = SendFakturaKilde(hva: .faktura(id: f.id)) } label: {
            HStack(alignment: .top, spacing: 12) {
                Ikonboks(symbol: "doc.text.fill", farge: .orange)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(Fakturautkastene.kortNavn(f.kunde)).font(.headline).foregroundStyle(Color(.label))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text(kr(f.brutto)).font(.headline).monospacedDigit().foregroundStyle(.tint).fixedSize()
                    }
                    Text("Faktura \(f.nr.map(String.init) ?? "") · laget, ikke sendt")
                        .font(.footnote.weight(.medium)).foregroundStyle(.orange)
                    if !f.innhold.isEmpty {
                        MerkeFlyt(mellomrom: 4) {
                            ForEach(Array(f.innhold.enumerated()), id: \.offset) { _, l in
                                Text(Self.innholdTekst(l))
                                    .font(.caption.weight(.medium)).foregroundStyle(.blue)
                                    .padding(.horizontal, 7).padding(.vertical, 3)
                                    .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.top, 3)
                    }
                    Label("Send", systemImage: "paperplane.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color.accentColor, in: Capsule())
                        .padding(.top, 4)
                }
            }
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Utkast som ikke er laget fra viderefaktureringen, gruppert etter fakturateksten (uten tekst sist)
    private var utkastGrupper: [UtkastGruppe] {
        let fraVf = Set(kursModell.ventende.compactMap(\.utkastId))
        let vfUuid = Set(fraVf.compactMap { kursModell.utkast[$0]?.uuid })
        let rader = utkast.rader.filter { !fraVf.contains($0.id) && !vfUuid.contains($0.uuid) }
        let nokkel = { (t: String) in t.trimmingCharacters(in: .whitespacesAndNewlines) }
        let utkastPer = Dictionary(grouping: rader) { nokkel($0.tekst) }
        let sendesPer = Dictionary(grouping: usendte.rader) { nokkel($0.tekst) }
        let navn = { (k: String) in Fakturautkastene.kortNavn(k) }
        return Set(utkastPer.keys).union(sendesPer.keys)
            .map { t in
                UtkastGruppe(tekst: t, tittel: Fakturautkastene.gruppeTittel(t),
                             rader: (utkastPer[t] ?? []).sorted { navn($0.kunde).localizedCompare(navn($1.kunde)) == .orderedAscending },
                             sendes: (sendesPer[t] ?? []).sorted { navn($0.kunde).localizedCompare(navn($1.kunde)) == .orderedAscending })
            }
            .sorted { ($0.tekst.isEmpty ? 1 : 0, $0.tittel) < ($1.tekst.isEmpty ? 1 : 0, $1.tittel) }
    }

    private func apne(_ u: Fakturautkastene.Rad) async {
        guard henterUtkast == nil else { return }
        henterUtkast = u.id
        defer { henterUtkast = nil }
        do { aapentUtkast = try await utkast.hent(u) }
        catch { store.feil = "Fikk ikke åpnet utkastet: \(norskFeil(error))"; await utkast.last() }
    }

    /// Fjernes fra lista med en gang; slettingen i Fiken venter til angre-boblen er borte (kan ikke angres i Fiken).
    /// Slettingen henger på boblen (som i Innboks): den kjøres når boblen går ut eller erstattes, aldri etter Angre – og
    /// med en gang appen går i bakgrunnen (RegnskapApp), så den ikke forsvinner om appen lukkes i angrefristen
    /// (gjennomgang 21.12.2026, gk-regnskap-1-12). Før ventet en egen oppgave 6,5 s, og ble borte om appen ble lukket.
    private func slett(_ u: Fakturautkastene.Rad) {
        guard let i = utkast.rader.firstIndex(of: u) else { return }
        withAnimation(.spring) { _ = utkast.rader.remove(at: i) }
        let liste = utkast
        let s = store
        store.vis(.init(tekst: "Utkastet til \(u.kunde) slettet", handling: {
            await MainActor.run {
                if !liste.rader.contains(where: { $0.id == u.id }) {
                    withAnimation(.spring) { liste.rader.insert(u, at: min(i, liste.rader.count)) }
                }
            }
        }, utfor: {
            do { _ = try await API.faktura("utkast_slett", ["utkast_id": u.id, "uuid": u.uuid]) }
            catch {
                await MainActor.run { s.feil = "Fiken slettet ikke utkastet til \(u.kunde): \(norskFeil(error))" }
                await liste.last()
            }
        }))
    }
}

/// Ny faktura: velg hvem først. Tidligere kunder viser hva de pleier å få faktura for;
/// trykk åpner kunden med «Pleier å fakturere» og fakturaene («Lik denne»).
/// (Tor 7.12.2026: kundelista hørte ikke hjemme på Salg-forsiden – historikken trengs bare når du lager en faktura.)
struct NyFakturaView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var sm: SuperforingModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var disk: GoogleDisk
    private var forbundet: Kontakt? { store.kunder.first { $0.navn.localizedCaseInsensitiveContains("lokomotivførerforbund") } }
    @State private var sok = ""
    @State private var ny: FakturaMal?

    private var kunder: [SalgView.Kunde] {
        let alle = SalgView.kunder(store.data.salg)
        guard !sok.isEmpty else { return alle }
        return alle.filter { k in
            k.navn.localizedCaseInsensitiveContains(sok)
                || k.fakturaer.contains { f in f.linjer.contains { ($0.tekst ?? "").localizedCaseInsensitiveContains(sok) } }
        }
    }

    var body: some View {
        List {
            if sok.isEmpty {
                Section {
                    Button { ny = FakturaMal() } label: {
                        Label("Ny kunde eller tom faktura", systemImage: "square.and.pencil")
                    }
                }
            }
            if kunder.isEmpty && !sok.isEmpty {
                ContentUnavailableView.search(text: sok).listRowBackground(Color.clear)
            } else {
            Section {
                ForEach(kunder) { k in
                    // Tor 13.12.2026: trykk på NLF kastet ham tilbake til lista. Siden er åpnet med
                    // navigationDestination(isPresented:), og en verdi-lenke herfra la seg i stabelen under den og
                    // lukket den. Lenke med målet direkte (samme KundeView) holder siden oppe.
                    NavigationLink {
                        // Tor 13.12.2026: til forbundet faktureres kurs – velg kurset først, i den samme kurslista
                        // (KursOversikt/KursSeksjoner/KursRad) som Superføring og Salg bruker, ikke en kopi
                        if let f = forbundet, k.kundeId == f.id {
                            KursOversikt(tomFakturaTil: f.id)
                                .environmentObject(store).environmentObject(sm).environmentObject(web).environmentObject(disk)
                        } else {
                            KundeView(kunde: k)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(k.navn)
                                Spacer()
                                Text(datoTekst(k.siste?.utstedt)).font(.footnote).foregroundStyle(.secondary)
                            }
                            Text(k.siste?.linjer.first?.tekst ?? k.siste?.tekst ?? "")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Tidligere kunder")
            } footer: {
                Text("Trykk på kunden for det de pleier å få faktura for, og lag en ny lik en gammel.")
            }
            }
        }
        .navigationTitle("Ny faktura")
        .tittelInline()
        .searchable(text: $sok, prompt: "Kunde eller hva fakturaen gjelder")
        .sheet(item: $ny) { FakturaEditor(mal: $0).arkStorrelse() }
    }
}

/// Én faktura: ubetalt åpner oppfølgingen (påminnelse, kanskje betalt, krediter), ellers fakta.
/// Samme side fra Salg-søket og fra kunden.
struct FakturaSide: View {
    let f: Faktura
    @EnvironmentObject var store: Store
    var body: some View {
        if f.oppgjort != true, let u = store.data.utestaende.first(where: { $0.invoice_id == f.id }) {
            FakturaOppfolgingView(u: u, faktura: f)
        } else {
            FakturaDetalj(f: f)
        }
    }
}

struct KundeView: View {
    let kunde: SalgView.Kunde
    @EnvironmentObject var store: Store
    @State private var ny: FakturaMal?

    var body: some View {
        List {
            // «Pleier å fakturere» er fjernet (Tor 13.12.2026: «den er jo ubrukelig» – grå tekst uten handling)
            Section("Fakturaer") {
                ForEach(kunde.fakturaer) { f in
                    NavigationLink { FakturaSide(f: f) } label: { FakturaRad(f: f, visKunde: false) }
                        .swipeActions(edge: .leading) {
                            Button { ny = FakturaMal(fra: f) } label: { Label("Lik denne", systemImage: "doc.on.doc") }
                                .tint(.accentColor)
                        }
                        .contextMenu {
                            Button { ny = FakturaMal(fra: f) } label: { Label("Ny faktura lik denne", systemImage: "doc.on.doc") }
                        }
                }
            }
        }
        .navigationTitle(kunde.navn)
        .tittelInline()
        .toolbar {
            ToolbarItem(placement: .soyleBunn) {
                Button("Ny faktura", systemImage: "plus") {
                    ny = kunde.siste.map { FakturaMal(fra: $0) } ?? FakturaMal(kundeId: kunde.kundeId)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .sheet(item: $ny) { FakturaEditor(mal: $0).arkStorrelse() }
    }
}

struct FakturaDetalj: View {
    let f: Faktura
    @State private var ny: FakturaMal?

    var body: some View {
        List {
            Section {
                LabeledContent("Kunde", value: f.kunde ?? "")
                LabeledContent("Fakturadato", value: datoTekst(f.utstedt))
                LabeledContent("Forfall", value: datoTekst(f.forfall))
                LabeledContent("Beløp", value: kr(f.belop))
                LabeledContent("Status", value: f.oppgjort == true ? "Betalt" : "Ikke betalt")
                if let s = f.sendt_via { LabeledContent("Sendt som", value: s == "email" ? "E-post" : s.uppercased()) }
                if let r = f.deres_ref { LabeledContent("Deres ref.", value: r) }
                if let r = f.var_ref { LabeledContent("Vår ref.", value: r) }
                if let r = f.ordre_ref { LabeledContent("Ordrereferanse", value: r) }
            }
            if let t = f.tekst, !t.isEmpty { Section("Fakturatekst") { Text(t) } }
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
        .navigationTitle("Faktura \(f.nr.map { String($0) } ?? "")")
        .tittelInline()
        .toolbar {
            ToolbarItem(placement: .soyleBunn) {
                Button("Ny lik denne", systemImage: "doc.on.doc") { ny = FakturaMal(fra: f) }
                    .buttonStyle(.borderedProminent)
            }
        }
        .sheet(item: $ny) { FakturaEditor(mal: $0).arkStorrelse() }
    }
}

struct FakturaRad: View {
    let f: Faktura
    var visKunde: Bool
    var sok: String = ""

    private var linjetreff: String? {
        guard !sok.isEmpty else { return nil }
        return f.linjer.compactMap(\.tekst).first { $0.localizedCaseInsensitiveContains(sok) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(visKunde ? (f.kunde ?? "") : "Nr. \(f.nr.map { String($0) } ?? "")")
                Spacer()
                Text(kr(f.belop)).monospacedDigit()
            }
            HStack {
                Text(linjetreff ?? f.linjer.first?.tekst ?? f.tekst ?? "")
                Spacer()
                if f.oppgjort != true {
                    Text("Ikke betalt").foregroundStyle(.orange)
                } else {
                    Text(datoTekst(f.utstedt))
                }
            }
            .font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

func tallTekst(_ v: Double?) -> String {
    guard let v else { return "1" }
    return v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v).replacingOccurrences(of: ".", with: ",")
}
