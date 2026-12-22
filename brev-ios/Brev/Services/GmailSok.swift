import Foundation
import Network

/// Gmails egen søkemotor (X-GM-RAW), den samme som på gmail.com (Tor 22.12.2026: «søker jeg via gmail på nett er det jo
/// instant»). Vanlig IMAP SEARCH TEXT er mye tregere på store kontoer. SwiftMail kan ikke sende X-GM-RAW, så dette er en
/// liten, egen forbindelse som bare kan tre ting: logge inn, åpne en mappe for lesing (EXAMINE) og søke. Den endrer aldri
/// noe på serveren, og bruker Google-innloggingen Brev alt har (ingen nye tillatelser).
actor GmailSok {
    enum Feil: Error { case lukket, avvist(String), forStort }

    private let epost: String
    private let vert: NWEndpoint.Host
    private let port: NWEndpoint.Port
    private let token: @Sendable () async throws -> String
    private var linje: Linje?
    private var mappe: String?
    private var nummer = 0
    private var sistBrukt = Date.distantPast
    private var opptatt = false
    private var venter: [CheckedContinuation<Void, Never>] = []

    init(epost: String, vert: String, port: Int, token: @escaping @Sendable () async throws -> String) {
        self.epost = epost
        self.vert = NWEndpoint.Host(vert)
        self.port = NWEndpoint.Port(rawValue: UInt16(clamping: port)) ?? 993
        self.token = token
    }

    /// UID-ene til treffene, eldste først (slik serveren gir dem)
    func uider(_ spørring: String, i mappe: String) async throws -> [UInt32] {
        await lås()
        defer { låsOpp() }
        try Task.checkCancellation()   // et nyere søk har tatt over mens dette sto i kø
        do {
            return try await søk(spørring, mappe)
        } catch {
            // Serveren svarte nei på selve søket: et nytt forsøk hjelper ikke
            if case Feil.avvist = error { throw error }
            if Task.isCancelled { throw CancellationError() }
            return try await søk(spørring, mappe)   // forbindelsen var gått ut: koble til på nytt, én gang
        }
    }

    func kobleFra() {
        linje?.lukk()
        linje = nil
        mappe = nil
    }

    /// Kobler til på forhånd (når Tor trykker i søkefeltet), så første søk slipper å vente på innloggingen
    func varm() async {
        await lås()
        defer { låsOpp() }
        _ = try? await forbindelse()
    }

    private func lås() async {
        if !opptatt { opptatt = true; return }
        await withCheckedContinuation { venter.append($0) }
    }
    private func låsOpp() {
        if venter.isEmpty { opptatt = false } else { venter.removeFirst().resume() }
    }

    private func søk(_ spørring: String, _ navn: String) async throws -> [UInt32] {
        let l = try await forbindelse()
        do {
            if mappe != navn {
                _ = try await kommando(l, "EXAMINE \(Self.sitert(navn))")
                mappe = navn
            }
            // Søket sendes som «literal» (lengden først), så anførselstegn og norske bokstaver alltid kommer riktig fram
            let svar = try await kommando(l, "UID SEARCH CHARSET UTF-8 X-GM-RAW", literal: Data(spørring.utf8))
            sistBrukt = Date()
            return Self.tolkSøk(svar)
        } catch {
            kobleFra()
            throw error
        }
    }

    private func forbindelse() async throws -> Linje {
        if let linje, Date().timeIntervalSince(sistBrukt) < 240 { return linje }
        kobleFra()
        let nøkkel = try await token()
        let ny = Linje(vert: vert, port: port)
        do {
            try await ny.start()
            _ = try await ny.linje()   // hilsenen
            let sasl = Data("user=\(epost)\u{01}auth=Bearer \(nøkkel)\u{01}\u{01}".utf8).base64EncodedString()
            _ = try await kommando(ny, "AUTHENTICATE XOAUTH2 \(sasl)")
        } catch {
            ny.lukk()
            throw error
        }
        linje = ny
        mappe = nil
        sistBrukt = Date()
        return ny
    }

    /// Sender en kommando og gir de umerkede linjene («* …») tilbake
    private func kommando(_ l: Linje, _ tekst: String, literal: Data? = nil) async throws -> [String] {
        nummer += 1
        let merke = "S\(nummer)"
        var ut = Data("\(merke) \(tekst)".utf8)
        if let literal { ut += Data(" {\(literal.count)}\r\n".utf8) } else { ut += Data("\r\n".utf8) }
        try await l.send(ut)
        var svar: [String] = []
        while true {
            let rad = try await l.linje()
            if rad.hasPrefix("+") {
                // Klar for resten av søket – eller (ved innlogging) en feilmelding som må kvitteres med en tom linje
                try await l.send((literal ?? Data()) + Data("\r\n".utf8))
            } else if rad.hasPrefix(merke + " ") {
                let status = rad.dropFirst(merke.count + 1)
                guard status.uppercased().hasPrefix("OK") else { throw Feil.avvist(String(status.prefix(80))) }
                return svar
            } else {
                svar.append(rad)
            }
        }
    }

    // MARK: Rene hjelpere (testes)

    static func tolkSøk(_ linjer: [String]) -> [UInt32] {
        linjer.filter { $0.uppercased().hasPrefix("* SEARCH") }
            .flatMap { $0.dropFirst(8).split(separator: " ").compactMap { UInt32($0) } }
            .sorted()
    }

    /// Mappenavn som IMAP-streng. Navn med æøå kommer alt kodet (UTF-7) fra serveren eller sendes i UTF-7 her.
    static func sitert(_ navn: String) -> String {
        "\"" + utf7(navn).replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    /// IMAPs egen UTF-7 (RFC 3501 5.1.3): «Forslag/Møter» → «Forslag/M&APg-ter»
    static func utf7(_ navn: String) -> String {
        // Navn fra serveren er alt kodet («M&APg-ter») og skal ikke kodes en gang til
        if navn.utf8.allSatisfy({ $0 >= 0x20 && $0 < 0x7F }) { return navn }
        var ut = "", bit: [UInt16] = []
        func tøm() {
            guard !bit.isEmpty else { return }
            var d = Data()
            for u in bit { d.append(UInt8(u >> 8)); d.append(UInt8(u & 0xFF)) }
            ut += "&" + d.base64EncodedString().replacingOccurrences(of: "=", with: "").replacingOccurrences(of: "/", with: ",") + "-"
            bit = []
        }
        for s in navn.unicodeScalars {
            if s.value >= 0x20, s.value <= 0x7E { tøm(); ut += s == "&" ? "&-" : String(s) } else { bit += Array(String(s).utf16) }
        }
        tøm()
        return ut
    }

    /// Én TLS-forbindelse som leses linje for linje
    private final class Linje: @unchecked Sendable {
        private let nett: NWConnection
        private var buffer = Data()
        private static let kø = DispatchQueue(label: "brev.gmailsok", qos: .userInitiated)

        init(vert: NWEndpoint.Host, port: NWEndpoint.Port) {
            let p = NWParameters.tls
            (p.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options)?.connectionTimeout = 10
            nett = NWConnection(host: vert, port: port, using: p)
        }

        private final class Engang: @unchecked Sendable {
            private let lås = NSLock()
            private var c: CheckedContinuation<Void, Error>?
            init(_ c: CheckedContinuation<Void, Error>) { self.c = c }
            /// nil = klar
            func svar(_ feil: Error?) {
                let venter = lås.withLock { let x = c; c = nil; return x }
                if let feil { venter?.resume(throwing: feil) } else { venter?.resume() }
            }
        }

        func start() async throws {
            try await frist {
                try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                    let engang = Engang(c)
                    self.nett.stateUpdateHandler = { tilstand in
                        switch tilstand {
                        case .ready: engang.svar(nil)
                        case .failed(let f), .waiting(let f): engang.svar(f); self.nett.cancel()
                        case .cancelled: engang.svar(Feil.lukket)
                        default: break
                        }
                    }
                    self.nett.start(queue: Self.kø)
                }
            }
        }

        func send(_ d: Data) async throws {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                nett.send(content: d, completion: .contentProcessed { f in
                    if let f { c.resume(throwing: f) } else { c.resume() }
                })
            }
        }

        func linje() async throws -> String {
            while true {
                if let slutt = buffer.firstRange(of: Data("\r\n".utf8)) {
                    let rad = String(decoding: buffer[buffer.startIndex..<slutt.lowerBound], as: UTF8.self)
                    buffer.removeSubrange(buffer.startIndex..<slutt.upperBound)
                    return rad
                }
                guard buffer.count < 8_000_000 else { throw Feil.forStort }
                try await frist { self.buffer += try await self.les() }
            }
        }

        private func les() async throws -> Data {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Data, Error>) in
                nett.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, ferdig, feil in
                    if let data, !data.isEmpty { c.resume(returning: data) }
                    else { c.resume(throwing: feil ?? Feil.lukket); _ = ferdig }
                }
            }
        }

        /// Svarer ikke serveren på 15 s, lukkes forbindelsen – da slipper også lesingen
        private func frist(_ jobb: () async throws -> Void) async throws {
            let vakt = Task { [nett] in
                try await Task.sleep(for: .seconds(15))
                nett.cancel()
            }
            defer { vakt.cancel() }
            try await jobb()
        }

        func lukk() { nett.stateUpdateHandler = nil; nett.cancel() }
    }
}
