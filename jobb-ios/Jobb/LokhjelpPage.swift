import SwiftUI
import PDFKit
import PhotosUI
import UniformTypeIdentifiers

/// Fanen Lokhjelp (0.4.20): velg loktype, skriv hva som feiler, legg eventuelt ved et bilde, og få svar
/// fra Claude ut fra håndbøkene Tor selv har importert – med kilder som åpner siden i håndboka.
/// Fanen vises bare når API-nøkkelen er lagt inn (Innstillinger → Lokhjelp (KI)).
struct LokhjelpPage: View {
    @ObservedObject private var lok = Lokhjelp.shared
    @State private var visBoker = false
    @State private var visKamera = false
    @State private var visBilder = false
    @State private var valgtBilde: PhotosPickerItem?
    @State private var kilde: LokKilde?
    @FocusState private var skriver: Bool

    private var kanSporre: Bool {
        !lok.sporrer && !lok.sporsmal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Group {
                if lok.typer.isEmpty { tom } else { skjema }
            }
            .navigationTitle("Lokhjelp")
            .navigationBarTitleDisplayMode(.inline)
            .modifier(MerTilbakePil())
            .navigationDestination(isPresented: $visBoker) { LokHandboker() }
            .sheet(item: $kilde) { LokKildeArk(kilde: $0) }
            .fullScreenCover(isPresented: $visKamera) {
                LokKamera { lok.bilde = LokKI.krymp($0) }.ignoresSafeArea()
            }
            .photosPicker(isPresented: $visBilder, selection: $valgtBilde, matching: .images)
            .onChange(of: valgtBilde) { _, ny in
                guard let ny else { return }
                Task {
                    if let d = try? await ny.loadTransferable(type: Data.self), let b = UIImage(data: d) {
                        lok.bilde = LokKI.krymp(b)
                    } else {
                        lok.feil = "Fikk ikke lest bildet fra Bilder. Prøv et annet bilde."
                    }
                    valgtBilde = nil
                }
            }
        }
    }

    private var tom: some View {
        ContentUnavailableView {
            Label("Legg inn en håndbok", systemImage: "books.vertical")
        } description: {
            Text("Lokhjelp svarer bare ut fra håndbøker du selv har lagt inn som PDF. Lag en loktype og importer håndboka.")
        } actions: {
            Button { visBoker = true } label: { HStack(spacing: 6) { Image(systemName: "plus"); Text("Håndbøker") }.fixedSize() }
                .buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder private var bildeknapper: some View {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            Button { skriver = false; visKamera = true } label: { Label("Ta bilde", systemImage: "camera") }
        }
        Button { skriver = false; visBilder = true } label: { Label("Velg bilde", systemImage: "photo") }
    }

    private var skjema: some View {
        List {
            Section {
                // Egen etikett så lange navn brytes – systemets valgrad kutter dem med prikker (25.12.2026)
                Menu {
                    Picker("Loktype", selection: $lok.valgt) {
                        ForEach(lok.typer) { Text($0.visningsnavn).tag($0.id) }
                    }
                } label: {
                    HStack {
                        Label("Loktype", systemImage: "tram").foregroundStyle(Color.primary)
                        Spacer(minLength: 12)
                        Text(lok.valgtType?.visningsnavn ?? "").foregroundStyle(Color.secondary).multilineTextAlignment(.trailing)
                        Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Color.secondary)
                    }
                    .contentShape(Rectangle())
                }
                Button { visBoker = true } label: {
                    HStack {
                        Label("Håndbøker", systemImage: "books.vertical")
                        Spacer()
                        let n = lok.valgtType?.boker.count ?? 0
                        Text(n == 0 ? "Ingen ennå" : "\(n)").foregroundStyle(n == 0 ? Color.orange : Color.secondary)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                }
            }

            Section {
                TextField("Hva er feilen? Feilkode, lampe eller symptom", text: $lok.sporsmal, axis: .vertical)
                    .lineLimit(2...6)
                    .focused($skriver)
                if let b = lok.bilde {
                    HStack(spacing: 12) {
                        Image(uiImage: b).resizable().scaledToFill()
                            .frame(width: 56, height: 56)
                            .clipShape(.rect(cornerRadius: 8))
                            .accessibilityLabel("Bildet som sendes med")
                        Text("Bildet sendes med").foregroundStyle(.secondary)
                        Spacer()
                        Button { lok.bilde = nil } label: { Label("Fjern", systemImage: "xmark.circle") }
                            .buttonStyle(.borderless)
                            .frame(minHeight: 44)
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 24) { bildeknapper }
                        VStack(alignment: .leading, spacing: 16) { bildeknapper }
                    }
                    .buttonStyle(.borderless)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                HStack(spacing: 12) {
                    Button {
                        skriver = false
                        lok.spor()
                    } label: { HStack(spacing: 6) { Image(systemName: "paperplane.fill"); Text("Spør") }.fixedSize() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!kanSporre)
                    if lok.sporrer {
                        KIVenter()
                        Text("Leter i håndbøkene og spør Claude").font(.footnote)
                            .transition(.opacity)
                    }
                }
                .frame(minHeight: 44)
            }

            if let feil = lok.feil {
                Section {
                    Label {
                        Text(feil).textSelection(.enabled)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                    Button { lok.spor() } label: { Label("Prøv igjen", systemImage: "arrow.clockwise") }
                        .disabled(!kanSporre)
                }
            }

            if let svar = lok.svar {
                Section {
                    Text(svar.tekst).textSelection(.enabled)
                        .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .top)), removal: .opacity))
                } header: {
                    Text("Svar")
                }
                Section {
                    ForEach(svar.kilder.isEmpty ? svar.sendt : svar.kilder) { k in
                        Button { kilde = k } label: {
                            Label("\(k.bokNavn) · side \(k.side)", systemImage: "doc.text.magnifyingglass")
                        }
                    }
                } header: {
                    Text(svar.kilder.isEmpty ? "Sidene Claude fikk" : "Kilder")
                } footer: {
                    Text("Trykk på en kilde for å åpne siden i håndboka. Kontroller alltid svaret mot håndboka før du gjør noe.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.interactively)
        .sensoryFeedback(trigger: lok.svar) { _, ny in ny == nil ? nil : .success }
        // Svaret glir fram i stedet for å bare dukke opp (kodegjennomgang 21.12.2026: KI-venting skal være gøy)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: lok.svar)
        .animation(.snappy, value: lok.sporrer)
    }
}

/// Mens Claude tenker: en ring i appens farger som går rundt, med gnister i midten som blinker
struct KIVenter: View {
    @State private var dreid = false
    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0.08, to: 0.92)
                .stroke(AngularGradient(colors: [.orange, .pink, .purple, .orange], center: .center),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(dreid ? 360 : 0))
                .animation(.linear(duration: 1.1).repeatForever(autoreverses: false), value: dreid)
            Image(systemName: "sparkles")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
                .symbolEffect(.variableColor.iterative, options: .repeating)
        }
        .frame(width: 26, height: 26)
        .onAppear { dreid = true }
        .accessibilityLabel("Venter på svar")
    }
}

