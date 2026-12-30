import Felles
import PhotosUI
import SwiftUI

/// Det han sier, ord for ord. Blir en vanlig melding når han tar en pause.
struct Sagt: View {
    let tekst: String
    var body: some View {
        Text(tekst).padding(.horizontal, 14).padding(.vertical, 9)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.leading, 36).frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// Lydbølgen der skrivefeltet ellers står (Tor 29.12.2026, skisse). Tastaturknappen går over til å skrive i samme samtale.
struct Snakkefelt: View {
    let ramme: Ramme
    let snakk: Snakk
    private var motor: Motor { ramme.motor }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if snakk.manglerModell { mangler }
            if let b = snakk.bilde { HStack { Vedleggsbrikke(vedlegg: b); Liten("Ta bort", "xmark") { snakk.bilde = nil } } }
            HStack(spacing: 8) {
                Button { ramme.sluttSnakk(skriv: true) } label: { Image(systemName: "keyboard").font(.title3).foregroundStyle(.tint).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Skriv i stedet").help("Skriv i stedet")
                if [.skriverUt, .tenker].contains(snakk.tilstand) { Ring().frame(width: 20, height: 20) }
                Bolge(nivaa: snakk.nivaa).frame(height: 28).opacity([.av, .stoppet].contains(snakk.tilstand) ? 0.3 : 1)
                Text(status).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                if case .feil = snakk.tilstand { Liten("Prøv igjen", "arrow.clockwise") { snakk.stopp(); Task { await snakk.start() } } }
                else if snakk.tilstand == .stoppet { Liten("Start på nytt", "arrow.clockwise") { snakk.stopp(); Task { await snakk.start() } } }
            }
            .padding(.leading, 4).padding(.trailing, 14).padding(.vertical, 2)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.quaternary) }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        #if os(iOS)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        #endif
    }

    /// Sies med en gang, ikke først når han har snakket. Det han sier, venter og får svar når modellen er klar.
    @ViewBuilder private var mangler: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let l = motor.mottaker {
                HStack(spacing: 10) { Ring(framdrift: l.framdrift).frame(width: 20, height: 20); Text(Modellstatus.tekst(l)).font(.subheadline) }
            } else if let m = motor.forslag(bilder: snakk.bilde != nil).first {
                Text(snakk.vises.isEmpty ? "Ingen modell kan svare ennå." : "Du får svar når en modell er klar.").font(.subheadline)
                Button { motor.lastInn(m.id) } label: { KnappEtikett(tekst: "Last inn \(m.navn)", symbol: "arrow.down.circle.fill") }.buttonStyle(.borderedProminent)
                if case .bytt(let b) = motor.plan(m) { Text("\(motor.navn(b)) lastes ut.").font(.footnote).foregroundStyle(.secondary) }
            } else if motor.koblet {
                Text("Ingen av modellene får plass nå.").font(.subheadline)
                Liten("Se modellene", "square.stack.3d.up") { ramme.gaaTil(.modeller) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var status: String {
        switch snakk.tilstand {
        case .av: "Gjør klar"
        case .lytter: "Jeg hører"
        case .horer: "Snakk i vei"
        case .skriverUt: "Skriver ned"
        case .venter: "Venter"
        case .tenker: "Tenker"
        case .svarer: "Svarer"
        case .stoppet: "Mikrofonen er stoppet"
        case .ingenTilgang: "Lokal KI får ikke bruke mikrofonen"
        case .feil(let t): t
        }
    }
}

/// Søylen mens de snakker: slutt å lytte, ta bilde, velg bilde
struct Snakkeverktoy: ToolbarContent {
    let ramme: Ramme
    let snakk: Snakk
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .soyleTopp) {
            Button("Slutt å snakke", systemImage: "mic.slash") { ramme.sluttSnakk() }
            Bildeknapper(snakk: snakk)
        }
    }
}
private struct Bildeknapper: View {
    let snakk: Snakk
    @State private var kamera = false
    @State private var velgBilde = false
    @State private var valgt: PhotosPickerItem?
    var body: some View {
        #if os(iOS)
        Button("Ta bilde", systemImage: "camera") { kamera = true }
            .fullScreenCover(isPresented: $kamera) { Kameraark { ta($0) }.ignoresSafeArea() }
        #endif
        Button("Velg bilde", systemImage: "photo") { velgBilde = true }
            .photosPicker(isPresented: $velgBilde, selection: $valgt, matching: .images)
            .onChange(of: valgt) { _, n in if let n { valgt = nil; Task { if let d = try? await n.loadTransferable(type: Data.self) { ta(d) } } } }
    }
    private func ta(_ d: Data) { snakk.bilde = try? Vedleggsleser.bilde(d, navn: "Bilde") }
}
