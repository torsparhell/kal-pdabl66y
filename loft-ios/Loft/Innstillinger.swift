import Felles
import SwiftUI

/// Innstillinger bak tannhjulet på I dag (designgjennomgangen 20.12.2026): navnet ditt, senteret,
/// vennelista og utlogging. Alt lagres mens du skriver.
struct Innstillinger: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) var lukk
    @State var navn = ""
    @State var senter = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Navnet ditt", text: $navn)
                        .textContentType(.givenName)
                        // Bare når navnet faktisk er endret – ikke når feltet fylles idet arket åpnes (yt-loft-2)
                        .onChange(of: navn) { _, ny in if ny != (API.minId().flatMap { lager.navn[$0] } ?? "") { lager.lagreNavn(ny) } }
                } header: { Text("Navn") } footer: { Text("Vennene dine ser dette navnet i vennelista.") }
                Section("Senteret") {
                    TextField("Navnet på senteret", text: $senter.enLinje, axis: .vertical)
                        .onChange(of: senter) { _, ny in
                            let s = ny.trimmingCharacters(in: .whitespaces)
                            guard !s.isEmpty, s != lager.profil.senter else { return }
                            lager.profil.senter = s
                            lager.lagreProfil()
                        }
                }
                Section {
                    NavigationLink { VenneListe() } label: {
                        RadEllerStabel {
                            Label("Venner", systemImage: "person.2")
                                .frame(maxWidth: .infinity, alignment: .leading)
                            let n = lager.forespurt.count
                            if n > 0 { Text("\(n) vil se øktene dine").font(.caption).foregroundStyle(Farge.handling) }
                        }
                    }
                } footer: { Text("Bare venner du har godtatt, ser sammendraget av øktene du deler.") }
                Section {
                    Button { lukk(); Task { await lager.loggUt() } } label: {
                        Label("Logg ut", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .foregroundStyle(Farge.dempet)
                } footer: { Text("Øktene ligger trygt i skyen og kommer tilbake når du logger inn igjen med Gjøreliste-kontoen.") }
            }
            .scrollContentBackground(.hidden)
            .background(Farge.bakgrunn)
            .navigationTitle("Innstillinger")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { lukk() } label: { Label("Lukk", systemImage: "xmark") } }
            }
            .task {
                senter = lager.profil.senter
                await lager.hentDeling()
                if navn.isEmpty, let meg = API.minId() { navn = lager.navn[meg] ?? "" }   // ikke over det han alt har skrevet
            }
        }
        .meldinger()
    }
}

/// Vennelista: forespørsler du kan godta, og venner du kan fjerne. Brukes både fra Innstillinger og fra Venner-fanen.
struct VenneListe: View {
    @EnvironmentObject var lager: Lager
    @State var kode = ""
    @State var leggerTil = false

    var body: some View {
        let meg = API.minId()
        List {
            if !lager.forespurt.isEmpty {
                Section("Vil se øktene dine") {
                    ForEach(lager.forespurt) { d in
                        RadEllerStabel(mellomrom: 8) {
                            Text(lager.navn[d.ser] ?? "Ukjent venn")
                                .frame(maxWidth: .infinity, alignment: .leading)
                          HStack {
                            Button { lager.godta(d) } label: { KnappEtikett(tekst: "Godta", symbol: "checkmark", hoyde: 22) }
                                .buttonStyle(.borderedProminent).controlSize(.small)
                            Button { lager.fjernVenn(d.ser) } label: { KnappEtikett(tekst: "Avslå", symbol: "xmark", hoyde: 22) }
                                .buttonStyle(.bordered).controlSize(.small)
                          }
                        }
                    }
                }
            }
            Section("Venner") {
                if lager.venner.isEmpty {
                    Text("Ingen venner ennå. Send vennekoden din, eller lim inn koden til en venn under.")
                        .font(.subheadline).foregroundStyle(Farge.dempet)
                }
                ForEach(lager.venner, id: \.self) { v in
                    RadEllerStabel(mellomrom: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(lager.navn[v] ?? "Ukjent venn")
                            Text(beskrivelse(v, meg: meg)).font(.caption).foregroundStyle(Farge.dempet)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Button { lager.fjernVenn(v) } label: { KnappEtikett(tekst: "Fjern", symbol: "person.badge.minus", hoyde: 22) }
                            .buttonStyle(.bordered).controlSize(.small)
                    }
                    .swipeActions { Button(role: .destructive) { lager.fjernVenn(v) } label: { Label("Fjern", systemImage: "person.badge.minus") } }
                }
            }
            Section {
                HStack {
                    TextField("Lim inn vennekoden", text: $kode)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        leggerTil = true
                        Task { await lager.leggTilVenn(kode: kode); kode = ""; leggerTil = false }
                    } label: { KnappEtikett(tekst: "Legg til", symbol: "person.badge.plus", hoyde: 22) }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(kode.isEmpty || leggerTil)
                }
                if let meg {
                    ShareLink(item: "Legg meg til som venn i Løft. Vennekoden min: \(meg.uuidString)") {
                        Label("Send vennekoden min", systemImage: "square.and.arrow.up")
                    }
                }
            } header: { Text("Legg til venn") } footer: {
                Text("Når du legger til en venn, ser de øktene du deler, og de får en forespørsel om å vise sine til deg.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Farge.bakgrunn)
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await lager.hentDeling() }
        .navigationTitle("Venner")
        .task { await lager.hentDeling() }
    }

    private func beskrivelse(_ v: UUID, meg: UUID?) -> String {
        let serMine = lager.deling.contains { $0.deler == meg && $0.ser == v && $0.status == "godtatt" }
        let jegSer = lager.deling.contains { $0.deler == v && $0.ser == meg && $0.status == "godtatt" }
        switch (serMine, jegSer) {
        case (true, true): return "Dere ser hverandres økter"
        case (true, false): return "Ser øktene dine · venter på at de godtar deg"
        default: return "Viser øktene sine til deg"
        }
    }
}

extension Lager {
    /// Forespørsler om å se øktene dine som du ikke har godtatt ennå.
    var forespurt: [Deling] {
        guard let meg = API.minId() else { return [] }
        return deling.filter { $0.deler == meg && $0.status == "forespurt" }
    }

    /// Alle du har en godtatt deling med, i én av retningene.
    var venner: [UUID] {
        guard let meg = API.minId() else { return [] }
        var ut: [UUID] = []
        for d in deling where d.status == "godtatt" {
            let v = d.deler == meg ? d.ser : d.deler
            if v != meg, !ut.contains(v) { ut.append(v) }
        }
        return ut
    }
}
