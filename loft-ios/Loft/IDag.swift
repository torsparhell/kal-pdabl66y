import SwiftUI

/// Forsiden «I dag»: kroppskartet (hero – unntak godkjent av Tor 15.12.2026), rolige tider på senteret,
/// dagens forslag og én stor Start-knapp.
struct IDag: View {
    @EnvironmentObject var lager: Lager
    @ObservedObject var helse = Helse.delt
    @State var visDagsform = false
    @State var visInnstillinger = false
    @State var nyttNavn: Rutine?
    @State var navnTekst = ""
    @Environment(\.dynamicTypeSize) private var skrift

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    helt
                    if let l = helse.bilde.linje {
                        Label { Text("Fra Helse: " + l).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "heart.text.square").foregroundStyle(Farge.kropp) }
                            .font(.caption).foregroundStyle(Farge.dempet)
                    }
                    senterkort
                    if let o = lager.aktiv { fortsettKort(o) } else { dagensKort }
                    if lager.aktiv == nil {
                        Hovedknapp(tekst: "Start", symbol: "play.fill") { visDagsform = true }
                    }
                    if let siste = lager.okter.first, lager.aktiv == nil {
                        Button { lager.gjenta(siste) } label: {
                            Kort {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Gjenta \(siste.navn)").font(.subheadline.weight(.semibold))
                                        Text("Som sist, uten coachen: \(Format.antall(siste.ovelser.count, "øvelse", "øvelser"))").font(.caption).foregroundStyle(Farge.dempet)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.clockwise").foregroundStyle(Farge.handling)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    if lager.aktiv == nil, !lager.rutiner.isEmpty { rutiner }
                    if let r = lager.okter.first(where: { $0.rekorder > 0 }) {
                        Kort {
                            HStack {
                                Image(systemName: "trophy").foregroundStyle(Farge.rekord)
                                Text("Siste rekord: \(r.navn), \(r.rekorder) stk")
                                Spacer()
                                Text(r.start.formatted(.dateTime.weekday(.abbreviated))).font(.caption).foregroundStyle(Farge.dempet)
                            }
                            .font(.subheadline)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Farge.bakgrunn)
            .huskerRullested("idag")
            .refreshable { await lager.hent(); await helse.hent() }
            .task { await helse.hent() }
            .navigationTitle("I dag")
            .navigationSubtitle(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { visInnstillinger = true } label: { Label("Innstillinger", systemImage: "gearshape") }
                        .badge(lager.forespurt.count)
                }
                ToolbarItem(placement: .bottomBar) {
                    if lager.aktiv == nil {
                        Button { visDagsform = true } label: { Label("Start", systemImage: "play.fill") }
                            .buttonStyle(.borderedProminent)
                    } else {
                        Button { lager.visOkt = true } label: { Label("Til økta", systemImage: "figure.strengthtraining.traditional") }   // sjekk-ok: verktøylinja – systemet viser symbolet
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .sheet(isPresented: $visDagsform, onDismiss: { if lager.aktiv != nil { lager.visOkt = true } }) {
                DagsformArk().environmentObject(lager)
            }
            .alert("Nytt navn på rutinen", isPresented: Binding(get: { nyttNavn != nil }, set: { if !$0 { nyttNavn = nil } })) {
                TextField("Navn", text: $navnTekst)
                Button("Lagre navnet") { if let r = nyttNavn { lager.endreNavn(r, til: navnTekst) }; nyttNavn = nil }
                Button("Avbryt", role: .cancel) { nyttNavn = nil }
            }
            .sheet(isPresented: $visInnstillinger) { Innstillinger().environmentObject(lager) }
        }
    }

    /// Lagrede rutiner (lagres fra øktdetaljen i Fremgang). Trykk starter økta uten coachen, som Gjenta.
    private var rutiner: some View {
        Kort {
            VStack(alignment: .leading, spacing: 0) {
                Text("Rutiner").font(.caption).foregroundStyle(Farge.dempet).padding(.bottom, 4)
                ForEach(lager.rutiner) { r in
                    HStack {
                        Button { lager.start(r) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(r.navn).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                    Text(r.ovelser.map(\.navn).joined(separator: ", "))
                                        .font(.caption).foregroundStyle(Farge.dempet).lineLimit(skrift >= .xxLarge ? nil : 2) // kutt-ok: forhåndsvisning av øvelsene, hele lista med stor skrift
                                }
                                Spacer()
                                Image(systemName: "play.fill").foregroundStyle(Farge.handling)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Menu {
                            Button { lager.start(r) } label: { Label("Start rutinen", systemImage: "play.fill") }
                            Button { navnTekst = r.navn; nyttNavn = r } label: { Label("Endre navn", systemImage: "pencil") }
                            Button(role: .destructive) { lager.slettRutine(r) } label: { Label("Slett rutinen", systemImage: "trash") }
                        } label: { Image(systemName: "ellipsis.circle").frame(width: 44, height: 44) }
                            .accessibilityLabel("Flere valg")
                    }
                    .padding(.vertical, 2)
                    .contextMenu {
                        Button { navnTekst = r.navn; nyttNavn = r } label: { Label("Endre navn", systemImage: "pencil") }
                        Button(role: .destructive) { lager.slettRutine(r) } label: { Label("Slett rutinen", systemImage: "trash") }
                    }
                    if r.id != lager.rutiner.last?.id { Divider().overlay(Farge.strek) }
                }
            }
        }
    }

    private var helt: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Kroppen er klar").font(.subheadline).foregroundStyle(Farge.dempet)
                Text("\(lager.klar)")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .foregroundStyle(Farge.kropp)
                    .contentTransition(.numericText())
                Text(lager.okter.isEmpty ? "Ingen økter ennå. Alt er uthvilt." : lager.forslag.hvorfor)
                    .font(.caption).foregroundStyle(Farge.dempet)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Kroppskart(restitusjon: lager.restitusjon).frame(width: 130)
        }
        .padding(.top, 4)
    }

    private var senterkort: some View {
        let timer = lager.travelhetIDag
        let naa = Calendar.current.component(.hour, from: Date())
        let harData = timer.contains { $0.niva != nil }
        let roligst = timer.filter { $0.time >= naa }.compactMap { t in t.niva.map { (t.time, $0) } }.min { $0.1 < $1.1 }
        return Kort {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(lager.profil.senter, systemImage: "building.2").font(.subheadline)
                    Spacer()
                    if let n = timer.first(where: { $0.time == naa })?.niva {
                        Text(n < 0.7 ? "Rolig nå" : n < 1.4 ? "Litt folk nå" : "Fullt nå")
                            .font(.caption).foregroundStyle(n < 0.7 ? Farge.kropp : Farge.dempet)
                    }
                }
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(timer) { t in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(t.time == naa ? Farge.handling : (t.niva ?? 1) < 0.7 && t.niva != nil ? Farge.kropp : Farge.strek)
                            .frame(height: 6 + 26 * CGFloat((t.niva ?? 0.4) / 2))
                    }
                }
                .frame(height: 34, alignment: .bottom)
                .accessibilityHidden(true)
                Text(!harData ? "Velg hvor fullt det er når du starter, så lærer appen når det er rolig."
                     : roligst.map { "Roligst rundt kl. \($0.0) i dag, ut fra det du har sagt før." } ?? "Ingen rolige tider registrert senere i dag.")
                    .font(.caption).foregroundStyle(Farge.dempet)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var dagensKort: some View {
        Kort {
            VStack(alignment: .leading, spacing: 3) {
                Text("Forslag i dag").font(.caption).foregroundStyle(Farge.dempet)
                Text(lager.forslag.navn).font(.title3.weight(.semibold))
                Text("Coachen lager økta når du har sagt hvordan dagen er.").font(.caption).foregroundStyle(Farge.dempet)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Farge.handling.opacity(0.35)))
    }

    private func fortsettKort(_ o: Okt) -> some View {
        Button { lager.visOkt = true } label: {
            Kort {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Pågår").font(.caption).foregroundStyle(Farge.handling)
                        Text(o.navn).font(.title3.weight(.semibold))
                        TimelineView(.periodic(from: o.start, by: 30)) { _ in
                            Text("\(o.antallSett) sett · \(o.minutter) min").font(.caption).foregroundStyle(Farge.dempet)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Farge.dempet)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// Før økta: ti sekunder om dagen, eller skriv/dikter det med mikrofonen på tastaturet.
struct DagsformArk: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) var lukk
    @State var form = Dagsform()
    // Forrige valg huskes til neste gang (gk 21.12.2026). «Apple sier» endres fra dag til dag og starter tom.
    @AppStorage("dagsform.energi") var energi = "Grei"
    @AppStorage("dagsform.tid") var tid = "45"
    @State var apple = ""
    @State private var jobb: Task<Void, Never>?
    @AppStorage("dagsform.pt") var pt = "Ta hensyn"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    rad("Apple sier (readiness på klokka)") { Valg(alternativer: ["Hvil", "Rolig", "Klar", "Kjør på"], valgt: $apple) }
                    if lager.profil.pt != nil {
                        rad("Programmet fra PT") { Valg(alternativer: ["Ta hensyn", "Følg det", "Ikke i dag"], valgt: $pt) }
                    }
                    rad("Energi") { Valg(alternativer: ["Tom", "Lav", "Grei", "God", "Topp"], valgt: $energi) }
                    rad("Tid, minutter") { Valg(alternativer: ["30", "45", "60", "75"], valgt: $tid) }
                    rad("Lyst på") { Valg(alternativer: ["Tungt", "Pump", "Rolig", "Nytt"], valgt: $form.lyst) }
                    rad("Kroppen") { Valg(alternativer: ["Fin", "Stiv", "Støl", "Vondt"], valgt: $form.kropp) }
                    rad("Senteret nå") { Valg(alternativer: ["Tomt", "Litt folk", "Fullt"], valgt: $form.senter) }
                    rad("Noe annet?") {
                        TextField("Skriv eller dikter", text: $form.sagt, axis: .vertical)
                            .lineLimit(2...5)
                            .padding(10)
                            .background(Farge.kort2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    Hovedknapp(tekst: lager.lagerOkt ? "Coachen lager økta" : "Lag økta", symbol: "sparkles", opptatt: lager.lagerOkt) {
                        lag()
                    }
                    .padding(.top, 4)
                }
                .padding(16)
            }
            .background(Farge.bakgrunn)
            .scrollDismissesKeyboard(.interactively)
            .onAppear {
                if let e = Helse.delt.bilde.foreslattEnergi { energi = ["Tom", "Lav", "Grei", "God", "Topp"][e - 1] }
            }
            .navigationTitle("Hvordan er dagen?")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: lager.aktiv == nil) { _, tom in if !tom { lukk() } }   // økta kom mens arket ble åpnet på nytt
            .toolbar {
                // Avbryt betyr avbryt: økta coachen holder på med, starter ikke etterpå (ko-loft-12)
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { jobb?.cancel(); lukk() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { lag() } label: { Label("Lag økta", systemImage: "sparkles") }.disabled(lager.lagerOkt)
                }
            }
        }
        .meldinger()   // feilen fra coachen lå skjult bak arket (ko-loft-12)
        .presentationDetents([.large])
    }

    private func lag() {
        form.energi = ["Tom": 1, "Lav": 2, "Grei": 3, "God": 4, "Topp": 5][energi] ?? 3
        form.minutter = Int(tid) ?? 45
        form.apple = apple.isEmpty ? nil : apple
        form.pt = lager.profil.pt == nil ? nil : pt
        let f = form
        jobb = Task {
            await lager.lagOkt(f)
            if lager.aktiv != nil { lukk() }
        }
    }

    private func rad<V: View>(_ tittel: String, @ViewBuilder _ innhold: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tittel).font(.caption).foregroundStyle(Farge.dempet)
            innhold()
        }
    }
}
