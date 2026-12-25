import Charts
import SwiftUI

/// Økt ferdig: et kort han har lyst til å vise fram (som Any Distance), styrkescore, coachens fortelling og følelsen.
struct FerdigSkjerm: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) var lukk
    @State var folelse = "Bra"
    @State var sagt = ""
    @State var deles = UserDefaults.standard.bool(forKey: "delMedVenner")
    // Det han skriver her, tas vare på til økta er lagret: også ved «Tilbake til økta» og når appen lukkes
    @AppStorage("ferdig.okt") private var kladdOkt = ""
    @AppStorage("ferdig.sagt") private var kladdSagt = ""
    @AppStorage("ferdig.folelse") private var kladdFolelse = ""
    @State var delebilde: Image?
    @Environment(\.accessibilityReduceMotion) var reduserBevegelse
    @Environment(\.dynamicTypeSize) private var skrift

    var body: some View {
        NavigationStack {
            ScrollView {
                if let o = lager.aktiv {
                    VStack(alignment: .leading, spacing: 12) {
                        Resultatkort(okt: o)
                        score
                        Kort(farge: Farge.coachBunn) {
                            Label {
                                if let t = o.oppsummering {
                                    Text(t).fixedSize(horizontal: false, vertical: true)
                                } else if lager.oppsummeres.contains(o.id) {
                                    HStack(spacing: 8) {
                                        ProgressView().tint(Farge.coach)
                                        Text("Coachen skriver")
                                    }
                                } else {
                                    Text(o.snittHvile.map { "Snitt hvile \(Format.tid($0))." } ?? "Godt jobba.")
                                }
                            } icon: {
                                Image(systemName: "sparkles").foregroundStyle(Farge.coach)
                                    .symbolEffect(.bounce, value: o.oppsummering)
                            }
                            .font(.subheadline)
                            .animation(reduserBevegelse ? nil : .easeInOut(duration: 0.3), value: o.oppsummering)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Hvordan føltes det?").font(.caption).foregroundStyle(Farge.dempet)
                            Valg(alternativer: ["Tungt", "Bra", "Lett"], valgt: $folelse)
                            TextField("Si mer til coachen", text: $sagt, axis: .vertical)
                                .lineLimit(1...4)
                                .padding(10)
                                .background(Farge.kort2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        Kort {
                            Toggle(isOn: $deles) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Del med venner")
                                    Text("Bare de du har godtatt ser økta og kan gi kudos").font(.caption).foregroundStyle(Farge.dempet)
                                }
                            }
                            .tint(Farge.handling)
                        }
                        Hovedknapp(tekst: "Lagre økta", symbol: "checkmark") { lagre() }
                    }
                    .padding(16)
                }
            }
            .background(Farge.bakgrunn)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Økt ferdig")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { tilbake() } label: { Label("Tilbake til økta", systemImage: "chevron.backward") }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if let o = lager.aktiv, let bilde = delebilde {
                        ShareLink(item: bilde, preview: SharePreview(o.navn, image: bilde)) { Label("Del bilde", systemImage: "square.and.arrow.up") }
                    }
                    Button { lagre() } label: { Label("Lagre", systemImage: "checkmark") }
                }
            }
            .interactiveDismissDisabled()
            .onAppear(perform: start)
            .onChange(of: sagt) { _, ny in kladdSagt = ny }
            .onChange(of: folelse) { _, ny in kladdFolelse = ny }
        }
    }

    private var score: some View {
        let naa = lager.styrkescore()
        let for14 = lager.styrkescore(per: Date().addingTimeInterval(-14 * 86400))
        let punkter = (0..<8).reversed().map { u in
            Punkt(uke: u, score: lager.styrkescore(per: Date().addingTimeInterval(-Double(u) * 7 * 86400)))
        }
        // Med stor skrift får teksten hele bredden og grafen legges under, så «på 14 dager» ikke brytes opp
        let stor = skrift >= .xxLarge
        let oppsett = stor ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout())
        let tall = Text("\(naa)").font(.title.weight(.bold)).monospacedDigit()
        let endring = naa == for14 ? nil : Text("\(naa > for14 ? "+" : "")\(naa - for14) på 14 dager")
            .font(.subheadline).foregroundStyle(naa > for14 ? Farge.kropp : Farge.dempet)
        return Kort {
            oppsett {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Styrkescore").font(.caption).foregroundStyle(Farge.dempet)
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) { tall; endring?.fixedSize() }
                        VStack(alignment: .leading, spacing: 2) { tall; endring }
                    }
                    Text("Beste 1RM i de fem øvelsene du gjør mest").font(.caption2).foregroundStyle(Farge.dempet)
                }
                if !stor { Spacer() }
                Chart(punkter) { p in
                    LineMark(x: .value("Uke", -p.uke), y: .value("Score", p.score))
                        .foregroundStyle(Farge.kropp)
                        .interpolationMethod(.catmullRom)
                }
                .chartXAxis(.hidden).chartYAxis(.hidden)
                .frame(width: 120, height: 44)
                .accessibilityHidden(true)
            }
        }
    }

    private func start() {
        guard let o = lager.aktiv else { return }
        if o.slutt == nil { lager.avslutt() }
        if kladdOkt == o.id.uuidString {
            sagt = kladdSagt
            if !kladdFolelse.isEmpty { folelse = kladdFolelse }
        } else { kladdOkt = o.id.uuidString; kladdSagt = ""; kladdFolelse = "" }
        guard let ferdig = lager.aktiv else { return }
        delebilde = delbart(ferdig)
        if ferdig.oppsummering == nil { lager.hentOppsummering(ferdig) }
    }

    private func lagre() {
        guard lager.aktiv != nil else { return }   // dobbelttrykk: notatet skal bare lagres én gang
        UserDefaults.standard.set(deles, forKey: "delMedVenner")
        let notat = sagt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notat.isEmpty {
            lager.profil.notater.append("\(Date().formatted(date: .numeric, time: .omitted)): \(notat)")
            if lager.profil.notater.count > 40 { lager.profil.notater.removeFirst() }
            lager.lagreProfil()
        }
        lager.endreAktiv { o in
            o.humor.append(Humor(ord: folelse.lowercased() + (notat.isEmpty ? "" : ": " + notat)))
        }
        lager.lagreFerdig(folelse: folelse, deles: deles)
        kladdOkt = ""; kladdSagt = ""; kladdFolelse = ""
        lukk()
    }

    private func tilbake() {
        lager.angreAvslutt()
    }

    @MainActor private func delbart(_ o: Okt) -> Image? {
        let r = ImageRenderer(content: Resultatkort(okt: o).frame(width: 360).padding(12).background(Farge.bakgrunn))
        r.scale = 3
        return r.uiImage.map { Image(uiImage: $0) }
    }
}

