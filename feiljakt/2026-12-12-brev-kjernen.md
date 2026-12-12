# Brev-kjernen – etterkontroll 12.12.2026

Rettet samme dag: funn 1, 2, 5 og 7. Åpent: 3, 4, 6, 8, harEgenTekst og UIDVALIDITY.

Etterkontroll av kjernen i Brev – 8 funn, alle fulgt i koden slik den sto i arbeidskopien 12.12.2026. SwiftMail-kilden lå ikke lokalt, så det biblioteket gjør innvendig (f.eks. `archive`, avbrudd) er ikke lest.

---

## 1. HØY | `brev-mac/BrevMac/ReaderView.swift:270` og `:274`

**Hva brukeren ville merket:** «Slett» eller «Arkiver» i leseren på Mac tar også brukerens egne svar i Sendt, en kladd i samme samtale og eldre e-post fra Arkiv/søk – ikke bare det som ligger i innboksen.

**Bevis:** `samtale` (linje 110–118) fylles fra `mail.thread(for: item)`, og bassenget der er `items + folderItems.values.flatMap { $0 } + searchResults + samtaleTillegg` (`MailStore.swift:681`). Knappene kjører `for i in samtale { await mail.archive(i) }` / `mail.trash(i)` uten filter. iPhone (`MessageDetailView.swift:201`, `:403`) og gjøremål-popoveren på Mac (`:307`) filtrerer på `folder == "INBOX"`; iPhone-leserens Slett (`:531`) tar bare den ene e-posten.

**Retting:**
```swift
// før
Button { remove { for i in samtale { await mail.archive(i) } } } label: {
Button { remove { for i in samtale { await mail.trash(i) } } } label: {
// etter
Button {
    let iInnboks = samtale.filter { $0.folder == "INBOX" }
    let mål = iInnboks.isEmpty ? [item] : iInnboks
    remove { for i in mål { await mail.archive(i) } }
} label: {
Button {
    // Bare e-postene i samme mappe som den du ser på – aldri Sendt, Kladd eller Arkiv
    let sammeMappe = samtale.filter { $0.folder == item.folder }
    let mål = sammeMappe.isEmpty ? [item] : sammeMappe
    remove { for i in mål { await mail.trash(i) } }
} label: {
```

## 2. MIDDELS | `brev-ios/Brev/Services/MailStore.swift:2711–2717`

**Hva brukeren ville merket:** e-post som ble arkivert eller slettet uten nett (Mac på toget) dukker opp i innboksen igjen etter 10–30 minutter.

**Bevis:** `pendingActions[index].attempts += 1` og `if … attempts >= 30 { pendingActions.remove(at: index) }` kjører ved enhver feil. Kommentaren sier «med nett», men nettet sjekkes ikke. Mac-en kaller `flushOutbox()` hvert 30. sekund (`MainView.swift:260`) i tillegg til `scheduleRetry` hvert minutt.

**Retting:**
```swift
// før
pendingActions[index].attempts += 1
if pendingActions[index].attempts >= 30 { pendingActions.remove(at: index) }
scheduleRetry()
// etter
scheduleRetry()   // starter også nettvakten
// Uten nett skal handlingen vente, ikke gis opp
if pathMonitor?.currentPath.status == .satisfied { pendingActions[index].attempts += 1 }
if pendingActions[index].attempts >= 30 { pendingActions.remove(at: index) }
```

## 3. MIDDELS | `MailStore.swift:1655`, `:1665`, `:1703` og `brev-ios/Brev/BrevApp.swift:113`

**Hva brukeren ville merket:** «Lagre kladd» uten nett (eller rødt kryss på Mac uten nett) gir en kladd som ikke står i Kladd og ikke åpnes igjen, før noe annet tilfeldigvis tømmer køen.

**Bevis:** alle tre vaktene sier `if !outbox.isEmpty || !pendingActions.isEmpty` – kladder med `saveToServer == true` teller ikke. `flushLocalDrafts` har `catch { break }` uten nytt forsøk. Kladden vises ikke: oppstart filtrerer `saveToServer != true` (`:75`), og `loadFolder(.drafts)` viser bare serveren.

**Retting:**
```swift
// ny, i MailStore
var harKøTilServer: Bool {
    !outbox.isEmpty || !pendingActions.isEmpty || LocalDrafts.all().contains { $0.saveToServer == true }
}
// scheduleRetry (1655):        if harKøTilServer { await flushOutbox() }
// startNetworkWatch (1665):    guard let self, self.harKøTilServer else { return }
// BrevApp.swift:113:           if phase == .active, mail.harKøTilServer {
// flushLocalDrafts (1703):     } catch { scheduleRetry(); break }
```

## 4. MIDDELS | `MailStore.swift:1695–1705`

**Hva brukeren ville merket:** samme kladd to ganger i Kladd.

