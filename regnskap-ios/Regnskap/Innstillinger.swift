import SwiftUI

// FORSLAG (grenen forslag/regnskap-tannhjul, 20.12.2026 – ikke slått sammen før Tor sier ja):
// Innstillinger bak et tannhjul øverst i søylen på alle fem fanene (iPhone) og i hver del på Mac.
// Samler det som lå spredt: «Hent fra Fiken nå» og «Logg ut» (før i ⋯-menyen på Oppfølging), Fiken-innloggingen
// (før bare i Bankkonto-menyen på Superføring) og Aritma-innloggingen (før bare i søylen på Fiken-siden).

/// Tannhjulet øverst i søylen. Samme knapp og samme side fra alle fanene.
struct InnstillingerKnapp: ToolbarContent {
    var body: some ToolbarContent {
        ToolbarItem(placement: .soyleTopp) { Tannhjul() }
    }
    private struct Tannhjul: View {
        @State private var vis = false
        var body: some View {
            Button { vis = true } label: { Label("Innstillinger", systemImage: "gearshape") }
                .accessibilityLabel("Innstillinger")
                .sheet(isPresented: $vis) { InnstillingerView().arkStorrelse() }
        }
    }
}

struct InnstillingerView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var web: FikenWeb
    @Environment(\.dismiss) private var dismiss
    @State private var visAritma = false
    @State private var visFikenInnlogging = false
    @State private var bekreftLoggUt = false
    @State private var henter = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        henter = true
                        Task { await store.oppdaterNa(); henter = false }
                    } label: {
                        HStack {
                            Label("Hent fra Fiken nå", systemImage: "arrow.clockwise")
                            if henter { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(henter)
                } footer: {
                    Text("Appen henter av seg selv. Bruk denne når du nettopp har ført noe direkte i Fiken.")
                }

                Section("Fiken på nett") {
                    if web.innlogget == true {
                        LabeledContent("Fiken", value: "Innlogget")
                        Button("Logg ut av Fiken", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            Task { await web.loggUt() }
                        }
                    } else {
                        Button { visFikenInnlogging = true } label: {
                            Label("Logg inn i Fiken", systemImage: "person.crop.circle.badge.plus")
                        }
                    }
                    Button { visAritma = true } label: {
                        LabeledContent {
                            Text(AritmaInnlogging.hent() == nil ? "Ikke lagret" : "Lagret")
                        } label: { Label("Aritma-innlogging", systemImage: "key") }
                    }
                }

                Section {
                    if bekreftLoggUt {
                        // Valget står der det tas, ikke i en popup (regel 13.12.2026)
                        Button("Logg ut av Regnskap og slett det som er lagret på enheten", role: .destructive) {
                            store.loggUt()
                            dismiss()
                        }
                        Button("Bli innlogget") { bekreftLoggUt = false }
                    } else {
                        Button("Logg ut", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            withAnimation { bekreftLoggUt = true }
                        }
                    }
                }
            }
            .navigationTitle("Innstillinger")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Lukk") { dismiss() } } }
            .sheet(isPresented: $visAritma) { AritmaInnloggingArk {} }
            .sheet(isPresented: $visFikenInnlogging) { FikenInnlogging {}.arkStorrelse() }
        }
    }
}
