import SwiftUI

/// Tegningen bak profilknappen (Tor 28.12.2026). Motivet hører til profilen: Tor har fjell, sol og tog, Elisabeth måne,
/// flaggermus og gravsteiner. Bunnen er fargen som er valgt på profilsiden, så resten er lagt oppå i hvitt og svart.
struct ProfilTegning: View {
    let profil: String
    let farge: ProfilUtseende.Farge

    var body: some View {
        ZStack {
            Rectangle().fill(farge.bunn)
            LinearGradient(colors: [.black.opacity(0.18), .clear, .white.opacity(0.10)], startPoint: .top, endPoint: .bottom)
            Canvas { c, str in
                // Tegnet i 230 × 56 og festet til høyre kant, så navnet får plassen til venstre
                let s = str.height / 56
                c.translateBy(x: str.width - 230 * s, y: 0)
                c.scaleBy(x: s, y: s)
                let venstre = -max(0, str.width / s - 230)
                if profil == "Tor" { Self.fjell(&c, fra: venstre) } else { Self.natt(&c, fra: venstre, rosa: farge.tekst) }
            }
            // Toner ut mot navnet
            .mask { LinearGradient(stops: [.init(color: .black.opacity(0.25), location: 0), .init(color: .black, location: 0.5)], startPoint: .leading, endPoint: .trailing) }
        }
        .accessibilityHidden(true)
    }

    private static func form(_ p: [(Double, Double)]) -> Path {
        var v = Path()
        v.addLines(p.map { CGPoint(x: $0.0, y: $0.1) })
        v.closeSubpath()
        return v
    }

    private static func fjell(_ c: inout GraphicsContext, fra: Double) {
        let sol = Color(red: 1, green: 0.84, blue: 0.36)
        c.fill(Path(ellipseIn: CGRect(x: 74, y: 1, width: 34, height: 34)), with: .color(sol.opacity(0.25)))
        c.fill(Path(ellipseIn: CGRect(x: 80, y: 7, width: 22, height: 22)), with: .color(sol))
        // Fjellene bak og foran, med snø på toppene
        c.fill(form([(30, 46), (70, 18), (92, 32), (124, 8), (168, 46)]), with: .color(.black.opacity(0.22)))
        c.fill(form([(110, 46), (160, 12), (186, 30), (204, 20), (240, 46)]), with: .color(.black.opacity(0.36)))
        c.fill(form([(124, 8), (112.8, 16.4), (119, 15), (124, 19), (129, 14.5), (134, 16.6)]), with: .color(.white.opacity(0.85)))
        c.fill(form([(160, 12), (148, 20.2), (155, 19), (160, 23), (165, 18.5), (172, 20.3)]), with: .color(.white.opacity(0.9)))
        // Bakken, sviller og skinner i hele bredden
        c.fill(Path(CGRect(x: fra, y: 45, width: 230 - fra, height: 11)), with: .color(.black.opacity(0.42)))
        for x in stride(from: 226.0, to: fra, by: -9) { c.fill(Path(CGRect(x: x, y: 49.5, width: 5, height: 3.5)), with: .color(.white.opacity(0.28))) }
        c.fill(Path(CGRect(x: fra, y: 48, width: 230 - fra, height: 1.4)), with: .color(.white.opacity(0.75)))
        // Toget: to vogner og en lang, skrå front mot venstre
        var tog = Path()
        tog.move(to: CGPoint(x: 222, y: 28))
        tog.addLine(to: CGPoint(x: 128, y: 28))
        tog.addQuadCurve(to: CGPoint(x: 104, y: 42), control: CGPoint(x: 113, y: 29))
        tog.addQuadCurve(to: CGPoint(x: 107, y: 45), control: CGPoint(x: 103, y: 45))
        tog.addLine(to: CGPoint(x: 222, y: 45))
        tog.closeSubpath()
        c.fill(tog, with: .color(.white))
        c.fill(form([(119, 31.5), (128, 31.5), (128, 37), (112, 37)]), with: .color(.black.opacity(0.75)))
        for x in stride(from: 133.0, through: 211, by: 11) where x != 166 {
            c.fill(Path(roundedRect: CGRect(x: x, y: 31.5, width: 8, height: 5.5), cornerRadius: 1.5), with: .color(.black.opacity(0.7)))
        }
        c.fill(Path(CGRect(x: 106, y: 40, width: 116, height: 2)), with: .color(Color(red: 0.90, green: 0.32, blue: 0.24)))
        c.fill(Path(CGRect(x: 169.5, y: 28, width: 1.2, height: 17)), with: .color(.black.opacity(0.35)))
        for x in [122.0, 134, 156, 180, 204, 214] { c.fill(Path(ellipseIn: CGRect(x: x, y: 43, width: 6, height: 6)), with: .color(.black.opacity(0.85))) }
        c.fill(Path(ellipseIn: CGRect(x: 105.5, y: 38.4, width: 3.4, height: 2.4)), with: .color(sol))
    }