// MARK: - Håndbøker: loktyper og importerte PDF-er

struct LokHandboker: View {
    @ObservedObject private var lok = Lokhjelp.shared
    @State private var nyttNavn = ""
    @State private var importTil: String?
    @State private var visImport = false

    private var nyttNavnTomt: Bool { nyttNavn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        List {
            ForEach(lok.typer) { type in
                Section {
                    HStack {
                        TextField("Navn på loktypen", text: Binding(get: { type.navn },
                                                                     set: { lok.endreNavn(type: type.id, til: $0.replacingOccurrences(of: "\n", with: "")) }), axis: .vertical)
                            .font(.headline)
                        Menu {
                            Button(role: .destructive) { lok.slettType(type) } label: { Label("Slett loktypen", systemImage: "trash") }
                        } label: {
                            Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel("Flere valg")
                    }
                    ForEach(type.boker) { bok in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bok.navn)
                                Text("\(bok.sider) sider").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button { lok.slettBok(bok, i: type.id) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless)
                                .frame(minWidth: 44, minHeight: 44)
                                .accessibilityLabel("Slett \(bok.navn)")
                        }
                        .swipeActions {
                            Button(role: .destructive) { lok.slettBok(bok, i: type.id) } label: { Label("Slett", systemImage: "trash") }
                        }
                    }
                    if let imp = lok.importerer, imp.type == type.id {
                        ProgressView(value: imp.andel) {
                            Text("Leser «\(imp.navn)»").font(.footnote)
                        }
                    }
                    Button {
                        importTil = type.id
                        visImport = true
                    } label: { Label("Importer håndbok", systemImage: "square.and.arrow.down") }
                        .disabled(lok.importerer != nil)
                }
            }

            if let feil = lok.importFeil {
                Section {
                    Label {
                        Text(feil).textSelection(.enabled)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                }
            }

            Section {
                HStack {
                    TextField("Ny loktype", text: $nyttNavn)
                        .onSubmit(leggTil)
                    Button(action: leggTil) { Label("Legg til", systemImage: "plus") }
                        .buttonStyle(.borderless)
                        .frame(minHeight: 44)
                        .disabled(nyttNavnTomt)
                }
            } footer: {
                Text("En loktype er en samling håndbøker. Importer PDF-er du selv har funnet. Teksten leses én gang ved importen, og håndbøkene lagres bare på denne telefonen.")
            }
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Håndbøker")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $visImport, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { resultat in
            guard let type = importTil else { return }
            switch resultat {
            case .success(let filer): lok.importer(filer, til: type)
            case .failure(let feil): lok.importFeil = "Fikk ikke åpnet fila (feilkode \((feil as NSError).code))"
            }
        }
        .overlay(alignment: .bottom) {
            if let a = lok.angre {
                AngreBoble(angre: { lok.angreSlett() }) { Text(a.tekst) }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: lok.angre?.id)
    }

    private func leggTil() {
        guard !nyttNavnTomt else { return }
        lok.nyType(nyttNavn)
        nyttNavn = ""
    }
}

// MARK: - Kilden: siden i håndboka

struct LokKildeArk: View {
    let kilde: LokKilde
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if FileManager.default.fileExists(atPath: LokhjelpLager.pdf(kilde.bok).path) {
                    VStack(spacing: 0) {
                        Text(kilde.bokNavn)
                            .font(.footnote).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal).padding(.bottom, 6)
                        LokPDF(fil: LokhjelpLager.pdf(kilde.bok), side: kilde.side - 1)
                            .ignoresSafeArea(edges: .bottom)
                    }
                } else {
                    ContentUnavailableView("Fant ikke håndboka", systemImage: "doc.questionmark",
                                           description: Text("Håndboka er slettet fra telefonen. Importer den på nytt under Håndbøker."))
                }
            }
            .navigationTitle("Side \(kilde.side)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Lukk") { dismiss() }
                }
            }
        }
    }
}

/// Systemets PDF-visning, åpnet på siden svaret viser til
struct LokPDF: UIViewRepresentable {
    let fil: URL
    let side: Int

    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.displayDirection = .vertical
        v.document = PDFDocument(url: fil)
        if let p = v.document?.page(at: side) {
            // Etter første utlegg, ellers hopper visningen tilbake til side 1
            DispatchQueue.main.async { v.go(to: p) }
        }
        return v
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}
}

// MARK: - Kamera

/// Systemets kamera for ett bilde. Bildet blir bare med spørsmålet – det lagres ikke i Bilder eller i appen.
struct LokKamera: UIViewControllerRepresentable {
    let ferdig: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Mottaker { Mottaker(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Mottaker: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let kamera: LokKamera
        init(_ kamera: LokKamera) { self.kamera = kamera }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let b = info[.originalImage] as? UIImage { kamera.ferdig(b) }
            kamera.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { kamera.dismiss() }
    }
}
