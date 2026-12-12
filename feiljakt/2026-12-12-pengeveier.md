# Pengeveiene – dybdesjekk 12.12.2026

Rettet samme dag i appene: funn 1 (valuta sperret), 2 (sti-skygging), 3 (startet-flagg), 5 (markSent ved levering), 6 (bare app-delen), 8 (teksten), 9. Åpent: 4, 6 (Edge-delen), 7, 10 og K1–K5.

## Dybdesjekk av pengeveiene – funn utover det som alt er kjent

Alt er lest i arbeidskopien (HEAD + dagens ucommittede rettinger). Ingenting er endret, bygget eller kjørt. Jeg gjorde én ren leseforespørsel mot Supabase (indeksene på `brev_planlagt`) for å bekrefte funn 4. Linjenumre er omtrentlige (±3). Kodebitene er ikke kompilert.

Tilgangssjekk: alle Edge-funksjonene (`regnskap`, `-faktura`, `-soknad`, `-utkast`, `-kilde`, `-kikonto`, `-epostindeks`, `-mottak`) sjekker `is_owner()` før noe skjer. Opplastingsveien i mottak bruker Vault-nøkkelen. Ingen funn der.

## Nye funn

### 1. HØY | `felles/Regnskap/BokforView.swift:752` (og `klar` :175, knappen :428)
**Hva brukeren ville merket:** En faktura i euro («Bokfør 100,00 EUR») blir ført som 100,00 kroner, og fra Brev blir den en ubetalt regning på 100,00 kr.

**Bevis:** `les()` setter `valuta = f.valuta`, og `belop` er da i valutaen. `bokfor()` sender `"belop": tolkBelop(belop)` uten valuta. `bokforKjop` i `regnskap-ios/supabase/index.ts:154` har fast `currency: "NOK"`. `klar` stopper bare på `betaltModus` og `uvisst`. Finner appen ingen banklinje (eller i Brev, som ikke har `finnLinjer`), er knappen åpen.

**Retting (minst mulig):** sperr direkte føring i valuta.
```swift
// før
guard !betaltModus, !uvisst else { return false }
// etter
guard !betaltModus, !uvisst, valuta == nil else { return false }
```
ENDRER DESIGN (lite): knappen blir grå for valutafakturaer, så det trengs én forklarende linje der `feil` vises, f.eks. «Fakturaen er i EUR. Før den fra banklinja, der kronebeløpet står.» Skriver brukeren selv inn kronebeløpet, bør `valuta` nullstilles; det må i så fall legges på beløpsfeltet.

### 2. HØY | `felles/Regnskap/FikenBetalingsside.swift:21–30`
**Hva brukeren ville merket:** Regningen står som «Registrert – ikke sendt til banken ennå» med knappen «Legg til utbetaling» også etter at den er lagt til utbetaling. Det frister til å gjøre det én gang til.

**Bevis:** Closure-parameteren heter `sti` og skygger for egenskapen `sti`:
```swift
FikenNettside(start: start) { metode, sti, body, status in
    ...
    let s = sti.lowercased()
    if sti == nil, metode != "NAV", ...   // sti er her en String → alltid false
```
`tilBank` settes derfor aldri, og `regnskap_regning_til_bank` kalles aldri. Feilen kom med commit f8dd1ae (Regnskap 0.40) og rammer både Brev og Regnskap. Tittelen «Lagt til utbetaling» og haptikken er også døde.

**Retting:**
```swift
// før
FikenNettside(start: start) { metode, sti, body, status in
    Task { _ = try? await API.rpc("fiken_kartlegg", [..., "p_sti": sti, ...]) }
    let s = sti.lowercased()
    if sti == nil, metode != "NAV", ...
// etter
FikenNettside(start: start) { metode, adresse, body, status in
    Task { _ = try? await API.rpc("fiken_kartlegg", [..., "p_sti": adresse, ...]) }
    let s = adresse.lowercased()
    if self.sti == nil, metode != "NAV", ...
```
Ingen designendring; dette gjenoppretter det som var ment. Ordlista («betal», «godkjenn» osv.) bør sjekkes mot `fiken_kartlegging` etter første bruk, siden den ikke har vært i drift siden 0.40.

