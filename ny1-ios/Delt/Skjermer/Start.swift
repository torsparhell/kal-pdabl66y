import Felles
import PhotosUI
import SwiftUI

/// Startsiden: tre ferdige jobber å velge mellom, og skrivefeltet
struct StartSide: View {
    @Bindable var ramme: Ramme
    private var motor: Motor { ramme.motor }
    @FocusState private var fokus: Bool
    @State private var valgt: Jobb?
    @State private var endrer: Jobb?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                topp
                Toppmeldinger(motor: motor)
                if motor.kontakt == .ikkeKoblet { KobleTil(motor: motor) }
                jobber
            }
            .padding(.horizontal, 16).padding(.top, 4)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) { Skrivefelt(ramme: ramme, fokus: $fokus).frame(maxWidth: 744) }
        .fastTopp()
        .navigationTitle("Lokal KI")
        .refreshable { motor.nyttForsok(); await motor.synk() }
        .sheet(item: $valgt) { JobbArk(jobb: $0, ramme: ramme) }
        .sheet(item: $endrer) { JobbSkjema(jobb: $0, ramme: ramme) }
        .dropDestination(for: URL.self) { u, _ in ramme.leggVed(u); return true }
    }

    private var topp: some View {
        // Tittelen er systemets egen. Linja under har modellen til venstre og svarene i dag til høyre.
        ViewThatFits(in: .horizontal) {
            HStack { modell(true); Spacer(minLength: 12); antall.fixedSize() }
            VStack(alignment: .leading, spacing: 2) { modell(true); antall }
            VStack(alignment: .leading, spacing: 2) { modell(false); antall }
        }
    }
    @ViewBuilder private func modell(_ enLinje: Bool) -> some View {
        if motor.koblet {
            Button { ramme.gaaTil(.modeller) } label: { Modellstatus(motor: motor, enLinje: enLinje).frame(minHeight: 32).contentShape(Rectangle()) }.buttonStyle(.plain)
        }
    }
    @ViewBuilder private var antall: some View {
        let n = motor.svarIDag
        if n > 0 { Text("\(n) svar hjemme i dag").font(.subheadline).foregroundStyle(.tint).contentTransition(.numericText()) }
    }

    private var jobber: some View {
        let alle = ramme.jobber.alle, fra = alle.isEmpty ? 0 : motor.valg.startside % alle.count
        let tre = (0..<min(3, alle.count)).map { alle[(fra + $0) % alle.count] }
        return VStack(spacing: 8) {
            ForEach(tre) { j in jobbrad(j) }
            Flyt {
                Liten("Vis 3 andre", "arrow.triangle.2.circlepath") { withAnimation(.snappy) { motor.valg.startside = (fra + 3) % alle.count } }
                Liten("Lag egen", "plus") { endrer = Jobb(id: UUID().uuidString.lowercased(), navn: "", om: "", instruks: "", inn: .tekst, symbol: "star", egen: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2)
        }
    }
    private func jobbrad(_ j: Jobb) -> some View {
        HStack(spacing: 0) {
            Button { valgt = j } label: {
                HStack(spacing: 14) {
                    Image(systemName: j.symbol).font(.title3).foregroundStyle(.tint).frame(width: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(j.navn).font(.headline)
                        if !j.om.isEmpty { Text(j.om).font(.subheadline).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12).padding(.leading, 14).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Button("Endre jobben", systemImage: "pencil") { endrer = j }
                if j.egen {
                    Button(Jobb.ferdige.contains { $0.id == j.id } ? "Tilbake til slik den var" : "Slett jobben", systemImage: "trash", role: .destructive) {
                        ramme.jobber.slett(j.id)
                        ramme.boble = Boble(tekst: "«\(j.navn)» er tatt bort", angre: { [jobber = ramme.jobber] in jobber.lagre(j) })
                    }
                }
            } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).foregroundStyle(.secondary).accessibilityLabel("Flere valg for \(j.navn)")
        }
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .transition(.opacity)
    }
}

/// «Gemma 4 12B er klar» med ring mens noe skjer
struct Modellstatus: View {
    let motor: Motor
    /// Krever hele bredden på én linje, så naboen må vike
    var enLinje = false
    var body: some View {
        HStack(spacing: 8) {
            if let m = motor.mottaker {
                switch m.status {
                case .laster, .trapper, .lasterUt: Ring(framdrift: m.framdrift).frame(width: 16, height: 16)
                default: Circle().fill(.tint).frame(width: 9, height: 9)
                }
                Text(Self.tekst(m))
            } else {
                Circle().stroke(.secondary, lineWidth: 1.5).frame(width: 9, height: 9)
                Text(motor.lastetTekst.first.map { "\($0.navn) er lastet, bare for inkognito" } ?? "Ingen modell er lastet")
            }
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .font(.subheadline)
        .fixedSize(horizontal: enLinje, vertical: true)
    }
    static func tekst(_ m: LastetModell) -> String {
        switch m.status {
        case .laster: m.framdrift.map { "\(m.navn) lastes inn, \(Int($0 * 100)) %" } ?? "\(m.navn) lastes inn"
        case .klar, .ukjent: "\(m.navn) er klar"
        case .svarer: "\(m.navn) svarer"
        case .trapper: "\(m.navn) tilpasses plassen"
        case .lasterUt: "\(m.navn) lastes ut"
        }
    }
}

/// En jobb: innholdet inn, og så rett til svaret
struct JobbArk: View {
    let jobb: Jobb
    let ramme: Ramme
    @Environment(\.dismiss) private var lukk
    @State private var tekst = ""
    @State private var vedlegg: [Vedlegg] = []
    @State private var velgFil = false
    @State private var velgBilde = false
    @State private var kamera = false
    @State private var bilder: [PhotosPickerItem] = []
    @State private var feil: String?
    @State private var opptaker = Taleopptaker()
    @FocusState private var fokus: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(jobb.inn == .bilde ? "Hva vil du vite om bildet?" : "Lim inn eller skriv teksten", text: $tekst, axis: .vertical).lineLimit(4...12).focused($fokus)
                    ForEach(vedlegg.indices, id: \.self) { i in
                        HStack { Vedleggsbrikke(vedlegg: vedlegg[i]); Spacer(); Button("Ta bort", systemImage: "xmark") { vedlegg.remove(at: i) }.labelStyle(.iconOnly).buttonStyle(.borderless) }
                    }
                    if opptaker.tilstand == .tarOpp { Bolge(nivaa: opptaker.nivaa).frame(height: 32) }
                    Flyt { knapper }.padding(.vertical, 2)
                    if let feil { Text(feil).font(.footnote).foregroundStyle(.orange) }
                } footer: { Text(jobb.instruks) }
            }
            .formStyle(.grouped)
            .navigationTitle(jobb.navn).tittelInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt", systemImage: "xmark") { opptaker.avbryt(); lukk() } }
                ToolbarItem(placement: .confirmationAction) { Button("Start", systemImage: "arrow.up", action: start).disabled(tomt || ramme.motor.svarer != nil) }
            }
        }
        .arkstorrelse()
        .photosPicker(isPresented: $velgBilde, selection: $bilder, maxSelectionCount: 5, matching: .images)
        .onChange(of: bilder) { _, ny in
            guard !ny.isEmpty else { return }
            bilder = []
            Task { for b in ny { if let d = try? await b.loadTransferable(type: Data.self) { ta(d, "Bilde") } } }
        }
        .fileImporter(isPresented: $velgFil, allowedContentTypes: [.pdf, .text, .image], allowsMultipleSelection: true) { r in
            guard case .success(let l) = r else { return }
            for u in l {
                let ok = u.startAccessingSecurityScopedResource()
                if let d = try? Data(contentsOf: u) { ta(d, u.lastPathComponent) }
                if ok { u.stopAccessingSecurityScopedResource() }
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $kamera) { Kameraark { ta($0, "Bilde") }.ignoresSafeArea() }
        #endif
        .onAppear { if jobb.inn == .tekst { fokus = true } }
    }
    private var tomt: Bool { vedlegg.isEmpty && tekst.allSatisfy(\.isWhitespace) }
    @ViewBuilder private var knapper: some View {
        Liten("Lim inn", "doc.on.clipboard") { if let t = Utklipp.tekst { tekst += (tekst.isEmpty ? "" : "\n") + t } else { feil = "Det ligger ingen tekst på utklippstavla." } }
        if opptaker.tilstand == .tarOpp {
            Liten("Gjør om til tekst", "checkmark") { snakket() }
        } else { Liten("Snakk", "mic") { Task { await opptaker.start(); if opptaker.tilstand == .ingenTilgang { feil = "Lokal KI får ikke bruke mikrofonen." } } } }
        #if os(iOS)
        Liten("Ta bilde", "camera") { kamera = true }
        #endif
        Liten("Velg bilde", "photo") { velgBilde = true }
        Liten("Velg fil", "doc") { velgFil = true }
    }
    private func ta(_ d: Data, _ navn: String) {
        do { vedlegg.append(try Vedleggsleser.les(d, navn: navn)); feil = nil } catch { feil = (error as? Vedleggsleser.Feil)?.tekst }
    }
    /// Lyden blir tekst i skrivefeltet på startsiden, sammen med instruksen, så ingenting går tapt om PC-en sover
    private func snakket() {
        guard let u = opptaker.stopp() else { return }
        klargjor()
        do { try ramme.motor.skrivUt(u, navn: "Opptak", maal: .utkast); try? FileManager.default.removeItem(at: u); lukk() } catch { feil = "Opptaket lot seg ikke lagre." }
    }
    private func klargjor() {
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        ramme.motor.nySamtale([jobb.navn, t.isEmpty ? vedlegg.first?.navn ?? "" : t].filter { !$0.isEmpty }.joined(separator: ": "),
                              Utkast(tekst: jobb.instruks + (t.isEmpty ? "\n\n" : "\n\n" + t), vedlegg: vedlegg))
        ramme.sti = [.samtale]
    }
    private func start() { klargjor(); lukk(); ramme.send() }
}

