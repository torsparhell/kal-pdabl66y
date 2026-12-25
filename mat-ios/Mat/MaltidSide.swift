import Felles
import SwiftUI

/// Ett måltid: bildet, varene med mengde, spørsmålet fra Claude og summen. Samme side for nytt, gjettet og gammelt.
struct MaltidSide: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) private var lukk
    var id: UUID
    @State private var leggTil = Skjermbilde.begynner("leggtil")

    var body: some View {
        NavigationStack {
            ScrollView {
                if let m = lager.maltid(id) {
                    VStack(alignment: .leading, spacing: 14) {
                        FeilBanner()
                        Bilde(id: id)
                        if m.venter == nil {
                            TextField("Tittel", text: Binding(get: { m.tittel }, set: { var n = m; n.tittel = $0; lager.lagre(n) }), axis: .vertical).font(.title3.weight(.semibold))
                            DatePicker("Spist", selection: Binding(get: { m.tid }, set: { var n = m; n.tid = $0; lager.lagre(n) }), in: ...Date())
                                .font(.subheadline).foregroundStyle(Farge.dempet)
                        }
                        MaltidInnhold(id: id, tom: { lukk() })
                        if m.venter == nil {
                            Brikke(tekst: "Legg til", symbol: "plus") { leggTil = true }
                            Summer(m: m)
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 24)
                }
            }
            .testbunn()
            .background(Farge.bakgrunn)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Måltid").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { lukk() } label: { Label("Lukk", systemImage: "xmark") } }
                ToolbarItem(placement: .primaryAction) { Button(role: .destructive) { lukk(); lager.slett(id) } label: { Label("Slett", systemImage: "trash") }.tint(Farge.dempet) }
                ToolbarItem(placement: .bottomBar) {
                    Button { lukk() } label: { Label("Ferdig", systemImage: "checkmark") }   // sjekk-ok: verktøylinja – systemet viser symbolet
                        .buttonStyle(.borderedProminent)
                }
            }
            .sheet(isPresented: $leggTil) { LeggTilArk(id: id) }
        }
    }
}

private struct Bilde: View {
    var id: UUID
    @State private var bilde: UIImage?
    var body: some View {
        if let bilde {
            Image(uiImage: bilde).resizable().scaledToFill()
                .frame(maxWidth: .infinity).frame(height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityLabel("Bildet av måltidet")
        } else if FileManager.default.fileExists(atPath: Lager.bildefil(id).path) {
            // Plassen holdes mens bildet leses. .task må henge på noe som finnes, ellers kjøres den aldri.
            Color.clear.frame(height: 170)
                .task {
                    let fil = Lager.bildefil(id)
                    bilde = await Task.detached { UIImage(contentsOfFile: fil.path)?.preparingForDisplay() }.value
                }
        }
    }
}

/// Varene i måltidet – eller at Claude jobber med det. Brukes av Måltid og Skriv.
struct MaltidInnhold: View {
    @EnvironmentObject var lager: Lager
    var id: UUID
    var tom: () -> Void = {}
    @State private var valgt: Vare? = Skjermbilde.er("vare") ? Lager.delt.maltid(Skjermbilde.vanlig)?.varer[2] : nil