### 3. HØY/MIDDELS | `brev-ios/Brev/Services/MailStore.swift:1317`
**Hva brukeren ville merket:** En e-post sendes to ganger når iOS fryser eller dreper Brev midt i sendingen (i bakgrunnen eller ved dårlig dekning).

**Bevis:** Sjekken «kom den fram sist?» kjøres bare når `entry.attempts > 0`, og `attempts` økes bare i `catch`. Fryses appen mens `svc.deliver` venter på svar, kjøres ingen `catch`. Ved neste oppstart er `attempts == 0`, og `flushOutbox` sender på nytt uten sjekk. Kommentaren i `finishBeforeSuspend` (:1092) sier at nettopp dette har skjedd.

**Retting:** husk at et forsøk er startet før `deliver`. `attempts` kan ikke brukes, for Utboks viser «Sendes så snart det er nett» når den er 0.
```swift
// OfflineStore.swift, OutboxEntry
var startet: Bool?          // et sendeforsøk er påbegynt (lagres før deliver)

// MailStore.send – før
if entry.attempts > 0, let mid = entry.messageID {
// etter
if entry.attempts > 0 || entry.startet == true, let mid = entry.messageID {
...
if !already {
    if let i = outbox.firstIndex(where: { $0.id == entry.id }), outbox[i].startet != true {
        outbox[i].startet = true; OutboxEntry.saveAll(outbox)
    }
    // deliver som før
```
Ingen designendring. Kontoer som verken lagrer Sendt selv eller får egenkopi (du er selv mottaker) har fortsatt ingen sjekk.

### 4. MIDDELS | `brev-ios/Brev/Services/PlanlagtAPI.swift:39`, `MailStore.swift:1133–1139`
**Hva brukeren ville merket:** En «Send senere»-e-post kan gå ut to–tre ganger hvis svaret på opplastingen forsvinner (stort vedlegg, 60 s tidsgrense).

**Bevis:** `lastOpp` er en ren INSERT. `brev_planlagt` har bare primærnøkkel og `brev_planlagt_venter (send_at)`, ingen unik `message_id` (sjekket i databasen). Mistes svaret, ligger raden på serveren mens telefonen har `serverID == nil`. Da gjør `flushOutbox` begge deler: laster opp én gang til (:1133) og sender selv når tiden kommer (:1137, `serverID == nil`).

**Retting (bare klient):** slå opp før opplasting, og bruk raden som finnes.
```swift
// PlanlagtAPI: GET rest/v1/brev_planlagt?message_id=eq.<mid>&status=eq.venter&select=id&limit=1
static func finn(messageID: String) async throws -> UUID?

// uploadScheduled, før PlanlagtAPI.lastOpp(...)
if entry.attempts > 0 || entry.startet == true, let mid = entry.messageID,
   let id = try? await PlanlagtAPI.finn(messageID: mid) {
    // sett outbox[i].serverID = id, lagre, return
}
```
Sett `startet = true` før `lastOpp`, samme felt som i funn 3; da sjekker også telefonens egen sending Sendt først. `request()` er i dag bare POST, så `finn` trenger en GET-variant. Ingen designendring.

### 5. MIDDELS | `brev-ios/Brev/Services/MailStore.swift:2449–2463` (dagens retting er ufullstendig)
**Hva brukeren ville merket:** Fakturaen som «ligger i utboksen og sendes når nettet er tilbake» blir sendt, men e-posten viser fortsatt «Send til Fiken». Nytt trykk gir to bilag i Fiken. En søknad om utgiftsdekning når heller aldri Regnskap.

**Bevis:** `Fiken.markSent`, `fikenSent.insert`, `kobleKontingent` og `regnskap_soknad_ny` kjøres bare når `send()` lykkes inne i `sendToFiken`. Leverer `flushOutbox` den senere, fjernes den fra utboksen uten merking. Da finner heller ikke dagens sperre (`X-Brev-Fiken-Kilde` i utboksen) noe. Det samme skjer når `flushOutbox` alt holder på med den: `send()` returnerer straks på `sending.contains(id)`, og brukeren får «ikke sendt ennå».

