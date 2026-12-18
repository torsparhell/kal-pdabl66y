# Tors smak – det han faktisk klager på

Laget 7.12.2026 etter gjennomgangen. `IOS-DESIGNREGLER.md` sier hvilke komponenter som skal brukes. Denne fila sier
hva Tor reagerer på når skjermen er ferdig. Hvert punkt kommer fra noe han har sagt (sitatene er hans, fra
`ENDRINGSLOGG.md` og appenes `DESIGN.md`). **Les denne før du lager eller endrer en skjerm**, og gå gjennom testen
nederst før du sier at noe er ferdig.

## De ti tingene
1. **Hver rad og hver skjerm skal føre til noe han kan gjøre.** Ingen lister som bare er til pynt.
   «Hva er poenget med å liste opp de kundene her, jeg kan jo ikke gjøre noe med det?» · «hva i helvete skal jeg
   klare å gjøre med den på mobil?»
2. **Forsiden skal invitere til å begynne.** Store, tydelige knapper for det han oftest gjør, ikke en passiv oversikt.
   «Hvorfor er ikke forsiden noen store knapper … som gjør det lettere for meg å faktisk starte å gjøre noe?»
3. **Vis alltid sammenhengen.** Hvem, hva og hvorfor skal stå der, ikke bare et filnavn, et beløp eller en kode.
   Finnes opplysningen i e-posten, kalenderen eller en annen app, hent den og vis den.
   «alltid vis kontekst om du kan» · «jeg forstår ikke hva jeg godkjenner» · «gjør det tydelig hvorfor du tror disse
   vedleggene er korrekte og gjør det lett for meg å verifisere»
4. **Hovedhandlingen skal synes.** Farget knapp med tekst, på fast plass. Ikke gjemt i «…» eller som et lite ikon.
   Send-knappen i Brev Mac var «lite synlig»; «vedlegg skulle være mye mer synlige».
5. **Hvert trykk skal gi svar med en gang.** Knappen slås av og viser at noe skjer, og det står hva som skjedde etterpå.
   Aldri et trykk uten synlig virkning (Tor fikk «ingen respons på knappen» i Brev).
6. **Det som kan endres, skal se ut som det kan endres.** «gjør det lettere å se at redigerbare felt er redigerbare».
7. **Spar høyden.** Den ytre skjermen er lav. Ingenting skal stå fast og ta en linje hvis det ikke brukes hele tiden.
   «Jeg trenger ikke at søkefeltet tar opp en egen linje hele tiden når jeg har så lite vertikal plass»
8. **Appen skal gjøre jobben, ikke han.** Husk det han valgte sist, foreslå ut fra det han har gjort før, og fyll ut selv.
   «Veldig slitsomt … skal ikke den være smart og lære av mine titler og kontoer?»

9. **Handlinger skal synes uten å lete.** Sveip, langt trykk og «…» er snarveier, aldri eneste vei. Hver handling
   har en synlig knapp med tekst, øverst der han ser den – ikke nederst i innholdet (lagt til 12.12.2026).
   «Jeg vil ha en Reply-knapp her også» (den lå bak prikkene) · fant aldri «Påminn meg hvis ingen svarer» ·
   sveip er usynlig (11.12) · «Gå til EHF-oversikten» lå nederst i e-posten.
10. **Én skjerm, én skisse – ikke lapp på lapp.** Er samme skjerm endret to ganger på en uke, stopp: tegn HELE
   skjermen på nytt i én skisse og la Tor velge, i stedet for en tredje lapp (lagt til 12.12.2026). Forsiden i
   Superføring ble endret seks ganger 8.–11.12 og banklinjesiden tre ganger («veldig veldig lang og rotete»).

**Rødt** (Tor 12.12.2026): rødt stresser, så bruk det ikke for ting han skal gjøre. Unntak: det *han selv* har avvist og ikke vil se igjen, kan være rødt – da ser han bort fra det («vi bruker den mekanismen til vår fordel»).

I tillegg, for appene med tall og penger (Regnskap, Budsjett): **nøyaktig og presist, ikke lekent.**
«et regnskapsprogram må ha et mer nøyaktig og presist design» · «mer fokus på regnskap og å fullføre linjer, ikke poeng på den måten».
Gjøreliste er motsatt: der skal poeng og belønning være store.

## Det åpenbare – bygg det uten at han ber om det (lagt til 12.12.2026)
Gjennomgangen av app-chattene 11.–12.12 viste at Tor oftest måtte mase om ting «alle forventer». Bruker skjermen
noe av dette, skal det være med fra første versjon, med Apples standardløsning – det er ikke ny design og trenger ingen skisse:
- **Åpne det raden handler om.** Nevnes et vedlegg, bilag, kjøp, en e-post eller en banklinje, skal ett trykk på raden
  åpne det. «Jeg må, igjen, kunne trykke på vedleggene for å verifisere» (12.12, tredje gang).
