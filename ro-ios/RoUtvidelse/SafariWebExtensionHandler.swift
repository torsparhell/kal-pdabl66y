// Broen mellom Safari-utvidelsen (bakgrunn.js) og appen. Utvidelsen sender
//   { type: "hent" }                 → svarer med innstillingene fra nøkkelringen
//   { type: "lagre", innst: {...}, grunnlag: {...} }
//                                    → fletter dem med det appen har endret siden grunnlaget, lagrer og svarer med
//                                      resultatet (ok: false + feil når nøkkelringen sa nei)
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
        if feil == nil, melding["type"] as? String == "lagre" {
            if var ny = Self.innstillinger(melding["innst"]) {
                var skalLagres = true
                if let l = lagret {
                    if let g = Self.innstillinger(melding["grunnlag"]) {
                        // Appen kan ha endret noe annet mens Safari ikke fikk kontakt: begge deler blir med (etter-ro-04)
                        ny = RoInnstillinger.flett(grunnlag: g, mine: ny, deres: l)
                        skalLagres = ny != l
                        ny.endret = max(Date().timeIntervalSince1970, l.endret + 0.001)
                    } else {
                        skalLagres = ny.endret >= l.endret // eldre utvidelse uten grunnlag: nyeste vinner
                    }
                }
                // Sier fra når nøkkelringen sa nei, så utvidelsen beholder endringen og prøver igjen (ro-1/ro-2).
                if skalLagres { if let f = RoLager.lagre(ny) { feil = f } else { lagret = ny } }
            } else {
                feil = "kunne ikke tolke innstillingene fra Safari"
            }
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

    private static func innstillinger(_ objekt: Any?) -> RoInnstillinger? {
        guard let objekt, JSONSerialization.isValidJSONObject(objekt),
              let data = try? JSONSerialization.data(withJSONObject: objekt) else { return nil }
        return try? JSONDecoder().decode(RoInnstillinger.self, from: data)
    }
}
