import SwiftUI
import PDFKit

/// Skriv ut visningen du står i – dag, uke eller måned (Liste: måneden øverst i lista) (Arkiv → Skriv ut, ⌘P, 12.12.2026).
///
/// Samme mønster som utskrift i Brev for Mac: lag en PDF og gi den til systemets utskriftsvindu
/// (der ligger også «Lagre som PDF»). Skjermvisningene ruller og er laget for mus, så utskriften har sin
/// egen enkle side med bare tekst og streker: tittelen øverst, og hendelsene per dag under.
/// Siden blir så høy som innholdet trenger og krympes til arket, så ingen tittel kuttes.
@MainActor
enum KalenderUtskrift {
    struct Linje: Identifiable {
        let id: String
        let tid: String?
        let tittel: String
        let sted: String?
        let farge: Color
        let heldags: Bool
    }

    struct Dag: Identifiable {
        let id: Date
        let linjer: [Linje]
        /// Usant for dagene i månedsvisningen som hører til måneden før eller etter
        let iPerioden: Bool
    }

    static func skrivUt(ui: MacUI, calendar: CalendarStore) {
        let visning = ui.visning == .liste ? .maaned : ui.visning
        let side = UtskriftSide(tittel: ui.tittel, sett: calendar.activeSetName,
                                uker: uker(visning, ui: ui, calendar: calendar), visning: visning)
        let renderer = ImageRenderer(content: side)
        let data = NSMutableData()
        renderer.render { størrelse, tegn in
            var boks = CGRect(origin: .zero, size: størrelse)
            guard let mottak = CGDataConsumer(data: data as CFMutableData),
                  let pdf = CGContext(consumer: mottak, mediaBox: &boks, nil) else { return }
            pdf.beginPDFPage(nil)
            tegn(pdf)
            pdf.endPDFPage()
            pdf.closePDF()
        }
        guard let doc = PDFDocument(data: data as Data) else {
            calendar.error = "Utskriften kunne ikke lages."
            return
        }
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo.shared
        info.jobDisposition = .spool
        info.orientation = visning == .dag ? .portrait : .landscape
        doc.printOperation(for: info, scalingMode: .pageScaleToFit, autoRotate: true)?.run()
    }

    /// Dagene som skrives ut, uke for uke (dag: én dag, uke: sju dager, måned: alle ukene som berører måneden)
    private static func uker(_ visning: Visning, ui: MacUI, calendar: CalendarStore) -> [[Dag]] {
        switch visning {
        case .dag:
            return [[dag(ui.dato, calendar: calendar, iPerioden: true)]]
        case .uke:
            let man = CalendarMath.monday(of: ui.dato)
            return [(0..<7).map { dag(CalendarMath.add(.day, $0, to: man), calendar: calendar, iPerioden: true) }]
        case .maaned, .liste:
            let start = CalendarMath.startOfMonth(ui.synligMåned ?? ui.dato)
            let neste = CalendarMath.add(.month, 1, to: start)
            var man = CalendarMath.monday(of: start)
            var ut: [[Dag]] = []
            while man < neste && ut.count < 6 {
                ut.append((0..<7).map { i in
                    let d = CalendarMath.add(.day, i, to: man)
                    return dag(d, calendar: calendar, iPerioden: CalendarMath.sameMonth(d, start))
                })
                man = CalendarMath.add(.day, 7, to: man)
            }
            return ut
        }
    }

    private static func dag(_ dato: Date, calendar: CalendarStore, iPerioden: Bool) -> Dag {
        let start = CalendarMath.cal.startOfDay(for: dato)
        let slutt = CalendarMath.add(.day, 1, to: start)
        let klokke = DateFormatter()
        klokke.locale = Locale(identifier: "nb_NO")
        klokke.dateFormat = "HH:mm"
        let hendelser = calendar.events(on: start).sorted {
            if $0.allDay != $1.allDay { return $0.allDay }
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.title < $1.title
        }
        let linjer = hendelser.map { e -> Linje in
            var tid: String?
            if !e.allDay {
                let starterHer = e.start >= start
                let slutterHer = e.end <= slutt
                if starterHer && slutterHer {
                    tid = klokke.string(from: e.start) + "–" + klokke.string(from: e.end)
                } else if starterHer {
                    tid = "fra " + klokke.string(from: e.start)
                } else if slutterHer {
                    tid = "til " + klokke.string(from: e.end)
                }
            }
            return Linje(id: e.id, tid: tid, tittel: e.title.isEmpty ? "Uten tittel" : e.title,
                         sted: (e.location?.isEmpty == false) ? e.location : nil,
                         farge: calendar.calendar(e.calendarKey)?.color ?? Color.gray, heldags: e.allDay)
        }
        return Dag(id: start, linjer: linjer, iPerioden: iPerioden)
    }
}

