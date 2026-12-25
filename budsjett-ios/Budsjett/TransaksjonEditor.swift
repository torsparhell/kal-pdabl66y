import Felles
import SwiftUI

struct TransaksjonEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let eksisterende: Transaksjon?
    let kontoId: String

    @State var konto = ""
    @State var dato = Date()
    @State var ut = true
    @State var belopTekst = ""
    @State var motpart = ""
    @State var notat = ""
    @State var valg: KategoriValg = .ingen
    /// Av fra start på iPhone og Mac (Tor 22.12.2026): en fast regel lages bare når han slår den på. Uten regel foreslås kategorien fra sist.
    @State var husk = false
    @State var splitt = false
    @State var deler: [Del] = []
    @State var lagrer = false
    /// Slik feltene så ut sist de ble lagret; autolagringen sender bare når noe er endret.
    @State var lagret: String?
    @State var slettes = false
    /// Telles opp når «Ferdig» trykkes mens beløpet eller delene ikke går opp (gir et lite dunk; arket blir stående)
    @State var ferdigAvvist = 0
    @State private var fylt = false

    private var fraBank: Bool { eksisterende?.kilde == "bank" }
    private var belop: Double? { tolkBelop(belopTekst).map { ut ? -abs($0) : abs($0) } }
    private var delSum: Double { deler.reduce(0) { $0 + $1.belop } }
    /// En del uten kategori ville ikke telt i noen kategori
    private var delMangler: Bool { splitt && deler.contains(where: \.manglerKategori) }
    private var gyldig: Bool { belop != nil && !(splitt && abs(delSum - (belop ?? 0)) > 0.005) && !delMangler }
    private var tilstand: String {
        "\(konto)|\(Fmt.iso(dato))|\(ut)|\(belopTekst)|\(motpart)|\(notat)|\(valg)|\(splitt)|\(husk)|"
            + deler.map { "\($0.kategori_id ?? "-"):\(String(format: "%.2f", $0.belop)):\($0.notat ?? "")" }.joined(separator: ",")
    }
    private var endret: Bool { lagret != nil && lagret != tilstand }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Retning", selection: $ut) {
                        Text("Utgift").tag(true)
                        Text("Inntekt").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .disabled(fraBank)
                    TextField("Beløp", text: $belopTekst)
                        .keyboardType(.decimalPad)
                        .font(.title2.monospacedDigit())
                        .disabled(fraBank)
                    TextField("Betalt til / fra", text: $motpart, axis: .vertical).utenLinjeskift($motpart)
                } footer: {
                    // Sier fra ved feltet i stedet for å lukke og kaste endringene (feiljakt 2026-12-22-fe-budsjett-3)
                    if eksisterende != nil, endret, belop == nil {
                        Text("Skriv et beløp, så lagres endringene.").foregroundStyle(.orange)
                    }
                }
                Section {
                    if !splitt {
                        NavigationLink {
                            KategoriVelger(valg: $valg, kontoId: konto)
                        } label: {
                            LabeledContent("Kategori") {
                                Text(valg.tekst(store)).foregroundStyle(valg == .ingen ? Color.orange : Color.secondary)
                            }
                        }
                        if case .kategori = valg, !motpart.isEmpty, eksisterende != nil {
                            Toggle("Bruk alltid for «\(motpart)»", isOn: $husk)
                        }
                    }
                    Toggle("Del opp på flere kategorier", isOn: $splitt.animation())
                        .onChange(of: splitt) { _, p in
                            if p && deler.isEmpty, let b = belop {
                                var forste = Del(delId: nil, kategori_id: nil, belop: b, notat: nil)
                                if case .kategori(let id) = valg { forste.kategori_id = id }
                                deler = [forste, Del(delId: nil, kategori_id: nil, belop: 0, notat: nil)]
                            }
                        }
                }
                if splitt {
                    Section {
                        ForEach($deler) { $d in
                            DelRad(del: $d, ut: ut)
                        }
                        .onDelete { deler.remove(atOffsets: $0) }
                        Button { deler.append(Del(delId: nil, kategori_id: nil, belop: 0, notat: nil)) } label: {
                            Label("Legg til del", systemImage: "plus")
                        }
                    } header: { Text("Deler") } footer: {
                        if let b = belop, abs(delSum - b) > 0.005 {
                            Text("Delene må bli \(Fmt.belop(b, presis: true)). Det mangler \(Fmt.belop(b - delSum, presis: true)).").foregroundStyle(.orange)
                        } else if delMangler {
                            Text("Velg kategori på alle delene, så kan de lagres.").foregroundStyle(.orange)
                        }
                    }
                }
                Section {
                    Picker("Konto", selection: $konto) {
                        ForEach(store.oversikt?.kontoer ?? []) { k in Text(k.navn).tag(k.id) }
                    }
                    .disabled(fraBank)
                    DatePicker("Dato", selection: $dato, displayedComponents: .date)
                        .disabled(fraBank)
                    TextField("Notat", text: $notat, axis: .vertical)
                }
                if let t = eksisterende, let tekst = t.tekst, !tekst.isEmpty, tekst != t.motpart {
                    Section("Fra banken") { Text(tekst).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
                }
                if let t = eksisterende, t.kilde != "bank" {
                    Section {
                        // Slettes med en gang, med angre-boble nederst (designgjennomgangen 20.12.2026)
                        Button("Slett transaksjonen", role: .destructive) {
                            slettes = true
                            store.slettMedAngre([t.id])
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(eksisterende == nil ? "Ny transaksjon" : "Transaksjon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if eksisterende == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Lagre") { Task { await lagre() } }
                            .disabled(!gyldig || lagrer)
                    }
                } else {
                    // En transaksjon du har fra før, lagres av seg selv (autolagring, designgjennomgangen 20.12.2026)
                    ToolbarItem(placement: .confirmationAction) {
                        // Lukker med en gang; autolagringen i onDisappear sender endringen (før ventet arket opptil 20 s, gk-budsjett-07)
                        // Går ikke beløpet eller delene opp, ville endringene blitt kastet uten melding: da blir arket
                        // stående, og teksten ved feltet sier hva som mangler (feiljakt 2026-12-22-fe-budsjett-3)
                        Button("Ferdig") { if endret && !gyldig { ferdigAvvist += 1 } else { dismiss() } }
                    }
                }
            }
            .onAppear(perform: fyllUt)
            .sensoryFeedback(.success, trigger: lagrer) { gammel, ny in gammel && !ny }
            .sensoryFeedback(.error, trigger: ferdigAvvist)
        }
        // Lukkes arket mens beløpet eller delene ikke går opp, ville endringen gått tapt: da blir arket stående.
        // En ny med noe i feltene: et sveip ned mister ikke det han har skrevet, bare «Avbryt» forkaster.
        .interactiveDismissDisabled(eksisterende == nil ? !(belopTekst + motpart + notat).isEmpty : endret && !gyldig)
        // Når arket lukkes og når appen legges bort (felles/Autolagring, 21.12.2026 – samme som før)
        .lagreVedBortgang { autolagre() }
    }

    /// Autolagring for en transaksjon du har fra før: når arket lukkes eller appen legges bort.
    private func autolagre() {
        guard eksisterende != nil, !slettes, endret, gyldig else { return }
        lagret = tilstand
        // Store hentes her, mens arket fortsatt finnes; lagringen kan bli ferdig etter at det er lukket.
        let st = store
        Task { await lagre(lukk: false, st: st) }
    }

    private func fyllUt() {
        // Bare første gang: onAppear kommer også når Tor går tilbake fra kategorivelgeren, og da ble det han hadde
        // skrevet og valgt, satt tilbake (feiljakt 2026-12-22-ff-budsjett-2)
        guard !fylt else { return }
        fylt = true
        konto = kontoId
        guard let t = eksisterende else { return }
        dato = Fmt.dag(t.dato) ?? Date()
        ut = t.belop < 0
        belopTekst = String(format: "%.2f", abs(t.belop)).replacingOccurrences(of: ".", with: ",")
        motpart = t.motpart ?? ""
        notat = t.notat ?? ""
        if let o = t.overforing_konto_id { valg = .overforing(o) }
        else if let k = t.kategori_id { valg = .kategori(k) }
        if let d = t.deler, !d.isEmpty { splitt = true; deler = d }
        if lagret == nil { lagret = tilstand }
    }

    private func lagre(lukk: Bool = true, st: Store? = nil) async {
        let lager = st ?? self.store
        guard let b = belop else { return }
        lagrer = true
        defer { lagrer = false }
        var f: [String: Any] = [
            "konto_id": konto, "dato": Fmt.iso(dato), "belop": b,
            "motpart": jsonVerdi(motpart.isEmpty ? nil : motpart),
            "notat": jsonVerdi(notat.isEmpty ? nil : notat),
            "tekst": jsonVerdi(eksisterende?.tekst),
            "kategori_id": NSNull(), "overforing_konto_id": NSNull(),
        ]
        if let id = eksisterende?.id { f["id"] = id }
        if splitt {
            f["deler"] = deler.filter { abs($0.belop) > 0.004 }.map { d -> [String: Any] in
                ["kategori_id": jsonVerdi(d.kategori_id), "belop": d.belop, "notat": jsonVerdi(d.notat)]
            }
        } else {
            f["deler"] = [[String: Any]]()
            switch valg {
            case .kategori(let id): f["kategori_id"] = id
            case .overforing(let k): f["overforing_konto_id"] = k
            case .ingen: break
            }
        }
        // Uten nett legges endringen i køen (høyst 20 s venting); avviser serveren den, blir arket stående så ingenting går tapt.
        if await lager.lagre(f) {
            // «Husk valget» går i bakgrunnen, så arket lukkes uten å vente på et nytt nettkall.
            if case .kategori(let id) = valg, !splitt, husk, let t = eksisterende, !motpart.isEmpty {
                let s = lager, mp = motpart
                // De andre hos samme sted får kategorien på serveren: listene hentes igjen etterpå (kontroll 2026-12-22-ko-budsjett-5)
                Task { if await s.settKategori([t.id], id, husk: mp) { s.transaksjonerEndret += 1 } }
            }
            if lukk { dismiss() } else if lager.ko.isEmpty { await lager.last() }
        }
    }
}

