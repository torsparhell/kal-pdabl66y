import Felles
import SwiftUI

/// Startsiden: modellen, tom flate og skrivefeltet (Tor 27.12.2026: ingen forslag til hva man kan gjøre)
struct StartSide: View {
    @Bindable var ramme: Ramme
    private var motor: Motor { ramme.motor }
    @FocusState private var fokus: Bool

    var body: some View {
        #if os(macOS)
        macStart
        #else
        telefonStart
        #endif
    }

    #if os(macOS)
    /// Som Claude på Mac: hilsen og skrivefeltet midt i vinduet (Tor 30.12.2026, skisse A)
    private var macStart: some View {
        VStack(spacing: 18) {
            Toppmeldinger(motor: motor)
            if motor.kontakt == .ikkeKoblet { KobleTil(motor: motor) }
            Spacer(minLength: 0)
            Text(hilsen).font(.system(.largeTitle, design: .serif, weight: .medium))
            VStack(spacing: 6) {
                Skrivefelt(ramme: ramme, fokus: $fokus)
                HStack {
                    topp
                    Spacer()
                    if motor.tilstand?.kanVelge == true { modusvalg }
                }
                .padding(.horizontal, 20)
            }
            Spacer(minLength: 0)
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: 720).frame(maxWidth: .infinity, maxHeight: .infinity)
        .feilOverst(motor)
        .navigationTitle("Lokal KI")
        .dropDestination(for: URL.self) { u, _ in ramme.leggVed(u); return true }
    }
    private var hilsen: String {
        let t = Calendar.current.component(.hour, from: Date())
        let h = t < 5 ? "God natt" : t < 10 ? "God morgen" : t < 12 ? "God formiddag" : t < 18 ? "God ettermiddag" : "God kveld"
        let navn = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        return navn.isEmpty ? h : "\(h), \(navn)"
    }
    private var modusvalg: some View {
        Menu(motor.valg.automatisk ? "Automatisk" : "Manuell") {
            Picker("Modus", selection: Binding(get: { motor.valg.automatisk }, set: { motor.settAutomatisk($0) })) { Text("Manuell").tag(false); Text("Automatisk").tag(true) }
                .pickerStyle(.inline).labelsHidden()
        }
        .menuStyle(.borderlessButton).fixedSize()
    }
    #endif

    private var telefonStart: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                topp
                Toppmeldinger(motor: motor)
                if motor.kontakt == .ikkeKoblet { KobleTil(motor: motor) }
            }
            .padding(.horizontal, 16).padding(.top, 4)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .simultaneousGesture(TapGesture().onEnded { fokus = false })
        .safeAreaBar(edge: .bottom) { Skrivefelt(ramme: ramme, fokus: $fokus).frame(maxWidth: 744) }
        .fastTopp()
        .feilOverst(motor)
        .navigationTitle("Lokal KI")
        .refreshable { motor.nyttForsok(); await motor.synk() }
        .dropDestination(for: URL.self) { u, _ in ramme.leggVed(u); return true }
    }

    /// Tittelen er systemets egen. Linja under viser modellen, og ingenting annet (Tor 27.12.2026).
    @ViewBuilder private var topp: some View {
        if motor.koblet {
            Button { ramme.gaaTil(.modeller) } label: { Modellstatus(motor: motor).frame(minHeight: 32).contentShape(Rectangle()) }.buttonStyle(.plain)
        }
    }
}

/// «Gemma 4 12B er klar» med ring mens noe skjer
struct Modellstatus: View {
    let motor: Motor
    /// Krever hele bredden på én linje, så naboen må vike
    var enLinje = false
    var body: some View {
        HStack(spacing: 8) {
            if let b = motor.bildemodell {
                Image(systemName: "photo").font(.caption).foregroundStyle(.tint)
                Text("\(b.navn) lager bilder")
            } else if let m = motor.mottaker {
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
        case .laster: m.framdrift.flatMap { $0 >= 0.01 ? "\(m.navn) lastes inn, \(Int($0 * 100)) %" : nil } ?? "\(m.navn) lastes inn"
        case .klar, .ukjent: "\(m.navn) er klar"
        case .svarer: "\(m.navn) svarer"
        case .trapper: "\(m.navn) tilpasses plassen"
        case .lasterUt: "\(m.navn) lastes ut"
        }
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