**Retting:** merk i `send()`, der leveringen faktisk skjer.
```swift
// Fiken.swift
static func markSent(key: String) { /* som markSent(item), med nøkkelen */ }

// MailStore.send, rett etter markDelivered(entry.id)
if let kilde = entry.headers?["X-Brev-Fiken-Kilde"] { Fiken.markSent(key: kilde); fikenSent.insert(kilde) }
```
Nøkkelen i headeren er ASCII-filtrert og kuttet til 200 tegn, og er lik `Fiken.key(item)` for vanlige Message-ID-er. Søknadsbeskjeden kan løses ved å legge `p_message_id`, `p_emne`, `p_person` og filnavnene i oppføringen og kalle RPC-en samme sted; det er en større endring. I `sendToFiken` bør en pågående sending ventes ut i stedet for å gi feilmelding. Ingen designendring.

### 6. MIDDELS | `regnskap-ios/Regnskap/FakturaEditor.swift:294–304`, `regnskap-ios/supabase/index.ts:239–248`, `Oppfolging.swift:211–221`
**Hva brukeren ville merket:** Ved tidsavbrudd på «Send til kunden» står knappen der fortsatt med en rå feilmelding. Nytt trykk sender fakturaen (EHF eller e-post) en gang til.

**Bevis:** `send()` fanger alt med `feil = error.localizedDescription`, uten `FikenWeb.uklart`. `sendFaktura` i `index.ts` sjekker ikke `dispatches`, slik `send` i `faktura/index.ts:229` gjør. Kreditering (`gjorKreditering`) og påminnelse har samme `catch`.

**Retting:**
```ts
// index.ts sendFaktura, før body bygges – påminnelser sender med vilje på nytt
if (!b.melding) {
  const f = await (await fiken(`invoices/${Number(b.faktura_id)}`)).json();
  if ((f.dispatches ?? []).length > 0 || f.sentManually) throw new Feil(`Faktura ${f.invoiceNumber} er alt sendt`, 409);
}
```
```swift
// FakturaEditor.send – catch
feil = FikenWeb.uklart(error) ? "Uvisst om fakturaen ble sendt. Sjekk Utsendelser på fakturaen i Fiken før du prøver igjen." : norskFeil(error)
```
Samme `uklart`-tekst trengs i `Oppfolging.gjorKreditering` og påminnelsens `send()`. `Send`-knappen bør også være av når `lagetId == "?"`; i dag sendes `faktura_id: "?"`. Ingen designendring.

### 7. MIDDELS | `regnskap-ios/supabase/soknad/index.ts:306–326` (også :55 og :242), `Soknad.swift:436`
**Hva brukeren ville merket:** «Registreringen feilet» selv om kjøpet ble laget. Forsvinner svaret på selve registreringen, lager et nytt trykk ett kjøp til, altså to utbetalinger.

**Bevis:**
- `try`-blokka i steg 4 dekker `createPurchase` og all oppryddingen etterpå (sletting i innboksen, `regnskap_sendt`, `fiken.kjor()`). Feiler `kjor()`, svarer funksjonen «registreringen feilet» med kjøpet laget. Appen åpner da ikke betalingssiden og lager ingen regning.
- `fiken()` her har ingen tidsgrense. Henger `createPurchase`, er `kjop_id` ikke lagret. Neste forsøk sletter «det halvferdige utkastet» (404 svelges, :242) og lager nytt utkast og nytt kjøp.
- Klienten har ingen `uklart`-håndtering.

**Retting:**
```ts
// :55 – tidsgrense
const r = await fetch(url, { signal: AbortSignal.timeout(60000), ...init, headers: {...} });

// steg 4 – bare selve registreringen i try
let kjop: number | null;
try { kjop = idFraLocation(await fiken(`purchases/drafts/${utkast}/createPurchase`, { method: "POST" })); }
catch (err) { return { ok: false, utkast_id: utkast, uvisst: !(err instanceof Feil) || /svarte 5/.test((err as Error).message),
                       feil: `…registreringen feilet: ${(err as Error).message}` }; }
await sql`update public.regnskap_soknad set kjop_id = ${kjop}, registrert_at = now() where message_id = ${e.message_id}`;
try { /* rydding, regnskap_sendt, fiken.kjor() */ } catch { /* kjøpet er registrert uansett */ }
return { ok: true, kjop_id: kjop, ... };

// :242 – utkastet er borte: kan ha blitt et kjøp
if (halv) {
  try { await fiken(`purchases/drafts/${halv.utkast_id}`, { method: "DELETE" }); }
  catch (err) { if (/svarte 404/.test((err as Error).message) && !b.tving)
    throw new Feil("Forrige forsøk kan ha blitt registrert. Sjekk Kjøp i Fiken (Utgiftsdekning " + dato + ") før du prøver igjen.", 409); }
}
```
I appen: `catch { feil = FikenWeb.uklart(error) ? "Uvisst om søknaden ble registrert. Sjekk Kjøp i Fiken før du prøver igjen." : norskFeil(error) }`.

