import SwiftUI

/// Til gjennomgang: transaksjoner som mangler kategori, og Claudes forslag gruppert etter undergruppe,
/// så hele grupper kan godtas med ett trykk.
struct InnboksView: View {
    @Lager var store: Store
    @State var transaksjoner: [Transaksjon] = []
    @State var valgt: Transaksjon?
    /// En oppdelt transaksjon åpnes i skjemaet, der delene får kategori (kortet setter bare én på hele)
    @State private var redigerer: Transaksjon?
    private func apne(_ t: Transaksjon) { if (t.deler ?? []).isEmpty { valgt = t } else { redigerer = t } }
    @State var lastet = false
    @State var godkjent = 0
    /// Gruppene står der de sto første gang, så lista ikke hopper når antallet endres (Tor 24.12.2026)
    @State var rekkefolge: [String] = []
    @State private var venter: [Transaksjon] = []

    struct ForslagsGruppe: Identifiable, Hashable {
        let kategori: String
        let detalj: String
        let transaksjoner: [Transaksjon]
        var id: String { kategori + "|" + detalj }
        var sum: Double { transaksjoner.reduce(0) { $0 + $1.belop } }
        var tittel: String { detalj == kategori ? kategori : "\(kategori) · \(detalj)" }
    }

    /// Godtatte forslag skjules med en gang (angre-boblen kan hente dem tilbake)
    private var synlige: [Transaksjon] { transaksjoner.filter { !store.godtatt.contains($0.id) && !store.slettet.contains($0.id) } }
    /// Regnes én gang per tegning i body (før flere ganger, gk-budsjett-37)
    private func grupper(_ synlige: [Transaksjon]) -> [ForslagsGruppe] {
        let forslag = synlige.filter { !$0.trengerKategori }
        let ordbok = Dictionary(grouping: forslag) { t in
            t.overforing_konto_id != nil ? "Overføringer|Mellom egne kontoer" : "\(t.kategori ?? "")|\(t.detalj ?? t.kategori ?? "")"
        }
        return ordbok.map { (nokkel, liste) in
            let deler = nokkel.split(separator: "|", maxSplits: 1).map(String.init)
            return ForslagsGruppe(kategori: deler.first ?? "", detalj: deler.count > 1 ? deler[1] : "", transaksjoner: liste.sorted { $0.dato > $1.dato })
        }
        .sorted { a, b in
            let pa = rekkefolge.firstIndex(of: a.id) ?? Int.max, pb = rekkefolge.firstIndex(of: b.id) ?? Int.max
            return pa != pb ? pa < pb : a.transaksjoner.count > b.transaksjoner.count
        }
    }