- **Dra for å oppdatere** på alle lister som henter data (`.refreshable`). Han ba om det på seks skjermer 12.12.
- **Logiske navn.** Vis aldri maskinlagde filnavn eller e-postemner som navn på et bilag (`Bilagsnavn`). «Sagt mange ganger.»
- **Datoer og beløp sier hva de er** («kjøpt», «faktura», «betalt», «belastet»), og et beløp brytes aldri over to linjer.
- **Vanlige filtyper vises i appen** (PDF, bilder, .ics, EHF) og kan deles (Del-arket). Brev manglet PDF til han ba om det.
- **Tett nok for den lave skjermen.** En rad er én eller to linjer – aldri et kort på seks. Det han skal gjøre, skal
  synes uten å rulle 2–3 skjermer («designkatastrofe», 11.12).
- **Tom skjerm, uten nett og feil** har en setning som sier hva som skjer og hva han kan gjøre.
- **Samme sak i alle utgavene** i samme push (iPhone, Mac, nett).
Er du i tvil om noe er «åpenbart» eller ny design: lite og likt det Apple gjør = bygg. Ny skjerm eller ny flyt = skisse.

## Forbildet for hver app
Er du i tvil om hvordan noe skal se ut eller oppføre seg, gjør som forbildet. Tor sammenligner selv («i Spark er
bilder synlige med en gang»).

| App | Forbilde |
|---|---|
| Brev | Spark (og Mail for systemoppførsel) |
| Almanakk | Fantastical |
| Budsjett | YNAB |
| Gjøreliste (Mac) | Påminnelser, med egen poengtopp |
| Møter, Hjem, Jobb, Regnskap, Referat | Apples egne apper (se CLAUDE.md) – ikke bestemt nærmere, spør Tor ved tvil |

## Slik jobber du med design
- **Ny skjerm eller redesign: vis en skisse først.** Tegn skjermen i chatten (to varianter når valget ikke er
  opplagt) og la Tor velge før du skriver kode. Han bestemmer seg fort når han ser det («Ja bygg som dette»,
  «Ser ut som bra design kjør på», «Tors valg A»), og det sparer en hel runde med bygg og klage.
  **Ingen unntak for «bygg», «lag nå», «kan du bygge»** – det er slik Tor alltid ber om ting (Tor 7.12.2026,
  etter at Send faktura i Regnskap 0.27 ble bygget uten skisse). Database og edge-funksjoner kan lages mens han ser på skissen.
- **Skissen er tegnet – aldri ASCII** (Tor 9.12.2026: «shitty ascii skissen»). Bruk en tegnet mockup i chatten
  (show_widget), som ser ut som telefonen hans. Ingen bokser av streker og tegn, ingen tekst-tegning.
- **Skissen viser hele flyten:** knappen → skjermen den åpner → hva hvert trykk gjør. «Bygg A» godkjenner bare det
  skissen viste. Fjernet bekreftelse, ny rekkefølge eller annen oppførsel bak en knapp teller som design og skal
  være med i skissen (7.12.2026: Regnskap 0.31 bygde tre ting skissen ikke viste).
- **Bygget skal ligne skissen.** Før du melder ferdig: gå gjennom skissen element for element mot koden (rekkefølge,
  tekster, hva som er én rad, hva som er foldet) og si rett ut hva som avviker. Regnskap 0.44 (8.12.2026) «lignet
  ikke skissen» og måtte bygges om samme dag.
- **Hva er «ny skjerm»?** Ny side, nytt ark, ny dialog, ny seksjon eller rad-type Tor ikke har sett, og endret
  oppførsel. Ikke: en feilretting, eller en tekst/farge han har bedt om. Er du i tvil: skisse.
- **Et spørsmål er ikke en bestilling** (Tor 8.12.2026). «Er det ikke …?», «har vi …?», et skjermbilde med kryss:
  svar, og spør om han vil ha endringen. `feil-sjekk.py --nye` stopper pushen når `--bestilt` er et spørsmål,
  og når en ny visning mangler `--skisse`.
- **Små endringer han har bedt om: bare gjør dem**, uten skisse.
- **Mange forslag på én gang** (Tor 12.12.2026, etter 17 skisser i gjennomgangen): han orker ikke velge én og én over uker
  («jeg vil heller kjøre på … så kan jeg heller angre siden»). Bygg da det som følger reglene og smaken, før hver endring
  i `ENDRINGSLOGG.md` med hvordan den angres, og si kort hva som er nytt. Skisse-før-kode gjelder fortsatt enkeltbestillinger.
