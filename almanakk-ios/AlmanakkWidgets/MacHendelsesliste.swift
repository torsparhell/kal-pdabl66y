#if os(macOS)
import WidgetKit
import SwiftUI

/// «Hendelsesliste» på skrivebordet og i varslingssenteret på Mac (Tor 22.12.2026, skissen «Almanakk Mac: widgeter»).
/// Dataene, lenkene og hva som får plass er de samme som på iPhone (WidgetData.swift); utseendet følger skissen.
struct MacHendelsesliste: View {
    let entry: CalendarEntry
    @Environment(\.widgetFamily) private var family

    private let luft: CGFloat = 5
    private var liten: Bool { family == .systemSmall }

    var body: some View {
        if entry.hasData {
            GeometryReader { geo in
                let forste = entry.days.first { !$0.items.isEmpty }?.items.first
                let toLinjer: (WidgetItem) -> Bool = { $0.kind != .allDay && (family == .systemLarge || (liten && $0 == forste)) }
                // Høydene i punkter: tekstlinje 16, tilleggslinje 15, pluss lufta mellom radene
                let layout = Widgetliste.fyll(entry.days, plass: Int(geo.size.height), hode: 27, linje: 21) { toLinjer($0) ? 36 : 21 }
                VStack(alignment: .leading, spacing: luft) {
                    ForEach(layout.days, id: \.day.id) { del in
                        if del.day.id != layout.days.first?.day.id { Divider() }
                        hode(del.day)
                        if del.day.items.isEmpty {
                            Text("Ingen hendelser").foregroundStyle(.secondary)
                        }
                        ForEach(del.items) { rad($0, toLinjer: toLinjer($0)) }
                    }
                    if layout.hidden > 0 {
                        Text(layout.hidden == 1 ? "1 hendelse til" : "\(layout.hidden) hendelser til")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.body)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .overlay(alignment: .bottomTrailing) { if !liten { nyKnapp } }
                // Klikk et annet sted enn på en hendelse: i dag. Den lille kan ikke ha lenker per rad: første hendelse.
                .widgetURL(liten ? (forste?.lenke ?? Kalenderlenke.iDag.url) : Kalenderlenke.iDag.url)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "calendar").font(.title2).foregroundStyle(.blue)
                Text("Åpne Almanakk én gang, så vises kalenderen her.").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// «Mandag 18. januar» og været; i dag i blått
    private func hode(_ day: WidgetDay) -> some View {
        let idag = WidgetFormat.cal.isDate(day.day, inSameDayAs: entry.date)
        let tekst = (liten ? WidgetFormat.kortDag : WidgetFormat.langDag).string(from: day.day)
        return HStack(spacing: 8) {
            Text(tekst.prefix(1).uppercased() + tekst.dropFirst())
                .fontWeight(.bold)
                .foregroundStyle(idag ? Color.blue : Color.primary)
                .fixedSize()
            Spacer(minLength: 0)
            if !liten, let w = day.weather {
                Text(Vaerord.tekst(ikon: w.icon, hoy: w.high)).foregroundStyle(.secondary).fixedSize()
            }
        }
    }

    @ViewBuilder
    private func rad(_ item: WidgetItem, toLinjer: Bool) -> some View {
        if liten { radInnhold(item, toLinjer: toLinjer) } else {
            Link(destination: item.lenke) { radInnhold(item, toLinjer: toLinjer).contentShape(Rectangle()) }
                .buttonStyle(.plain)
        }
    }

    private func radInnhold(_ item: WidgetItem, toLinjer: Bool) -> some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 2).fill(item.color).frame(width: 4)
            if toLinjer {
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.title).fontWeight(.semibold).utenEllipse()
                    // Stedet bare når hele får plass
                    ViewThatFits(in: .horizontal) {
                        if let sted = item.location, !sted.isEmpty, !liten { Text(item.timeText + " · " + sted).fixedSize() }
                        Text(item.timeText).utenEllipse()
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            } else {
                Text(tid(item) + item.title).fontWeight(.semibold).utenEllipse()
            }
        }
        .foregroundStyle(Color.primary)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// «09:00 » foran navnet, «til 00:30 » når den startet dagen før. Heldags har bare navnet.
    private func tid(_ item: WidgetItem) -> String {
        switch item.kind {
        case .allDay: return ""
        case .ends: return "til " + WidgetFormat.time.string(from: item.end) + " "
        case .timed, .starts: return WidgetFormat.time.string(from: item.start) + " "
        }
    }

    private var nyKnapp: some View {
        let mål: CGFloat = family == .systemLarge ? 44 : 34
        return Link(destination: Kalenderlenke.ny.url) {
            Image(systemName: "plus")
                .font(.title2.weight(.medium))
                .foregroundStyle(.red)
                .frame(width: mål, height: mål)
                .background(Color(nsColor: .windowBackgroundColor), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ny hendelse")
    }
}
#endif
