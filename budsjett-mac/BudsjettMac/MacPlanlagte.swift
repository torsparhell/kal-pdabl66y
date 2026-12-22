import Felles
import SwiftUI
import AppKit

/// 20.12.2026 (Tor sa ja): Innstillinger → Planlagte på Mac.
/// Samme liste og samme skjema som på iPhone (budsjett.planlagte på serveren): «Ny planlagt» og dobbeltklikk åpner
/// skjemaet med beløp, mottaker, konto, kategori, dato, gjentakelse og notat (før kunne Mac bare legge til uten
/// kategori og notat og ikke endre, gk-budsjett-34). Sletting med ⌫ eller «Slett valgte» gir angre-boble (gk-budsjett-26).
struct PlanlagteFane: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var lager = PlanlagteLager.shared
    @State private var valgte = Set<String>()
    @State private var redigerer: Planlagt?

    var body: some View {
        VStack(spacing: 0) {
            Table(lager.sortert, selection: $valgte) {
                TableColumn("Neste") { p in Text(Fmt.kortDato(p.neste)) }
                TableColumn("Mottaker") { p in Text(p.motpart ?? "Uten navn") }
                TableColumn("Kategori") { p in Text(store.kategoriNavn(p.kategori_id) ?? "–") }
                TableColumn("Gjentas") { p in Text(p.gjentakelse.navn) }
                TableColumn("Beløp") { p in Text(Fmt.belop(p.belop, presis: true)).monospacedDigit() }
            }
            .contextMenu(forSelectionType: String.self) { ids in
                if let id = ids.first, let p = lager.alle.first(where: { $0.id == id }) {
                    Button("Endre") { redigerer = p }
                    Button("Slett", role: .destructive) { slett(ids) }
                }
            } primaryAction: { ids in
                if let id = ids.first, let p = lager.alle.first(where: { $0.id == id }) { redigerer = p }
            }
            .onDeleteCommand { slett(valgte) }
            HStack {
                Button("Slett valgte") { slett(valgte) }.disabled(valgte.isEmpty)
                Spacer()
                Button {
                    let konto = store.oversikt?.kontoer.first { $0.pa_budsjett }?.id ?? ""
                    redigerer = Planlagt(konto_id: konto, belop: 0, neste: Fmt.iso(Date()))
                } label: { Label("Ny planlagt", systemImage: "plus") }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }
            .padding(12)
        }
        .angreBoble()
        .sheet(item: $redigerer) { p in MacPlanlagtEditor(planlagt: p).feilBannerIArk() }
        .task { await lager.hent(store) }
    }

    private func slett(_ ids: Set<String>) {
        valgte = []
        Task { for p in lager.alle where ids.contains(p.id) { await lager.slett(p, store) } }
    }
}

/// Skjemaet for en planlagt transaksjon på Mac (samme felt som PlanlagtEditor på iPhone).
/// Ny: Avbryt / Legg til. Eksisterende: autolagres når skjemaet lukkes eller appen legges bort.
struct MacPlanlagtEditor: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var lager = PlanlagteLager.shared
    @Environment(\.dismiss) private var dismiss
    @State var planlagt: Planlagt
    @State private var ut = true
    @State private var belopTekst = ""
    @State private var forkast = false
    /// Raden slik den sto da skjemaet ble åpnet eller sist lagret
    @State private var apnet: Planlagt?

    private var erNy: Bool { !lager.alle.contains { $0.id == planlagt.id } }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Picker("Retning", selection: $ut) { Text("Utgift").tag(true); Text("Inntekt").tag(false) }
                    .pickerStyle(.segmented)
                TextField("Beløp", text: $belopTekst)
                TextField("Betalt til / fra", text: Binding(get: { planlagt.motpart ?? "" }, set: { planlagt.motpart = $0.isEmpty ? nil : $0 }))
                Picker("Konto", selection: $planlagt.konto_id) {
                    ForEach(store.oversikt?.kontoer ?? []) { k in Text(k.navn).tag(k.id) }
                }
                Picker("Kategori", selection: Binding(get: { planlagt.kategori_id ?? "" }, set: { planlagt.kategori_id = $0.isEmpty ? nil : $0 })) {
                    Text("Uten kategori").tag("")
                    if let inn = store.inntektKategori { Text("Inntekt – klar til fordeling").tag(inn.id) }
                    ForEach(store.valgbareGrupper) { g in
                        Section(g.gruppe.navn) { ForEach(g.kategorier) { k in Text(k.navn).tag(k.id) } }
                    }
                }
                DatePicker("Neste gang", selection: $planlagt.nesteDato, displayedComponents: .date)
                Picker("Gjentas", selection: $planlagt.gjentakelse) {
                    ForEach(Gjentakelse.allCases) { g in Text(g.navn).tag(g) }
                }
                TextField("Notat", text: Binding(get: { planlagt.notat ?? "" }, set: { planlagt.notat = $0.isEmpty ? nil : $0 }), axis: .vertical)
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if !erNy {
                    Button("Slett", role: .destructive) {
                        forkast = true
                        let p = planlagt, s = store
                        Task { await PlanlagteLager.shared.slett(p, s) }
                        dismiss()
                    }
                }
                Spacer()
                if erNy {
                    Button("Avbryt") { forkast = true; dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Legg til") {
                        oppdater()
                        let p = planlagt, s = store
                        forkast = true
                        Task { await PlanlagteLager.shared.lagre(p, s) }
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(tolkBelop(belopTekst) == nil || planlagt.konto_id.isEmpty)
                } else {
                    Button("Ferdig") { dismiss() }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(14)
        }
        .frame(width: 460, height: 460)
        .onAppear {
            ut = planlagt.belop <= 0
            belopTekst = planlagt.belop == 0 ? "" : String(format: "%.2f", abs(planlagt.belop)).replacingOccurrences(of: ".", with: ",")
            if apnet == nil { apnet = planlagt }
        }
        // Når skjemaet lukkes, ved appbytte og (nytt 21.12.2026, felles/Autolagring) når appen avsluttes
        .lagreVedBortgang { autolagre() }
    }

    private func oppdater() {
        if let b = tolkBelop(belopTekst) { planlagt.belop = ut ? -abs(b) : abs(b) }
    }

    private func autolagre() {
        guard !erNy, !forkast, let for_ = apnet else { return }
        oppdater()
        guard for_ != planlagt else { return }   // bare det Tor har endret, ikke det som er endret i lista imens
        let p = planlagt, s = store
        apnet = p
        // ⌘Q: en Task rekker aldri å kjøre, så endringen legges rett i køen på disk (feiljakt 2026-12-22-ff-budsjett-1)
        if Store.avslutter { s.skrivNa("planlagt_lagre", lager.endring(p, apnet: for_)); return }
        Task { await PlanlagteLager.shared.lagre(p, apnet: for_, s) }
    }
}
