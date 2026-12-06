import Foundation

/// Pakker øyeblikksbildet for overføring til Apple Watch (WatchConnectivity).
/// Komprimert med LZFSE, så det holder seg godt under grensen for applicationContext.
extension WidgetSnapshot {
    func pakket() -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let json = try? encoder.encode(self) else { return nil }
        return try? (json as NSData).compressed(using: .lzfse) as Data
    }

    static func pakketUt(_ data: Data) -> WidgetSnapshot? {
        guard let json = try? (data as NSData).decompressed(using: .lzfse) as Data else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(WidgetSnapshot.self, from: json)
    }
}
