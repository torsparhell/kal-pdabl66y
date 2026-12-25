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
    @State var leggTil = false
    @FocusState private var skriver: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Navnet på senteret", text: $lager.profil.senter.enLinje, axis: .vertical)
                        .font(.headline)
                        .focused($skriver)
                        .submitLabel(.done)
                        .onSubmit { lager.lagreProfil(); skriver = false }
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
                                Text(Format.antall(a.ovelser.count, "øvelse", "øvelser") + ": " + a.ovelser.prefix(4).joined(separator: ", "))
                                    .font(.caption).foregroundStyle(Farge.dempet).fixedSize(horizontal: false, vertical: true)
                            } else {
                                Text("Prøv igjen litt lenger unna, så hele apparatet er med.").font(.caption).foregroundStyle(Farge.dempet)
                            }
                        }
                    }
                    if let feil { Text(feil).font(.caption).foregroundStyle(Farge.handling) }
                    Button { leggTil = true } label: {
                        Label("Legg til selv", systemImage: "square.and.pencil").padding(.vertical, 4)
                    }
                }

                Section {
                    TextField("Skriv eller dikter programmet PT-en har gitt deg: øvelser, sett, reps, hvilke dager",
                              text: Binding(get: { lager.profil.pt ?? "" }, set: { lager.profil.pt = $0.isEmpty ? nil : $0 }), axis: .vertical)
                        .lineLimit(3...12)
                        .focused($skriver)
                        .onChange(of: lager.profil.pt) { _, _ in lager.lagreProfil() }
                } header: {
                    Text("Program fra PT")
                } footer: {
                    Text("Et forslag, ikke noe du må følge. Coachen tar hensyn til det, og du velger hvor mye når du starter.")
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
                                Text(u.ovelser.isEmpty ? "Ingen øvelser ennå" : u.ovelser.prefix(3).joined(separator: ", ") + (u.ovelser.count > 3 ? " og \(u.ovelser.count - 3) til" : ""))
                                    .font(.caption).foregroundStyle(Farge.dempet)
                            }
                        }
                        .swipeActions { Button(role: .destructive) { lager.slett(u) } label: { Label("Fjern", systemImage: "trash") } }
                        .contextMenu { Button(role: .destructive) { lager.slett(u) } label: { Label("Fjern", systemImage: "trash") } }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Farge.bakgrunn)
            .huskerRullested("senter")
            .refreshable { await lager.hent() }
            .navigationTitle("Senteret")
            .toolbar {
                // Tastaturet lukkes med retur, ved å dra i lista eller med «Ferdig» (PT-feltet har linjeskift på retur)
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Ferdig") { lager.lagreProfil(); skriver = false }.bold()
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button { leggTil = true } label: { Label("Legg til selv", systemImage: "square.and.pencil") }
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
            .sheet(item: $valgt) { u in UtstyrSide(utstyr: u).environmentObject(lager) }
            .sheet(isPresented: $leggTil) {
                UtstyrSide(utstyr: Utstyr(senter: lager.profil.senter, navn: "", type: "maskin", ovelser: []), ny: true).environmentObject(lager)
            }
        }
    }

    private func tolk(_ data: Data) {
        tolker = true
        feil = nil
        resultat = nil
        Task {
            // Krympes utenfor hovedtråden, så «Coachen ser på bildet» kommer med en gang (yt-loft-4)
            let liten = await Task.detached(priority: .userInitiated) { Komprimering.bilde(data, maksSide: 1024, kvalitet: 0.7) ?? data }.value
            let (a, f) = await lager.kjennIgjen(bilde: liten)
            resultat = a
            if f != nil { feil = nil }   // feilen vises i banneret øverst med «Prøv igjen» (gk 21.12.2026)
            tolker = false
        }
    }
}

