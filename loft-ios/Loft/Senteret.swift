import Felles
import SwiftUI
import UIKit

/// Senteret: utstyret Tor har, og kameraet som kjenner igjen apparater (coachen, loft-coach apparat).
struct Senteret: View {
    @EnvironmentObject var lager: Lager
    @State var visKamera = false
    @State var tolker = false
    @State var resultat: Apparat?
    @State var feil: String?
    @State var valgt: Utstyr?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Navnet på senteret", text: $lager.profil.senter)
                        .font(.headline)
                        .onSubmit { lager.lagreProfil() }
                        .onChange(of: lager.profil.senter) { _, _ in lager.lagreProfil() }
                } footer: { Text("Trykk for å endre navnet.") }

                Section {
                    Button { visKamera = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: tolker ? "sparkles" : "camera.viewfinder")
                                .font(.title2).foregroundStyle(Farge.handling)
                                .symbolEffect(.pulse, isActive: tolker)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tolker ? "Coachen ser på bildet" : "Ta bilde av et apparat").foregroundStyle(.primary)
                                Text("Coachen finner ut hva det er og hvilke øvelser det gir").font(.caption).foregroundStyle(Farge.dempet)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .disabled(tolker)
                    if let a = resultat {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(a.gjenkjent ? a.navn : "Fant ikke ut hva det var").font(.headline)
                                Spacer()
                                if a.gjenkjent { Pille(tekst: "Lagt til", symbol: "checkmark", farge: Farge.kroppMork.opacity(0.4), tekstfarge: Farge.kropp) }
                            }
                            if a.gjenkjent {
                                Text("\(a.ovelser.count) øvelser: " + a.ovelser.prefix(4).joined(separator: ", "))
                                    .font(.caption).foregroundStyle(Farge.dempet).fixedSize(horizontal: false, vertical: true)
                            } else {
                                Text("Prøv igjen litt lenger unna, så hele apparatet er med.").font(.caption).foregroundStyle(Farge.dempet)
                            }
                        }
                    }
                    if let feil { Text(feil).font(.caption).foregroundStyle(Farge.handling) }
                }

                Section(lager.utstyr.isEmpty ? "" : "Utstyret ditt (\(lager.utstyr.count))") {
                    if lager.utstyr.isEmpty {
                        Text("Ingen apparater ennå. Uten liste lager coachen økter for et vanlig senter.")
                            .font(.subheadline).foregroundStyle(Farge.dempet)
                    }
                    ForEach(lager.utstyr) { u in
                        Button { valgt = u } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(u.navn).foregroundStyle(.primary)
                                Text([u.merke, "\(u.ovelser.count) øvelser"].compactMap { $0 }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(Farge.dempet)
                            }
                        }
                        .swipeActions { Button(role: .destructive) { lager.slett(u) } label: { Label("Fjern", systemImage: "trash") } }
                        .contextMenu { Button(role: .destructive) { lager.slett(u) } label: { Label("Fjern", systemImage: "trash") } }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Farge.bakgrunn)
            .refreshable { await lager.hent() }
            .navigationTitle("Senteret")
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    Button { visKamera = true } label: { Label("Nytt apparat", systemImage: "camera") }
                        .buttonStyle(.borderedProminent)
                        .disabled(tolker)
                }
            }
            .fullScreenCover(isPresented: $visKamera) {
                Kamera { data in
                    visKamera = false
                    guard let data else { return }
                    tolk(data)
                }
                .ignoresSafeArea()
            }
            .sheet(item: $valgt) { u in UtstyrDetalj(utstyr: u).environmentObject(lager) }
        }
    }

    private func tolk(_ data: Data) {
        tolker = true
        feil = nil
        resultat = nil
        Task {
            let liten = Komprimering.bilde(data, maksSide: 1024, kvalitet: 0.7) ?? data
            let (a, f) = await lager.kjennIgjen(bilde: liten)
            resultat = a
            if let f { feil = "Coachen svarte ikke: \(f)" }
            tolker = false
        }
    }
}

struct UtstyrDetalj: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) var lukk
    var utstyr: Utstyr
    var body: some View {
        NavigationStack {
            List {
                if let m = utstyr.merke { LabeledContent("Merke", value: m) }
                if let b = utstyr.bruk, !b.isEmpty { Section("Slik stiller du det inn") { Text(b) } }
                Section("Øvelser") { ForEach(utstyr.ovelser, id: \.self) { Text($0) } }
            }
            .navigationTitle(utstyr.navn)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { lukk() } label: { Label("Lukk", systemImage: "xmark") } }
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) { lager.slett(utstyr); lukk() } label: { Label("Fjern", systemImage: "trash") }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Systemets kamera (bildebiblioteket hvis kameraet mangler).
struct Kamera: UIViewControllerRepresentable {
    var ferdig: (Data?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Koordinator { Koordinator(ferdig: ferdig) }

    final class Koordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let ferdig: (Data?) -> Void
        init(ferdig: @escaping (Data?) -> Void) { self.ferdig = ferdig }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            ferdig((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.85))
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { ferdig(nil) }
    }
}
