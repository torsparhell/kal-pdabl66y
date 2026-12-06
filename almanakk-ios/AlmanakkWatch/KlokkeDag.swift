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
                Text(hendelse.title)
                    .font(.headline)
                    .lineLimit(2)
                Text(hendelse.allDay ? "Hele dagen" : KlokkeFormat.tidsrom(hendelse))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if let sted = hendelse.location, !sted.isEmpty {
                    Text(sted)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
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
                Label(når, systemImage: "clock")
                    .font(.footnote)
                if let sted = hendelse.location, !sted.isEmpty {
                    Label(sted, systemImage: "mappin.and.ellipse")
                        .font(.footnote)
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