/// Det oransje kortet: kilo løftet, hva det tilsvarer, rekorder, sett og hvile.
struct Resultatkort: View {
    var okt: Okt
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(okt.start.formatted(.dateTime.weekday(.wide))) · \(okt.navn)".uppercased()).font(.caption.weight(.semibold))
                Spacer()
                Image(systemName: "dumbbell.fill")
            }
            Text(Format.tonn(okt.volum))
                .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                .minimumScaleFactor(0.6)
            Text("= \(Format.dyr(okt.volum)), løftet på \(okt.minutter) min").font(.subheadline)
            let rekorder = Text("**\(okt.rekorder)** \(okt.rekorder == 1 ? "rekord" : "rekorder")").fixedSize()
            let sett = Text("**\(okt.antallSett)** sett").fixedSize()
            let hvile = okt.snittHvile.map { Text("**\(Format.tid($0))** hvile").fixedSize() }
            ViewThatFits(in: .horizontal) {
                HStack {
                    rekorder
                    Spacer()
                    sett
                    Spacer()
                    hvile
                }
                VStack(alignment: .leading, spacing: 2) { rekorder; sett; hvile }
            }
            .font(.footnote)
            .padding(.top, 4)
        }
        .foregroundStyle(Farge.paaHandling)
        .padding(16)
        .background(Farge.handling, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct Punkt: Identifiable {
    var uke: Int
    var score: Int
    var id: Int { uke }
}
