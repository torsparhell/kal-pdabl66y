import SwiftUI

/// FORSLAG 20.12.2026 (gren forslag/budsjett-planlagte): Innstillinger → Planlagte på Mac.
/// Samme liste som på iPhone (budsjett.planlagte på serveren). Ny planlagt nederst, Slett valgte med ⌫.
struct PlanlagteFane: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var lager = PlanlagteLager.shared
    @State private var valgte = Set<String>()
    @State private var belop = ""
    @State private var ut = true
    @State private var motpart = ""
    @State private var konto = ""
    @State private var dato = Date()
    @State private var gjentakelse = Gjentakelse.manedlig

    var body: some View {
        VStack(spacing: 0) {
            Table(lager.sortert, selection: $valgte) {
                TableColumn("Neste") { p in Text(Fmt.kortDato(p.neste)) }
                TableColumn("Mottaker") { p in Text(p.motpart ?? "Uten navn") }
                TableColumn("Kategori") { p in Text(store.kategoriNavn(p.kategori_id) ?? "–") }
                TableColumn("Gjentas") { p in Text(p.gjentakelse.navn) }
                TableColumn("Beløp") { p in Text(Fmt.belop(p.belop, presis: true)).monospacedDigit() }
            }
            .onDeleteCommand { slett() }
            Form {
                HStack {
                    Picker("", selection: $ut) { Text("Utgift").tag(true); Text("Inntekt").tag(false) }
                        .pickerStyle(.segmented).frame(width: 150)
                    TextField("Beløp", text: $belop).frame(width: 90)
                    TextField("Betalt til / fra", text: $motpart)
                    Picker("Konto", selection: $konto) {
                        ForEach(store.oversikt?.kontoer ?? []) { k in Text(k.navn).tag(k.id) }
                    }
                    DatePicker("Neste", selection: $dato, displayedComponents: .date)
                    Picker("Gjentas", selection: $gjentakelse) {
                        ForEach(Gjentakelse.allCases) { g in Text(g.navn).tag(g) }
                    }
                    Button("Legg til planlagt") { leggTil() }
                        .disabled(tolkBelop(belop) == nil || konto.isEmpty)
                    Button("Slett valgte") { slett() }.disabled(valgte.isEmpty)
                }
            }
            .padding(12)
        }
        .task {
            await lager.hent(store)
            if konto.isEmpty { konto = store.oversikt?.kontoer.first { $0.pa_budsjett }?.id ?? "" }
        }
    }

    private func leggTil() {
        guard let b = tolkBelop(belop) else { return }
        let p = Planlagt(konto_id: konto, belop: ut ? -abs(b) : abs(b), motpart: motpart.isEmpty ? nil : motpart,
                         neste: Fmt.iso(dato), gjentakelse: gjentakelse)
        belop = ""; motpart = ""
        Task { await lager.lagre(p, store) }
    }

    private func slett() {
        let ids = valgte
        valgte = []
        Task { for p in lager.alle where ids.contains(p.id) { await lager.slett(p, store) } }
    }
}