enum KategoriValg: Hashable {
    case ingen
    case kategori(String)
    case overforing(String)

    @MainActor func tekst(_ store: Store) -> String {
        switch self {
        case .ingen: return "Velg"
        case .kategori(let id): return store.kategoriNavn(id) ?? "Ukjent"
        case .overforing(let k): return "Overføring: " + (store.oversikt?.kontoer.first { $0.id == k }?.navn ?? "konto")
        }
    }
}

struct DelRad: View {
    @EnvironmentObject var store: Store
    @Binding var del: Del
    let ut: Bool
    @State var tekst = ""
    @State var valg: KategoriValg = .ingen
    /// Plass til hele beløpet, også med stor skrift
    @ScaledMetric private var belopsbredde: CGFloat = 110

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink {
                KategoriVelger(valg: $valg, kontoId: nil)
            } label: {
                Text(valg.tekst(store)).foregroundStyle(valg == .ingen ? Color.orange : Color.primary)
            }
            HStack(spacing: 12) {
                TextField("Beløp", text: $tekst)
                    .keyboardType(.decimalPad)
                    .monospacedDigit()
                    .frame(maxWidth: belopsbredde)
                // Notat per del, som på Mac (likhetsregelen, 22.12.2026)
                TextField("Notat", text: Binding(get: { del.notat ?? "" }, set: { del.notat = $0.isEmpty ? nil : $0 }))
            }
        }
        .onAppear {
            tekst = abs(del.belop) < 0.005 ? "" : String(format: "%.2f", abs(del.belop)).replacingOccurrences(of: ".", with: ",")
            if let k = del.kategori_id { valg = .kategori(k) }
        }
        .onChange(of: tekst) { _, n in del.belop = (tolkBelop(n) ?? 0) * (ut ? -1 : 1) }
        .onChange(of: ut) { _, u in del.belop = (tolkBelop(tekst) ?? 0) * (u ? -1 : 1) }   // delene bytter fortegn med summen
        .onChange(of: valg) { _, n in if case .kategori(let id) = n { del.kategori_id = id } else { del.kategori_id = nil } }
    }
}