Bivirkning: slettes utkastet for hånd i Fiken, sperres nytt forsøk. Da trengs `tving: true` fra appen (ny knapp = ENDRER DESIGN) eller at raden nullstilles for hånd. Uten `tving` er rettingen usynlig.

Mindre: uten `kontakt_id` lager hvert nytt forsøk en ny leverandør (:255). Slå opp på navn/kontonummer i `fiken.kontakter` først, slik `forslag` gjør.

### 8. MIDDELS | `regnskap-ios/Regnskap/VippsSamle.swift:249–254`, `BanklinjeView.swift:1463–1490`
**Hva brukeren ville merket:** Ved tidsavbrudd ber appen om å «lage det interne bilaget i Fiken» selv, også når Fiken faktisk førte det. Da blir flyttingen 3908 → 6861 ført to ganger.

**Bevis:** `catch { feilet.append("Overføringen … feilet: … Inntektene er ført – lag det interne bilaget i Fiken.") }` uten `FikenWeb.uklart`. De tre `omfor`-kallene i `BanklinjeView` har samme mønster. Linjene er da alt fjernet fra lista, så teksten er eneste veiledning.

**Retting (minst mulig, bare tekst):**
```swift
} catch {
    feilet.append(FikenWeb.uklart(error)
        ? "Uvisst om overføringen til Arrangementer for \(navn) ble ført. Se etter «Vipps \(navn) – overført fra Vipps-salg» \(datoTekst(dato)) i Fiken før du lager bilaget selv."
        : "Overføringen til Arrangementer for \(navn) feilet: \(norskFeil(error)). Inntektene er ført – lag det interne bilaget i Fiken.")
}
```
Bedre på sikt: la `omfor` i `index.ts` slå opp `journalEntries?date=` før POST og avvise med 409 når en postering med samme tekst og beløp finnes. Vipps-linjene har «· utb. <nr>» i teksten og er entydige. Da kan appen prøve igjen selv.

### 9. LAV/MIDDELS | `regnskap-ios/Regnskap/FakturaEditor.swift:271–283` (dagens retting er ufullstendig)
**Hva brukeren ville merket:** Mens appen venter på autolagringen (opptil 45 s) er «Lag faktura» fortsatt trykkbar. To trykk gir to løp og en feilmelding selv om fakturaen ble laget.

**Bevis:** `sender = true` settes først etter ventingen og lagringen (:282). Knappen er `.disabled(!klar || sender)`. Skjemaet kan også endres mens fakturaen opprettes.

**Retting:** flytt sperren øverst.
```swift
private func lagFraUtkast() async {
    guard !sender else { return }
    sender = true
    defer { sender = false }
    feil = nil
    var runder = 0
    ... // resten som før, uten de tre linjene lenger ned
```
Vurder `.disabled(sender)` på hele `Form`. Ingen designendring ut over at knappen viser spinneren litt tidligere.

### 10. LAV | `regnskap-ios/supabase/index.ts:186, 234, 376` (også :183 og :229–232)
**Hva brukeren ville merket:** «Kjøpet kan være ført likevel. Sjekk i Fiken» eller «Uvisst om fakturaen ble laget» når alt gikk bra og bare synken etterpå feilet.

**Bevis:** `await sql\`select fiken.kjor()\`` står ubeskyttet etter vellykket Fiken-kall i `bokforKjop`, `lagFaktura` og `krediter`. `regnskap_sendt`-innsettingen (:183) er også ubeskyttet. Et kast gir 500, som `uklart` tolker som uvisst. `faktura/index.ts` har alt `try { … } catch {}` rundt det samme.