    var body: some View {
        if let m = lager.maltid(id) {
            VStack(alignment: .leading, spacing: 14) {
                if m.venter != nil { venting(m) }
                if !m.varer.isEmpty {
                    Kort {
                        VStack(spacing: 0) {
                            ForEach(m.varer) { v in
                                rad(v, m)
                                if v.id != m.varer.last?.id { Strek() }
                            }
                        }
                    }
                }
                if let s = m.sporsmal, m.venter == nil {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) { Image(systemName: "sparkles"); Text(s.tekst) }.font(.subheadline).foregroundStyle(Farge.claude)
                        Flyt { ForEach(s.valg) { v in Brikke(tekst: v.tekst, valgt: m.svar == v.tekst) { lager.svar(id, v) } } }
                    }
                    .sensoryFeedback(.selection, trigger: m.svar)
                }
            }
            .animation(.spring, value: m)
            .sheet(item: $valgt) { v in
                VareArk(vare: v, lagre: { ny in bytt(v.id, ny) }, fjern: { fjern(v) })
            }
        }
    }

    private func venting(_ m: Maltid) -> some View {
        Kort {
            HStack(spacing: 12) {
                if lager.tolker.contains(id) {
                    ClaudeRing()
                    Text(m.kilde == "bilde" ? "Claude ser på bildet" : "Claude finner maten").foregroundStyle(Farge.claude)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(m.stopp ?? "Ikke lest ennå").foregroundStyle(Farge.claude)
                        TextField("Skriv hva det var", text: Binding(get: { m.venter ?? "" }, set: { var n = m; n.venter = $0; n.stopp = nil; lager.lagre(n) }), axis: .vertical)
                        Button { lager.tolk(id) } label: { KnappEtikett(tekst: "Prøv igjen", symbol: "sparkles", hoyde: 24) }.buttonStyle(.bordered)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func rad(_ v: Vare, _ m: Maltid) -> some View {
        HStack(spacing: 10) {
            Button { valgt = v } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(v.navn).multilineTextAlignment(.leading)
                    Text("\(v.mengde == "\(Int(v.gram)) g" ? v.mengde : "\(Regler.ryddMengde(v.mengde)) · \(Int(v.gram)) g") · \(Regler.tall(v.verdi(.kcal), .kcal)) kcal" + (v.kilde == "anslag" ? " · anslag" : ""))
                        .font(.caption).foregroundStyle(Farge.dempet).multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Viser næringen og hvor tallene er fra")
            Stegknapper(navn: v.navn, ned: { bytt(v.id, Regler.endret(v, gram: Regler.ned(v))) }, opp: { bytt(v.id, Regler.endret(v, gram: Regler.opp(v))) })
        }
        .padding(.vertical, 8)
        .sensoryFeedback(.selection, trigger: v.gram)
    }

    private func bytt(_ vid: UUID, _ ny: Vare) {
        guard var m = lager.maltid(id), let i = m.varer.firstIndex(where: { $0.id == vid }) else { return }
        m.varer[i] = ny
        lager.lagre(m)
    }

    private func fjern(_ v: Vare) {
        guard let for_ = lager.maltid(id) else { return }
        if for_.varer.count == 1 { tom(); lager.slett(id); return }
        var m = for_
        m.varer.removeAll { $0.id == v.id }
        lager.lagre(m)
        lager.visAngre("Fjernet \(v.navn)") { lager.lagre(for_) }
    }
}

private struct Summer: View {
    @EnvironmentObject var lager: Lager
    var m: Maltid
    var body: some View {
        Kort {
            VStack(spacing: 0) {
                ForEach([Naering.kcal, .protein, .fiber, .karbo, .fett, .sukker]) { n in
                    HStack { Text(n.navn); Spacer(); Text("\(Regler.tall(m.verdi(n), n)) \(n.enhet)").monospacedDigit() }.font(.subheadline).padding(.vertical, 7)
                    if n != .sukker { Strek() }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// Én vare: mengden, næringen og hvor tallene kommer fra.
struct VareArk: View {
    @Environment(\.dismiss) private var lukk
    @State var vare: Vare
    var lagre: (Vare) -> Void
    var fjern: (() -> Void)?
    @State private var gram = ""
    @FocusState private var skriver: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Gram", text: $gram).keyboardType(.numberPad).focused($skriver).font(.title2.weight(.semibold)).monospacedDigit()
                            .onChange(of: gram) { _, ny in if skriver, let g = Double(ny), g > 0 { sett(g) } }
                        Text("g").foregroundStyle(Farge.dempet)
                        Stegknapper(navn: vare.navn, ned: { velg(Regler.ned(vare)) }, opp: { velg(Regler.opp(vare)) })
                    }
                    if !vare.porsjoner.isEmpty {
                        Flyt {
                            ForEach(vare.porsjoner, id: \.self) { p in Brikke(tekst: "\(Regler.porsjonstekst(1, p.navn, gange: false)), \(Int(p.gram)) g", valgt: vare.gram == p.gram) { velg(p.gram) } }
                        }
                        .padding(.vertical, 4)
                    }
                } header: { Text("Mengde") }
                Section {
                    ForEach(Naering.allCases.filter { vare.per100[$0.rawValue] != nil }) { n in
                        LabeledContent(n.navn) { Text("\(Regler.tall(vare.verdi(n), n)) \(n.enhet)").monospacedDigit() }
                    }
                } header: { Text("Næring") } footer: { Text("Kilde: \(vare.kildeTekst)") }
                if let fjern {
                    Section { Button { lukk(); fjern() } label: { Label("Fjern fra måltidet", systemImage: "minus.circle") }.foregroundStyle(Farge.dempet) }
                }
            }
            .navigationTitle(vare.navn).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button { lukk() } label: { Label("Ferdig", systemImage: "checkmark") } } }
            .onAppear { gram = String(Int(vare.gram)) }
        }
        .presentationDetents([.medium, .large])
    }

    private func velg(_ g: Double) { skriver = false; sett(g); gram = String(Int(vare.gram)) }
    private func sett(_ g: Double) { vare = Regler.endret(vare, gram: g); lagre(vare) }
}

/// Legg til en vare i måltidet: søk i Matvaretabellen, eller la Claude finne det som er skrevet.
struct LeggTilArk: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) private var lukk
    var id: UUID
    @State private var tekst = Skjermbilde.er("leggtil-treff") ? "ost og brød med litt pålegg" : ""
    @State private var treff: [Vare] = []
    @State private var opptatt = false
    @State private var melding: String?
    @FocusState private var fokus: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("F.eks. smør, eller en halv avokado", text: $tekst).focused($fokus).submitLabel(.done).onSubmit(claude)
                    if tekst.count > 1 {
                        Button(action: claude) { HStack(spacing: 10) { if opptatt { ClaudeRing() } else { Image(systemName: "sparkles") }; Text("La Claude finne «\(tekst)»") } }
                            .foregroundStyle(Farge.claude).disabled(opptatt)
                    }
                    if let melding { Text(melding).font(.subheadline).foregroundStyle(Farge.claude) }
                }
                if !treff.isEmpty {
                    Section("Matvaretabellen") {
                        ForEach(treff) { v in
                            Button { leggTil([v]) } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(v.navn).foregroundStyle(Color.primary)
                                        Text("\(Regler.ryddMengde(v.mengde)) · \(Regler.tall(v.verdi(.kcal), .kcal)) kcal").font(.caption).foregroundStyle(Farge.dempet)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill").foregroundStyle(Farge.gul)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Legg til").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { lukk() } label: { Label("Lukk", systemImage: "xmark") } } }
            .onAppear { fokus = true }
            .task(id: tekst) {
                guard tekst.count > 1 else { treff = []; return }
                do {
                    try await Task.sleep(for: .milliseconds(350))
                    treff = try await API.sok(tekst)
                    melding = nil
                } catch is CancellationError {} catch { if !Task.isCancelled { melding = error.localizedDescription } }
            }
        }
    }

    private func claude() {
        guard !opptatt, tekst.count > 1 else { return }
        opptatt = true; melding = nil
        Task {
            do { leggTil(try await API.tolk(tekst: tekst, bilde: nil).varer) } catch {
                melding = error.localizedDescription
                Feillogg.logg("legg-til", error.localizedDescription, feil: error)
            }
            opptatt = false
        }
    }

    private func leggTil(_ v: [Vare]) {
        guard var m = lager.maltid(id), !v.isEmpty else { return }
        m.varer += v
        lager.lagre(m)
        lukk()
    }
}