struct KategoriVelger: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @Binding var valg: KategoriValg
    let kontoId: String?
    /// Kategorien Claude tror kjøpet hører i – øverst i lista
    var forslag: String? = nil
    @State var sok = ""

    private func tilgjengelig(_ id: String) -> Double? { store.alleKategorierIBudsjett.first { $0.id == id }?.tilgjengelig }

    var body: some View {
        List {
            if sok.isEmpty, let inn = store.inntektKategori {
                Section {
                    rad(.kategori(inn.id), "Inntekt – klar til fordeling", nil)
                }
            }
            if sok.isEmpty, let forslag, let navn = store.kategoriNavn(forslag) {
                Section("Forslag") { rad(.kategori(forslag), navn, tilgjengelig(forslag)) }
            }
            ForEach(store.valgbareGrupper) { par in
                let treff = par.kategorier.filter { sok.isEmpty || $0.navn.localizedCaseInsensitiveContains(sok) }
                if !treff.isEmpty {
                    Section(par.gruppe.navn) {
                        ForEach(treff) { k in rad(.kategori(k.id), k.navn, tilgjengelig(k.id)) }
                    }
                }
            }
            if let kontoId {
                let andre = (store.oversikt?.kontoer ?? []).filter { $0.id != kontoId && (sok.isEmpty || $0.navn.localizedCaseInsensitiveContains(sok)) }
                if !andre.isEmpty {
                    Section("Overføring til eller fra konto") {
                        ForEach(andre) { k in rad(.overforing(k.id), k.navn, nil) }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $sok, placement: .navigationBarDrawer(displayMode: .always), prompt: "Søk")
        .navigationTitle("Kategori")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func rad(_ v: KategoriValg, _ navn: String, _ belop: Double?) -> some View {
        Button {
            valg = v
            dismiss()
        } label: {
            HStack {
                Text(navn).foregroundStyle(.primary)
                Spacer()
                if let belop {
                    Text(Fmt.belop(belop)).monospacedDigit().foregroundStyle(belop < 0 ? Color.orange : Color.secondary)
                }
                if valg == v { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
        }
    }
}
