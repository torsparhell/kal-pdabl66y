import Foundation

/// Skjermbilderunde 25.12.2026 – finnes bare i grenen skjermbilder/almanakk. Startes med «-skjermbilde <navn>».
/// Bare oppdiktede data, ingen nett, ingen innlogging.
enum Skjermtest {
    static let navn: String = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-skjermbilde"), a.indices.contains(i + 1) else { return "" }
        return a[i + 1]
    }()
    static var på: Bool { !navn.isEmpty }
    static var bunn: Bool { navn.hasSuffix("-bunn") }
    static let dagVarsel = Notification.Name("skjermtest.dag")
    static let rullVarsel = Notification.Name("skjermtest.rull")
}

/// Alle nettkall stoppes i testen
final class SkjermtestIngenNett: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}

enum SkjermtestTekst {
    static var sok: String { Skjermtest.navn == "sok-treff" ? "møte" : Skjermtest.navn == "sok-ingen" ? "xyzzy" : "" }
}
