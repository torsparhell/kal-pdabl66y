// Nettet i testene: alle kall gjennom URLSession.shared havner her, og testen bestemmer svaret. Uten svar feiler kallet som
// «uten nett». I tillegg stenger tester/kjor.sh nettet for hele prosessen.
import Foundation
import XCTest

struct NettKall {
    let metode: String, url: URL, kropp: Data
    var sti: String { url.path }
    var json: [String: Any] { (try? JSONSerialization.jsonObject(with: kropp) as? [String: Any]) ?? [:] }
    func sporsmal(_ navn: String) -> String? { URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == navn }?.value }
}

final class FalsktNett: URLProtocol, @unchecked Sendable {
    typealias Svar = (NettKall) throws -> (Int, String)
    nonisolated(unsafe) private static var svar: Svar = { _ in throw URLError(.notConnectedToInternet) }
    nonisolated(unsafe) private static var alle: [NettKall] = []
    private static let las = NSLock()

    /// Kallene hittil, uten feilloggen (app_feil)
    static var kall: [NettKall] { las.withLock { alle.filter { !$0.sti.hasSuffix("/app_feil") } } }
    /// Endringene (ikke lesing), som «PATCH hjem_liste»
    static var endringer: [String] { kall.filter { $0.metode != "GET" }.map { "\($0.metode) \($0.url.lastPathComponent)" } }

    static func sett(_ s: @escaping Svar) { URLProtocol.registerClass(FalsktNett.self); las.withLock { svar = s; alle = [] } }
    static func utenNett() { sett { _ in throw URLError(.notConnectedToInternet) } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        var kropp = request.httpBody ?? Data()
        if let s = request.httpBodyStream {
            s.open(); defer { s.close() }
            var buf = [UInt8](repeating: 0, count: 65536)
            while case let n = s.read(&buf, maxLength: buf.count), n > 0 { kropp.append(buf, count: n) }
        }
        let k = NettKall(metode: request.httpMethod ?? "GET", url: request.url!, kropp: kropp)
        let s = Self.las.withLock { Self.alle.append(k); return Self.svar }
        // På egen tråd, så et tregt svar ikke holder igjen de andre kallene
        DispatchQueue.global().async { self.svar(k, s) }
    }
    private func svar(_ k: NettKall, _ s: Svar) {
        do {
            let (kode, tekst) = try s(k)
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: k.url, statusCode: kode, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(tekst.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
}

/// Norsk tid, uansett hvor maskinen står: «2026-12-31 23:30»
func tid(_ s: String) -> Date {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Europe/Oslo")
    f.dateFormat = s.count > 10 ? "yyyy-MM-dd HH:mm" : "yyyy-MM-dd"
    return f.date(from: s)!
}
func tekst(_ d: Date?) -> String {
    guard let d else { return "nil" }
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Europe/Oslo")
    f.dateFormat = "yyyy-MM-dd HH:mm"
    return f.string(from: d)
}

/// Venter til noe stemmer (høyst fem sekunder)
@MainActor func vent(_ hva: String = "", fil: StaticString = #filePath, linje: UInt = #line, til: @MainActor () -> Bool) async {
    for _ in 0..<250 { if til() { return }; try? await Task.sleep(for: .milliseconds(20)) }
    XCTFail("Ventet for lenge: \(hva)", file: fil, line: linje)
}
