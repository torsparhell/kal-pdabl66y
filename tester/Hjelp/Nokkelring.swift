// Nøkkelringen i testene: en ordbok i minnet. Funksjonene har samme navn som Apples, og siden de ligger i samme modul som
// appkoden, er det disse appkoden kaller. Testene leser og skriver derfor aldri den ekte nøkkelringen på maskinen.
import Foundation
import Security

enum FalskNokkelring {
    nonisolated(unsafe) static var poster: [String: Data] = [:]
    static let las = NSLock()
    static func nokkel(_ q: CFDictionary) -> String {
        let d = q as NSDictionary
        return [kSecAttrService, kSecAttrAccount].map { d[$0] as? String ?? "" }.joined(separator: "|")
    }
}

func SecItemCopyMatching(_ q: CFDictionary, _ ut: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
    FalskNokkelring.las.withLock {
        guard let d = FalskNokkelring.poster[FalskNokkelring.nokkel(q)] else { return errSecItemNotFound }
        ut?.pointee = d as CFData
        return errSecSuccess
    }
}

@discardableResult
func SecItemAdd(_ q: CFDictionary, _ ut: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
    FalskNokkelring.las.withLock {
        FalskNokkelring.poster[FalskNokkelring.nokkel(q)] = (q as NSDictionary)[kSecValueData] as? Data
        return errSecSuccess
    }
}

func SecItemUpdate(_ q: CFDictionary, _ nytt: CFDictionary) -> OSStatus {
    FalskNokkelring.las.withLock {
        let k = FalskNokkelring.nokkel(q)
        guard FalskNokkelring.poster[k] != nil else { return errSecItemNotFound }
        FalskNokkelring.poster[k] = (nytt as NSDictionary)[kSecValueData] as? Data
        return errSecSuccess
    }
}

@discardableResult
func SecItemDelete(_ q: CFDictionary) -> OSStatus {
    FalskNokkelring.las.withLock { FalskNokkelring.poster.removeValue(forKey: FalskNokkelring.nokkel(q)) == nil ? errSecItemNotFound : errSecSuccess }
}