/// Lage eller endre en jobb
struct JobbSkjema: View {
    @State var jobb: Jobb
    let ramme: Ramme
    @Environment(\.dismiss) private var lukk
    private let symboler = ["star", "envelope", "list.bullet", "lightbulb", "book", "calendar", "cart", "hammer", "globe", "heart", "music.note", "tram"]
    var body: some View {
        NavigationStack {
            Form {
                Section("Navn") { TextField("Lag møteinnkalling", text: $jobb.navn); TextField("Kort om hva du gir", text: $jobb.om) }
                Section("Dette skal modellen gjøre") { TextField("Skriv en vennlig innkalling ut fra stikkordene", text: $jobb.instruks, axis: .vertical).lineLimit(4...10) }
                Section("Symbol") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 46))]) {
                        ForEach(symboler, id: \.self) { s in
                            Button { jobb.symbol = s } label: { Image(systemName: s).font(.title3).frame(width: 44, height: 44).background(jobb.symbol == s ? Color.accentColor.opacity(0.2) : .clear, in: Circle()) }.buttonStyle(.plain).foregroundStyle(.tint)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(jobb.navn.isEmpty ? "Ny jobb" : "Endre jobben").tittelInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt", systemImage: "xmark") { lukk() } }
                ToolbarItem(placement: .confirmationAction) { Button("Lagre", systemImage: "checkmark") { ramme.jobber.lagre(jobb); ramme.motor.valg.startside = 0; lukk() }.disabled(jobb.navn.isEmpty || jobb.instruks.isEmpty) }
            }
        }
        .arkstorrelse()
    }
}

