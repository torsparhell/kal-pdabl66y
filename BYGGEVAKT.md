# Byggevakt for Claude Code (Tor 25.12.2026)

Gjelder **Claude Code** (Mac, Windows og skyen). **Chat bruker `send_later` og `bygg-status.py` som før** (CLAUDE.md, BYGG.md). Ett unntak (Tor 25.12.2026): Chat reserverer også med `bygg_ta` før den retter et rødt bygg, og slipper med `bygg_slipp` (punkt 4), så to chatter ikke retter samme feil.
Tor skal aldri måtte spørre om et bygg er ferdig. Code følger byggene til de er ute, og retter det som feiler.

## Slik gjør du i Code
1. **Siste commit i pushen** har linja `Bygg-vakt: code` (egen linje, rett over `Co-Authored-By`). Den gir skyen lov til å ta feilen. Uten den rører skyen den aldri.
2. **Rett etter push:** start `python3 .github/scripts/byggevakt.py folg` **i bakgrunnen** (Windows: `python`). Avslutt svaret; Tor kan skrive videre. Den vekker deg når alt er ferdig, eller ved første feil. Dette er unntaket fra «aldri løkke» i CLAUDE.md: skriptet venter, ikke du, og det koster ingen kvote.
3. **Ferdig:** si kort til Tor hva som er ute, og hva som venter på Apple, med linja «Byggemaskin». «Ute» betyr lastet opp; TestFlight er ikke sjekket.
4. **Rødt:** reserver først: `select bygg_ta(<kjøring>, '<chat> på <maskin>');`
   - `ok: false`: en annen har den. Ikke rett.
   - `ok: true`: rett, prøvebygg, push med merket, og start `folg` på nytt. Reservasjonen varer en time; kall `bygg_ta` igjen hvis du trenger mer.
   - Ligger feilen bare i en commit merket `[annen]`: `select bygg_slipp(<kjøring>, '<samme navn>', 'andres feil');` og la den ligge.
   - Må du stoppe: `select bygg_slipp(<kjøring>, '<samme navn>');` så kan en annen ta den med en gang.
   - Tredje mislykkede forsøk på samme feil: slipp den, stopp og si fra til Tor.
5. **Ny Code-chat som skal bygge noe, eller Tor skriver «rett byggefeilene»:** se etter åpne feil først:
   `select run_id, app, melding, utdrag, tatt_av, tatt_til from bygg_vakt where status = 'rodt' and losning is null and fra_code order by run_id;`

## Slik henger det sammen
- **GitHub** (`byggevakt.yml`): melder hvert ferdige bygg på main til tabellen `bygg_vakt` gjennom Edge-funksjonen `bygg-logg`. Går også hver halvtime og tar det som glapp. Virker selv om alle maskinene er av.
- **Delingen:** `bygg_ta` og `bygg_slipp`, med én lås, så to maskiner aldri får samme feil. Grønt bygg lukker feilen av seg selv.
- **Skyen** (jobben `byggfeil` i `planlagt-claude.yml`, på API-kreditten): starter når en Code-feil har stått 20 minutter uten at noen har tatt den. Ett forsøk per app i døgnet, høyst tre i døgnet til sammen, tak 4 USD per runde. Klarer den det ikke, får Tor ett varsel.
- **Av/på for skyen:** `update planlagt_jobb set aktiv = false where jobb = 'byggfeil';` Er den av, får Tor varselet i stedet.
- **Ikke med:** Elisabeths og venners apper (egne vakter). «Venter på Apple» og «GitHub fant ingen maskin» er ikke feil; det tar `opplasting-ko.yml` og `bygg-igjen.yml`.
- Ny app: legg navnet på workflowen i `byggevakt.yml`. `python3 .github/scripts/byggevakt.py --selvtest` sier fra om noe mangler.
- Database: `supabase/migrasjoner/2026-12-25-bygg_vakt.sql`.
