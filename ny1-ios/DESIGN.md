# Design – Lokal KI (iPhone og Mac)

> Les først `design/IOS-DESIGNREGLER.md` og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen.

## GJELDER NÅ
- **Innlogging (29.12.2026, godkjent skisse):** «Bruk passkey» øverst, «Eller med passord og kode» under, så e-post og passord. Har kontoen tofaktor: «Skriv koden». Delene er felles (`felles/Sources/Felles/Innloggingsdeler.swift`).
- **Farge:** grønn, `#0F6E56` (lys) og `#1D9E75` (mørk). Oransje for det som ikke virker. Aldri rødt.
- **Hvor chatten går (Tor 1.1.2027, skisse A, iPhone og Mac):** en knapp rett over skrivefeltet, «Visning · [modell]» eller «MacBooken · [modell]», med «Inkognito» under når det gjelder. Se nederst.
- **Start:** systemets store tittel «Lokal KI» (bare én), ellers tom flate, og skrivefeltet nederst med velgeren over (ingen teller for svar i dag). Ingen forslag til hva man kan gjøre (Tor 27.12.2026).
- **Søylen på start:** søk, tidligere samtaler, modeller. Nederst uthevet: «Snakk sammen».
- **Samtale:** svaret i full bredde, spørsmålet i grønn boble til høyre. Under svaret: én lav rad med symboler (Kopier, Les opp, Ny gren, Prøv en annen modell). Samme marg som resten av appen. Fast bakgrunn bak tittelen (`fastTopp`), på alle sidene som ruller. Privat samtale: «Privat, blir på PC-en» og eventuelt «Bare trygge sider» rett over skrivefeltet. Stopp øverst i søylen mens den svarer. To svar står side om side på den indre skjermen og på Mac.
- **Snakk sammen (Tor 29.12.2026, skisse):** ligger i samtalen, ikke på en egen side. Lydbølgen står der skrivefeltet er, med tastaturknapp til venstre som går over til å skrive i samme samtale. Ordene hans vises mens han snakker (Apples diktering på enheten); NB-Whisper skriver dem ut nøyaktig når han tar en pause (høyst fire sekunders venting, ellers brukes enhetens tekst). Setningen som leses høyt, merkes. Søylen: slutt å snakke, ta bilde, velg bilde. Mangler modell, står det med en gang, og det han har sagt, venter. Usendt tale havner i skrivefeltet når han slutter.
- **To måter å snakke på (Tor 29.12.2026):** mikrofonen i skrivefeltet er «skriv ned, så send». «Snakk sammen» er samtalen fram og tilbake.
- **To moduser (Tor 29.12.2026):** Automatisk er standard (Tor 30.12.2026), Manuell er som før. I Automatisk: PC-en velger modell og maskin når appen åpnes, ved ny samtale og ved «Snakk sammen» (`/api/velg`). Valget står øverst på Modeller, og synes bare når tjenesten har `kanVelge`. Aldri automatikk i Manuell.
- **Uten modell:** én modell foreslås med én knapp. Teksten venter og sendes av seg selv.
- **Venting er en grønn ring** som fylles, aldri en grå spinner. Lite glimt og et kort dunk når svaret er klart.
- **Modeller:** som PC-siden (Tor 26.12.2026 kl. 23.56): skjermkort og minne som to tynne stolper, så modellene med avhuking, én linje om hva den er god til, størrelse og «Får plass» / «Mangler 2,9». Resten bak trykk på navnet. Det som er huket av, er stripet i stolpene (oransje når det mangler plass). Nederst, bare når noe er huket av: hvordan det går, og én knapp med hele handlingen («Last inn 2 modeller, og ta ut Gemma 4 12B»). Tallene er tjenestens (`/api/proev`), aldri appens egne. Ledig er ledig (Tor 27.12.2026): ingen skjult reserve. Raden viser det modellen krever på skjermkortet; filstørrelsen står bak trykk på navnet og ved nedlasting. Panelet nederst har sidens farge, ingen glass. Eldre tjeneste uten dette: knappene per modell («Bytt med Gemma»). Tvangslukking av programmer finnes ikke her.
- **Inkognito (Tor 27.12.2026):** usensurerte modeller ligger i egen gruppe nederst på Modeller og svarer bare i inkognito. Samtalen heter «Inkognito» og har en fast linje øverst: «Slettes kl. 04.15», «Lagre» (på PC-en) og «Slett nå». Ny og åpne inkognito, og «Lagret fra inkognito», ligger øverst på Samtaler. Uten «Del», «Ny gren» og «Snakk sammen». Har PC-en en eldre tjeneste uten inkognito, vises modellene ikke. Rett dit og nettsider: se nederst.
- **Klokkeslett:** alltid `Klokke` («22.49», «26. des. 22.49»). Systemets formater følger 12-timersvalget på enheten.
- **Kontakt:** linja øverst sier hva som er galt: uten nett, Tailscale av eller PC-en svarer ikke. «Vekk PC-en» vises bare i det siste tilfellet.
- **Innstillinger** bak tannhjulet på siden Modeller. «Start på nytt» starter tjenesten på PC-en, også over Tailscale (Tor 30.12.2026). Ingen bekreftelse: teksten under sier hva som skjer.
- **Mac (Tor 30.12.2026, skisse A):** start som Claude: hilsen og skrivefeltet midt i vinduet, modellstatus og «Automatisk» under. Sidefelt til venstre (ny, søk, modeller, innstillinger, samtalene), **skjult til han åpner det**. Modellpanelet til høyre er skjult og åpnes med knappen øverst til høyre. Sidefeltet er et unntak han har godkjent for denne appen.
- **Skrivefeltet** ligger nederst med systemets `safeAreaBar`, som i Meldinger. Det er innholdet på siden, ikke en egen knapperad.

