# e4 (Android) – Pæng, budsjettappen til Elisabeth

- Pakkenavn i Google Play `no.sparhell.app07` (kan aldri endres; appen tok over en tom venneapp). I koden heter pakka `no.sparhell.e4`. Navnet hun ser, står bare i `app_navn` i `app/src/main/res/values/verdier.xml`.
- Workflow `.github/workflows/e4-android.yml`: funksjonstester som sperre, signert AAB (`E4.aab`), intern testing når kjøringen startes med valget «Send til intern testing i Google Play» (byggejobben gjør det selv).
- Fellesmodul `../elisabeth-felles/`: chat, innlogging, tema, oppdatering, varsler, krasj og feilbanner. Bruk den, lag ikke egne kopier.
- **Oversikt:** måneden med inntekter, utgifter og det som er igjen, rammene samlet, og hver kategori med strek mot rammen sin. **Alle beløp:** det samme per dag, med filter.
  «Nytt beløp» står på begge fanene. Alt legges inn og endres i ark nedenfra (`ArkSkjermer.kt`), det samme arket uansett hvor hun kommer fra.
- **Kontoer:** fane med brukskonto, sparing og gjeld (navn, type, saldo lagt inn for hånd; `Kontoer.kt`). **Rapport:** én total = brukskonto + sparing − gjeld, med oppdeling per type. Ingen kobling til utgifter/inntekter.
- Beløp lagres som hele øre. Rammen er per måned og gjelder alle månedene. Forslagene til kategorier har faste id-er, så to telefoner ikke lager hver sin.
  Fjernes en kategori, blir beløpene stående som «Uten kategori».
- Appen sier hva som er brukt og igjen, aldri at det er for mye eller dumt.
- Ikonet lages av `trening/ny-app/ikon.py`. Lommeboka er også i velkomstkortet. Standardtema: Kawaii.
- Lagring: `trening_data` med `app = 'e4'`, låst til henne. `Sky.kt` og `Modell.kt` gjør som i `symptomer-android/`: kopi på telefonen, fletting
  mellom telefoner, `AppInfo.harUlagret`, `sendNaa`, `vedNyBruker` og `vedUtlogging`, og «Slett alle dataene mine» i Innstillinger.
- Personvern: `Skjul.iDenneAppen` og `SkjulForSkjermbilde` fjernes aldri. Ingenting hun har skrevet eller lagt inn, skal i repoet.
- **Beskrivelsen til chatten** (`trening.sh beskrivelse`, sendes ved første levering): Oversikt per måned med inntekter, utgifter, det som er igjen og alle rammene samlet.
  Kategorier for utgifter og inntekter med forslag og egne navn; utgiftskategorier kan ha en ramme per måned, og hver viser hva som er brukt og igjen. «Nytt beløp» med utgift/inntekt,
  beløp, kategori, dato og notat. Alle beløp per dag med filter, endring, sletting og angre. Tema, «Samme tema i alle appene», pynt og «Slett alle dataene mine» i Innstillinger.
  Lagres i kontoen og på telefonen. Kontoer (brukskonto, sparing, gjeld) med saldo hun legger inn selv, og fanen Rapport med total beholdning minus gjeld. Har ikke: kobling mellom kontoer og beløp, bankkobling, faste månedlige beløp, varsler om rammer, deling.