    private static func natt(_ c: inout GraphicsContext, fra: Double, rosa: Color) {
        let måne = Color(red: 1, green: 0.93, blue: 0.82), grå = Color(red: 0.56, green: 0.48, blue: 0.66)
        // Månen: en sigd, tegnet i eget lag så utskjæringen ikke tar med seg bunnen
        c.fill(Path(ellipseIn: CGRect(x: 172, y: -4, width: 46, height: 46)), with: .color(måne.opacity(0.10)))
        c.drawLayer { l in
            l.fill(Path(ellipseIn: CGRect(x: 180, y: 4, width: 30, height: 30)), with: .color(måne))
            l.blendMode = .destinationOut
            l.fill(Path(ellipseIn: CGRect(x: 172, y: 0, width: 27, height: 27)), with: .color(.black))
        }
        let stjerner: [(Double, Double, Double)] = [(24, 12, 3), (58, 24, 2), (88, 8, 3.4), (130, 20, 2.2), (160, 9, 2.8), (222, 10, 2.2)]
        for (x, y, r) in stjerner {
            var p = Path()
            p.move(to: CGPoint(x: x, y: y - r))
            let spisser: [(Double, Double)] = [(r, 0), (0, r), (-r, 0), (0, -r)]
            for (dx, dy) in spisser { p.addQuadCurve(to: CGPoint(x: x + dx, y: y + dy), control: CGPoint(x: x, y: y)) }
            c.fill(p, with: .color(.white.opacity(0.9)))
        }
        flaggermus(c, x: 112, y: 17, b: 24, farge: rosa)
        flaggermus(c, x: 148, y: 27, b: 16, farge: rosa.opacity(0.75))
        flaggermus(c, x: 74, y: 15, b: 13, farge: rosa.opacity(0.55))
        let steiner: [(Double, Double, Double, Double)] = [(98, 33, 13, 18), (124, 29, 16, 20), (154, 34, 12, 16), (202, 32, 15, 18)]
        for (x, y, b, h) in steiner {
            let stein = Path(roundedRect: CGRect(x: x, y: y, width: b, height: h + 6), cornerRadii: .init(topLeading: b / 2, bottomLeading: 0, bottomTrailing: 0, topTrailing: b / 2))
            c.fill(stein, with: .color(grå))
            hjerte(c, x: x + b / 2, y: y + b * 0.42, b: b * 0.42, farge: rosa)
        }
        // Bakketoppen foran steinene
        var bakke = Path()
        bakke.move(to: CGPoint(x: fra, y: 56))
        bakke.addLine(to: CGPoint(x: fra, y: 52))
        bakke.addQuadCurve(to: CGPoint(x: 230, y: 46), control: CGPoint(x: 150, y: 41))
        bakke.addLine(to: CGPoint(x: 230, y: 56))
        bakke.closeSubpath()
        c.fill(bakke, with: .color(Color(red: 0.20, green: 0.13, blue: 0.27)))
    }

    private static func hjerte(_ c: GraphicsContext, x: Double, y: Double, b: Double, farge: Color) {
        var p = Path()
        p.move(to: CGPoint(x: x, y: y + b * 0.8))
        p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x - b, y: y + b * 0.1), control2: CGPoint(x: x - b * 0.4, y: y - b * 0.55))
        p.addCurve(to: CGPoint(x: x, y: y + b * 0.8), control1: CGPoint(x: x + b * 0.4, y: y - b * 0.55), control2: CGPoint(x: x + b, y: y + b * 0.1))
        c.fill(p, with: .color(farge))
    }

    private static func flaggermus(_ c: GraphicsContext, x: Double, y: Double, b: Double, farge: Color) {
        let v = b / 2
        func pkt(_ dx: Double, _ dy: Double) -> CGPoint { CGPoint(x: x + v * dx, y: y + v * dy) }
        var p = Path()
        p.move(to: pkt(-1, -0.35))
        p.addQuadCurve(to: pkt(-0.2, -0.1), control: pkt(-0.45, -0.6))
        p.addLine(to: pkt(-0.16, -0.42))
        p.addLine(to: pkt(0, -0.2))
        p.addLine(to: pkt(0.16, -0.42))
        p.addLine(to: pkt(0.2, -0.1))
        p.addQuadCurve(to: pkt(1, -0.35), control: pkt(0.45, -0.6))
        p.addQuadCurve(to: pkt(0.45, 0.15), control: pkt(0.6, -0.1))
        p.addQuadCurve(to: pkt(0, 0.5), control: pkt(0.12, 0.02))
        p.addQuadCurve(to: pkt(-0.45, 0.15), control: pkt(-0.12, 0.02))
        p.addQuadCurve(to: pkt(-1, -0.35), control: pkt(-0.6, -0.1))
        p.closeSubpath()
        c.fill(p, with: .color(farge))
    }
}
