import SwiftUI
import SwiftMail

/// Varsel om falsk avsender (Tor 6.12.2026). Brev ser på det mottakerserveren (Gmail, webhotellet)
/// har skrevet i Authentication-Results, og på navn som later som de er en annen adresse.
/// For å unngå falske alarmer (videresending fra sparhell til Gmail kan få SPF til å feile):
/// bare DMARC-feil der domenet selv ber om karantene/avvisning og ARC ikke bekrefter videresendingen.
/// Delt mellom iPhone og Mac.
extension MailItem {
    var avsenderAdvarsel: String? {
        let adresse = senderAddress.lowercased()
        guard !adresse.isEmpty else { return nil }
        let egen = MailItem.egneAdresser.contains(adresse)
        let domene = adresse.split(separator: "@").last.map(String.init) ?? ""

        // 1. Navnet viser en annen adresse enn den e-posten faktisk kommer fra («PayPal <service@paypal.com>» <x@svindel.ru>)
        // Egne adresser: navnesjekken hoppes over (egne svar og videresendinger), men DMARC-sjekken under gjelder
        // fortsatt – svindel som later som den er fra deg selv skal advares (gk-brev-3-25)
        if !egen, let navn = sender?.name?.lowercased(),
           let treff = navn.range(of: #"[a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,}"#, options: .regularExpression) {
            let vist = String(navn[treff])
            let vistDomene = vist.split(separator: "@").last.map(String.init) ?? ""
            if vist != adresse && vistDomene != domene {
                return "Navnet viser «\(vist)», men e-posten kommer fra «\(adresse)»."
            }
        }

        // 2. Mottakerserveren kunne ikke bekrefte avsenderen (første Authentication-Results = vår egen server)
        let felt = info.additionalHeaderFields ?? []
        guard let ar = felt.first(where: { $0.name.lowercased() == "authentication-results" })?.value.lowercased() else { return nil }
        let arcOK = felt.contains { $0.name.lowercased() == "arc-authentication-results" && $0.value.lowercased().contains("arc=pass") }
            || ar.contains("arc=pass")
        if ar.contains("dmarc=fail"), !arcOK, ar.contains("p=reject") || ar.contains("p=quarantine") {
            return "E-posten later som den er fra \(domene), men \(domene) har ikke godkjent den (DMARC feilet). Vær forsiktig med lenker og vedlegg."
        }
        return nil
    }
}

/// Rød rad over teksten når avsenderen kan være falsk
struct FalskAvsenderRad: View {
    let item: MailItem
    var body: some View {
        if let tekst = item.avsenderAdvarsel {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Avsenderen kan være falsk").font(.subheadline.weight(.semibold))
                    Text(tekst).font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
            } icon: {
                Image(systemName: "exclamationmark.shield.fill")
            }
            .foregroundStyle(.orange)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityElement(children: .combine)
        }
    }
}