- **Tilbake fra en samtale (Tor 27.12.2026):** går til Samtaler (oversikten), som i Claude-appen. Derfra til start.
- **Spørsmål (30.12):** til toppen.
- **Tastaturet (Tor 27.12.2026):** legges ned ved trykk utenfor og når han sender. Nye svar og siste linje ligger alltid over det når han følger bunnen.

- **Arbeidsområde (Tor 27.12.2026, skisse):** egen lys grønn del i skjermkort-stolpen, oransje skravert når den er for liten, med én linje under.
- **Statusikoner (valg A):** minne og regnekraft til høyre for tittelen i samtalen, grønne eller oransje. Trykk åpner oversikten (samme stolpe).
- **Svar i bakgrunnen:** PC-en skriver ferdig, appen henter det igjen.

- **Tale til tekst (Tor 27.12.2026):** mikrofonen bruker Apples diktering på enheten. PC-ens talemodell velges under +. Boksen «Talen trenger plassen» har «Ta bort» og ingen spinner.

- **To knapper under opptak (Tor 27.12.2026):** ✓ stopper så han kan rette, ↑ stopper og sender.

- **Bilder (27.12, moss-image 30.12):** se nederst før du endrer bildevalg.

- **Samtaleoversikten (Tor 27.12.2026, skisse):** som i Claude-appen: «Lokal KI», modellstatus, «Festet» og «Nylige» med bare titler. Søylen: tilbake og Modeller øverst; innstillinger, søk og ny samtale (grønn) nederst. Fest, gi nytt navn og slett: hold på raden.
- **Kø, steg og «Rydd og fortsett» (30.12, skisse):** se seksjonen nederst.
- **Flere samtaler (Tor 30.12.2026):** flere kan svare samtidig, ett svar om gangen i hver. Ring på raden i oversikten mens den svarer, **blå prikk** (Tor ba om blå) til den er lest. Trykk i skrivefeltet viser det siste i samtalen.
- **Del (30.12.2026):** én knapp med «Som tekst» og «Som PDF». Filen heter det samtalen heter. Aldri i inkognito.
- **Utseende (30.12.2026):** følg enheten, lys eller mørk, under Innstillinger.
- **Varsler (Tor 1.1.2027):** egen side med bryter per hendelse, egne for inkognito. Også når appen er lukket. Uten innhold. Se nederst.

## Historikk
- 26.12.2026: Første versjon (0.1.0) etter skisse v2, med Tors tillegg om vekking.
- 29.12.2026: Bildehjelper på MacBooken (`bildehjelper` i tilstanden).

## Spørsmålet til toppen (Tor 30.12.2026, kl. 18.39)
På iPhone rulles et nytt spørsmål til toppen, og svaret skrives under uten at siden følger med, som i Claude. Pilknappen vises når det er mer nedenfor (rettet 1.1.2027: sto framme også helt nederst). Det er luft under siste tekst, som kan rulles forbi, også når svaret er ferdig (Tor 1.1.2027). Mac er uendret.

