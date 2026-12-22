import Foundation

/// Været i ord («–4°, sol»), til listevisningen og widgetene på Mac (skissen Tor sa ja til 22.12.2026).
/// Regnes ut fra SF-symbolet fra Yr, som både appen og widgetbildet har.
enum Vaerord {
    static func tekst(ikon: String, hoy: Double) -> String { grader(hoy) + ", " + ord(ikon) }

    static func grader(_ t: Double) -> String {
        let n = Int(t.rounded())
        return (n < 0 ? "–" : "") + "\(abs(n))°"
    }

    static func ord(_ ikon: String) -> String {
        if ikon.contains("bolt") { return "torden" }
        if ikon.contains("snow") { return "snø" }
        if ikon.contains("sleet") { return "sludd" }
        if ikon.contains("heavyrain") { return "mye regn" }
        if ikon.contains("drizzle") { return "lett regn" }
        if ikon.contains("sun.rain") || ikon.contains("moon.rain") { return "regnbyger" }
        if ikon.contains("rain") { return "regn" }
        if ikon.contains("fog") { return "tåke" }
        if ikon.hasPrefix("cloud.sun") || ikon.hasPrefix("cloud.moon") { return "delvis skyet" }
        if ikon.hasPrefix("sun") { return "sol" }
        if ikon.hasPrefix("moon") { return "klart" }
        return "skyet"
    }
}
