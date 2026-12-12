import Foundation

// Hvor bilagene i Fiken-innboksen kom fra (Tor 12.12.2026: «Jeg må se kilde. Altså hvor og når kom den til meg»).
// Fiken-API-et sier ikke hvordan et bilag kom inn, men fiken.no gjør det (innkommende-bilag/dokumenter/paginering):
// kilde EPOST/WEB/APP/API, når, av hvem og e-postavsenderen. Appen henter lista med Tors Fiken-innlogging og lagrer den
// i Supabase (regnskap_innboks_kilde_lagre), så regnskap_data gir hvert bilag kilde_info – også med e-posten filen
// opprinnelig kom med, funnet på filnavnet i alle postkassene i e-postindeksen.
enum InnboksKildeSynk {
    /// Lagrer kilden for bilag som mangler den. Svarer true når noe nytt ble lagret (da hentes dataene på nytt).
    @MainActor static func synk(web: FikenWeb, store: Store) async -> Bool {
        guard web.innlogget == true else { return false }
        let mangler = Set(store.data.innboks.filter { $0.kilde_info == nil }.map(\.document_id))
        guard !mangler.isEmpty,
              let svar = try? await web.get("innkommende-bilag/dokumenter/paginering?kunKanBrukesSomBilag=false&size=200&sok=&status=ubrukt&type="),
              let liste = svar["data"].v as? [[String: Any]] else { return false }
        let nye = liste.filter { ($0["id"] as? NSNumber).map { mangler.contains($0.intValue) } ?? false }
        guard !nye.isEmpty, (try? await API.rpc("regnskap_innboks_kilde_lagre", ["p": nye])) != nil else { return false }
        return true
    }
}
