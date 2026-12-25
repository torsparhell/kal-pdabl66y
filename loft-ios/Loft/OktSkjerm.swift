import Felles
import SwiftUI

/// Fokusmodus: én øvelse om gangen, store tall, rekorden før settet, hvile med ring og coachen i øret.
struct OktSkjerm: View {
    @EnvironmentObject var lager: Lager
    @EnvironmentObject var coach: Coach
    @ObservedObject var spotify = Spotify.delt
    @State var visUsikker = false
    @State var visListe = false
    @State var velger: OvelseVelger.Modus?

    var body: some View {
        NavigationStack {
            Group {
                if let o = lager.aktiv, let ov = o.aktivOvelse {
                    innhold(o, ov)
                } else if lager.aktiv != nil {
                    ContentUnavailableView {
                        Label("Ingen øvelser igjen", systemImage: "checkmark.circle")
                    } description: {
                        Text("Trykk Ferdig for å avslutte økta, legg til en øvelse selv, eller be coachen om én til.")
                    } actions: {
                        Button { velger = .leggTil } label: { KnappEtikett(tekst: "Legg til øvelse", symbol: "plus", hoyde: 28) }.buttonStyle(.bordered)
                    }
                } else {
                    ContentUnavailableView("Ingen økt pågår", systemImage: "figure.strengthtraining.traditional")
                }
            }
            .background(Farge.bakgrunn)
            .navigationTitle(lager.aktiv?.aktivOvelse?.navn ?? "Økt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { lager.visOkt = false } label: { Label("Lukk", systemImage: "chevron.down") }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { coach.veksle() } label: {
                        Label(coach.tilstand == .av ? "Slå på coachen" : "Slå av coachen",
                              systemImage: coach.tilstand == .av ? "mic.slash" : "waveform")
                    }
                    Button { lager.visFerdig = true } label: { Label("Ferdig", systemImage: "flag.checkered") }
                    Menu {
                        if lager.aktiv?.aktivOvelse?.gruppe != nil {
                            Button { lager.delOppSupersett() } label: { Label("Del opp supersettet", systemImage: "link.badge.plus") }
                        } else if let o = lager.aktiv, o.ovelser.indices.contains(o.aktiv + 1) {
                            Button { lager.supersettMedNeste() } label: { Label("Supersett med \(o.ovelser[o.aktiv + 1].navn)", systemImage: "link") }
                        }
                        Button { velger = .leggTil } label: { Label("Legg til øvelse", systemImage: "plus") }
                        if lager.aktiv?.aktivOvelse != nil {
                            Button { velger = .bytt } label: { Label("Bytt øvelse", systemImage: "arrow.triangle.2.circlepath") }
                        }
                        Button { visListe = true } label: { Label("Hele økta", systemImage: "list.bullet") }
                        Button { lager.angreSett() } label: { Label("Angre siste sett", systemImage: "arrow.uturn.backward") }
                        Button(role: .destructive) { lager.forkastAktiv() } label: { Label("Forkast økta", systemImage: "trash") }
                    } label: { Label("Flere valg", systemImage: "ellipsis.circle") }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button { lager.settFerdigFraKnapp() } label: { Label("Sett ferdig", systemImage: "checkmark") }
                        .buttonStyle(.borderedProminent)
                        .disabled(lager.aktiv?.aktivOvelse == nil)
                }
            }
            .sheet(isPresented: $visUsikker) { UsikkerArk().environmentObject(lager).environmentObject(coach) }
            .sheet(isPresented: $visListe) { HeleOkta().environmentObject(lager) }
            .sheet(item: $velger) { m in OvelseVelger(modus: m).environmentObject(lager) }
            .sheet(isPresented: $lager.visFerdig) { FerdigSkjerm().environmentObject(lager) }
            .sensoryFeedback(.success, trigger: lager.aktiv?.antallSett ?? 0)
            .onChange(of: spotify.sang) { _, _ in LiveAktivitet.oppdater(lager) }
            .task {
                while !Task.isCancelled {
                    await spotify.oppdater()
                    // Hvert 20. sekund mens noe spilles, ellers hvert minutt (yt-loft-1)
                    try? await Task.sleep(for: .seconds(spotify.spiller ? 20 : 60))
                }
            }
            .onChange(of: lager.nyRekord) { _, ny in
                guard ny != nil else { return }
                Task { try? await Task.sleep(for: .seconds(4)); lager.nyRekord = nil }
            }
        }
    }

    private func innhold(_ o: Okt, _ ov: Ovelse) -> some View {
        let neste = ov.nesteSett ?? Sett(kg: ov.sett.last?.kg ?? ov.mal.kg, reps: ov.mal.reps)
        let rekordReps = lager.rekordReps(ov.navn, kg: neste.kg)
        let forrige = lager.forrige(ov.navn)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    TimelineView(.periodic(from: o.start, by: 30)) { _ in
                        Text("Øvelse \(o.aktiv + 1) av \(o.ovelser.count) · \(o.minutter) min").font(.caption).foregroundStyle(Farge.dempet)
                    }
                    Spacer()
                    coachPille
                }
                Button { visUsikker = true } label: { Ovelsesbilde(navn: ov.navn, hoyde: 140) }
                    .buttonStyle(.plain)
                if let g = ov.gruppe { supersett(o, g) }
                if let h = coach.hindring {
                    Kort(farge: Farge.coachBunn) { Text(h).font(.caption).fixedSize(horizontal: false, vertical: true) }
                }
                if let r = lager.nyRekord {
                    Kort(farge: Farge.handling) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("NY PERSONLIG REKORD").font(.caption.weight(.bold))
                            Text(r).font(.title2.weight(.heavy))
                        }
                        .foregroundStyle(Farge.paaHandling)
                    }
                    .transition(.scale.combined(with: .opacity))
                }
                // Store tall: kg × reps for neste sett. Trykk på + og − for å endre.
                let vekt = tall(Format.kg(neste.kg), "kg", farge: .primary,
                                minus: { lager.justerNeste(kg: neste.kg - 2.5) }, pluss: { lager.justerNeste(kg: neste.kg + 2.5) })
                let antall = tall("\(neste.reps)", "reps", farge: Farge.handling,
                                  minus: { lager.justerNeste(reps: neste.reps - 1) }, pluss: { lager.justerNeste(reps: neste.reps + 1) })
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .lastTextBaseline) {
                        vekt
                        Spacer()
                        Text("×").font(.title).foregroundStyle(Farge.dempet)
                        Spacer()
                        antall
                    }
                    VStack(alignment: .leading, spacing: 8) { vekt; antall }
                }
                if let rr = rekordReps, rr <= neste.reps + 4 {
                    Pille(tekst: rr <= neste.reps ? "Dette settet blir ny rekord" : "\(rr) reps = ny rekord",
                          symbol: "trophy", farge: Farge.rekordBunn, tekstfarge: Farge.rekord)
                }
                HStack(spacing: 6) {
                    ForEach(ov.sett) { s in
                        Capsule()
                            .fill((s.ferdig ? Farge.handling : Farge.strek).opacity(s.type == "oppvarming" ? 0.45 : 1))
                            .overlay(Capsule().stroke(s.id == neste.id ? Farge.handling : .clear, lineWidth: 1.5))
                            .frame(height: 10)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("\(ov.ferdigeSett.count) av \(ov.sett.count) sett ferdig")
                settvalg(ov, neste)
                if !forrige.isEmpty {
                    Text("Forrige gang: " + forrige.map { "\(Format.kg($0.kg)) × \($0.reps)" }.joined(separator: ", "))
                        .font(.caption).foregroundStyle(Farge.dempet)
                }
                hvile
                if let svar = coach.sisteSvar {
                    Kort(farge: Farge.coachBunn) {
                        Label { Text(svar).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "sparkles").foregroundStyle(Farge.coach) }
                            .font(.subheadline)
                    }
                }
                if !coach.hort.isEmpty {
                    Text("«\(coach.hort)»").font(.caption).foregroundStyle(Farge.dempet).italic()
                }
                let valgene = Group {
                    knapp("Usikker", "lifebuoy") { visUsikker = true }
                    knapp("Opptatt", "arrow.left.arrow.right") {
                        lager.rapporterTravelhet(2)
                        coach.spor("\(ov.navn) er opptatt. Gi meg noe annet jeg kan gjøre nå, med samme muskler.")
                    }
                    knapp("Bytt", "arrow.triangle.2.circlepath") { velger = .bytt }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { valgene }
                    VStack(spacing: 8) { valgene }
                }
                if let tips = ov.tips, !tips.isEmpty {
                    Label(tips, systemImage: "lightbulb").font(.caption).foregroundStyle(Farge.dempet)
                }
                TextField("Notat: grep, høyde", text: Binding(
                    // Øvelsens eget notat. Forrige notat vises bare til han har rørt feltet: et tømt felt er tom tekst,
                    // ikke «ingen notat», så det gamle ikke hopper tilbake mens han visker (fe-loft-1)
                    get: { lager.aktiv?.aktivOvelse?.notat ?? lager.sisteNotat(ov.navn) ?? "" },
                    set: { lager.settNotat($0) }), axis: .vertical)
                    .font(.subheadline)
                    .padding(10)
                    .background(Farge.kort2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                musikk
                resten(o)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .animation(.spring, value: lager.nyRekord)
        }
    }

    /// Settype for neste sett og RPE for siste ferdige sett (designgjennomgangen 20.12.2026).
    private func settvalg(_ ov: Ovelse, _ neste: Sett) -> some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(Sett.typer, id: \.navn) { t in
                    Button { lager.settType(t.kode) } label: {
                        if neste.type == t.kode { Label(t.navn, systemImage: "checkmark") } else { Text(t.navn) }
                    }
                }
            } label: { KnappEtikett(tekst: neste.typeNavn, symbol: "tag", hoyde: 22) }
            .accessibilityLabel("Settype for neste sett: \(neste.typeNavn)")
            if let siste = ov.sett.last(where: \.ferdig) {
                Menu {
                    Button { lager.settRPE(nil) } label: { Text("Ingen RPE") }
                    ForEach([6.0, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10], id: \.self) { v in
                        Button { lager.settRPE(v) } label: {
                            if siste.rpe == v { Label("RPE \(Format.kg(v))", systemImage: "checkmark") } else { Text("RPE \(Format.kg(v))") }
                        }
                    }
                } label: { KnappEtikett(tekst: siste.rpe.map { "RPE \(Format.kg($0))" } ?? "RPE siste sett", symbol: "gauge.with.dots.needle.50percent", hoyde: 22) }
            }
            Spacer(minLength: 0)
        }
        .font(.caption)
        .buttonStyle(.bordered)
    }

    /// Supersett: øvelsene i gruppa som knapper øverst (A1, A2), og hvor i runden han er.
    private func supersett(_ o: Okt, _ g: String) -> some View {
        let medlemmer = o.ovelser.indices.filter { o.ovelser[$0].gruppe == g }
        let runde = (medlemmer.map { o.ovelser[$0].ferdigeSett.count }.min() ?? 0) + 1
        let runder = medlemmer.map { o.ovelser[$0].sett.count }.max() ?? 1
        return VStack(alignment: .leading, spacing: 6) {
            RadEllerStabel {
                ForEach(Array(medlemmer.enumerated()), id: \.element) { n, i in
                    Button { lager.velgOvelse(i) } label: {
                        Text("\(g)\(n + 1) \(o.ovelser[i].navn)")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .padding(.horizontal, 8)
                            .foregroundStyle(i == o.aktiv ? Farge.paaHandling : .primary)
                            .background(i == o.aktiv ? Farge.handling : Farge.kort2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("Supersett \(g) · runde \(min(runde, runder)) av \(runder) · ingen hvile mellom øvelsene, hvile etter runden")
                .font(.caption).foregroundStyle(Farge.dempet)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Spotify: sangen og ⏮ ⏯ ⏭ (styres også fra låseskjermen og med stemmen: «neste sang», «pause musikken»).
    private var musikk: some View {
        Kort {
            VStack(alignment: .leading, spacing: 6) {
                if spotify.tilkoblet {
                    HStack(spacing: 14) {
                        Image(systemName: "music.note").foregroundStyle(Farge.kropp)
                        Text(spotify.sang ?? "Spotify spiller ikke").font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button { Task { await spotify.forrige() } } label: { Image(systemName: "backward.fill") }.accessibilityLabel("Forrige sang")
                        Button { Task { await spotify.veksle() } } label: { Image(systemName: spotify.spiller ? "pause.fill" : "play.fill") }
                            .accessibilityLabel(spotify.spiller ? "Pause" : "Spill")
                        Button { Task { await spotify.neste() } } label: { Image(systemName: "forward.fill") }.accessibilityLabel("Neste sang")
                    }
                    .buttonStyle(.plain)
                } else {
                    Button { spotify.kobleTil() } label: { Label("Koble til Spotify", systemImage: "music.note") }
                        .font(.subheadline)
                }
                if let m = spotify.melding { Text(m).font(.caption).foregroundStyle(Farge.dempet).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }

    private var coachPille: some View {
        let (tekst, symbol): (String, String) = {
            switch coach.tilstand {
            case .av: return ("Coachen er av", "mic.slash")
            case .lytter: return ("Lytter", "waveform")
            case .tenker: return ("Tenker", "sparkles")
            case .snakker: return ("Snakker", "speaker.wave.2")
            }
        }()
        return Button { coach.veksle() } label: {
            Pille(tekst: tekst, symbol: symbol, farge: Farge.coachBunn, tekstfarge: Farge.coach)
                .symbolEffect(.variableColor.iterative, isActive: coach.tilstand == .lytter)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var hvile: some View {
        if let slutt = lager.hvileSlutt {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let igjen = max(0, Int(slutt.timeIntervalSince(ctx.date).rounded()))
                let total = lager.hvileStart.map { slutt.timeIntervalSince($0) } ?? Double(igjen)
                Kort {
                    RadEllerStabel(mellomrom: 12) {
                        ZStack {
                            Circle().stroke(Farge.strek, lineWidth: 7)
                            Circle().trim(from: 0, to: CGFloat(Double(igjen) / max(total, 1)))
                                .stroke(Farge.kropp, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Text(Format.tid(igjen)).font(.subheadline.monospacedDigit())
                        }
                        .frame(width: 64, height: 64)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Hvile").font(.headline)
                            Text(coach.tilstand == .av ? "Telefonen gir lyd og vibrasjon når hvilen er over."
                                                    : "Coachen sier fra når du er klar. Ikke før, ikke etter.").font(.caption).foregroundStyle(Farge.dempet)
                                .fixedSize(horizontal: false, vertical: true)
                            // Alle tre på én rad når de får plass, ellers «Hopp over hvile» på egen linje. Aldri brutt tekst.
                            let justering = HStack {
                                Button { lager.hvileSlutt = slutt.addingTimeInterval(-15) } label: { Text("−15 s").fixedSize() }
                                Button { lager.hvileSlutt = slutt.addingTimeInterval(15) } label: { Text("+15 s").fixedSize() }
                            }
                            let hopp = Button { lager.hvileSlutt = nil } label: { KnappEtikett(tekst: "Hopp over hvile", symbol: "forward.end", hoyde: 22) }
                            ViewThatFits(in: .horizontal) {
                                HStack { justering; hopp }
                                VStack(alignment: .leading) { justering; hopp }
                            }
                            .font(.caption).buttonStyle(.bordered)
                        }
                    }
                }
            }
        }
    }

    private func resten(_ o: Okt) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Resten av økta").font(.caption).foregroundStyle(Farge.dempet).padding(.bottom, 6)
            ForEach(Array(o.ovelser.enumerated()), id: \.element.id) { i, ov in
                Button { lager.velgOvelse(i) } label: {
                    HStack {
                        if ov.gruppe != nil { Rectangle().fill(Farge.handling).frame(width: 3) }
                        Ovelsesbilde(navn: ov.navn, hoyde: 36)
                        Image(systemName: ov.erFerdig ? "checkmark.circle.fill" : i == o.aktiv ? "circle.inset.filled" : "circle")
                            .foregroundStyle(ov.erFerdig ? Farge.kropp : i == o.aktiv ? Farge.handling : Farge.dempet)
                        Text((ov.gruppe.map { g in "\(g)\((o.ovelser.indices.filter { o.ovelser[$0].gruppe == g }.firstIndex(of: i) ?? 0) + 1) " } ?? "") + ov.navn)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(ov.sett.count) × \(ov.mal.reps) · \(Format.kg(ov.mal.kg)) kg").font(.caption).foregroundStyle(Farge.dempet)
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider().overlay(Farge.strek)
            }
            Button { velger = .leggTil } label: {
                Label("Legg til øvelse", systemImage: "plus").font(.subheadline).padding(.vertical, 10)
            }
            .tint(Farge.handling)
            if !o.endringer.isEmpty {
                Text("Coachen har justert: " + o.endringer.suffix(3).map(\.tekst).joined(separator: " · "))
                    .font(.caption).foregroundStyle(Farge.coach).padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func tall(_ verdi: String, _ enhet: String, farge: Color, minus: @escaping () -> Void, pluss: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verdi)
                .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                .foregroundStyle(farge)
                .contentTransition(.numericText())
            HStack(spacing: 6) {
                Text(enhet).font(.caption).foregroundStyle(Farge.dempet)
                Button(action: minus) { Image(systemName: "minus") }.accessibilityLabel("Mindre \(enhet)")
                Button(action: pluss) { Image(systemName: "plus") }.accessibilityLabel("Mer \(enhet)")
            }
            .buttonStyle(.bordered).controlSize(.mini)
        }
        .fixedSize()
    }

    private func knapp(_ tekst: String, _ symbol: String, _ handling: @escaping () -> Void) -> some View {
        Button(action: handling) {
            Label(tekst, systemImage: symbol)
                .font(.subheadline)
                .fixedSize()
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Farge.kort2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// «Usikker?»: tre ting å tenke på, hva han har klart før, og en vei ut.
struct UsikkerArk: View {
    @EnvironmentObject var lager: Lager
    @EnvironmentObject var coach: Coach
    @Environment(\.dismiss) var lukk
    @ObservedObject private var bilder = Illustrasjoner.delt

    var body: some View {
        let ov = lager.aktiv?.aktivOvelse
        let tidligere = lager.okter.filter { $0.ovelser.contains { $0.navn.lowercased() == ov?.navn.lowercased() } }
        let kg = tidligere.flatMap(\.ovelser).filter { $0.navn.lowercased() == ov?.navn.lowercased() }.flatMap(\.ferdigeSett)
            .reduce(0.0) { $0 + $1.kg * Double($1.reps) }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let navn = ov?.navn { Ovelsesbilde(navn: navn, hoyde: 280); VideoKnapp(navn: navn) }
                    Kort {
                        Label {
                            Text(tidligere.isEmpty
                                 ? "Første gang er det helt vanlig å være usikker. Start lett, ingen ser på deg så mye som det føles."
                                 : "Du har gjort denne \(tidligere.count) \(tidligere.count == 1 ? "gang" : "ganger") før og løftet \(Format.tonn(kg)) på den. Du kan dette.")
                            .fixedSize(horizontal: false, vertical: true)
                        } icon: { Image(systemName: "heart").foregroundStyle(Farge.kropp) }
                    }
                    if let tips = ov?.tips, !tips.isEmpty {
                        Kort { Label(tips, systemImage: "lightbulb").fixedSize(horizontal: false, vertical: true) }
                    }
                    Button {
                        coach.spor("Jeg er usikker på \(ov?.navn ?? "øvelsen"). Gi meg tre korte ting å tenke på for teknikken, og ro meg ned.")
                        lukk()
                    } label: { Kort(farge: Farge.coachBunn) { Label("Spør coachen om teknikken", systemImage: "sparkles").foregroundStyle(Farge.coach) } }
                    .buttonStyle(.plain)
                    Button {
                        coach.spor("Jeg er usikker på \(ov?.navn ?? "øvelsen") og vil heller gjøre noe roligere og tryggere for de samme musklene.")
                        lukk()
                    } label: { Kort { Label("Bytt til noe roligere", systemImage: "arrow.left.arrow.right") } }
                    .buttonStyle(.plain)
                    // Søket bare når øvelsen ikke har en video («Se video» øverst): aldri to knapper for det samme
                    if let navn = ov?.navn, bilder.videoURL(for: navn) == nil, let url = URL(string: "https://www.youtube.com/results?search_query=" +
                                                           (navn + " teknikk").addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!) {
                        Link(destination: url) { Kort { Label("Se hvordan det gjøres (YouTube)", systemImage: "play.rectangle") } }
                    }
                }
                .padding(16)
            }
            .background(Farge.bakgrunn)
            .navigationTitle(ov?.navn ?? "Usikker")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { lukk() } label: { Label("Lukk", systemImage: "xmark") } } }
        }
        .presentationDetents([.medium, .large])
    }
}

struct HeleOkta: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) var lukk
    var body: some View {
        NavigationStack {
            List {
                if let o = lager.aktiv {
                    ForEach(Array(o.ovelser.enumerated()), id: \.element.id) { i, ov in
                        Section(ov.navn) {
                            ForEach(ov.sett) { s in
                                HStack {
                                    Image(systemName: s.ferdig ? "checkmark.circle.fill" : "circle").foregroundStyle(s.ferdig ? Farge.kropp : Farge.dempet)
                                    Text("\(Format.kg(s.kg)) kg × \(s.reps)")
                                    if !s.merknad.isEmpty { Text(s.merknad).font(.caption).foregroundStyle(Farge.dempet) }
                                    if s.rekord { Image(systemName: "trophy").foregroundStyle(Farge.rekord) }
                                }
                            }
                            Button("Gå til \(ov.navn)") { lager.velgOvelse(i); lukk() }
                        }
                    }
                }
            }
            .navigationTitle("Hele økta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { lukk() } label: { Label("Lukk", systemImage: "xmark") } } }
        }
    }
}
