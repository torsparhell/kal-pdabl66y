# Brev for Windows

Windows-utgaven av Brev (e-postappen). En ekte Windows-app (C#, WinUI 3), ikke en nettside.
Designbeslutningene står i `DESIGN.md`.

## Installere første gang

1. Last ned installasjonsprogrammet:
   https://github.com/torsparhell/kal-pdabl66y/releases/download/brev-windows/Brev-win-Setup.exe
2. Åpne fila. Windows viser en blå boks («Windows beskyttet PC-en din»), fordi appen ikke er
   kodesignert. Trykk **Mer info** og så **Kjør likevel**. Det skjer bare denne ene gangen.
3. Brev installerer seg og starter. Den ligger i Start-menyen og på skrivebordet etterpå.

Ingenting annet trengs på PC-en. Alt appen bruker, følger med.

## Oppdateringer – som i Chrome

- Mens Brev er åpen, ser den etter en ny versjon rett etter oppstart og så hvert 30. minutt,
  og laster den ned i det stille. Du merker ingenting.
- Er en versjon lastet ned, men ikke lagt inn (Brev ble stoppet, eller PC-en startet på nytt), legges den inn stille neste gang du åpner Brev, før vinduet vises. Samme versjon prøves bare én gang av seg selv.
- Når den nye versjonen er lastet ned, kommer den blå knappen **Start på nytt for å oppgradere**
  nederst til venstre. Ett trykk, så starter Brev på nytt i ny versjon. Ingen spørsmål.
- Trykker du ikke på knappen, legges den nye versjonen inn av seg selv når du avslutter Brev («Avslutt Brev» i systemkurven – X skjuler bare vinduet). Ligger Brev skjult i kurven, oppgraderer den seg selv og starter igjen i kurven.
  Neste gang du åpner Brev, er det den nye versjonen.
- Var det ikke nett eller noe annet gikk galt, prøver den igjen ved neste sjekk. Du får aldri en feilboks.

En ny versjon lages hver gang noe i `brev-windows/` endres på `main`. Versjonen heter `0.1.<byggnummer>`
og står under Innstillinger → Generelt.

## Slik virker den (steg 2, 12.12.2026)

- **Første gang:** «Legg til e-postkonto» midt i vinduet. Velg **Annen e-post (IMAP)**, skriv adresse og passord –
  serverne fylles ut av seg selv (kan endres under «Servere»). «Legg til» prøver innloggingen før kontoen lagres.
  **Gmail med «Logg inn med Google» kommer i neste versjon** (knappen er grå til Google-nøkkelen er lagt inn i bygget).
  Til da kan Gmail legges til som IMAP med et app-passord fra Google.
- **Tre kolonner:** postkassene til venstre (Innboks med antall uleste, Festet, Sendt, Kladd, Arkiv, kontoene med mappene
  sine), lista i midten, e-posten til høyre. Venstre kolonne foldes til en smal stripe med knappen øverst eller `/`.
- **E-posten** vises som i Spark, med bilder. Lenker åpnes i nettleseren. Vedlegg er kort under hodet: PDF-er åpnes i
  Brevs eget vindu, andre filer lagres i Nedlastinger og åpnes. Høyreklikk gir «Lagre som».
- **Møtesvar og invitasjoner** (16.12.2026): øverst i e-posten står en linje om møtet, f.eks. «Kari har godtatt:
  Styremøte · ons. 3. feb. 2027 kl. 09:00». Har en e-post ingen tekst i det hele tatt, står det hva den inneholder
  (f.eks. bare vedlegg) – leseren er aldri helt tom.
- **Lest:** en e-post merkes som lest når den har vært åpen i 2 sekunder (kan endres i Innstillinger → Generelt).
- **Arkiver, Slett, Flytt:** raden glir ut med en gang, og bobla nederst har «Angre» (eller Ctrl+Z). Sveip med to fingre
  mot venstre på styreflaten arkiverer også. Høyreklikk på en rad gir alle handlingene.
- **Henting:** ved oppstart, med en gang e-post kommer eller forsvinner (Realtime), og med F5. Klokka er reserve:
  hvert 6. minutt, eller hvert 2. når forbindelsen mangler eller en konto ikke svarte. Får Brev ikke hentet fra en konto, står det en stille linje
  øverst i lista med «Prøv igjen» – aldri en boks.
- **Taster:** E arkiver, Delete/# slett, U lest/ulest, S fest, Enter åpne, Esc lukk e-posten (lista blir bred), F5 hent,
  Ctrl+Z angre, `/` smal venstrekolonne. Lista står også i Innstillinger → Hurtigtaster.
- **Søket** (22.12.2026) leter i all e-post: først i det som ligger på PC-en (de 1000 nyeste per konto, også i teksten), så på serveren i innboks og arkiv. «Alle mapper» tar med resten. Velg en person fra forslagene for å søke bare på e-post fra eller til den personen (navneboble foran feltet).
- **Festet** viser festede e-poster i innboksene.

## Skrive, svare og sende (steg 3, 13.12.2026)

- **Ny e-post:** den blå knappen øverst i venstre kolonne, C eller Ctrl+N. **Svar** (blå), **Svar alle** (pila ved Svar)
  og **Videresend** står over e-posten; R, A og F (eller Ctrl+R, Ctrl+Shift+R, Ctrl+Shift+F). Svar går fra kontoen
  e-posten kom til.
- **Skrivevinduet** er et eget vindu. **Send** står først øverst (Ctrl+Enter). Til, Kopi og Blindkopi foreslår adresser
  fra e-posten din – Enter eller Tab tar det første forslaget, × eller Backspace fjerner en adresse.
  Fet, kursiv, lister og lenke står ved siden av Send (Ctrl+B, Ctrl+I). Vedlegg: bindersen, Ctrl+Shift+A eller dra
  filene inn i vinduet. Sitatet står foldet som «Vis sitert tekst» nederst, med «Fjern sitat».
- **Signatur:** Innstillinger → Kontoer → **Signatur** på kontoen. Den settes inn under teksten, over sitatet.
- **Alt lagres av seg selv.** Lukker du vinduet med X, ligger e-posten i **Kladd**. Krasjer Brev eller PC-en, åpnes
  vinduet igjen neste gang. **Forkast** (søppelbøtta) sletter kladden – «Angre» i bobla legger den tilbake.
- **Sending:** vinduet lukkes, og bobla «Sender · Angre» står i 6 sekunder (6, 10, 20 eller 30 i Innstillinger →
  Generelt). Angre åpner e-posten igjen. Uten nett havner den i **Utboks** (står i venstre kolonne bare da) og sendes
  av seg selv når nettet er tilbake. Andre feil: e-posten åpnes igjen, og feilen står i banneret øverst.
- **Ingen dobbeltsending (16.12.2026):** hver e-post har en fast Message-ID som brukes ved alle forsøk. Brøt sendingen
  etter at serveren hadde begynt å ta imot innholdet (svar på DATA), er den «usikker»: den ligger i Utboks med
  «Sjekker Sendt før nytt forsøk», og Brev leter etter Message-ID-en i Sendt hvert minutt. Finnes den, regnes den som
  sendt. Sendes på nytt først når den ikke er funnet etter minst to sjekker og minst 2 minutter. Kan Sendt ikke
  sjekkes, venter den. Det samme gjelder e-post som var midt i sendingen da Brev stoppet. Merk: for andre kontoer enn
  Gmail legger Brev selv kopien i Sendt etter sendingen, så der finnes den bare hvis serveren lagrer sendt post selv.
  Finnes den ikke der, sendes den ikke på nytt av seg selv: den blir i Utboks til du velger **Prøv igjen** eller **Send nå** (25.12.2026).
- Skriver du «vedlagt» uten å ha lagt ved noe, kommer en gul linje med **Send likevel** og **Legg ved**.
- **Samtaler** vises som kort: de andre e-postene i samtalen står som én linje hver over og under – klikk for å lese.
- **Ctrl+K** åpner kommandosenteret: skriv det du vil gjøre («svar», «arkiv», «sendt»), piltaster og Enter.
- **Dobbeltklikk** på en e-post åpner den i eget vindu, med de samme knappene.
- **Lista blir stående** der du var: henting og ny e-post flytter den aldri, og Brev åpner alltid i Innboks,
  på samme sted i lista som da du lukket den.

Kladder lagres også i Kladd-mappa på serveren når skrivevinduet lukkes (20.12.2026). Bilder du limer eller drar inn i teksten, settes inn der markøren står (22.12.2026); andre filer legges ved. Ikke ennå: «Send senere» og påminnelser, merke som besvart, søk på serveren, Utsett, Filtre.

## Nytt natt til 22.12.2026 (paritet med iPhone og Mac)

- **Ikke spam** står i leseren når e-posten ligger i Søppelpost. **Flytt til mappe** har Innboks øverst.
- **Mottakere:** klikk på navnet i en boble for å flytte den mellom Til, Kopi og Blindkopi, eller fjerne den.
- **Adresseforslag:** de du har skrevet til (500 siste i Sendt per konto, hentet høyst én gang i døgnet og husket i
  `%APPDATA%\Brev\adressebok.json`) kommer først. Avsendere i Søppelpost foreslås ikke.
- **Vedlegg:** en grå linje under filnavnet sier hva som er lest i fila og om den er ført i Fiken (PDF, bilder og
  XML under 8 MB hentes i bakgrunnen for å slå det opp).
- **Meld av** står til høyre under hodet på nyhetsbrev. **VIP:** høyreklikk på en e-post; stjerne i lista og egen postkasse.
- **Festet** viser også arkivert e-post du har festet.
- **Kladden** lagres i Kladd på serveren mens du skriver, ikke bare når vinduet lukkes. Svar merker originalen som besvart.

## Nytt 22.12.2026 (de ni tingene, bygget uten skisse – ikke prøvd på PC)
- **Dra navneboblene** mellom Til, Kopi og Blindkopi.
- **Sending** i skrivevinduet: påminn hvis ingen svarer, viktig, lesekvittering, send senere og «Send og arkiver». Send senere sendes av serveren og virker for kontoer hentet fra iPhone.
- **Utsett** i leseren, på raden og i høyreklikkmenyen, og postkassen **Utsatt**.
- **Fiken-kort** («Send til Fiken», «Til Lillebu»), **invitasjonskort** (Ja / Kanskje / Nei, Legg i kalender), møtesvar som linjer og møter Claude finner i teksten.
- **Utkast-kort** i samtalen med «Send nå», **bildevisning** med Lagre og Kopier, **vedlegg som foldbar liste** i skrivevinduet.
- **Rekkefølge i menyen** i Innstillinger → Generelt, og **blå ✦** når Claude har forslag til gjøremål.
- Ikke med: «Betal i Fiken», uka rundt møtet i invitasjonskortet, «Del» i bildevisningen. Se `DESIGN.md`, «Ni ting uten skisse».

## Hvor dataene ligger

| Hva | Hvor |
|---|---|
| Kontoene (uten passord) og innstillingene | `%APPDATA%\Brev\kontoer.json` og `innstillinger.json` – overlever avinstallering |
| Passord og Google-nøkler | Windows' Legitimasjonsbehandling (Credential Manager), som «Brev/…» |
| Kontosynk-innloggingen (Supabase, bare den fornybare nøkkelen) | Legitimasjonsbehandling, «Brev/brev.supabase.refresh» |

**Kontosynk (16.12.2026):** kontoene hentes fra serveren ved oppstart og hvert kvarter (`Brev.Core/Kontosynk.cs`,
`Services/Kontohenting.cs`). Kilden er tabellen `brev_push_kontoer`, som Ekte push på iPhone fyller (lista der følger
iPhone-lista; Mac og iPhone synker seg imellom med iCloud-nøkkelringen). RPC `brev_kontoer_synk()` gir lista med
IMAP-passordene; Gmail får korte nøkler (1 time) fra Edge-funksjonen `brev-google-tilgang` – Google-nøkkelen forlater
aldri serveren, så Gmail virker uten egen Google-klient på Windows. Kontoer hentet herfra har `fraServer: true` og
fjernes når de forsvinner fra serveren; kontoer lagt til for hånd blir liggende (har en samme e-post som en på
serveren, byttes den ut). Tom liste på serveren (Ekte push slått av) fjerner ingenting.
Ikke bygget: konto lagt til på Windows går ikke til iPhone.

**Stemmeknappen (16.12.2026):** `Services/Stemme.cs` tar opp (NAudio, 16 kHz mono, stopper etter 1,6 s stille) og
gjenkjenner med Whisper.net + NB-Whisper medium (`%LOCALAPPDATA%\Brev\modeller\nb-whisper-medium-q5_0.bin`, lastes ned
fra Hugging Face første gang; Vulkan-runtime bruker grafikkortet, ellers CPU). Kommandoer tolkes i `Brev.Core/Stemmekommando.cs`;
resten går til Edge-funksjonen `brev-stemme` (Claude Haiku, ca. 5 øre per svar) og åpner i skrivevinduet.
| Kladder og vedleggene deres (også Utboks) | `%APPDATA%\Brev\kladder\` – én `.json` per kladd og en mappe med vedleggene |
| Logg | `%LOCALAPPDATA%\Brev\logg\` |
| Feil som venter på å bli sendt til Supabase | `%LOCALAPPDATA%\Brev\feil-ventende\` |
| Buffer for visning av e-post (WebView2) | `%LOCALAPPDATA%\Brev\visning\` |
| Det lokale lageret til søket (kan slettes, bygges opp igjen) | `%LOCALAPPDATA%\Brev\sok\epost.db` |

Brev viser ingen feilbokser (fra 13.12.2026). Feil som du må vite om, står i **feilbanneret** øverst i vinduet:
hva som feilet (for eksempel «Henting fra sparhell.no»), feilkoden, meldingen, **Prøv igjen** når det går an,
**Kopier feilteksten** og × for å skjule. Høyst tre om gangen, nyeste øverst. Hver feil i banneret (og hver krasj)
lagres også i loggfila og i Supabase-tabellen `app_feil` (app `brev`, plattform `windows`), så Claude finner den.
Databasen må tillate plattformen `windows` i policyen `feil_inn` (13.12.2026 tillot den bare ios, mac og android);
før det venter feilene i køen på PC-en (høyst 200, i 30 dager) og sendes når den tar imot.

## Logger

Feil skrives også til tekstfiler her:

```
%LOCALAPPDATA%\Brev\logg\
```

(Lim inn linja i adressefeltet i Filutforsker.) Én fil per dag, `brev-ÅÅÅÅ-MM-DD.log`. Filer eldre enn
14 dager slettes av seg selv.

## Hva som ligger hvor

| Mappe / fil | Innhold |
|---|---|
| `Brev.App/` | Selve appen: vinduet og oppdateringen. |
| `Brev.App/Program.cs` | Oppstarten: Velopack først, så «bare én Brev om gangen», så vinduet. |
| `Brev.App/MainWindow.xaml` | Hovedvinduet – tittellinja og et skall som viser hovedsiden. |
| `Brev.App/Views/HovedSide.xaml` | De tre kolonnene: postkassene (NavigationView), lista og leseren (WebView2). Angre-bobla. |
| `Brev.App/Views/LeggTilKonto.xaml` | Det ene skjemaet for ny konto (første oppstart og Innstillinger → Kontoer). |
| `Brev.App/Views/InnstillingerVindu.xaml` | Innstillinger som eget vindu: Generelt, Kontoer, Hurtigtaster. |
| `Brev.App/Views/Leser.xaml` | Leseren: knapperaden, samtalen som kort, e-posten (WebView2) og vedleggene. Samme i hovedvinduet og i eget vindu. |
| `Brev.App/Views/Lesevindu.cs` | E-post i eget vindu (dobbeltklikk). |
| `Brev.App/Views/Skrivevindu.xaml` | Skrivevinduet. `Adressefelt.cs` er Til/Kopi/Blindkopi med bobler og forslag. |
| `Brev.App/Views/HovedSide.*.cs` | Hovedsiden delt i biter: `Skriving` (svar, kladder), `Kommandoer` (Ctrl+K), `Rulling` (plassen i lista). |
| `Brev.App/Views/HovedSide.Samtaler.cs` | Én rad per samtale i lista. Reglene for hva som hører sammen, står i `Brev.Core/Samtaler.cs`. |
| `Brev.App/Views/PdfVindu.cs` | PDF i eget vindu. PDF-motoren er `Brev.Core/PdfDokument.cs` (PDFium), utskriften `Services/PdfUtskrift.cs`, lisensene `Lisenser/PDFium.txt`. |
| `Brev.App/Services/Tema.cs` | Lys og mørk modus: alle Brevs egne farger. |
| `Brev.App/Views/AngreBoble.cs` | Bobla nederst med «Angre». |
| `Brev.App/Services/Kladder.cs` | Kladdene på disken (`KladdLager`). |
| `Brev.App/Services/Utsending.cs` | Sending med angre og Utboks. |
| `Brev.App/Services/RikTekst.cs` | Gjør teksten i skrivevinduet om til HTML (fet, kursiv, lister, lenker) og ren tekst. |
| `Brev.App/Services/Adressebok.cs` | Adresseforslagene (fra e-posten som er hentet). |
| `Brev.App/Views/SveipFlate.cs` | Sveip for å arkivere (styreflate og berøring). |
| `Brev.App/Views/Feilbanner.xaml` | Feilbanneret øverst i vinduet. `Feilbanner.Vis(tjeneste, kode, melding, provIgjen)` fra hvor som helst. |
| `Brev.App/Services/Feillogg.cs` | Sender feilene til Supabase (`app_feil`), med kø på disken når det ikke går. |
| `Brev.Core/Forhandsvisning.cs` | Renser forhåndsvisningen i lista (markdown, lenker, HTML-tegn, fylltegn) – samme regler som iPhone. |
| `Brev.Core/Serverforslag.cs` | Serverne «Legg til konto» foreslår: kjente tilbydere, ellers `mail.<domene>`. |
| `Brev.App/ViewModels/` | Radene i lista og datogruppene (endrer bare det som er endret, så lista ikke hopper). |
| `Brev.App/Services/Epost.cs` | Kontoene, hemmelighetene, Google og e-postmotoren samlet ett sted. |
| `Brev.App/Services/WindowsHemmeligheter.cs` | Passord i Windows' Legitimasjonsbehandling. |
| `Brev.App/Services/EpostHtml.cs` | Gjør e-posten om til siden som vises (fargene snus i mørk modus, som på iPhone og Mac). |
| `Brev.App/Services/UpdateService.cs` | Oppdateringen (sjekk, nedlasting, omstart). |
| `Brev.App/Views/OppdateringsKnapp.xaml` | Den blå knappen. Kan flyttes hvor som helst; den styrer seg selv. |
| `Brev.App/Services/Logg.cs` | Loggfilene. |
| `Brev.Core/` | E-postmotoren (kontoer, henting, sending). Ingen skjermbilder. |
| `Brev.Core.Tests/` | Automatiske tester av motoren. Kjøres før hvert bygg. |
| `Brev.sln` | Samler de tre prosjektene (for Visual Studio). |
| `../.github/workflows/brev-windows.yml` | Bygget: tester, bygger, pakker og legger ut. |

## For den som bygger (Claude)

- **Bygg:** workflowen «Brev Windows» på `windows-latest`. Den kjører testene, `dotnet publish`, pakker
  med Velopack (`vpk pack`) og laster opp til den faste GitHub-releasen `brev-windows`.
  Status: `python3 .github/scripts/bygg-status.py brev-windows`.
- **Oppdateringskilden** er den faste releasen, lest som vanlige filer
  (`…/releases/download/brev-windows/releases.win.json`). Ikke bruk «siste release» – repoet har
  releaser for andre apper. Releasen merkes aldri som «latest».
- **Samme Velopack-versjon to steder:** `Velopack` i `Brev.App/Brev.App.csproj` og `VPK_VERSJON` i workflowen.
- **Hovedsiden** er `Views/HovedSide` (satt i `MainWindow.xaml.cs`). `<views:OppdateringsKnapp />` står i
  `PaneFooter` nederst i venstre kolonne.
- **Brukerdata** (kontoer, innstillinger) ligger i `%APPDATA%\Brev\` (`Services/Appmapper`). `%LOCALAPPDATA%\Brev\`
  er installasjonsmappa til Velopack og slettes ved avinstallering – der ligger bare logg og visningsbuffer.
- **Kontofargene** er `colorIndex` i kontoen og samme fargeliste som `brev-ios/Brev/Theme.swift` (`Services/Farger.cs`).
- **Ingen bokser:** feil Tor må vite om går til `Views.Feilbanner.Vis(...)` (tjeneste, kode, norsk melding, «Prøv igjen»);
  den logger og sender til Supabase selv. Feil som bare gjelder én konto i lista kan fortsatt stå som stille linje der.
- **Aksentfargen** er Brev-blå (`#2172F2`) i `App.xaml`, uansett hvilken aksentfarge Windows har. Bruk
  `AccentButtonStyle` og systemets aksent-pensler, ikke egne blåfarger, så alt følger med.
- **Google-innlogging:** hemmelighetene `BREV_GOOGLE_CLIENT_ID` og `BREV_GOOGLE_CLIENT_SECRET` i GitHub
  blir til `ByggKonstanter.GoogleClientId` og `ByggKonstanter.GoogleClientSecret` når appen bygges.
  Tomme verdier er greit.
- **Kjøre fra byggemappa** (uten installasjon) går fint: da er oppdateringen slått av, og ingenting logges.
- **Kodesignering** finnes ikke ennå. Se kommentaren i steget «Pakk» i workflowen.

## Byggemaskinen på Tors PC (18.12.2026)
- Runneren `torspc` ligger i `C:\Users\Tor\actions-runner`. Windows-tjenesten feilet med «Error 1», så den er slått av (Disabled).
- Den startes i stedet av den planlagte oppgaven **«GitHub Runner»** i Oppgaveplanlegging (`run.cmd` som SYSTEM ved oppstart). Start på nytt: `schtasks /end /tn "GitHub Runner"` og `schtasks /run /tn "GitHub Runner"` (PowerShell som administrator).
- Bygget bruker PowerShell 7 (`pwsh`). Den må være installert for hele PC-en (MSI), ellers finner ikke SYSTEM den: `winget install --id Microsoft.PowerShell --scope machine --installer-type wix`.

## Fra CLAUDE.md (flyttet ordrett 25.12.2026)
Brev har også en Windows-app i `brev-windows/` (fra 12.12.2026; workflow `brev-windows.yml`, C#/.NET 8 og WinUI 3, ikke Swift). Den deler ingen kode med Apple-utgavene: `Brev.Core` er e-postmotoren (MailKit), `Brev.App` er vinduet. Installasjon og oppdatering går via GitHub-releasen `brev-windows` (Velopack). Les `brev-windows/DESIGN.md` og `brev-windows/README.md` først. **Windows bygges i batcher (Tor 13.12.2026):** endringer i Brev iPhone/Mac bygges ikke i Windows samtidig – før dem i tabellen `brev_windows_venter` i stedet (unntak fra regelen om like utgaver, se `config chat-apper`).
