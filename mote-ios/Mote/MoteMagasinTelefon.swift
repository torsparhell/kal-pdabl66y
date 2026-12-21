import SwiftUI

// Magasin på iPhone (Tor sa ja 20.12.2026, av som standard – slås på i Innstillinger): Magasin-designet fra Møter på Mac, tilpasset iPhone.
// Velges i Innstillinger → Utseende (standard er Klassisk liste, så ingenting endrer seg før Tor velger det).
// Bare toppen av møtesiden og opptaket endres: sakslista, notatene og resten er de samme radene som før
// (aldri samme side to ganger). Ingen egne linjer øverst eller nederst – alt står i lista og ruller med den.

extension Mote {
    /// «MANDAG 15. FEBRUAR · STYRET» – overlinja i Magasin (Mac og iPhone)
    var magasinOverlinje: String {
        let dag = startDato.map { d in
            return Dato.fUkedagDato.string(from: d)
        } ?? "Uten dato"
        return "\(dag) · \(organKort)".uppercased()
    }

    /// «17:00 · om 3 t 15 min», «17:00 · i morgen», «Var 3. nov. kl. 17:00» – tida i Magasin (Mac og iPhone)
    var magasinTid: String {
        guard let s = startDato else { return "Uten tid" }
        if erHeldag {
            if pagar() || Calendar.current.isDateInToday(s) { return "Hele dagen" }
            if s > .now { let r = Dato.relativ(s); return r.isEmpty ? Dato.kort(s) : "Hele dagen · \(r.lowercased())" }
            return "Var \(Dato.kort(s))"
        }
        let kl = Dato.fKlokke.string(from: s)
        if pagar() { return "Startet \(kl)" }
        let igjen = s.timeIntervalSinceNow
        if igjen > 0 && Calendar.current.isDateInToday(s) {
            let t = Int(igjen) / 3600, m = (Int(igjen) % 3600) / 60
            return "\(kl) · om " + (t > 0 ? "\(t) t \(m) min" : "\(m) min")
        }
        if igjen > 0 {
            let r = Dato.relativ(s)
            return r.isEmpty ? "\(kl) · \(Dato.kort(s))" : "\(kl) · \(r.lowercased())"
        }
        return "Var \(Dato.kort(s)) kl. \(kl)"
    }
}

#if os(iOS)
/// Den mørke indigo toppen: dagen i stor serif, overlinja, tittelen, brikker for tid og sted, og «ta stilling».
struct MagasinToppTelefon: View {
    let mote: Mote
    /// Vedtakssaker uten standpunkt, alle vedtakssaker, og saker som er nye eller endret siden sist
    let uten: Int
    let totalt: Int
    let nye: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .lastTextBaseline, spacing: 14) {
                if let s = mote.startDato {
                    Text(s.formatted(.dateTime.day()))
                        .font(Magasin.serif(56))
                        .monospacedDigit()
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(mote.magasinOverlinje)
                        .font(.caption2.weight(.semibold)).tracking(1.2)
                        .opacity(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(mote.tittel)
                        .font(Magasin.serif(26, .medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // Brikkene brytes til ny linje i stedet for å kuttes (aldri ellipser)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { brikker }
                VStack(alignment: .leading, spacing: 8) { brikker }
            }
            if totalt > 0, mote.erKommende || mote.erUtsatt || mote.pagar() {
                let ferdig = uten == 0
                VStack(alignment: .leading, spacing: 2) {
                    Text(ferdig ? "KLAR TIL MØTET" : "DU MÅ TA STILLING")
                        .font(.caption2.weight(.semibold)).tracking(1)
                    Text(ferdig ? "Alle \(totalt) saker" : (uten == 1 ? "1 sak av \(totalt)" : "\(uten) saker av \(totalt)"))
                        .font(.title3.weight(.semibold))
                    if nye > 0 {
                        Text(nye == 1 ? "1 er ny eller endret siden sist" : "\(nye) er nye eller endret siden sist")
                            .font(.footnote)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.14), in: .rect(cornerRadius: 14))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20).padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Magasin.blekk)
    }

    @ViewBuilder private var brikker: some View {
        if mote.erUtsatt {
            brikke("Utsatt – venter på ny dato", "calendar.badge.clock")
        } else {
            brikke(mote.magasinTid, "clock")
        }
        if let s = mote.sted, !s.isEmpty { brikke(s, "mappin.and.ellipse") }
        if mote.pagar() { brikke("Pågår nå", "dot.radiowaves.left.and.right") }
    }

    private func brikke(_ tekst: String, _ symbol: String) -> some View {
        Label(tekst, systemImage: symbol)
            .font(.footnote)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(.white.opacity(0.16), in: .capsule)
    }
}

/// Den røde opptakstripa, som på Mac: klokka og «Vi er her». Trykk åpner opptaket (der Stopp står øverst med
/// bekreftelse, som før) – stripa har ingen Stopp, så tommelen aldri stopper et opptak ved et uhell.
struct OpptakStripeTelefon: View {
    let saker: [Sak]
    let aapne: () -> Void
    private var o: OpptakStore { OpptakStore.shared }
    private var sisteSak: String? {
        o.aktivt?.notes.last(where: { $0.erSak }).map { String($0.text.dropFirst(4)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: aapne) {
                HStack {
                    Label(Opptak.tid(o.sekunder), systemImage: "record.circle.fill")
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .symbolEffect(.pulse, isActive: true)
                    Spacer()
                    Label("Åpne opptaket", systemImage: "chevron.right")
                        .labelStyle(.titleAndIcon).font(.footnote.weight(.semibold))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Menu {
                ForEach(saker) { s in
                    Button((s.nr.map { "Sak \($0): " } ?? "") + s.tittel) { o.viErHer(s) }
                }
            } label: {
                // Ikke Label: i en knapp med ramme ble den en høy, tom pille (alle-apper-label-hoy-tom-pille).
                // Bilde og tekst side om side, og teksten får bryte over flere linjer (KnappEtikett er alltid én linje).
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "mappin.and.ellipse")
                    Text(sisteSak.map { "Vi er her: \($0)" } ?? "Vi er her: velg sak")
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                .font(.footnote)
            }
            .buttonStyle(.bordered).tint(.white)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 0.64, green: 0.18, blue: 0.18))
    }
}
#endif
