import Contacts
import Felles

/// Kontakten «Handlelista» (Tor 30.12.2026: Teslaen viste bare et tall). Bilen får bare et nummer fra telefonen og
/// slår opp navnet i kontaktene, så Handle ringer fra nummeret til denne kontakten.
enum HandleKontakt {
    static let navn = "Handlelista"
    /// Ingen har dette: norske nummer begynner ikke på 0.
    static let nummer = "00000426"

    private static var harLov: Bool {
        let s = CNContactStore.authorizationStatus(for: .contacts)
        if #available(iOS 18.0, *), s == .limited { return true }
        return s == .authorized
    }

    private static func finnes(_ lager: CNContactStore) -> Bool {
        let treff = try? lager.unifiedContacts(matching: CNContact.predicateForContacts(matchingName: navn),
                                               keysToFetch: [CNContactPhoneNumbersKey as CNKeyDescriptor])
        return treff?.contains { $0.phoneNumbers.contains { $0.value.stringValue.filter(\.isNumber) == nummer } } == true
    }

    /// Spør om lov (iOS spør bare én gang) og lager kontakten om den mangler. Kalles mens appen er åpen.
    static func klargjor() async {
        if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined { await beOmLov() }
        let lager = CNContactStore()
        guard harLov, !finnes(lager) else { return }
        let k = CNMutableContact()
        k.contactType = .organization
        k.organizationName = navn
        k.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMain, value: CNPhoneNumber(stringValue: nummer))]
        let lagring = CNSaveRequest()
        lagring.add(k, toContainerWithIdentifier: nil)
        do { try lager.execute(lagring) }
        catch { Feillogg.logg("ring", "Fikk ikke lagret kontakten «\(navn)»: \(error.localizedDescription)", feil: error) }
    }

    /// Nummeret det skal ringes fra, eller nil når kontakten ikke finnes.
    static func ringenummer() -> String? {
        harLov && finnes(CNContactStore()) ? nummer : nil
    }

    private nonisolated static func beOmLov() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            CNContactStore().requestAccess(for: .contacts) { _, _ in c.resume() }
        }
    }
}
