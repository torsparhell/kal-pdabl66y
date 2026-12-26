import PhotosUI
import SwiftUI

struct SnakkSide: View {
    let ramme: Ramme
    @State private var snakk: Snakk
    @State private var kamera = false
    @State private var velgBilde = false
    @State private var valgt: PhotosPickerItem?
    init(ramme: Ramme) { self.ramme = ramme; _snakk = State(initialValue: Snakk(motor: ramme.motor)) }
    private var motor: Motor { ramme.motor }

    var body: some View {
        VStack(spacing: 16) {
            Toppmeldinger(motor: motor)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !snakk.sagt.isEmpty { Text(snakk.sagt).font(.title3).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }
                    if !snakk.sagt.isEmpty, let v = snakk.svar { Markdown(tekst: v.tekst).equatable().font(.title3) }
                    if snakk.sagt.isEmpty { Text("Si noe, så svarer modellen høyt. Snakk i vei for å avbryte.").font(.title3).foregroundStyle(.secondary) }
                }
            }
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            if let b = snakk.bilde { HStack { Vedleggsbrikke(vedlegg: b); Liten("Ta bort", "xmark") { snakk.bilde = nil } } }
            Bolge(nivaa: snakk.nivaa, stolper: 36).frame(height: 64).opacity(snakk.tilstand == .av ? 0.3 : 1)
            HStack(spacing: 10) {
                if [.skriverUt, .tenker].contains(snakk.tilstand) { Ring().frame(width: 20, height: 20) }
                Text(status).font(.headline)
                if case .feil = snakk.tilstand { Liten("Prøv igjen", "arrow.clockwise") { snakk.stopp(); Task { await snakk.start() } } }
            }
            .frame(minHeight: 36)
        }
        .padding(16).frame(maxWidth: 720).frame(maxWidth: .infinity)
        .navigationTitle("Snakk sammen").tittelInline()
        .toolbar {
            ToolbarItemGroup(placement: .soyleTopp) {
                #if os(iOS)
                Button("Ta bilde", systemImage: "camera") { kamera = true }
                #endif
                Button("Velg bilde", systemImage: "photo") { velgBilde = true }
            }
        }
        .photosPicker(isPresented: $velgBilde, selection: $valgt, matching: .images)
        .onChange(of: valgt) { _, n in if let n { valgt = nil; Task { if let d = try? await n.loadTransferable(type: Data.self) { ta(d) } } } }
        #if os(iOS)
        .fullScreenCover(isPresented: $kamera) { Kameraark { ta($0) }.ignoresSafeArea() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        #endif
        .task { ramme.opplesing.stopp(); await snakk.start() }
        .onDisappear { if !kamera, !velgBilde { snakk.stopp() } }
    }
    private func ta(_ d: Data) { snakk.bilde = try? Vedleggsleser.bilde(d, navn: "Bilde") }
    private var status: String {
        switch snakk.tilstand {
        case .av: "Gjør klar mikrofonen"
        case .lytter: "Jeg hører"
        case .horer: "Snakk i vei"
        case .skriverUt: "Skriver ned det du sa"
        case .tenker: "Tenker"
        case .svarer: "Svarer"
        case .ingenTilgang: "Lokal KI får ikke bruke mikrofonen"
        case .feil(let t): t
        }
    }
}
