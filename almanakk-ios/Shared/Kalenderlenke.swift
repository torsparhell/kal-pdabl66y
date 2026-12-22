import Foundation

/// Lenkene fra widgetene til appen (almanakk://…). Samme kode lager og leser dem, på iPhone og Mac.
enum Kalenderlenke: Equatable {
    case ny
    case iDag
    /// Trykk på en hendelse i widgeten åpner den (Tor 7.12.2026)
    case hendelse(id: String, dato: Date?)

    init?(_ url: URL) {
        guard url.scheme == "almanakk" else { return nil }
        switch url.host {
        case "new": self = .ny
        case "today": self = .iDag
        case "event":
            guard let deler = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
                  let id = deler.first(where: { $0.name == "id" })?.value else { return nil }
            let sek = deler.first { $0.name == "dato" }?.value.flatMap(Double.init)
            self = .hendelse(id: id, dato: sek.map(Date.init(timeIntervalSince1970:)))
        default: return nil
        }
    }

    var url: URL {
        var c = URLComponents()
        c.scheme = "almanakk"
        switch self {
        case .ny: c.host = "new"
        case .iDag: c.host = "today"
        case .hendelse(let id, let dato):
            c.host = "event"
            c.queryItems = [URLQueryItem(name: "id", value: id)]
                + (dato.map { [URLQueryItem(name: "dato", value: String(Int($0.timeIntervalSince1970)))] } ?? [])
        }
        return c.url ?? URL(string: "almanakk://today")!
    }
}