**Retting:**
```ts
const synk = async () => { try { await sql`select fiken.kjor()`; } catch { /* synken tar den neste gang */ } };
// bytt «await sql`select fiken.kjor()`» med «await synk()» etter skrivekall, og pakk :183 i try/catch
```
`lagFaktura` lar dessuten utkastet ligge igjen når `createInvoice` avvises med 4xx; slett det i en `catch` før feilen kastes videre.

**Sett, men ikke blant de ti:** `editOutbox` og `removeFromOutbox` i `MailStore` sjekker ikke `sending.contains(id)`. «Rediger» eller sletting i Utboks mens e-posten sendes gir en sendt e-post pluss en kladd. Én linje: `guard !sending.contains(id)`.

## De fem kjente, ikke rettede – anbefalt løsning

**K1 `vippsLeggVed` faller tilbake på `bilag[0]`** (`index.ts:452`) – trygt å rette nå, ingen designendring.
Reserven er bare farlig når bilagene kommer fra datosøket (alle Vipps-posteringer den dagen). Kommer de fra `Location`, er de fra samme føring.
```ts
let fraLocation = false;
if (location) { try { samle(await (await fiken(location)).json()); fraLocation = bilag.length > 0; } catch { /* prøver dato under */ } }
...
const mål = bilag.find((x) => x.tekst.includes(a)) ?? (fraLocation ? bilag[0] : undefined);
```

**K2 `tilFikenInnboks` uten `fikenTrygg` og tidsgrense** (`mottak/index.ts:256–264`) – trygt å rette nå, ingen designendring.
```ts
async function tilFikenInnboks(bytes: Uint8Array, mime: string, navn: string, beskrivelse: string) {
  const [t] = await sql`select fiken.token() as t`;
  const n = fikenTrygg(navn) || "bilag";                      // kopier fikenTrygg fra regnskap/index.ts
  const fd = new FormData();
  fd.append("name", n); fd.append("description", fikenTrygg(beskrivelse).slice(0, 200)); fd.append("filename", n);
  fd.append("file", new Blob([bytes], { type: mime }), n);
  const r = await fetch(`${FIKEN}/inbox`, { method: "POST", signal: AbortSignal.timeout(60000), headers: { Authorization: `Bearer ${t.t}` }, body: fd });
  if (!r.ok) throw Object.assign(new Error(`Fiken svarte ${r.status}: ${(await r.text()).slice(0, 300)}`), { status: 502 });
  try { await sql`select fiken.kjor()`; } catch { /* synken tar den neste gang */ }
}
// i de to catch-blokkene: { status: (e as any).status ?? 500, headers: cors }
```
Med 502 + «Fiken svarte 4xx» slutter appen å kalle rene avvisninger «uvisst». I `til-fiken` bør det i tillegg stå en vakt på `sendt_fiken` (409 hvis alt sendt og ikke `inn.igjen`), som `send_til_innboks` har.

**K3 `flyttKonto` fører etter 6,5 s i løs Task** (`Kurs.swift:2833–2853`) – trygt å rette nå; kontovelgeren blir grå i 6,5 s (knapt synlig).
Tre svakheter: to raske valg gir to løse føringer, uklar feil vises som «ble ikke ført» og ruller tilbake (nytt forsøk = dobbelt bilag), og `KontoFlytting` ligger bare i UserDefaults.
```swift
@State private var flytteJobb: Task<Void, Never>?
// kontovelgeren: .disabled(flytteJobb != nil)

flytteJobb = Task {
    defer { flytteJobb = nil }
    try? await Task.sleep(for: .seconds(6.5))
    guard !angret.satt else { return }
    do {
        _ = try await API.handling("omfor", [...])
        KontoFlytting.lagre(handelId, .init(kode: ny.kode, navn: ny.navn, dato: dato))
    } catch {
        if FikenWeb.uklart(error) {
            KontoFlytting.lagre(handelId, .init(kode: ny.kode, navn: ny.navn, dato: dato))   // anta ført: hindrer dobbel flytting
            feil = "Uvisst om flyttingen til \(ny.kode) ble ført. Sjekk i Fiken før du flytter igjen."
        } else {
            withAnimation { flyttet = forrige }; feil = "Flyttingen til \(ny.kode) ble ikke ført: \(norskFeil(error))"
        }
    }
}
```
Lukkes siden innen 6,5 s, føres det fortsatt (Task-en eies ikke av visningen). Drepes appen, føres ingenting, og siden viser gammel konto ved neste åpning; det er riktig. Senere, ikke nå: lagre flyttingen i Supabase. Etter reinstallasjon vet ikke appen at kjøpet er flyttet, og neste flytting krediterer feil konto.