**Bevis:**
- Ingen sperre mot to samtidige kjøringer. `flushOutbox()` startes fra `LocalDrafts.swift:154` (hvert lukket Mac-vindu), `MainView.swift:217`, `:260`, nettvakten og push. To kjøringer leser samme `LocalDrafts.all()` før den første har rukket `LocalDrafts.remove`, og begge gjør `saveDraft` (IMAP APPEND).
- `if let old = d.draft` (`:1701`) overser `d.draftRef` (satt av «Rediger» i Utboks, `:1265`), så den gamle kladden blir stående.

**Retting:**
```swift
// etter
private var lagrerKladder = false
private func flushLocalDrafts() async {
    guard !lagrerKladder else { return }
    lagrerKladder = true
    defer { lagrerKladder = false }
    for d in LocalDrafts.all() where d.saveToServer == true {
        guard let accountID = d.accountID ?? accounts.active.first?.id, let account = accounts.account(accountID) else { continue }
        do {
            try await service(for: account).saveDraft(d.email(from: account))
            LocalDrafts.remove(d.id)
            let gammel = d.draftRef ?? d.draft.map { DraftRef(accountID: $0.accountID, uid: $0.uid, folder: $0.folder) }
            if let gammel { await deleteDraft(gammel) }
            folderItems[.drafts] = nil
        } catch { scheduleRetry(); break }
    }
}
```
Ikke dekket av dette: `inMailbox` (`MailService.swift:130–135`) kjører APPEND på nytt etter enhver feil, så et tapt svar fra serveren kan fortsatt gi dobbel kladd.

## 5. MIDDELS | `brev-mac/BrevMac/MacComposeView.swift:131–138` og `:238`

**Hva brukeren ville merket:** det siste som ble skrevet før skrivevinduet ble lukket med rødt kryss (eller Brev ble avsluttet) mangler i kladden. Ble det skrevet under 1,5 sekund før lukking, finnes ingen kladd.

**Bevis:** autolagringen venter `Task.sleep(for: .seconds(1.5))` og avbrytes når vinduet forsvinner. `onDisappear` kaller `LocalDrafts.tilKladdEllerFjern(context.draftKey, …)`, som leser kopien på disk, uten å lagre `context` først. Nøkkelen til autolagringen på Mac mangler også `context.bcc` (iPhone har den, `ComposeView.swift:303`).

**Retting:**
```swift
// før
.onDisappear {
    if inline && !ferdig { state.composeContexts[windowID] = context }
// etter
.onDisappear {
    // Det siste du skrev skal med før kladden legges i Kladd eller Brev avsluttes
    if !ferdig && hasContent { LocalDrafts.save(LocalDraft(context)) }
    if inline && !ferdig { state.composeContexts[windowID] = context }
// og linje 238: legg til |\(context.bcc) i .task(id:)
```

## 6. MIDDELS | `brev-ios/Brev/Models/NavnSynk.swift:226–236`

**Hva brukeren ville merket:** får en rolleadresse nytt navn i Brev, får alle kontaktkort med den adressen det navnet i Kontakter (iCloud) – f.eks. heter kortet til «Ola Nordmann» plutselig «Kari Hansen Studieutvalg».

**Bevis:** `for kontakt in funnet { … m.givenName = fornavn; m.middleName = ""; m.familyName = etternavn; lagre.update(m) }` der `funnet` er alle kort med adressen. «Kontakter» er på som standard (`tilKontakter … ?? true`, linje 19).

**Retting** (ENDRER DESIGN: ny feiltekst på Kontakter-linja i Endre navn-arket):
```swift
// etter, rett før for-løkka
guard funnet.count == 1 else {
    throw Feil.server("Adressen står på \(funnet.count) kontaktkort. Navnet er ikke endret i Kontakter.")
}
```
Dette stopper ikke tilfellet med ett kort (den forrige personens) som har rolleadressen; det krever at Kontakter-bryteren slås av for slike adresser.

## 7. LAV–MIDDELS | `brev-ios/Brev/Models/Rules.swift:45` og `:59`

**Hva brukeren ville merket:** en regel med «Hvor som helst – inneholder ikke X» arkiverer/sletter ny e-post som faktisk inneholder X.

**Bevis:** `.anywhere` leser `item.preview ?? ""`. Forhåndsvisningen er `nil` for ny e-post når `applyRules()` kjører (`MailStore.swift:1817`, før `loadPreviews()` i `:1833`), og alltid i `applyRulesInBackground`. `.notContains` gir da `true`.

**Retting:**
```swift
// før
case .notContains: return !haystacks.contains { $0.contains(needle) }
// etter
case .notContains:
    // Teksten er ikke hentet ennå: vent til neste oppdatering i stedet for å gjette
    if field == .anywhere, item.preview == nil { return false }
    return !haystacks.contains { $0.contains(needle) }
```

## 8. LAV | `MailStore.swift:1360–1363` (og `:22`), `brev-ios/Brev/Services/Feillogg.swift:17–30`

**Hva brukeren ville merket:** ingenting – men emnet på e-posten, kontoadressen og rå SMTP-feil (kan inneholde mottakeradressen) sendes til `app_feil`.

