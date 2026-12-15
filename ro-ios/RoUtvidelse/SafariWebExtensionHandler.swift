// Broen mellom Safari-utvidelsen (bakgrunn.js) og appen. Utvidelsen sender
//   { type: "hent" }                 → svarer med innstillingene fra nøkkelringen
//   { type: "lagre", innst: {...} }  → lagrer dem hvis de er nyere enn det som ligger der
// Hver melding merker også at utvidelsen er i bruk, så appen ser at den er slått på (første start).
import Foundation
import SafariServices

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let melding = item?.userInfo?[SFExtensionMessageKey] as? [String: Any] ?? [:]
        RoLager.merkSett()

        var lagret = RoLager.innstillinger()
        if melding["type"] as? String == "lagre",
           let innst = melding["innst"],
           JSONSerialization.isValidJSONObject(innst),
           let data = try? JSONSerialization.data(withJSONObject: innst),
           let ny = try? JSONDecoder().decode(RoInnstillinger.self, from: data),
           ny.endret >= (lagret?.endret ?? 0) {
            RoLager.lagre(ny)
            lagret = ny
        }

        var svar: [String: Any] = ["ok": true]
        if let lagret, let d = try? JSONEncoder().encode(lagret),
           let objekt = try? JSONSerialization.jsonObject(with: d) {
            svar["innst"] = objekt
        }
        let ut = NSExtensionItem()
        ut.userInfo = [SFExtensionMessageKey: svar]
        context.completeRequest(returningItems: [ut], completionHandler: nil)
    }
}