- **Store knapper spiser plass** (Tor 12.12.2026). Korte knapper på skjermen, hele setninger bare i bokser (designreglene 7b).
- **Du ser ikke skjermen.** Koden er skrevet uten at du har sett resultatet. Si aldri at noe «ser bra ut». Har
  appen skjermbilder fra bygget, se på dem før du melder ferdig.

## Testen før du sier «ferdig»
- [ ] Kan han gjøre noe med alt som vises? (1)
- [ ] Står det hvem/hva/hvorfor ved siden av tall, filnavn og forslag? (3)
- [ ] Er hovedknappen farget, med tekst, og synlig uten å rulle på den lave ytre skjermen? (4, 7)
- [ ] Skjer det noe synlig i samme øyeblikk han trykker, og står det igjen et resultat? (5)
- [ ] Har hver handling en synlig knapp – ikke bare sveip, langt trykk eller «…»? (9)
- [ ] Sier hver knapp hva som skjer, og er det ingen boks som bare må trykkes bort?
- [ ] Kuttes ingen tittel, knapp, navn eller infoboks med «…»? (designsjekken teller `lineLimit(1)` o.l.)
- [ ] Blir det han skriver lagret selv om han trykker Tilbake?
- [ ] Er dette tredje endring av samme skjerm denne uka? Da: hel skisse først. (10)
- [ ] Har du tatt bort noe fra skjermen for hver ting du la til? (7)
- [ ] Er det samme bygget i alle utgavene (iPhone, Mac, nett, Android)?
- [ ] Kan han åpne vedlegget/kjøpet/e-posten fra hver rad som nevner det, og dra for å oppdatere? («Det åpenbare»)
- [ ] Er skissen tegnet i telefonens bredde (466 pt), og er ingen rad høyere enn to linjer?
- [ ] Har du sagt bare det du har sett? Ikke «virker», «ser bra ut» eller «er fakturert» uten å ha lest koden eller raden.

## Slik fungerer Tor – motivasjon, stress og hvordan løsningene skal være (Tor 18.12.2026)
Skrevet ned etter at Tor ba om det («det kan hjelpe oss designe bedre i fremtiden»). Gjelder alle appene, særlig Gjøreliste.

**Han ser bare hovedskjermen.** Han har aldri åpnet husarbeidslista, «Lagt bort» eller prosjektlistene. Det som ikke står i hovedlista, finnes ikke for ham. Valg og alternativer må stå der han allerede ser – aldri bare i en sideliste eller meny.

**Valg, ikke kommandoer.** Én oppgave eller én knapp alene kjennes som en ordre, og da er det lettere å lukke appen. Gi to–tre likestilte alternativer (ingen uthevet), og alltid en vei ut («Gjør noe annet», «Vis 3 andre»). Står det bare «Ring», og han ikke vil ringe, gjør han ingenting.

**Gjør det klart, så han bare trykker.** Det beste er når Claude har gjort forarbeidet (funnet nummeret, skrevet teksten, delt opp oppgaven) og han bare trykker. Det skal skje med en gang – å trykke og vente til «neste kjøring» er dårlig. Gjør jobben i forkant (i kjøringene), ikke når han trykker.

**Claude kan ta feil – vis grunnlaget.** Vis kort hva et forslag bygger på, så han ser med en gang om det er feil (det er kanskje noen andre på kontoret som har det).

**Små biter, én om gangen.** Store lister og vegger av tunge oppgaver stresser ham så mye at han ikke åpner appen. Vis bare neste steg; resten kan han se hvis han vil.

**Motivasjon: poeng, dopamin, framgang.** Det store poengtallet, ringer som fylles og å se at han kommer à jour, motiverer. Poengene skal være rettferdige: gjorde han jobben, skal han ha poengene, uansett hvem som krysset av. Husarbeid er like mye arbeid som annet. Ting som irriterer (kombo) eller føles som mas, tas bort.

**Stress:** rødt, store tall over det som gjenstår, en vegg av oppgaver, tvang til å velge dag («i dag»/«i morgen»), popup-bokser og ting som står og krever ham.

**Han er ofte uenig med seg selv** og vil gjerne tenke høyt. Et spørsmål er ikke en bestilling. Gi en ærlig vurdering av hva som er best for ham, med det du har tenkt på og det han kanskje ikke har tenkt på.

**KI er gøy – venting og resultater skal føles som belønning (Tor 18.12.2026).** «Ikke bare ha en liten kjip grå drit
som spinner … gjør det GØY å bruke appen! KI er GØY.» Når Claude jobber for ham: raden blir låst grønn og sirkelen blir
en spinnende grønn ring. Når svaret er klart: en liten animasjon som sier fra, og valgene åpnes som en «lootbox light».
Ikke gå av skaftet: ingen slotmaskin, ikke konfetti og lyder hver gang. Han har sagt det før (spillifisering, dopamin,
den store poengtoppen) – grå, nøktern status der noe gøy skjer er feil for ham.
