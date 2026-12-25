// Broen mellom Safari-utvidelsen (bakgrunn.js) og appen. Utvidelsen sender
//   { type: "hent" }                 → svarer med innstillingene fra nøkkelringen
//   { type: "lagre", innst: {...} }  → lagrer dem hvis de er nyere enn det som ligger der (ok: false + feil når
//                                      nøkkelringen sa nei)
//   { type: "feil", melding: "…" }   → lagrer feilen Tor så i Safari i app_feil
// Hver melding merker også at utvidelsen er i bruk, så appen ser at den er slått på (første start).
import Felles
import Foundation
import SafariServices

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let melding = item?.userInfo?[SFExtensionMessageKey] as? [String: Any] ?? [:]
        RoLager.merkSett()

        if melding["type"] as? String == "feil" {
            Feillogg.logg("safari", melding["melding"] as? String ?? "ukjent feil")
            // Utvidelsen kan bli stoppet med en gang den har svart, så sendingen ventes ut
            nonisolated(unsafe)
            let kontekst = context
            Task {
                await Feillogg.sendLagrede()
                kontekst.completeRequest(returningItems: [], completionHandler: nil)
            }
            return
        }

        // Kan ikke innstillingene leses, lagres heller ingenting over dem – da kunne blokkeringslista bli borte
        // (kontroll 2026-12-22-ko-ro-2). Utvidelsen beholder endringen og sender den ved neste synk.
        let lest = RoLager.lesInnstillinger()
        var lagret = lest.innst
        var feil = lest.feil
        if feil == nil, melding["type"] as? String == "lagre",
           let innst = melding["innst"],
           JSONSerialization.isValidJSONObject(innst),
           let data = try? JSONSerialization.data(withJSONObject: innst),
           let ny = try? JSONDecoder().decode(RoInnstillinger.self, from: data),
           ny.endret >= (lagret?.endret ?? 0) {
            // Sier fra når nøkkelringen sa nei, så utvidelsen beholder endringen og prøver igjen (ro-1/ro-2).
            if let f = RoLager.lagre(ny) { feil = f } else { lagret = ny }
        }

        var svar: [String: Any] = ["ok": feil == nil]
        if let feil { svar["feil"] = feil }
        if let lagret, let d = try? JSONEncoder().encode(lagret),
           let objekt = try? JSONSerialization.jsonObject(with: d) {
            svar["innst"] = objekt
        }
        let ut = NSExtensionItem()
        ut.userInfo = [SFExtensionMessageKey: svar]
        context.completeRequest(returningItems: [ut], completionHandler: nil)
    }
}
