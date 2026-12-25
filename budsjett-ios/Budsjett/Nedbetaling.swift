import SwiftUI
import Charts

// Nedbetalingsplanen for ett lån eller kort: når du er gjeldfri og hva rentene koster. Delt mellom iPhone (egen side
// fra Plan) og Mac (ark fra Gjeld i Plan) – flyttet hit fra PlanView.swift 22.12.2026 (likhetsregelen).

struct GjeldView: View {
    let gjeld: Plan.Gjeld
    @State var manedlig: Double = 2000
    @State var renteTekst = ""

    private var saldo: Double { -gjeld.saldo }
    private var rente: Double { tolkRente(renteTekst) ?? gjeld.rente ?? 0 }

    struct Punkt: Identifiable { let dato: Date; let saldo: Double; var id: Date { dato } }

    /// Regner ut nedbetalingen måned for måned med rentes rente.
    private var beregning: (punkter: [Punkt], renter: Double, ferdig: Date?) {
        var s = saldo
        var punkter = [Punkt(dato: Date().forsteIManed, saldo: s)]
        var renter = 0.0
        let r = rente / 100 / 12
        var d = Date().forsteIManed
        for _ in 0..<600 {
            let renteMnd = s * r
            if manedlig <= renteMnd { return (punkter, renter, nil) }
            renter += renteMnd
            s = s + renteMnd - manedlig
            d = d.leggTilManeder(1)
            punkter.append(Punkt(dato: d, saldo: max(0, s)))
            if s <= 0 { return (punkter, renter, d) }
        }
        return (punkter, renter, nil)
    }

    var body: some View {
        #if os(macOS)
        Form { innhold(beregning) }
            .formStyle(.grouped)
            .navigationTitle(gjeld.navn)
            .onAppear { fyll() }
        #else
        List { innhold(beregning) }
            .listStyle(.insetGrouped)
            .navigationTitle(gjeld.navn)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { fyll() }
        #endif
    }

    @ViewBuilder private func innhold(_ b: (punkter: [Punkt], renter: Double, ferdig: Date?)) -> some View {
        Section {
            LabeledContent("Gjenstår", value: Fmt.belop(saldo)).monospacedDigit()
            HStack {
                Text("Effektiv rente")
                Spacer()
                TextField("Effektiv rente", text: $renteTekst, prompt: Text(gjeld.rente.map { "\($0)" } ?? "f.eks. 22,5"))
                    .labelsHidden()
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .multilineTextAlignment(.trailing).frame(maxWidth: 100)
                Text("%")
            }
        }
        Section {
            VStack(alignment: .leading) {
                LabeledContent("Nedbetaling i måneden", value: Fmt.belop(manedlig)).monospacedDigit()
                Slider(value: $manedlig, in: 500...max(5000, min(30000, saldo)), step: 250)
            }
            if let f = b.ferdig {
                LabeledContent("Gjeldfri", value: f.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "nb_NO"))))
                LabeledContent("Renter totalt", value: Fmt.belop(b.renter)).monospacedDigit()
            } else {
                Text("Beløpet dekker ikke rentene. Øk nedbetalingen.").foregroundStyle(.orange)
            }
        } footer: {
            Text("Budsjetter beløpet i kategorien «Nedbetaling forbrukslån» hver måned, så ser du at gjelda går ned uten å logge inn i banken.")
        }
        if b.punkter.count > 1 {
            Section {
                Chart(b.punkter) { p in
                    AreaMark(x: .value("Måned", p.dato), y: .value("Gjeld", p.saldo))
                        .foregroundStyle(Color.accentColor.opacity(0.25))
                    LineMark(x: .value("Måned", p.dato), y: .value("Gjeld", p.saldo))
                }
                // Hele kroner: uten denne sto store lån som «3,0E6»
                .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { Text(Fmt.kolonne(v.as(Double.self) ?? 0)) } } }
                .frame(height: 180)
                .padding(.vertical, 6)
            }
        }
    }

    private func fyll() {
        if let r = gjeld.rente { renteTekst = r.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "nb_NO"))) }
        manedlig = min(max(500, (saldo / 24 / 250).rounded(.up) * 250), max(5000, min(30000, saldo)))
    }
}