    var body: some View {
        let synlige = self.synlige
        let mangler = synlige.filter { $0.trengerKategori }
        let grupper = self.grupper(synlige)
        List {
            if lastet && synlige.isEmpty {
                ContentUnavailableView("Alt er gjennomgått", systemImage: "checkmark.circle",
                                       description: Text("Nye transaksjoner fra banken dukker opp her med et forslag til kategori."))
            }
            // Kortfakturaen leses inn her (Tor 2.1.2027); vises bare når tallene ligger på PC-en
            if PCBudsjett.shared.iBruk {
                Section { PCFakturaKnapp() }
            }
            if !mangler.isEmpty {
                Section("Trenger kategori") {
                    ForEach(mangler) { t in rad(t) }
                }
            }
            if !grupper.isEmpty {
                Section {
                    // Kort, ikke grå tekstvegg (gk-budsjett-31)
                    Text("**Sveip** for å godta · **trykk** for å endre").font(.footnote)
                }
            }
            ForEach(grupper) { g in
                Section {
                    DisclosureGroup {
                        ForEach(g.transaksjoner) { t in rad(t) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(g.tittel).foregroundStyle(.primary)
                                Text("\(g.transaksjoner.count) stk · \(Fmt.belop(g.sum))")
                                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            }
                            Spacer()
                            // Godtas med en gang, med angre-boble nederst (designgjennomgangen 20.12.2026)
                            Button("Godta alle") {
                                store.godtaMedAngre(g.transaksjoner.map(\.id),
                                                    tekst: g.transaksjoner.count == 1 ? "1 forslag godtatt" : "\(g.transaksjoner.count) forslag godtatt")
                                godkjent += 1
                            }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                    }
                }
            }
            if !venter.isEmpty {
                Section("Venter på faktura") {
                    ForEach(venter) { t in
                        NavigationLink { VenterPaFakturaView(t: t) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                NavnOgBelop {
                                    Text(t.kontoVenterNavn)
                                } belop: {
                                    Text(Fmt.belop(t.belop)).monospacedDigit()
                                }
                                Label {
                                    Text("Ført inn på antatte kategorier").foregroundStyle(.secondary)
                                } icon: {
                                    Image(systemName: "clock").foregroundStyle(.orange)
                                }
                                .font(.caption)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Til gjennomgang")
        .task { await last() }
        .refreshable { Task { await store.synk(); await last() } }
        // Lista hentes ikke på nytt for hvert kort (feiljakt 2026-12-22-yt-budsjett-3): et valg oppdaterer radene her,
        // og andre lagringer (overføring, ny kategori, hele transaksjonen) sier fra med transaksjonerEndret
        .onChange(of: store.transaksjonerEndret) { Task { await last() } }
        .sheet(item: $valgt) { t in
            ForslagKort(t: t, vedValg: { id, motpart in velg(t, id, motpart) })
                .feilBannerIArk()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $redigerer, onDismiss: { Task { await store.last() } }) { t in
            TransaksjonEditor(eksisterende: t, kontoId: t.konto_id).feilBannerIArk()
        }
        .sensoryFeedback(.success, trigger: godkjent)
        // Neste gang siden åpnes, sorteres gruppene på nytt
        .onDisappear { rekkefolge = [] }
    }

    @ViewBuilder private func rad(_ t: Transaksjon) -> some View {
        Button { apne(t) } label: { TransaksjonRad(t: t, visKonto: true) }
            .buttonStyle(.plain)
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                if !t.trengerKategori {
                    // Raden glir bort med en gang og gir angre-boble (gk-budsjett-27, -32)
                    Button { store.godtaMedAngre([t.id], tekst: "Forslaget er godtatt"); godkjent += 1 } label: {
                        Label("Godta", systemImage: "checkmark")
                    }.tint(.green)
                }
            }
            .swipeActions(edge: .trailing) {
                Button { apne(t) } label: { Label("Endre", systemImage: "square.and.pencil") }.tint(.blue)
            }
    }

    /// Raden er ferdig med en gang, og de andre hos samme sted får kategorien når valget huskes – det samme som
    /// serveren gjør i «sett_kategori». Feiler lagringen, hentes lista på nytt.
    private func velg(_ t: Transaksjon, _ id: String, _ motpart: String?) {
        withAnimation(Bevegelse.snappy) {
            transaksjoner.removeAll { $0.id == t.id }
            if let motpart {
                let navn = store.kategorier.first { $0.id == id }?.navn
                for i in transaksjoner.indices where transaksjoner[i].motpart == motpart && transaksjoner[i].kategori_id == nil
                    && transaksjoner[i].overforing_konto_id == nil && !transaksjoner[i].godkjent {
                    transaksjoner[i].kategori_id = id
                    transaksjoner[i].kategori = navn
                }
            }
        }
        Task {
            guard await store.settKategori([t.id], id, husk: motpart) else { await last(); return }
            if store.ko.isEmpty { await store.last() }
        }
    }

    private func last() async {
        var alle: [Transaksjon] = []
        var offset = 0
        while true {
            // Feilet hentingen, beholdes forrige liste (en feil skal ikke se ut som «Alt er gjennomgått»).
            guard let side = await store.transaksjoner(["ikke_godkjent": true, "limit": 1000, "offset": offset]) else { return }
            alle += side
            if side.count < 1000 || offset > 8000 { break }
            offset += 1000
        }
        // Også godkjente uten kategori (som Mac og widgeten teller)
        guard let uten = await store.transaksjoner(["ukategorisert": true, "limit": 500]) else { return }
        let ider = Set(alle.map(\.id))
        transaksjoner = alle + uten.filter { !ider.contains($0.id) }
        if let v = await store.transaksjoner(["venter_faktura": true, "limit": 50]) { venter = v }
        rekkefolge += grupper(synlige).map(\.id).filter { !rekkefolge.contains($0) }
        lastet = true
    }
}

extension Transaksjon {
    /// Kredittkortet til Elisabeth er det eneste som føres slik; banken kaller det Avida
    var kontoVenterNavn: String { tittel.localizedCaseInsensitiveContains("avida") ? "Kredittkort Elisabeth" : tittel }
}

/// Den antatte fordelingen til en faktura som ikke er gjennomgått ennå.
struct VenterPaFakturaView: View {
    @Lager var store: Store
    let t: Transaksjon

    var body: some View {
        List {
            Section {
                ForEach((t.deler ?? []).sorted { abs($0.belop) > abs($1.belop) }, id: \.id) { d in
                    NavnOgBelop {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.kategorier.first { $0.id == d.kategori_id }?.navn ?? "Uten kategori")
                            Text("\(Int((abs(d.belop) / max(abs(t.belop), 0.01) * 100).rounded())) %")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    } belop: {
                        Text(Fmt.belop(d.belop, presis: true)).monospacedDigit()
                    }
                }
            } header: {
                Text("\(t.tittel) · \(Fmt.kortDato(t.dato)) · \(Fmt.belop(t.belop, presis: true))").textCase(nil)
            } footer: {
                Text("Antatt ut fra tidligere fakturaer.\n**Les inn PDF-en under Til gjennomgang.**")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Venter på faktura")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Ett forslag: godta, velg et alternativ, skill ut som ny kategori eller skriv inn en egen.
struct ForslagKort: View {
    @Lager var store: Store
    @Environment(\.dismiss) var dismiss
    let t: Transaksjon
    /// Kategorien som er valgt, og mottakeren når valget skal huskes. Innboksen lagrer og oppdaterer lista.
    let vedValg: (_ kategori: String, _ motpart: String?) -> Void
    /// Av fra start, som på Mac og i «Bruk alltid for» (Tor 22.12.2026)
    @State var husk = false
    @State var visVelger = false
    @State var valg: KategoriValg = .ingen
    @State var visSkrivSelv = false
    @State var nyttNavn = ""
    @State var nyGruppe = ""
    @State var visRediger = false
    @State var ferdig = 0

    private var alternativer: [Forslag.Alternativ] { t.forslag?.alternativer ?? [] }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t.tittel).font(.headline)
                        HStack {
                            Text(Fmt.belop(t.belop, presis: true)).monospacedDigit()
                                .foregroundStyle(t.belop > 0 ? Color.green : Color.primary)
                            Spacer()
                            Text("\(Fmt.kortDato(t.dato)) · \(t.konto ?? "")").foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                        if let tekst = t.tekst, tekst != t.motpart {
                            Text(tekst).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if let kat = t.kategori, !t.trengerKategori {
                    Section {
                        Button { Task { await velg(t.kategori_id) } } label: {
                            HStack {
                                Label {
                                    VStack(alignment: .leading) {
                                        Text("Godta: \(kat)").fontWeight(.semibold)
                                        if let d = t.detalj, d != kat { Text(d).font(.caption).foregroundStyle(.secondary) }
                                    }
                                } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                                Spacer()
                            }
                        }
                    } header: { Text(t.forslag?.kilde == "lokal" ? "Forslag fra Lokal KI" : "Claudes forslag") }
                }

                Section {
                    ForEach(alternativer) { a in
                        Button { Task { await velg(a.id) } } label: { Label(a.navn, systemImage: "arrow.turn.down.right") }
                    }
                    if let ny = t.forslag?.ny_kategori, !ny.isEmpty, store.kategorier.first(where: { $0.navn == ny && !$0.skjult }) == nil {
                        Button {
                            Task { await skillUt(ny) }
                        } label: {
                            Label {
                                VStack(alignment: .leading) {
                                    Text("Ny kategori: \(ny)")
                                    Text("Flytter alle «\(ny)» fra Diverse dit").font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: { Image(systemName: "plus.square.on.square") }
                        }
                    }
                    Button { visVelger = true } label: { Label("Velg en annen kategori", systemImage: "list.bullet") }
                    Button { nyttNavn = t.detalj ?? ""; visSkrivSelv = true } label: { Label("Skriv selv", systemImage: "pencil") }
                } header: { Text("Eller") }

                Section {
                    if !t.tittel.isEmpty {
                        Toggle("Husk valget for «\(t.tittel)»", isOn: $husk)
                    }
                    Button("Åpne hele transaksjonen") { visRediger = true }
                } footer: {
                    Text("Når valget huskes, får nye kjøp hos samme sted samme kategori automatisk.")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Velg kategori")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk") { dismiss() } } }
            .navigationDestination(isPresented: $visVelger) {
                KategoriVelger(valg: $valg, kontoId: t.konto_id)
            }
            .onChange(of: valg) { _, ny in
                switch ny {
                case .kategori(let id): Task { await velg(id) }
                case .overforing(let k): Task { await overforing(k) }
                case .ingen: break
                }
            }
            .alert("Ny kategori", isPresented: $visSkrivSelv) {
                TextField("Navn", text: $nyttNavn)
                Button("Avbryt", role: .cancel) {}
                Button("Lag i Variable kostnader") { Task { await lagNy(gruppe: "Variable kostnader") } }
                    .disabled(nyttNavn.count > maksKategorinavn)
                Button("Lag i Faste kostnader") { Task { await lagNy(gruppe: "Faste kostnader") } }
                    .disabled(nyttNavn.count > maksKategorinavn)
            } message: { Text("Transaksjonen flyttes dit. Høyst \(maksKategorinavn) tegn i navnet.") }
            .sheet(isPresented: $visRediger, onDismiss: { dismiss(); Task { await store.last() } }) {
                TransaksjonEditor(eksisterende: t, kontoId: t.konto_id).feilBannerIArk()
            }
            .sensoryFeedback(.success, trigger: ferdig)
        }
    }

    /// Lukker med en gang og lagrer i bakgrunnen (endringen går i køen ved dårlig nett).
    private func velg(_ id: String?) async {
        guard let id else { return }
        ferdig += 1
        dismiss()
        vedValg(id, husk && !t.tittel.isEmpty ? t.motpart : nil)
    }

    private func overforing(_ konto: String) async {
        var f: [String: Any] = ["id": t.id, "konto_id": t.konto_id, "dato": t.dato, "belop": t.belop,
                                "motpart": jsonVerdi(t.motpart), "tekst": jsonVerdi(t.tekst), "notat": jsonVerdi(t.notat),
                                "overforing_konto_id": konto]
        f["deler"] = [[String: Any]]()
        let s = store
        ferdig += 1
        dismiss()
        Task { if await s.lagre(f), s.ko.isEmpty { await s.last() } }
    }

    /// Lukker med en gang (før ventet arket på nettet og kunne trykkes to ganger, gk-budsjett-07 og -09)
    private func skillUt(_ navn: String) async {
        ferdig += 1
        store.sendNy("skill_ut", ["detalj": t.detalj ?? navn, "navn": navn])
        dismiss()
    }

    private func lagNy(gruppe: String) async {
        let navn = nyttNavn.trimmingCharacters(in: .whitespaces)
        guard !navn.isEmpty, let g = store.grupper.first(where: { $0.navn == gruppe }) else { return }
        do {
            let data = try await API.shared.kall("kategori_lagre", ["gruppe_id": g.id, "navn": navn, "sortering": 99])
            struct Svar: Decodable { var id: String }
            let id = try JSONDecoder().decode(Svar.self, from: data).id
            await store.last()
            await velg(id)
        } catch { store.vis(error) }
    }
}