/// Første gang: koble til PC-en
struct KobleTil: View {
    let motor: Motor
    @State private var skanner = false
    @State private var adresse = ""
    @State private var feil = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Koble til PC-en").font(.headline)
            Text("Slå på Tailscale her og på PC-en. Skann så koden fra PC-en, eller skriv adressen som står der.").font(.subheadline).foregroundStyle(.secondary)
            #if os(iOS)
            Button { skanner = true } label: { KnappEtikett(tekst: "Skann kode", symbol: "qrcode.viewfinder") }.buttonStyle(.borderedProminent)
                .sheet(isPresented: $skanner) { KodeSkanner(app: "Lokal KI") { t in guard let u = Tilkobling.tolk(t) else { return false }; koble(u); return true } }
            #else
            Text("Er iPhone koblet til, kommer Mac-en med av seg selv.").font(.subheadline)
            #endif
            HStack {
                TextField("https://", text: $adresse).textFieldStyle(.roundedBorder).epostfelt().onSubmit(bruk)
                Liten("Koble til", nil, bruk)
            }
            if feil { Text("Adressen må være https og slutte på .ts.net, med port.").font(.footnote).foregroundStyle(.orange) }
        }
        .padding(14).background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
    private func bruk() { if let u = Tilkobling.tolk(adresse) { koble(u) } else { feil = true } }
    private func koble(_ u: URL) { Tilkobling.lagre(u); motor.kobleTil(u) }
}