## Kø, steg og «Rydd og fortsett» (30.12.2026)
- **Kø (30.12.2026, skisse):** han kan skrive videre mens den svarer. Meldingen står under svaret med stiplet grønn ramme, «Venter», «Send nå» (stopper svaret og sender) og ✕. Sendes av seg selv når svaret er ferdig, uten at siden hopper. Stoppet han eller feilet svaret, blir den stående til han velger. Lagres på enheten (inkognito bare i minnet).
- **Steg (30.12.2026, skisse):** det modellen leste og gjorde, foldet til én linje over det ferdige svaret («3 steg · …», tjenestens ord). Trykk viser stegene. Ingen linje uten steg.
- **Rydd og fortsett (30.12.2026, skisse):** lav linje over skrivefeltet, «Nesten full» og knappen, når siste svar ikke fikk med alt eller stoppet av plass. Modellen lager et sammendrag som den fortsetter fra. Alle meldingene blir stående. Angre i boblen. Ingen bekreftelse.

## Bilder til alle modeller (flyttet ordrett fra «GJELDER NÅ» 30.12.2026)
- **Bilder til alle modeller (Tor 27.12.2026, bygget 29.12.2026):** kan ikke modellen se bilder, leser Gemma på MacBooken bildet og gir teksten videre. Appen viser da kamera og bildevalg som vanlig, uten nye knapper. PC-en styrer (`tilstand.bildehjelper`). Er Mac-en opptatt, er det som før («kan ikke se bilder»). Aldri i inkognito.

## Varsler (30.12.2026, erstattet av «Varsler» 1.1.2027 nederst)
- **Bryter «Varsler»** på Innstillinger (bak tannhjulet). Systemet spør om tillatelse bare når den slås på. Er varsler slått av i systemet: oransje linje og «Åpne innstillingene».
- **Lokale varsler, aldri fjernpush:** «Svaret er klart», «Kodejobben er ferdig», «Kodejobben stoppet», bare når appen ikke er framme. Aldri fra inkognito. Trykk åpner samtalen.
- **iPhone:** sikkert bare den korte stunden iOS gir etter at appen legges bort (rundt et halvt minutt). Etterpå vekker iOS appen når det selv vil (`BGAppRefreshTask`), uten noen garanti. Aldri etter at han har sveipet bort appen.
- **Mac:** virker så lenge Lokal KI kjører, ikke etter at den er avsluttet.

## Bilder fra bildemodellen (30.12.2026)
- **Velge (skisse):** modellen av typen `bilde` står i lista på Modeller, merket «Bilde» med bildesymbol. Symbolet til venstre velger den, og da går neste melding dit. PC-en laster den selv. Aldri til «Snakk sammen», som fortsatt bruker en tekstmodell. Automatisk modus bytter ikke bort fra den.
- **I samtalen:** grønn ring med «Laster MOSS-Image» eller «Tegner» og prosent. Bildet står i svaret med «Del», «Lagre» og «Ny». «Ny» bestiller det samme en gang til, og det forrige blir stående. Ingen ny side.
- **Etter omstart:** samtalen lagrer bare id-en (`bilde` på svaret). Bildet ligger i hurtiglageret på enheten og hentes ellers fra PC-en.


## Rett til inkognito (1.1.2027, godkjent skisse, iPhone og Mac)
- Bare en usensurert modell er klar eller lastes: send lager en ny inkognito og meldingen går dit. Kortet «Ingen modell er lastet» vises ikke da.
- De to linjene over skrivefeltet er erstattet av velgeren (se «Hvor chatten går»).
- Er en vanlig modell også lastet på PC-en, går meldingen til den som før. Det som deles fra en annen app, går aldri til inkognito av seg selv.
- Modellen på MacBooken regnes ikke som «vanlig modell lastet» her, med mindre han selv har valgt den (iPhone og Mac). I sidefeltet ligger «Inkognito» øverst, over Festet og Nylige, og lista følger PC-en.

## Lang innlimt tekst (1.1.2027, iPhone og Mac)
- Limes det inn 2000 tegn eller 30 linjer eller mer, blir det et vedlegg: «Innlimt tekst» med antall linjer. Teksten han alt har skrevet, blir stående.
- På Mac fanger ⌘V dette før feltet får teksten, og tar også PDF og filer.