/// Ett apparat: samme side for nytt og eksisterende (aldri to sider for det samme). Trykk rett på feltene;
/// eksisterende lagres mens du skriver, nytt lagres med «Legg til» (Avbryt lagrer ingenting).
struct UtstyrSide: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) var lukk
    @State var utstyr: Utstyr
    var ny = false
    @State private var nyOvelse = ""
    @State private var fjernet = false
    /// Faste id-er for radene (ikke plassen i lista), så sletting midt i lista ikke flytter eller krasjer rader (gk 21.12.2026).
    @State private var radIder: [UUID] = []

    static let typer = ["maskin", "kabel", "frivekt", "benk", "stativ", "kondisjon", "kroppsvekt", "annet"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Navn, f.eks. «Hack squat»", text: $utstyr.navn.enLinje, axis: .vertical).font(.headline)
                    Picker("Type", selection: Binding(get: { utstyr.type ?? "maskin" }, set: { utstyr.type = $0 })) {
                        ForEach(Self.typer, id: \.self) { Text($0.capitalized) }
                    }
                    TextField("Merke (valgfritt)", text: Binding(get: { utstyr.merke ?? "" }, set: { utstyr.merke = $0.isEmpty ? nil : $0 }))
                }
                Section {
                    ForEach(Array(zip(radIder, utstyr.ovelser.indices)), id: \.0) { _, i in
                        HStack {
                            Ovelsesbilde(navn: utstyr.ovelser.indices.contains(i) ? utstyr.ovelser[i] : "", hoyde: 36)
                            TextField("Øvelse", text: Binding(get: { utstyr.ovelser.indices.contains(i) ? utstyr.ovelser[i] : "" },
                                                              set: { if utstyr.ovelser.indices.contains(i) { utstyr.ovelser[i] = $0 } }).enLinje, axis: .vertical)
                            VideoKnapp(navn: utstyr.ovelser.indices.contains(i) ? utstyr.ovelser[i] : "", liten: true)
                            Button { fjern(IndexSet(integer: i)) } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.plain).foregroundStyle(Farge.dempet)
                                .accessibilityLabel("Fjern øvelsen")
                        }
                    }
                    .onDelete(perform: fjern)
                    HStack {
                        TextField("Ny øvelse eller treningsform", text: $nyOvelse).onSubmit(leggTilOvelse)
                        Button(action: leggTilOvelse) { Image(systemName: "plus.circle.fill") }
                            .disabled(nyOvelse.trimmingCharacters(in: .whitespaces).isEmpty)
                            .accessibilityLabel("Legg til øvelsen")
                    }
                } header: {
                    Text("Øvelser (\(utstyr.ovelser.count))")
                } footer: {
                    Text("Coachen lager øktene dine bare med det som står her.")
                }
                if let b = utstyr.bruk, !b.isEmpty { Section("Slik stiller du det inn") { Text(b) } }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(ny ? "Nytt apparat" : utstyr.navn)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if ny {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button { leggTilOvelse(); lager.lagre(utstyr, ny: true); lukk() } label: { Label("Legg til", systemImage: "checkmark") }
                            .disabled(utstyr.navn.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } else {
                    ToolbarItem(placement: .cancellationAction) { Button { lukk() } label: { Label("Lukk", systemImage: "xmark") } }
                    ToolbarItem(placement: .destructiveAction) {
                        Button(role: .destructive) { fjernet = true; lager.slett(utstyr); lukk() } label: { Label("Fjern", systemImage: "trash") }
                    }
                }
            }
            .onChange(of: utstyr) { _, u in if !ny { lager.lagre(u, ny: false) } }
            // En øvelse som er skrevet, men ikke lagt til med +, følger med når siden lukkes (alt lagres av seg selv)
            .onDisappear {
                let t = nyOvelse.trimmingCharacters(in: .whitespaces)
                guard !ny, !fjernet, !t.isEmpty else { return }
                var u = utstyr
                u.ovelser.append(t)
                lager.lagre(u, ny: false)
            }
            .onAppear { if radIder.count != utstyr.ovelser.count { radIder = utstyr.ovelser.map { _ in UUID() } } }
        }
        .presentationDetents([.large])
    }

    private func leggTilOvelse() {
        let t = nyOvelse.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        radIder.append(UUID())
        utstyr.ovelser.append(t)
        nyOvelse = ""
    }

    private func fjern(_ steder: IndexSet) {
        radIder.remove(atOffsets: steder)
        utstyr.ovelser.remove(atOffsets: steder)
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
            // JPEG-pakkingen av hele bildet (12–48 megapiksler) går utenfor hovedtråden, så kameraet ikke fryser (yt-loft-4)
            guard let bilde = info[.originalImage] as? UIImage else { ferdig(nil); return }
            let ferdig = self.ferdig
            DispatchQueue.global(qos: .userInitiated).async {
                let d = bilde.jpegData(compressionQuality: 0.85)
                DispatchQueue.main.async { ferdig(d) }
            }
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { ferdig(nil) }
    }
}
