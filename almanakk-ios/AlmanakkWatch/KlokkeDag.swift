import SwiftUI

/// Dagen du trykket på: hendelsene som en liste, som dagsarket i appen
struct KlokkeDag: View {
    let dag: Date
    let snap: WidgetSnapshot
    @EnvironmentObject var mottak: KlokkeMottak

    var body: some View {
        let liste = snap.synlige(sett: mottak.sett)
            .filter { $0.gjelder(dag) }
            .sorted { ($0.erBånd ? 0 : 1, $0.start) < ($1.erBånd ? 0 : 1, $1.start) }
        List {
            if liste.isEmpty {
                Text("Ingen hendelser")
                    .foregroundStyle(.secondary)
            }
            ForEach(liste) { e in
                NavigationLink {
                    KlokkeHendelse(hendelse: e, snap: snap)
                } label: {
                    KlokkeRad(hendelse: e, snap: snap)
                }
            }
        }
        .navigationTitle(KlokkeFormat.kortDag.string(from: dag).capitalized)
    }
}

struct KlokkeRad: View {
    let hendelse: WidgetSnapshot.Event
    let snap: WidgetSnapshot

    var body: some View {
        HStack(spacing: 6) {
            Capsule()
                .fill(Color(widgetHex: snap.hex(for: hendelse.calendarKey)))
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    if hendelse.jobbAvvik != nil {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            .accessibilityLabel("Endret i TPO")
                    }
                    Text(hendelse.title)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)   // hele tittelen, aldri «…»
                }
                Text(hendelse.allDay ? "Hele dagen" : KlokkeFormat.tidsrom(hendelse))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if let sted = hendelse.location, !sted.isEmpty {
                    Text(sted)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

/// Hendelseskortet på klokka (bare visning – endringer gjøres på iPhonen)
struct KlokkeHendelse: View {
    let hendelse: WidgetSnapshot.Event
    let snap: WidgetSnapshot

    var body: some View {
        let hex = snap.hex(for: hendelse.calendarKey)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(hendelse.title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(KlokkeTema.lysTekst(hex))
                    .frame(maxWidth: .infinity, alignment: .leading)
                // Vakter med tidslinje fra Jobb viser bare TPO-tidene, ikke kalendertidene (Tor 7.12.2026)
                if hendelse.jobbPunkter == nil {
                    Label(når, systemImage: "clock")
                        .font(.footnote)
                }
                if let sted = hendelse.location, !sted.isEmpty {
                    Label(sted, systemImage: "mappin.and.ellipse")
                        .font(.footnote)
                }
                // Vakt i jobbkalenderen: detaljene fra Jobb, med endringer som ikke er kvittert øverst (Tor 7.12.2026)
                if let avvik = hendelse.jobbAvvik, !avvik.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Label("Endret i TPO", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.weight(.semibold))
                        Text("Ikke kvittert i Jobb")
                            .font(.caption2.weight(.semibold))
                        ForEach(avvik, id: \.self) { Text($0).font(.caption2) }
                    }
                    .foregroundStyle(.orange)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                }
                if let punkter = hendelse.jobbPunkter, !punkter.isEmpty {
                    KlokkeVaktTidslinje(punkter: punkter)
                } else if let jobb = hendelse.jobb, !jobb.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(jobb.enumerated()), id: \.offset) { i, linje in
                            Text(linje)
                                .font(linje.hasPrefix("Dagsverk") ? .footnote.weight(.semibold) : .caption2)
                                .foregroundStyle(linje.hasPrefix("Dagsverk") ? Color.primary : Color.secondary)
                                .monospacedDigit()
                                .padding(.top, linje.hasPrefix("Dagsverk") && i > 0 ? 4 : 0)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let navn = snap.kalendernavn(hendelse.calendarKey) {
                    Label {
                        Text(navn)
                    } icon: {
                        Image(systemName: "circle.fill").foregroundStyle(Color(widgetHex: hex))
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(KlokkeFormat.kortDag.string(from: hendelse.start).capitalized)
    }

    private var når: String {
        if hendelse.allDay {
            let siste = hendelse.end.addingTimeInterval(-1)
            if KlokkeFormat.cal.isDate(hendelse.start, inSameDayAs: siste) { return "Hele dagen" }
            return "Hele dagen til " + KlokkeFormat.kortDag.string(from: siste)
        }
        if KlokkeFormat.cal.isDate(hendelse.start, inSameDayAs: hendelse.end) {
            return KlokkeFormat.tidsrom(hendelse)
        }
        return KlokkeFormat.tid.string(from: hendelse.start) + " – "
            + KlokkeFormat.kortDag.string(from: hendelse.end) + " " + KlokkeFormat.tid.string(from: hendelse.end)
    }
}

/// Vakta som tidslinje (Tor 7.12.2026, skisse B): tidene i en kolonne til venstre, pass dempet,
/// kjøring uthevet, slutt til slutt. Er vakta i dag, står neste oppgave med blå tid og «Neste: … om …» under.
struct KlokkeVaktTidslinje: View {
    let punkter: [WidgetSnapshot.JobbPunkt]

    var body: some View {
        TimelineView(.everyMinute) { kontekst in
            let nå = kontekst.date
            let neste = punkter.firstIndex { !$0.slutt && ($0.tid ?? .distantPast) > nå }
            let iDag = punkter.contains { $0.tid.map { KlokkeFormat.cal.isDate($0, inSameDayAs: nå) } ?? false }
            VStack(alignment: .leading, spacing: 4) {
              VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(punkter.enumerated()), id: \.offset) { i, p in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(p.tid.map { KlokkeFormat.tid.string(from: $0) } ?? "")
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(iDag && i == neste ? KlokkeTema.accent : .secondary)
                            .frame(width: 40, alignment: .leading)
                        Text(p.tekst)
                            .font(p.kjøring ? .footnote.weight(.semibold) : .footnote)
                            .foregroundStyle(p.kjøring || p.slutt ? Color.primary : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
              }
              // Tynn strek mellom tidene og oppgavene, som en tidslinje
              .overlay(alignment: .leading) {
                  Rectangle().fill(Color.gray.opacity(0.4)).frame(width: 1).offset(x: 43)
              }
                if iDag, let i = neste, let tid = punkter[i].tid {
                    Text("Neste: \(punkter[i].tekst) \(KlokkeFormat.om(tid.timeIntervalSince(nå)))")
                        .font(.caption2)
                        .foregroundStyle(KlokkeTema.accent)
                        .padding(.top, 2)
                }
            }
            .padding(.leading, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Velg kalendersett på klokka. Smart Stack-widgeten følger samme valg.
struct SettVelger: View {
    @EnvironmentObject var mottak: KlokkeMottak
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let snap = mottak.snapshot
        let aktivt = snap?.sets.first(where: { $0.id == snap?.activeSetID })?.name
        NavigationStack {
            List {
                rad("Som på iPhonen", undertittel: aktivt ?? "Alle kalendere", id: nil)
                rad("Alle kalendere", undertittel: nil, id: "all")
                if let sett = snap?.sets, !sett.isEmpty {
                    Section("Kalendersett") {
                        ForEach(sett, id: \.id) { s in
                            rad(s.name, undertittel: nil, id: s.id)
                        }
                    }
                }
            }
            .navigationTitle("Kalendersett")
        }
        .sensoryFeedback(.selection, trigger: mottak.sett)
    }

    private func rad(_ tittel: String, undertittel: String?, id: String?) -> some View {
        Button {
            mottak.sett = id
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(tittel)
                    if let undertittel {
                        Text(undertittel).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                if mottak.sett == id {
                    Image(systemName: "checkmark")
                        .foregroundStyle(KlokkeTema.accent)
                        .accessibilityLabel("Valgt")
                }
            }
        }
    }
}