## Usensurerte får lese godkjente adresser (Tor 1.1.2027, godkjent skisse)
- Vil en usensurert modell lese en nettside, står det et kort rett over skrivefeltet i den inkognitosamtalen: globus og «Modellen vil lese», hele adressen i systemskrift (monospace er sperret i designreglene; verten fet, resten grå, aldri kuttet; lange adresser brytes og kan rulles), «Les siden» og «Ikke les».
- **Helt domene (Tor 1.1.2027, skisse):** kortet «Modellen vil lese» har under knappene «Alt på <domene>» med «Denne chatten» og «Alltid». Uvanlig lange adresser spør likevel og har ikke de to knappene. Innstillinger › Nettsteder: domenene som leses uten å spørre, minusknapp på hver, Angre i boblen.
- Ingenting leses uten «Les siden». Bare for samtalen som er åpen. Adressen lagres aldri på enheten og går aldri i feilloggen.
- Mot PC-en: tilstand har `nettforespoersler: [{id, samtale, url}]`, svaret er `POST /api/nett-svar {id, godkjent}`.

## Alle modeller i inkognito (Tor 1.1.2027, iPhone, Mac og PC)
- Alle modeller kan velges i inkognito med de vanlige velgerne, også bildemodellen og modellen på MacBooken. «Aldri i inkognito» for bildemodellen gjelder ikke lenger.
- Bildemodellen og modellen på MacBooken tas bare i inkognito når PC-en sier de kan (`inkognito: true`). Mac-en tas da av seg selv når ingen annen kan svare.
- Det som velges i inkognito, huskes bare i minnet. Bilder laget i inkognito vises fra minnet: aldri på disk, i hurtiglager, widget eller logg, og uten «Del» og «Lagre». «Ny» virker.

## Varsler fra PC-en synes overalt (Tor 1.1.2027, iPhone og Mac)
- Den oransje linja (feil og varsler, også Skrivevakt og Sunshine) står fast øverst på hver side, over det som ruller, til han lukker den. Kontaktlinja er som før. På Mac bare i midten av vinduet.

## Varsler (Tor 1.1.2027, skisse A, iPhone og Mac)
Erstatter «aldri fjernpush» og «Aldri fra inkognito» (30.12).
- Innstillinger: raden «Varsler» (På/Av) til en egen side. Øverst «Varsler på denne enheten», så gruppene Venter på deg, Ferdig, Vakter, Feil, Modeller og PC, med én bryter per hendelse. Valgene gjelder bare enheten. Av som standard: Nedlasting ferdig, Modell lastet og klar, Modell lastet ut eller byttet, Ny utgave klar. Resten på.
- Nederst raden «Inkognito» til en side med samme oppsett og egne brytere for det som kan skje der (nettadresse, svar, bilde, feil). Standard som for vanlige. Inkognito varsler likt vanlige samtaler, og trykk åpner samtalen.
- Er varsler slått av i systemet: oransje linje og «Åpne innstillingene».
- Fjernvarsler går fra PC-en gjennom `lokalki-push` og Apple. Bare hendelsestypen (og en samtale-id) går den veien, aldri tittel, tekst, adresse eller filnavn.
- Svar, bilde og svarfeil går bare til enheten som spurte. «PC-en våknet ikke» er lokalt.
- Sunshine eller Parsec tilkoblet (`strom`) vises i den faste oransje linja, som Skrivevakt.

## Hvor chatten går (Tor 1.1.2027, skisse A, iPhone og Mac)
- Knapp rett over skrivefeltet, på start og i samtalen: «Visning · Muse usensurert», «Inkognito» under. Briller i inkognito, grønn prikk når den er klar, ring mens noe skjer.
- Trykk: «Visning (PC-en)» med lastede, bildemodellen («Lager bilder»), inntil fire «Lastes inn først», «MacBooken», og «Alle modeller».
- Visning først, også når bare den usensurerte kjører der (da inkognito). MacBooken bare når han velger den, eller Visning ikke kan svare.
- Det han velger selv, bytter ikke Automatisk bort fra så lenge den er lastet.
- Erstatter modellinja på startsiden og «Går til …»-linjene.
