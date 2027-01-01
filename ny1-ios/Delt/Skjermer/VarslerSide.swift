import SwiftUI

/// Innstillinger › Varsler (Tor 1.1.2027, skisse A): én bryter per hendelse, valg per enhet
struct VarslerSide: View {
    let ramme: Ramme
    private var motor: Motor { ramme.motor }
    private var push: VarselPush { .delt }
    @State private var avslaatt = false
    @State private var loggInn = false
    @Environment(\.scenePhase) private var fase
    @Environment(\.openURL) private var aapne

    var body: some View {
        Form {
            Section {
                Toggle("Varsler på denne enheten", isOn: Binding(get: { motor.valg.varsler && !avslaatt }, set: { sett($0) }))
                if avslaatt {
                    Label("Varsler for Lokal KI er slått av i systemet", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Button("Åpne innstillingene", systemImage: "gearshape") { if let u = Varsel.systeminnstillinger { aapne(u) } }
                }
                if motor.valg.varsler, !push.innlogget {
                    Label("Logg inn for varsler når appen er lukket", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Button("Logg inn", systemImage: "person.crop.circle") { loggInn = true }
                }
                if motor.valg.varsler, let f = push.feil {
                    Label(f, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Button("Prøv igjen", systemImage: "arrow.clockwise") { push.oppdater(motor) }
                }
                if motor.valg.varsler, motor.koblet, motor.tilstand?.varsler?.klar != true {
                    Label(motor.tilstand?.varsler == nil ? "Start Lokal KI på PC-en på nytt for å få varsler derfra" : "PC-en er ikke koblet til, og kan ikke sende varsler", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
            ForEach(Varselgruppe.allCases, id: \.self) { g in
                Section {
                    ForEach(g.typer) { Varselbryter(motor: motor, type: $0, ink: false) }
                } header: { Text(g.navn) } footer: {
                    if g == .ferdig { Text("Svar og bilde varsles på enheten du spurte fra.") }
                    if g == .modeller { Text("«PC-en våknet ikke» kommer bare mens appen kjører.") }
                }
                .disabled(!motor.valg.varsler)
            }
            Section {
                NavigationLink(value: Ramme.Side.varslerInk) { LabeledContent("Inkognito", value: motor.valg.varsler && motor.valg.varselInk ? "På" : "Av") }
            }
        }
        .formStyle(.grouped)
        .fastTopp(gruppert: true)
        .feilOverst(motor)
        .navigationTitle("Varsler").tittelInline()
        .sheet(isPresented: $loggInn) { LoggInnArk { if motor.lokalFeil?.kode == "LOGG_INN" { motor.lukkFeil() }; push.oppdater(motor) } }
        .task { await sjekk() }
        .onChange(of: fase) { _, ny in if ny == .active { Task { await sjekk() } } }
    }
    private func sjekk() async {
        let nei = await Varsel.avslaatt()
        avslaatt = nei && (avslaatt || motor.valg.varsler)
    }
    private func sett(_ paa: Bool) {
        guard paa else { motor.valg.varsler = false; return }
        Task {
            let ja = await Varsel.beOmTillatelse()
            motor.valg.varsler = ja
            avslaatt = !ja
        }
    }
}

struct VarslerInkSide: View {
    let ramme: Ramme
    private var motor: Motor { ramme.motor }

    var body: some View {
        Form {
            Section {
                Toggle("Varsler fra inkognito", isOn: Binding(get: { motor.valg.varselInk }, set: { motor.valg.varselInk = $0 }))
            } footer: {
                if !motor.valg.varsler { Text("Varsler på denne enheten er av.") }
            }
            .disabled(!motor.valg.varsler)
            ForEach(Varselgruppe.allCases.filter { $0.typer.contains(where: \.iInkognito) }, id: \.self) { g in
                Section(g.navn) {
                    ForEach(g.typer.filter(\.iInkognito)) { Varselbryter(motor: motor, type: $0, ink: true) }
                }
                .disabled(!motor.valg.varsler || !motor.valg.varselInk)
            }
        }
        .formStyle(.grouped)
        .fastTopp(gruppert: true)
        .feilOverst(motor)
        .navigationTitle("Inkognito").tittelInline()
    }
}

private struct Varselbryter: View {
    let motor: Motor
    let type: Varseltype
    let ink: Bool
    var body: some View {
        Toggle(type.navn, isOn: Binding(get: { motor.valg.bryter(type, ink: ink) }, set: { motor.valg.settBryter(type, ink: ink, $0) }))
    }
}
