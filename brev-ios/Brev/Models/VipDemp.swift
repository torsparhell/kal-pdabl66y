import Foundation

// FORSLAG 20.12.2026 (grenen forslag/brev-vip-demp): VIP-avsendere og demping av en samtale, som i Mail.
// - VIP: avsendere du velger. De får en stjerne i lista, en egen postkasse «VIP», og varsles alltid – også fra en
//   konto der varsler er slått av.
// - Demp samtalen: ingen varsler for nye svar i samtalen. Raden får en overstreket bjelle.
// Lagret på enheten (UserDefaults) og i tabellen brev_vip_demp, så iPhone, Mac og serveren som sender varslene
// (brev-push) er enige (gk-brev-3-12). Endringer uten nett ligger i kø til neste synk.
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
        leggIKø(Endring(slag: "vip", verdier: [adr], pa: vip.contains(adr)))
    }

    /// Demper eller opphever dempingen for hele samtalen e-postene hører til
    func byttDemp(_ samtale: [MailItem]) {
        let varDempet = samtale.contains(where: erDempet)
        let ider = samtale.reduce(into: Set<String>()) { $0.formUnion(Self.samtaleIder($1)) }
        // Lista lagres i rekkefølge, så det er de eldste som faller ut over 5000 – et Set har ingen rekkefølge,
        // og suffix kastet tilfeldige samtaler (gk-brev-3-24)
        var liste = UserDefaults.standard.stringArray(forKey: Self.dempNokkel) ?? Array(dempet)
        if varDempet {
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
        leggIKø(Endring(slag: "demp", verdier: ider.sorted(), pa: !varDempet))
    }

    // MARK: Synk

    private struct Endring: Codable { let slag: String; let verdier: [String]; let pa: Bool }
    private struct Server: Decodable { let vip: [String]; let demp: [String] }
    private static let køNokkel = "brev.vipDemp.kø"
    private static let startetNokkel = "brev.vipDemp.synket"
    private var synker = false

    private var kø: [Endring] {
        get { UserDefaults.standard.data(forKey: Self.køNokkel).flatMap { try? JSONDecoder().decode([Endring].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: Self.køNokkel) }
    }

    private func leggIKø(_ e: Endring) {
        guard !e.verdier.isEmpty else { return }
        kø.append(e)
        Task { await synk() }
    }

    /// Sender det som er endret her, og henter det som gjelder. Uten nett eller innlogging blir køen liggende.
    func synk() async {
        guard !synker else { return }
        synker = true
        defer { synker = false }
        // Første gang: det som alt er valgt på denne enheten, skal også til serveren
        if !UserDefaults.standard.bool(forKey: Self.startetNokkel) {
            let før = [Endring(slag: "vip", verdier: vip.sorted(), pa: true),
                       Endring(slag: "demp", verdier: UserDefaults.standard.stringArray(forKey: Self.dempNokkel) ?? [], pa: true)]
            kø = før.filter { !$0.verdier.isEmpty } + kø
            UserDefaults.standard.set(true, forKey: Self.startetNokkel)
        }
        repeat {
            let sendes = kø
            let endringer: [[String: Any]] = sendes.map { ["slag": $0.slag, "verdier": $0.verdier, "pa": $0.pa] }
            guard let data = try? await PushAPI.rpc("brev_vip_demp_synk", ["p_endringer": endringer]),
                  let server = try? JSONDecoder().decode(Server.self, from: data) else { return }
            kø = Array(kø.dropFirst(sendes.count))
            // Endret mens kallet gikk: ta en runde til, så det nye ikke overskrives av svaret
            guard kø.isEmpty else { continue }
            if Set(server.vip) != vip {
                vip = Set(server.vip)
                UserDefaults.standard.set(server.vip, forKey: Self.vipNokkel)
            }
            if Set(server.demp) != dempet {
                dempet = Set(server.demp)
                UserDefaults.standard.set(server.demp, forKey: Self.dempNokkel)
            }
        } while !kø.isEmpty
    }

    /// Message-ID, In-Reply-To og References – samme nøkler som samtalene i MailStore bruker
    static func samtaleIder(_ item: MailItem) -> Set<String> {
        var ider = Set((item.info.references ?? []).map(\.description))
        if let id = item.info.messageId?.description { ider.insert(id) }
        if let id = item.info.inReplyTo?.description { ider.insert(id) }
        return ider
    }
}
