import Felles
import SwiftUI

// Tor sa ja 20.12.2026:
// Planlagte og gjentakende transaksjoner som i YNAB («Scheduled»). Ligger på serveren (budsjett.planlagte,
// handlingene planlagte / planlagt_lagre / planlagt_slett / planlagte_kjor i budsjett-funksjonen), så iPhone og Mac
// ser det samme. Serveren fører det som har forfalt når appen åpnes – med lås, så ingenting føres to ganger.

/// Lista over planlagte transaksjoner (Innstillinger → Planlagte)
struct PlanlagteView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var lager = PlanlagteLager.shared
    @State private var redigerer: Planlagt?

    var body: some View {
        List {
            if lager.alle.isEmpty {
                ContentUnavailableView("Ingen planlagte", systemImage: "calendar.badge.clock",
                                       description: Text("Husleie, strøm og lønn kan legges inn her. De føres av seg selv på datoen."))
            }
            ForEach(lager.sortert) { p in
                Button { redigerer = p } label: { rad(p) }
                    .buttonStyle(.plain)
                    .swipeActions { Button("Slett", role: .destructive) { Task { await lager.slett(p, store) } } }
                    .contextMenu {
                        Button { redigerer = p } label: { Label("Endre", systemImage: "pencil") }
                        Button(role: .destructive) { Task { await lager.slett(p, store) } } label: { Label("Slett", systemImage: "trash") }
                    }
            }
        }
        .navigationTitle("Planlagte")
        .toolbar {
            ToolbarItem(placement: .bottomBar) {
                Button {
                    let konto = store.oversikt?.kontoer.first { $0.pa_budsjett }?.id ?? ""
                    redigerer = Planlagt(konto_id: konto, belop: 0, neste: Fmt.iso(Date()))
                } label: { Label("Ny planlagt", systemImage: "plus") }
                .buttonStyle(.borderedProminent)
            }
        }
        .angreBoble()
        .sheet(item: $redigerer) { p in PlanlagtEditor(planlagt: p).feilBannerIArk() }
        .refreshable { await lager.hent(store) }
        .task { await lager.hent(store) }
    }

    private func rad(_ p: Planlagt) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text((p.motpart ?? "").isEmpty ? "Uten navn" : p.motpart!).font(.body.weight(.medium))
                Text(store.kategoriNavn(p.kategori_id) ?? "Uten kategori")
                    .font(.subheadline).foregroundStyle(.secondary)
                Text("\(Fmt.kortDato(p.neste)) · \(p.gjentakelse.navn)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(Fmt.belop(p.belop, presis: true))
                .monospacedDigit().fixedSize()
                .foregroundStyle(p.belop < 0 ? Color.primary : Color.green)
        }
        .contentShape(Rectangle())
    }
}

/// Ny eller endret planlagt transaksjon. Eksisterende autolagres; ny lagres med «Legg til» (Avbryt forkaster).
struct PlanlagtEditor: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var lager = PlanlagteLager.shared
    @Environment(\.dismiss) private var dismiss
    @State var planlagt: Planlagt
    @State private var ut = true
    @State private var belopTekst = ""
    @State private var fylt = false
    /// Raden slik den sto da arket ble åpnet eller sist lagret. nil: ingen autolagring (ny, lagt til eller slettet)
    @State private var apnet: Planlagt?
    @State private var valg: KategoriValg = .ingen

    private var motpart: Binding<String> { Binding(get: { planlagt.motpart ?? "" }, set: { planlagt.motpart = $0.isEmpty ? nil : $0 }) }
    private var erNy: Bool { !lager.alle.contains { $0.id == planlagt.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Retning", selection: $ut) {
                        Text("Utgift").tag(true)
                        Text("Inntekt").tag(false)
                    }
                    .pickerStyle(.segmented)
                    TextField("Beløp", text: $belopTekst)
                        .keyboardType(.decimalPad)
                        .font(.title2.monospacedDigit())
                    TextField("Betalt til / fra", text: motpart, axis: .vertical).utenLinjeskift(motpart)
                }
                Section {
                    Picker("Konto", selection: $planlagt.konto_id) {
                        ForEach(store.oversikt?.kontoer ?? []) { k in Text(k.navn).tag(k.id) }
                    }
                    NavigationLink {
                        // Overføring kan ikke planlegges ennå: ble før vist som valgt, men lagret uten kategori (gk-budsjett-05)
                        KategoriVelger(valg: $valg, kontoId: nil)
                    } label: {
                        LabeledContent("Kategori") { Text(valg.tekst(store)).foregroundStyle(.secondary) }
                    }
                }
                Section {
                    DatePicker("Neste gang", selection: $planlagt.nesteDato, displayedComponents: .date)
                    Picker("Gjentas", selection: $planlagt.gjentakelse) {
                        ForEach(Gjentakelse.allCases) { g in Text(g.navn).tag(g) }
                    }
                }
                Section { TextField("Notat", text: Binding(get: { planlagt.notat ?? "" }, set: { planlagt.notat = $0.isEmpty ? nil : $0 }), axis: .vertical) }
                if !erNy {
                    Section {
                        Button("Slett planlagt transaksjon", role: .destructive) {
                            let p = planlagt, s = store
                            apnet = nil
                            Task { await PlanlagteLager.shared.slett(p, s) }
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(erNy ? "Ny planlagt" : "Planlagt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if erNy {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Legg til") { oppdater(); apnet = nil; let p = planlagt, s = store; Task { await PlanlagteLager.shared.lagre(p, s) }; dismiss() }
                            .disabled(tolkBelop(belopTekst) == nil || planlagt.konto_id.isEmpty)
                    }
                } else {
                    // Lukkes som de andre arkene; autolagringen tar resten
                    ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } }
                }
            }
            .onAppear {
                // Bare første gang – ikke når Tor kommer tilbake fra kategorivelgeren (feiljakt 2026-12-22-ff-budsjett-2)
                guard !fylt else { return }
                fylt = true
                ut = planlagt.belop <= 0
                belopTekst = planlagt.belop == 0 ? "" : String(format: "%.2f", abs(planlagt.belop))
                    .replacingOccurrences(of: ".", with: ",")
                if let k = planlagt.kategori_id { valg = .kategori(k) }
                apnet = planlagt
            }
            // Autolagring for eksisterende (regel 7.12.2026: ingenting går tapt om du lukker arket) – også ved appbytte (gk-budsjett-39)
            .lagreVedBortgang { autolagre() }
            .interactiveDismissDisabled(erNy && !(belopTekst + (planlagt.motpart ?? "") + (planlagt.notat ?? "")).isEmpty)
        }
    }

    private func autolagre() {
        guard !erNy, let for_ = apnet else { return }
        oppdater()
        guard for_ != planlagt else { return }   // bare det Tor har endret, ikke det som er endret i lista imens
        let p = planlagt, s = store
        apnet = p
        Task { await PlanlagteLager.shared.lagre(p, apnet: for_, s) }
    }

    private func oppdater() {
        if let b = tolkBelop(belopTekst) { planlagt.belop = ut ? -abs(b) : abs(b) }
        if case .kategori(let id) = valg { planlagt.kategori_id = id } else { planlagt.kategori_id = nil }
    }
}