/// Siden som skrives ut. Bare tekst, former og faste farger, så den tegnes likt uansett lyst eller mørkt utseende.
private struct UtskriftSide: View {
    let tittel: String
    let sett: String
    let uker: [[KalenderUtskrift.Dag]]
    let visning: Visning

    private var bredde: CGFloat { visning == .dag ? 620 : 1040 }
    private var minsteHøyde: CGFloat {
        switch visning {
        case .dag: return 640
        case .uke: return 520
        case .maaned, .liste: return 96
        }
    }
    private var skrift: CGFloat { visning == .dag ? 13 : visning == .uke ? 10 : 9 }
    private let strek = Color(white: 0.6)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(tittel).font(.system(size: 24, weight: .bold))
                Spacer(minLength: 12)
                Text(sett).font(.system(size: 11)).foregroundColor(Color(white: 0.35))
            }
            VStack(spacing: 0) {
                if visning != .dag {
                    HStack(spacing: 0) {
                        Color.clear.frame(width: 26, height: 1)
                        ForEach(["man.", "tir.", "ons.", "tor.", "fre.", "lør.", "søn."], id: \.self) { d in
                            Text(d)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Color(white: 0.35))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.leading, 5)
                        }
                    }
                    .padding(.bottom, 4)
                }
                ForEach(uker.indices, id: \.self) { i in
                    ukeRad(uker[i])
                }
            }
        }
        .padding(28)
        .frame(width: bredde, alignment: .topLeading)
        .foregroundColor(.black)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }

    private func ukeRad(_ dager: [KalenderUtskrift.Dag]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            if visning != .dag, let første = dager.first {
                Text("\(CalendarMath.weekNumber(første.id))")
                    .font(.system(size: 9))
                    .foregroundColor(Color(white: 0.45))
                    .frame(width: 26, alignment: .center)
                    .padding(.top, 6)
            }
            ForEach(dager) { dag in
                celle(dag)
                    .frame(maxWidth: .infinity, minHeight: minsteHøyde, maxHeight: .infinity, alignment: .topLeading)
                    .border(strek, width: 0.5)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func celle(_ dag: KalenderUtskrift.Dag) -> some View {
        VStack(alignment: .leading, spacing: visning == .dag ? 9 : 3) {
            if visning != .dag {
                Text(dagTekst(dag.id))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(dag.iPerioden ? .black : Color(white: 0.55))
            }
            if dag.linjer.isEmpty && visning == .dag {
                Text("Ingen hendelser").font(.system(size: skrift)).foregroundColor(Color(white: 0.45))
            }
            ForEach(dag.linjer) { linje in
                linjeRad(linje)
            }
        }
        .opacity(dag.iPerioden ? 1 : 0.6)
        .padding(visning == .dag ? 14 : 5)
    }

    private func linjeRad(_ l: KalenderUtskrift.Linje) -> some View {
        HStack(alignment: .top, spacing: 4) {
            // Heldags: firkant. Med klokkeslett: prikk. Begge i kalenderens farge.
            RoundedRectangle(cornerRadius: l.heldags ? 1.5 : skrift / 4)
                .fill(l.farge)
                .frame(width: skrift / 2, height: skrift / 2)
                .padding(.top, skrift * 0.3)
            VStack(alignment: .leading, spacing: 1) {
                if let tid = l.tid {
                    Text(tid).font(.system(size: skrift - 1)).foregroundColor(Color(white: 0.35))
                }
                Text(l.tittel)
                    .font(.system(size: skrift, weight: l.heldags ? .semibold : .regular))
                    .fixedSize(horizontal: false, vertical: true)
                if visning != .maaned, let sted = l.sted {
                    Text(sted)
                        .font(.system(size: skrift - 1))
                        .foregroundColor(Color(white: 0.35))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// «12» – og «1. jan.» den første i måneden, som på skjermen
    private func dagTekst(_ d: Date) -> String {
        guard CalendarMath.day(d) == 1 else { return "\(CalendarMath.day(d))" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "d. MMM"
        return f.string(from: d)
    }
}
