import SwiftUI

/// Tidligere samtaler og søk. Alt ligger på enheten, så det virker uten nett.
struct SamtalerSide: View {
    @Bindable var ramme: Ramme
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
                if motor.harInkognito { inkognito }
                ForEach(grupper, id: \.0) { g in Section(g.0) { ForEach(g.1) { rad($0) } } }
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
        .listeGruppert()
        .overlay {
            if sok.isEmpty, motor.liste.isEmpty, !motor.harInkognito { ContentUnavailableView("Ingen samtaler ennå", systemImage: "bubble.left.and.bubble.right", description: Text("De kommer hit når du har spurt om noe.")) }
            else if !sok.isEmpty, treff.isEmpty, !soker { ContentUnavailableView.search(text: sok) }
        }
        .searchable(text: $sok, isPresented: $aktiv, prompt: "Søk i alle samtaler")
        .task(id: sok) {
            soker = true
            try? await Task.sleep(for: .milliseconds(200))
            if Task.isCancelled { return }
            treff = await motor.sok(sok); soker = false
        }
        .refreshable { await motor.synk(); await motor.hentInkliste() }
        .task(id: motor.koblet) { await motor.hentInkliste() }
        .confirmationDialog("", isPresented: Binding(get: { sletter != nil }, set: { if !$0 { sletter = nil } }), titleVisibility: .hidden, presenting: sletter) { h in
            Button("Slett den lagrede samtalen for godt", role: .destructive) { motor.slettInkLagret(h.id) }
        }
        .fastTopp(gruppert: true)
        .navigationTitle("Samtaler").tittelInline()
        .toolbar { ToolbarItem(placement: .soyleBunn) { Button("Ny samtale", systemImage: "square.and.pencil") { ramme.hjem() }.buttonStyle(.borderedProminent) } }
        .onAppear { if ramme.sokStraks { ramme.sokStraks = false; aktiv = true } }
        .sheet(item: $nyttNavn) { h in NavneArk(navn: h.tittel) { motor.giNavn(h.id, $0) } }
    }

    /// Hentes fra PC-en hver gang, og ligger aldri på enheten. Er ikke med i søket.
    @ViewBuilder private var inkognito: some View {
        Section {
            Button { ramme.nyInkognito() } label: { Label("Ny inkognito", systemImage: "eyeglasses") }.disabled(!motor.koblet)
            ForEach(motor.inkliste) { h in inkrad(h, h.slettes.map { "Slettes kl. \(Klokke.tid($0))" } ?? "") { ramme.aapneInkognito(h.id) } slett: { motor.slettInk(h.id) } }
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

    private func rad(_ h: Samtalehode) -> some View {
        HStack(spacing: 4) {
            Button { ramme.aapne(h.id) } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(h.tittel.isEmpty ? "Uten navn" : h.tittel).fixedSize(horizontal: false, vertical: true)
                    if let d = Tid.tolk(h.endret) { Text(Klokke.datoTid(d)).font(.footnote).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if motor.svarer == h.id { Ring().frame(width: 18, height: 18) }
            Menu { valg(h) } label: { Image(systemName: "ellipsis").frame(width: 40, height: 40).contentShape(Rectangle()) }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).foregroundStyle(.secondary).accessibilityLabel("Flere valg")
        }
        .contextMenu { valg(h) }
        .swipeActions { Button("Slett", systemImage: "trash", role: .destructive) { ramme.slett(h) }.disabled(motor.svarer == h.id) }
    }
    @ViewBuilder private func valg(_ h: Samtalehode) -> some View {
        Button("Gi nytt navn", systemImage: "pencil") { nyttNavn = h }
        Button("Slett", systemImage: "trash", role: .destructive) { ramme.slett(h) }.disabled(motor.svarer == h.id)
    }
    private var grupper: [(String, [Samtalehode])] {
        let k = Calendar.current, naa = Date()
        func gruppe(_ h: Samtalehode) -> String {
            guard let d = Tid.tolk(h.endret) else { return "Eldre" }
            if k.isDateInToday(d) { return "I dag" }
            if k.isDateInYesterday(d) { return "I går" }
            return naa.timeIntervalSince(d) < 7 * 86400 ? "Siste uke" : "Eldre"
        }
        let g = Dictionary(grouping: motor.liste, by: gruppe)
        return ["I dag", "I går", "Siste uke", "Eldre"].compactMap { n in g[n].map { (n, $0) } }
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
