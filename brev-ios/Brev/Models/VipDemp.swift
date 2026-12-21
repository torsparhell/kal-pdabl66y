import Foundation

// FORSLAG 20.12.2026 (grenen forslag/brev-vip-demp): VIP-avsendere og demping av en samtale, som i Mail.
// - VIP: avsendere du velger. De får en stjerne i lista, en egen postkasse «VIP», og varsles alltid – også fra en
//   konto der varsler er slått av.
// - Demp samtalen: ingen varsler for nye svar i samtalen. Raden får en overstreket bjelle.
// Lagret på enheten (UserDefaults), delt av iPhone- og Mac-appen sin kode. Felles mellom enheter kommer senere.
@MainActor
final class VipDemp: ObservableObject {
    static let shared = VipDemp()
    private static let vipNokkel = "brev.vip"
    private static let dempNokkel = "brev.dempedeSamtaler"

    @Published private(set) var vip: Set<String> = Set(UserDefaults.standard.stringArray(forKey: vipNokkel) ?? [])
    @Published private(set) var dempet: Set<String> = Set(UserDefaults.standard.stringArray(forKey: dempNokkel) ?? [])

    func erVip(_ item: MailItem) -> Bool { vip.contains(item.senderAddress.lowercased()) }

    func erDempet(_ item: MailItem) -> Bool { !dempet.isDisjoint(with: Self.samtaleIder(item)) }

    func byttVip(_ item: MailItem) {
        let adr = item.senderAddress.lowercased()
        guard !adr.isEmpty else { return }
        if vip.contains(adr) { vip.remove(adr) } else { vip.insert(adr) }
        UserDefaults.standard.set(Array(vip), forKey: Self.vipNokkel)
    }

    /// Demper eller opphever dempingen for hele samtalen e-postene hører til
    func byttDemp(_ samtale: [MailItem]) {
        let ider = samtale.reduce(into: Set<String>()) { $0.formUnion(Self.samtaleIder($1)) }
        // Lista lagres i rekkefølge, så det er de eldste som faller ut over 5000 – et Set har ingen rekkefølge,
        // og suffix kastet tilfeldige samtaler (gk-brev-3-24)
        var liste = UserDefaults.standard.stringArray(forKey: Self.dempNokkel) ?? Array(dempet)
        if samtale.contains(where: erDempet) {
            dempet.subtract(ider)
            liste.removeAll { ider.contains($0) }
        } else {
            let nye = ider.subtracting(dempet)
            dempet.formUnion(ider)
            liste += nye.sorted()
        }
        liste = Array(liste.suffix(5000))
        dempet = Set(liste)
        UserDefaults.standard.set(liste, forKey: Self.dempNokkel)
    }

    /// Message-ID, In-Reply-To og References – samme nøkler som samtalene i MailStore bruker
    static func samtaleIder(_ item: MailItem) -> Set<String> {
        var ider = Set((item.info.references ?? []).map(\.description))
        if let id = item.info.messageId?.description { ider.insert(id) }
        if let id = item.info.inReplyTo?.description { ider.insert(id) }
        return ider
    }
}
