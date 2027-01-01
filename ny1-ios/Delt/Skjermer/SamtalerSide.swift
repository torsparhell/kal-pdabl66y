import SwiftUI

/// Tidligere samtaler og søk. Alt ligger på enheten, så det virker uten nett.
struct SamtalerSide: View {
    @Bindable var ramme: Ramme
    /// Mac: samme liste brukt som sidefelt
    var felt = false
    private var motor: Motor { ramme.motor }
    @State private var sok = ""
    @State private var treff: [Soketreff] = []
    @State private var soker = false
    @State private var aktiv = false
    @State private var nyttNavn: Samtalehode?
    @State private var sletter: Inkhode?

    var body: some View {
        List {
            if sok.allSatisfy(\.isWhitespace) {
                if felt {
                    Section {
                        snarvei("Ny samtale", "plus") { ramme.hjem() }
                        snarvei("Søk", "magnifyingglass") { aktiv = true }.keyboardShortcut("f")
                        snarvei("Modeller", "square.stack.3d.up") { ramme.trykkModeller() }
                        snarvei("Innstillinger", "gearshape") { ramme.gaaTil(.innstillinger) }
                    }
                } else if motor.koblet {
                    Button { ramme.gaaTil(.modeller) } label: { Modellstatus(motor: motor).contentShape(Rectangle()) }
                        .buttonStyle(.plain).listRowSeparator(.hidden)
                }
                // Mac: øverst, ellers havner den under alle samtalene i sidefeltet (Tor 1.1.2027)
                if felt, motor.harInkognito { inkognito }
                if !festede.isEmpty { Section("Festet") { ForEach(festede) { rad($0) } } }
                let nylige = motor.liste.filter { !motor.valg.festet.contains($0.id) }
                if !nylige.isEmpty { Section("Nylige") { ForEach(nylige) { rad($0) } } }
                if !felt, motor.harInkognito { inkognito }
            } else {
                ForEach(treff) { t in
                    Button { ramme.aapne(t.id); if let m = t.melding { motor.rullet(m, bunn: false) } } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.tittel).font(.headline)
                            if !t.utdrag.isEmpty { Text(t.utdrag).font(.subheadline).foregroundStyle(.secondary) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if sok.isEmpty, motor.liste.isEmpty, !motor.harInkognito { ContentUnavailableView("Ingen samtaler ennå", systemImage: "bubble.left.and.bubble.right", description: Text("De kommer hit når du har spurt om noe.")) }
            else if !sok.isEmpty, treff.isEmpty, !soker { ContentUnavailableView.search(text: sok) }
        }
        .modifier(Sokefelt(vis: aktiv || !sok.isEmpty, sok: $sok, aktiv: $aktiv))
        .task(id: sok) {
            soker = true
            try? await Task.sleep(for: .milliseconds(200))
            if Task.isCancelled { return }
            treff = await motor.sok(sok); soker = false
        }
        .refreshable { await motor.synk(); await motor.hentInkliste() }
        .task(id: inknokkel) { await motor.hentInkliste() }
        .confirmationDialog("", isPresented: Binding(get: { sletter != nil }, set: { if !$0 { sletter = nil } }), titleVisibility: .hidden, presenting: sletter) { h in
            Button("Slett den lagrede samtalen for godt", role: .destructive) { motor.slettInkLagret(h.id) }
        }
        .fastTopp()
        .feilOverst(motor, !felt)   // i sidefeltet på Mac står den alt i vinduet ved siden av
        .navigationTitle("Lokal KI")
        .toolbar {
            if !felt {
            ToolbarItem(placement: .soyleTopp) { Button("Modeller", systemImage: "square.stack.3d.up") { ramme.trykkModeller() } }
            ToolbarItemGroup(placement: .soyleBunn) {
                Button("Innstillinger", systemImage: "gearshape") { ramme.gaaTil(.innstillinger) }
                Button("Søk", systemImage: "magnifyingglass") { aktiv = true }
                Button("Ny samtale", systemImage: "square.and.pencil") { ramme.hjem() }.buttonStyle(.borderedProminent)
            }
            }
        }
        .onChange(of: ramme.sokStraks) { _, paa in if paa { ramme.sokStraks = false; aktiv = true } }
        .onAppear { if ramme.sokStraks { ramme.sokStraks = false; aktiv = true } }
        .sheet(item: $nyttNavn) { h in NavneArk(navn: h.tittel) { motor.giNavn(h.id, $0) } }
    }

    /// Når inkognitolista hentes på nytt. Sidefeltet på Mac blir stående, så der må den følge med på PC-ens endringer.
    private var inknokkel: String {
        guard felt else { return "\(motor.koblet)" }
        return "\(motor.koblet) \(motor.ink?.id ?? "") " + (motor.tilstand?.inkStand ?? []).map { "\($0.id):\($0.rev)" }.joined(separator: " ")
    }

    private func snarvei(_ t: String, _ s: String, _ g: @escaping () -> Void) -> some View {
        Button(action: g) { Label(t, systemImage: s).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
            .buttonStyle(.plain).listRowSeparator(.hidden)
    }

    /// Hentes fra PC-en hver gang, og ligger aldri på enheten. Er ikke med i søket.
    @ViewBuilder private var inkognito: some View {
        Section {
            Button { ramme.nyInkognito() } label: { Label("Ny inkognito", systemImage: "eyeglasses") }.disabled(!motor.koblet)
            ForEach(motor.inkliste) { h in inkrad(h, h.slettes.map { "Slettes kl. \(Klokke.tid($0))" } ?? "") { ramme.aapneInkognito(h.id) } slett: {
                motor.slettInk(h.id)
                ramme.boble = Boble(tekst: h.tittel.isEmpty ? "Inkognito-samtalen er slettet" : "«\(h.tittel)» er slettet", angre: { [ramme] in ramme.angreSlettInk() })
            } }
        } header: { Text("Inkognito") } footer: { Text("Uten nett, filer og andre samtaler. Slettes av seg selv.") }
        if !motor.inklagret.isEmpty {
            Section("Lagret fra inkognito, på PC-en") { ForEach(motor.inklagret) { h in inkrad(h, nil) { ramme.nyInkognito(fra: h.id) } slett: { sletter = h } } }
        }
    }
    private func inkrad(_ h: Inkhode, _ under: String?, aapne: @escaping () -> Void, slett: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            Button(action: aapne) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(h.tittel.isEmpty ? "Uten navn" : h.tittel).fixedSize(horizontal: false, vertical: true)
                    if let under { Text(under).font(.footnote).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(!motor.koblet)
            Symbolknapp("Slett \(h.tittel)", "trash", slett).disabled(!motor.koblet)
        }
    }

    private var festede: [Samtalehode] { motor.liste.filter { motor.valg.festet.contains($0.id) } }
    /// Bare tittelen, som i Claude-appen. Hold på raden for å feste, gi nytt navn eller slette.
    private func rad(_ h: Samtalehode) -> some View {
        HStack(spacing: 8) {
            Button { ramme.aapne(h.id) } label: {
                Text(h.tittel.isEmpty ? "Uten navn" : h.tittel).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if motor.valg.ulest.contains(h.id) { Circle().fill(Color.blue).frame(width: 10, height: 10).accessibilityLabel("Ulest") }
            if motor.svarer(h.id) || motor.kodejobber(h.id).contains(where: \.arbeider) { Ring().frame(width: 18, height: 18) }
        }
        .listRowSeparator(.hidden)
        .contextMenu { valg(h) }
        .swipeActions(edge: .leading) { festeknapp(h).tint(.accentColor) }
        .swipeActions { Button("Slett", systemImage: "trash", role: .destructive) { ramme.slett(h) }.disabled(motor.svarer(h.id)) }
    }
    private func festeknapp(_ h: Samtalehode) -> some View {
        let fast = motor.valg.festet.contains(h.id)
        return Button(fast ? "Løsne" : "Fest", systemImage: fast ? "pin.slash" : "pin") {
            if fast { motor.valg.festet.removeAll { $0 == h.id } } else { motor.valg.festet.append(h.id) }
        }
    }
    @ViewBuilder private func valg(_ h: Samtalehode) -> some View {
        festeknapp(h)
        let ulest = motor.valg.ulest.contains(h.id)
        Button(ulest ? "Merk som lest" : "Merk som ulest", systemImage: ulest ? "envelope.open" : "envelope") { motor.settUlest(h.id, !ulest) }
        Button("Gi nytt navn", systemImage: "pencil") { nyttNavn = h }
        Button("Slett", systemImage: "trash", role: .destructive) { ramme.slett(h) }.disabled(motor.svarer(h.id))
    }
}

/// Søkefeltet vises først når han trykker på søk i søylen
private struct Sokefelt: ViewModifier {
    let vis: Bool
    @Binding var sok: String
    @Binding var aktiv: Bool
    func body(content: Content) -> some View {
        if vis { content.searchable(text: $sok, isPresented: $aktiv, prompt: "Søk i alle samtaler") } else { content }
    }
}

struct NavneArk: View {
    @State var navn: String
    let lagre: (String) -> Void
    @Environment(\.dismiss) private var lukk
    @FocusState private var fokus: Bool
    var body: some View {
        NavigationStack {
            Form { TextField("Navn", text: $navn, axis: .vertical).focused($fokus) }.formStyle(.grouped)
                .navigationTitle("Navn på samtalen").tittelInline()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt", systemImage: "xmark") { lukk() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Lagre", systemImage: "checkmark") { lagre(navn); lukk() } }
                }
        }
        .presentationDetents([.medium]).arkstorrelse(380, 180).onAppear { fokus = true }
    }
}