**K4 `flyttHit` delete + post ikke atomisk** (`Kurs.swift:964–984`) – minste retting er trygg nå, ingen designendring.
Feiler `post` etter `delete`, er linja ute av viderefaktureringen og blir aldri fakturert. I dag er det bare en generell feilmelding.
```swift
/// Ut og inn igjen: feiler «inn», prøves det én gang til (ikke ved uklar feil), og ellers sies det nøyaktig hva som mangler
private func utOgInn(belop: Double, ut: () async throws -> Void, inn: () async throws -> Void) async throws {
    try await ut()
    do { try await inn() } catch {
        if FikenWeb.uklart(error) { throw FikenWeb.Feil(errorDescription: "Uvisst om linja på \(kr(belop)) ble lagt inn igjen i viderefaktureringen. Sjekk kjøpet i Fiken.") }
        try? await Task.sleep(for: .seconds(1))
        do { try await inn() } catch {
            throw FikenWeb.Feil(errorDescription: "Linja på \(kr(belop)) ble tatt ut av viderefaktureringen, men Fiken tok den ikke inn igjen (\(norskFeil(error))). Legg kjøpet til viderefakturering på nytt.")
        }
    }
}
```
Bruk den i begge `flyttHit`-variantene, og sett `knyttet` også når den kaster, slik at kostnaden står på riktig kurs som «ikke lagt til».

Bedre løsning, men må prøves mot Fiken først: ikke slett viderefaktureringen. Ta bare varelinja ut av det andre fakturautkastet, slik første halvdel av `dekkSelv` gjør. Kommentaren ved `slettUtkast` sier at linjene da går tilbake til viderefaktureringen. Da finnes ingen mellomtilstand.

**K5 InnboksView sletter etter 6,5 s selv om boblen er erstattet** (`InnboksView.swift:239–256`, `RegnskapStore.swift:72–79`) – trygt å rette nå, ingen designendring.
Selve slettingen er riktig; en erstattet boble kan ikke angres. Svakheten er at fristen lever i en egen klokke ved siden av boblen. Knytt handlingen til boblen:
```swift
// RegnskapStore.swift
struct Angre: Identifiable {
    let id = UUID()
    let tekst: String
    var utfor: (() async -> Void)? = nil     // kjøres når boblen går ut eller erstattes – ikke ved Angre
    let handling: () async -> Void
}
func vis(_ a: Angre) {
    if let forrige = angre, let u = forrige.utfor { Task { await u() } }   // erstattet = fristen er over nå
    withAnimation(.spring) { angre = a }
    let id = a.id
    Task {
        try? await Task.sleep(for: .seconds(6))
        if angre?.id == id { withAnimation(.spring) { angre = nil }; await a.utfor?() }
    }
}
```
`AngreBoble` setter alt `store.angre = nil` før `handling`, så `utfor` kjøres ikke ved Angre. I `slettFraFiken` flyttes `slett_innboks`-kallet inn som `utfor:`; den løse `Task`-en og `Flagg` fjernes. `flyttKonto` (K3) kan bruke samme mekanisme senere. `Angre(tekst:handling:)` med etterstilt closure kompilerer som før fordi `utfor` har standardverdi, men sjekk kallstedene.

**Trygge å rette nå uten synlig endring:** K1, K2, K4 (minste variant) og K5. K3 er trygg, med en grå velger i 6,5 s. Av de nye er funn 2, 3, 5, 6, 8, 9 og 10 usynlige. Funn 4 er usynlig, men trenger en ny GET-hjelper. Funn 1 trenger én tekstlinje. Funn 7 er usynlig så lenge `tving`-knappen droppes.
