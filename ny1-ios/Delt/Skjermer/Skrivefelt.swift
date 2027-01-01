import Felles
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Skrivefeltet nederst på startsiden og i samtalen. Teksten lagres mens den skrives.
struct Skrivefelt: View {
    @Bindable var ramme: Ramme
    @Bindable var motor: Motor
    @FocusState.Binding var fokus: Bool
    @State private var velgFil = false
    @State private var velgBilde = false
    @State private var kamera = false
    @State private var bilder: [PhotosPickerItem] = []
    @State private var viser: Vedlegg?
    #if os(macOS)
    @State private var limVakt: Any?
    #endif

    init(ramme: Ramme, fokus: FocusState<Bool>.Binding) { self.ramme = ramme; motor = ramme.motor; _fokus = fokus }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Venterad(ramme: ramme)
            if motor.koblet { Maalvelger(ramme: ramme) }
            if !motor.utkast.vedlegg.isEmpty { vedlegg }
            rad
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .photosPicker(isPresented: $velgBilde, selection: $bilder, maxSelectionCount: 5, matching: .images)
        .onChange(of: bilder) { _, ny in hent(ny) }
        .fileImporter(isPresented: $velgFil, allowedContentTypes: [.pdf, .text, .image, .audio, .json, .sourceCode, .commaSeparatedText], allowsMultipleSelection: true) { r in if case .success(let u) = r { ramme.leggVed(u) } }
        #if os(macOS)
        .onAppear { vaktLiming() }
        .onDisappear { if let v = limVakt { NSEvent.removeMonitor(v) }; limVakt = nil }
        #endif
        .sheet(isPresented: Binding(get: { viser != nil }, set: { if !$0 { viser = nil } })) { if let v = viser { VedleggArk(vedlegg: v) } }
        #if os(iOS)
        .fullScreenCover(isPresented: $kamera) { Kameraark { d in Task { await ramme.leggVed(d, "Bilde") } }.ignoresSafeArea() }
        #endif
    }

    private var vedlegg: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                // En kopi av lista: slår SwiftUI opp i den levende etter at den er tømt (sending), krasjer appen
                ForEach(Array(motor.utkast.vedlegg.enumerated()), id: \.offset) { i, v in
                    HStack(spacing: 4) {
                        Button { viser = v } label: { Vedleggsbrikke(vedlegg: v) }.buttonStyle(.plain)
                        Button { fjern(i) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(width: 30, height: 36) }.buttonStyle(.plain).accessibilityLabel("Ta bort \(v.navn)")
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
    }
    private func fjern(_ i: Int) {
        guard motor.utkast.vedlegg.indices.contains(i) else { return }
        let v = motor.utkast.vedlegg.remove(at: i)
        ramme.boble = Boble(tekst: "\(v.navn) er tatt bort", angre: { [motor] in motor.utkast.vedlegg.insert(v, at: min(i, motor.utkast.vedlegg.count)) })
    }

    private var rad: some View {
        HStack(alignment: .bottom, spacing: 6) {
            Menu {
                if let b = motor.bildemodell {
                    Button("\(b.navn) kan ikke se bilder", systemImage: "eye.slash") {}.disabled(true)
                } else if let m = motor.mottaker, !motor.serBilder(m.id) {
                    // Verken modellen eller bildehjelperen på Mac-en kan ta bildet nå
                    Button("\(m.navn) kan ikke se bilder", systemImage: "eye.slash") {}.disabled(true)
                } else {
                    #if os(iOS)
                    Button("Ta bilde", systemImage: "camera") { kamera = true }
                    #endif
                    Button("Velg bilde", systemImage: "photo") { velgBilde = true }
                    if Utklipp.harBilde { Button("Lim inn bilde", systemImage: "clipboard") { if let d = Utklipp.bilde { Task { await ramme.leggVed(d, "Bilde") } } } }
                }
                Button("Velg fil", systemImage: "doc") { velgFil = true }
                #if os(iOS)
                if Utklipp.harPDF { Button("Lim inn PDF", systemImage: "doc.on.clipboard") { if let d = Utklipp.pdf { Task { await ramme.leggVed(d, "Innlimt PDF") } } } }
                #endif
                Button("Ta opp til PC-ens talemodell", systemImage: "waveform.badge.mic") { taOpp(tilPC: true) }
            } label: { Image(systemName: "plus").font(.title3).frame(width: 40, height: 40).contentShape(Rectangle()) }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("Legg ved")
            if ramme.tale.tilstand == .tarOpp { opptak } else {
                TextField("Skriv til modellen", text: tekst, axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(1...6).focused($fokus).padding(.vertical, 9)
                    #if os(macOS)
                    .onSubmit { ramme.send() }
                    #endif
            }
            hoyre
        }
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onChange(of: motor.sendTale) { ramme.send() }
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.quaternary) }
    }
    /// Det han selv legger inn i feltet. Et langt jafs flyttes til et vedlegg.
    private var tekst: Binding<String> {
        Binding(get: { motor.utkast.tekst }, set: { ny in
            let gammel = motor.utkast.tekst, samtale = motor.utkastId
            motor.utkast.tekst = ny
            guard let d = Innliming.skill(gammel, ny) else { return }
            // Etter denne runden, så feltet tar imot den korte teksten igjen
            Task { @MainActor in
                guard motor.utkastId == samtale, motor.utkast.tekst == ny else { return }
                motor.utkast.tekst = d.rest
                motor.utkast.vedlegg.append(Innliming.vedlegg(d.innlimt))
            }
        })
    }
    #if os(macOS)
    /// ⌘V fanges før feltet får teksten, for det er der Mac-en fryser
    private func vaktLiming() {
        guard limVakt == nil else { return }
        limVakt = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            guard fokus, e.modifierFlags.intersection([.command, .shift, .option, .control]) == .command, e.charactersIgnoringModifiers?.lowercased() == "v" else { return e }
            let tavle = NSPasteboard.general
            if let u = tavle.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !u.isEmpty {
                ramme.leggVed(u)
            } else if let s = Utklipp.tekst {
                guard Innliming.erLang(s) else { return e }
                motor.utkast.vedlegg.append(Innliming.vedlegg(s))
            } else if let d = tavle.data(forType: .pdf) {
                Task { await ramme.leggVed(d, "Innlimt PDF") }
            } else { return e }
            return nil
        }
    }
    #endif
    private var opptak: some View {
        HStack(spacing: 10) {
            Bolge(nivaa: ramme.tale.nivaa).frame(height: 28)
            if let s = ramme.tale.startet { Text(s, style: .timer).monospacedDigit().font(.subheadline) }
            Button("Avbryt") { ramme.tale.avbryt() }.font(.subheadline)
        }
        .frame(maxWidth: .infinity, minHeight: 40)
    }
    @ViewBuilder private var hoyre: some View {
        if ramme.tale.tilstand == .tarOpp {
            HStack(spacing: 0) {
                rund("checkmark", "Stopp og se over teksten", fylt: false) { ferdigSnakket(send: false) }
                rund("arrow.up", "Stopp og send", fylt: true) { ferdigSnakket(send: true) }
            }
        } else if motor.utkast.tomt {
            rund("mic", "Snakk inn tekst", fylt: false) { taOpp(tilPC: false) }
        } else {
            rund("arrow.up", "Send", fylt: true) {
                #if os(iOS)
                fokus = false
                #endif
                ramme.send()
            }.keyboardShortcut(.return, modifiers: .command)
        }
    }
    private func ferdigSnakket(send: Bool) {
        if !ramme.tale.tilPC {
            Task {
                let t = await ramme.tale.stoppDiktat()
                guard !t.isEmpty else { ramme.boble = Boble(tekst: "Hørte ingen ord."); return }
                motor.utkast.tekst += (motor.utkast.tekst.isEmpty ? "" : " ") + t
                if send { ramme.send() }
            }
        } else if let u = ramme.tale.stopp() {
            do { try motor.skrivUt(u, navn: "Opptak", maal: send ? .send : .utkast); try? FileManager.default.removeItem(at: u) }
            catch { ramme.boble = Boble(tekst: "Opptaket lot seg ikke lagre.") }
        }
    }
    private func taOpp(tilPC: Bool) {
        Task {
            if let hinder = await ramme.tale.start(tilPC: tilPC) { ramme.boble = Boble(tekst: hinder) }
            else if ramme.tale.tilstand == .ingenTilgang { ramme.boble = Boble(tekst: "Lokal KI får ikke bruke mikrofonen.") }
        }
    }
    private func rund(_ s: String, _ navn: String, fylt: Bool, _ g: @escaping () -> Void) -> some View {
        Button(action: g) {
            Image(systemName: s).font(.body.weight(.semibold)).foregroundStyle(fylt ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
                .frame(width: 34, height: 34).background(fylt ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: Circle()).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(navn).help(navn)
    }
    private func hent(_ ny: [PhotosPickerItem]) {
        guard !ny.isEmpty else { return }
        bilder = []
        Task { for (i, b) in ny.enumerated() { if let d = try? await b.loadTransferable(type: Data.self) { await ramme.leggVed(d, ny.count > 1 ? "Bilde \(i + 1)" : "Bilde") } } }
    }
}

/// Hvor neste melding går, rett over skrivefeltet, og byttet i ett trykk (Tor 1.1.2027, skisse A)
struct Maalvelger: View {
    let ramme: Ramme
    private var motor: Motor { ramme.motor }

    var body: some View {
        Menu {
            Section("Visning (PC-en)") {
                ForEach(motor.lastetTekst.filter { !$0.mac }) { valg($0) }
                ForEach(bildemodeller) { m in
                    Toggle(isOn: Binding(get: { motor.bildemodell?.id == m.id }, set: { _ in motor.velgModell(m.id, true) })) {
                        Text(m.navn)
                        Text("Lager bilder")
                    }
                }
                ForEach(ulastet) { m in
                    Button { motor.lastInnMaal(m.id) } label: {
                        Text(m.navn)
                        Text(forklaring(m))
                    }
                }
            }
            if !mac.isEmpty { Section("MacBooken") { ForEach(mac) { valg($0) } } }
            Button("Alle modeller", systemImage: "square.stack.3d.up") { ramme.gaaTil(.modeller) }
        } label: { merke }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize(horizontal: false, vertical: true)
    }
    private var mac: [LastetModell] { motor.lastetTekst.filter { $0.mac && (motor.ink == nil || $0.inkognito) } }
    private var bildemodeller: [Modell] {
        (motor.tilstand?.modeller ?? []).filter { $0.type == .bilde && $0.status == .nedlastet && (motor.ink == nil ? !$0.bareInkognito : $0.inkognito) }
    }
    /// Nedlastede som får plass, høyst fire. Resten ligger under «Alle modeller».
    private var ulastet: [Modell] {
        guard let t = motor.tilstand else { return [] }
        let l = t.modeller.filter { $0.type == .tekst && $0.status == .nedlastet && t.lastet($0.id) == nil && (motor.harInkognito || !$0.bareInkognito) }
            .filter { if case .nei = motor.plan($0) { false } else { true } }
        return Array(l.prefix(4))
    }
    private func forklaring(_ m: Modell) -> String {
        var s = "Lastes inn først"
        if !m.bytt.isEmpty { s += ", tar ut \(motor.navn(m.bytt))" }
        if m.bareInkognito { s += ", inkognito" }
        return s
    }
    private func valg(_ l: LastetModell) -> some View {
        Toggle(isOn: Binding(get: { motor.bildemodell == nil && motor.gaarTil?.id == l.id }, set: { _ in motor.velgMaal(l.id) })) {
            Text(l.navn)
            if motor.usensurert(l.id) { Text("Inkognito") }
        }
    }

    private var inkognito: Bool { motor.ink != nil || motor.tilInkognito != nil }
    private var tittel: String {
        if let b = motor.bildemodell { return "Visning · \(b.navn)" }
        guard let m = motor.gaarTil else { return "Velg modell" }
        return "\(m.mac ? "MacBooken" : "Visning") · \(m.navn)"
    }
    private var under: String? {
        var deler: [String] = inkognito ? ["Inkognito"] : []
        if motor.bildemodell != nil { deler.append("Lager bilder") }
        else if let m = motor.gaarTil {
            switch m.status {
            case .laster: deler.append(m.framdrift.flatMap { $0 >= 0.01 ? "Lastes inn, \(Int($0 * 100)) %" : nil } ?? "Lastes inn")
            case .svarer: deler.append("Svarer")
            case .trapper: deler.append("Tilpasses plassen")
            case .lasterUt: deler.append("Lastes ut")
            case .klar, .ukjent: break
            }
        } else if !inkognito { deler.append("Ingen modell er lastet") }
        return deler.isEmpty ? nil : deler.joined(separator: " · ")
    }
    private var merke: some View {
        HStack(spacing: 8) {
            if inkognito { Image(systemName: "eyeglasses").foregroundStyle(.tint) }
            else if motor.bildemodell != nil { Image(systemName: "photo").foregroundStyle(.tint) }
            else if let m = motor.gaarTil, m.erKlar { Circle().fill(.tint).frame(width: 9, height: 9) }
            else if let m = motor.gaarTil { Ring(framdrift: m.framdrift).frame(width: 16, height: 16) }
            else { Circle().stroke(.secondary, lineWidth: 1.5).frame(width: 9, height: 9) }
            VStack(alignment: .leading, spacing: 0) {
                Text(tittel).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                if let under { Text(under).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.tint)
        }
        .padding(.horizontal, 12).padding(.vertical, 4).frame(minHeight: 40)
        .background(.background.secondary, in: Capsule())
        .contentShape(Capsule())
    }
}

/// Det som venter: på PC-en, på en modell eller på at lyd skal bli tekst
struct Venterad: View {
    let ramme: Ramme
    private var motor: Motor { ramme.motor }
    var body: some View {
        if motor.trengerModell { velgModell }
        else if motor.ink != nil {
            if motor.inkVenter { rad(ring: motor.mottaker, motor.koblet ? "Sendes når modellen er klar" : "Sendes når PC-en svarer") { Liten("Ikke send") { motor.ikkeSendLikevel() } } }
            else if motor.skriverUtLyd { HStack(spacing: 10) { Ring().frame(width: 20, height: 20); Text("Gjør lyden om til tekst").font(.subheadline) }.padding(.horizontal, 12) }
        } else if let v = motor.valg.ventende, v.samtale == motor.utkastId {
            rad(ring: v.modell.flatMap { motor.tilstand?.lastet($0) }, v.modell.map { "Sendes når \(motor.navn([$0])) er klar" } ?? "Sendes når PC-en svarer") { Liten("Ikke send") { motor.ikkeSendLikevel() } }
        }
        if motor.ink != nil { EmptyView() } else if !motor.lydTrengerBytte.isEmpty {
            rad(ring: nil, venter: false, "Talen trenger plassen til \(motor.navn(motor.lydTrengerBytte))") {
                Liten("Bytt modell") { motor.byttForLyd() }
                if let l = motor.ventelyd.first { Liten("Ta bort") { motor.fjernLyd(l.id) } }
            }
        } else if let l = motor.ventelyd.first {
            rad(ring: nil, motor.skriverUtLyd ? "Gjør lyden om til tekst" : "Lyden blir tekst når PC-en svarer") { Liten("Ta bort") { motor.fjernLyd(l.id) } }
        }
    }
    private var velgModell: some View {
        VStack(alignment: .leading, spacing: 8) {
            let f = motor.forslag(bilder: motor.utkast.vedlegg.contains { $0.type == .bilde })
            if let m = f.first {
                Text("Ingen modell er lastet. Teksten venter.").font(.subheadline)
                Button { motor.lastInnOgSend(m.id) } label: { KnappEtikett(tekst: "Last inn \(m.navn)", symbol: "arrow.down.circle.fill") }.buttonStyle(.borderedProminent)
                if case .bytt(let b) = motor.plan(m) { Text("\(motor.navn(b)) lastes ut.").font(.footnote).foregroundStyle(.secondary) }
            } else {
                Text("Ingen av modellene får plass nå.").font(.subheadline)
                Liten("Se modellene", "square.stack.3d.up") { ramme.gaaTil(.modeller) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    private func rad<K: View>(ring: LastetModell?, venter: Bool = true, _ t: String, @ViewBuilder knapp: () -> K) -> some View {
        HStack(spacing: 10) {
            if venter { Ring(framdrift: ring?.framdrift).frame(width: 20, height: 20) } else { Image(systemName: "waveform").foregroundStyle(.tint) }
            Text(t).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            knapp()
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct Vedleggsbrikke: View {
    let vedlegg: Vedlegg
    var body: some View {
        HStack(spacing: 8) {
            if vedlegg.type == .bilde, let b = vedlegg.bildedata.flatMap(PlattformBilde.init(data:)) {
                Image(plattform: b).resizable().scaledToFill().frame(width: 30, height: 30).clipShape(RoundedRectangle(cornerRadius: 6))
            } else { Image(systemName: vedlegg.type == .pdf ? "doc.richtext" : "doc.text").foregroundStyle(.tint) }
            VStack(alignment: .leading, spacing: 0) {
                Text(vedlegg.navn).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                if let s = vedlegg.sider { Text(s == 1 ? "1 side" : "\(s) sider").font(.caption).foregroundStyle(.secondary) }
                else if vedlegg.navn == Innliming.navn { let n = Innliming.linjer(vedlegg.tekst); Text(n == 1 ? "1 linje" : "\(n) linjer").font(.caption).foregroundStyle(.secondary) }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
    }
}

struct VedleggArk: View {
    let vedlegg: Vedlegg
    @Environment(\.dismiss) private var lukk
    private var biter: [String] {
        let l = vedlegg.tekst.split(separator: "\n", omittingEmptySubsequences: false)
        return stride(from: 0, to: l.count, by: 40).map { l[$0..<min($0 + 40, l.count)].joined(separator: "\n") }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                if let b = vedlegg.bildedata.flatMap(PlattformBilde.init(data:)) { Image(plattform: b).resizable().scaledToFit() }
                else {
                    // Bit for bit: én Text med tusenvis av linjer fryser
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(biter.enumerated()), id: \.offset) { _, b in Text(b).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    }
                    .padding()
                }
            }
            .navigationTitle(vedlegg.navn).tittelInline()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk", systemImage: "xmark") { lukk() } } }
        }
        .arkstorrelse()
    }
}

/// Bølgen som følger stemmen
struct Bolge: View {
    var nivaa: Double
    var stolper = 24
    @State private var siste: [Double] = []
    var body: some View {
        GeometryReader { g in
            HStack(alignment: .center, spacing: 3) {
                ForEach(0..<stolper, id: \.self) { i in
                    let v = siste.indices.contains(i) ? siste[i] : 0
                    Capsule().fill(.tint).frame(height: max(3, g.size.height * v))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { siste = Array(repeating: 0, count: stolper) }
        .onChange(of: nivaa) { _, n in siste = Array((siste + [n]).suffix(stolper)) }
        .accessibilityHidden(true)
    }
}

#if os(iOS)
struct Kameraark: UIViewControllerRepresentable {
    let ferdig: (Data) -> Void
    @Environment(\.dismiss) private var lukk
    func makeCoordinator() -> C { C(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let v = UIImagePickerController()
        if UIImagePickerController.isSourceTypeAvailable(.camera) { v.sourceType = .camera }
        v.delegate = context.coordinator
        return v
    }
    func updateUIViewController(_ v: UIImagePickerController, context: Context) {}
    @MainActor final class C: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let ark: Kameraark
        init(_ a: Kameraark) { ark = a }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo i: [UIImagePickerController.InfoKey: Any]) {
            if let b = i[.originalImage] as? UIImage, let d = b.jpegData(compressionQuality: 0.9) { ark.ferdig(d) }
            ark.lukk()
        }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { ark.lukk() }
    }
}
#endif