**Bevis:** `detaljer: ["feil": String(describing: error), "konto": account.email, …, "emne": entry.subject]`. `sendLagrede()` poster med bare `apikey`, uten innlogging. Tilgangsreglene på tabellen er ikke sjekket (ingen nettkall i gjennomgangen).

**Retting:**
```swift
// Feillogg.swift – ny hjelper, brukt på melding og detaljer i logg()
static func utenAdresser(_ s: String) -> String {
    s.replacingOccurrences(of: #"[A-Z0-9._%+-]+@([A-Z0-9.-]+\.[A-Z]{2,})"#, with: "x@$1",
                           options: [.regularExpression, .caseInsensitive])
}
// "melding": utenAdresser(String(melding.prefix(1500))),
// "detaljer": detaljer.mapValues { utenAdresser(String($0.prefix(3000))) },
// MailStore.swift:1363: fjern  "emne": entry.subject
```
Koster: Claude ser ikke lenger hvilken e-post feilen gjaldt, bare tid, konto-domene og feiltekst.

---

## Anbefalt `harEgenTekst` (`brev-ios/Brev/Services/LocalDrafts.swift:218`)

```swift
var harEgenTekst: Bool {
    var egen = body.replacingOccurrences(of: insertedSignature ?? "", with: "")
    let erVideresending = videresendtTekst != nil
    if let v = videresendtTekst { egen = egen.replacingOccurrences(of: v, with: "") }
    if !egen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
    // Vedlegg du har lagt ved (i en videresending følger originalens vedlegg med av seg selv)
    if !erVideresending, !(filer ?? []).isEmpty { return true }
    let mottakere = (to + cc + (bcc ?? "")).trimmingCharacters(in: .whitespacesAndNewlines)
    // Svar: mottaker og emne er fylt ut av Brev og teller ikke
    let erSvar = inReplyTo != nil || !references.isEmpty || sitat != nil
    if erSvar { return false }
    // Videresending: emnet er fylt ut, men mottakeren har du skrevet selv
    if erVideresending { return !mottakere.isEmpty }
    // Ny e-post: mottaker eller emne er noe du har skrevet
    return !mottakere.isEmpty || !subject.trimmingCharacters(in: .whitespaces).isEmpty
}
```
- Dette endrer også én ting som ikke var bedt om: en urørt videresending uten mottaker ryddes nå bort. I dag lagres den som kladd, fordi den videresendte teksten teller som egen tekst.
- Svakhet: et vedlegg brukeren selv legger til i en videresending uten mottaker og tekst, teller ikke.
- En ny e-post fra en mailto-lenke beholdes, fordi mottakeren er fylt ut.

## Korte svar uten eget funn

- **UIDVALIDITY:** sjekkes ingen steder (ingen treff i koden). `PendingAction`, hurtigbufferen, utsettelser og `BodyDisk` bruker bare konto + mappe + UID. Bytter serveren UIDVALIDITY mens en handling ligger i køen, kan feil e-post bli arkivert eller slettet. Sjelden (Gmail gjør det ikke), men mulig etter en flytting hos en egen IMAP-server. Tiltak: hent Message-ID for UID-en i `flushActions` og sammenlign med `action.messageID` før `.trash`/`.move`.
- **App drept før flush:** handlingen ligger på disk med `notBefore` og utføres ved neste `flushOutbox`; e-posten holdes ute av lista imens. Men `loadFolder` og `preloadSentIfNeeded` filtrerer ikke på køen, så en e-post slettet fra Sendt/Arkiv kan vises igjen til handlingen er utført.
- **Nyere svar:** iPhone og Mac-lista tar medlemmene slik de var da knappen ble trykket; et svar som kommer i ventetiden blir liggende i innboksen. Samtaler kobles også på likt emne når ett av dem er et svar (`thread(for:)`, linje 691), så urelaterte «Sv: Faktura» i samme konto følger med – men de vises da også som én rad.
- **MailService:** låsen (`lås`/`låsOpp`) er riktig, og `folderName` kalles aldri med låsen holdt. `Tidsgrense` brukes bare på innbokshentingen; arkivering, kladd og åpning av e-post har ingen tidsgrense.
- **Regler:** testmodus for regelpakker utfører ikke (`enabled = false`, og `applies` krever `enabled`). Tomme vilkår treffer ikke (`applies` krever minst ett vilkår med verdi).
- **Push:** tokenet meldes inn på nytt ved hver oppstart/aktivering (10 min sperre settes bare etter vellykket synk på iPhone). Varseltrykk gir aldri en annen e-post enn den i varselet (`finnFraVarsel`).
- **NameBook:** navn er knyttet til adressen i små bokstaver, og eldre navn styres av dato; fant ingen vei til feil adresse i Brev selv (bare funn 6 i Kontakter).

## Ikke rukket

LimInnBilde, MottakerFelt, SearchIndex, Google-delen av NavnSynk, RegelSynk utover «siste som laster opp vinner», og hva SwiftMail faktisk gjør ved `archive` fra Sendt og ved avbrutt operasjon.
