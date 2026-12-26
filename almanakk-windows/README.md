# Almanakk for Windows

Windows-utgaven av Almanakk (C#, WinUI 3). Den kan det samme som Mac-appen og ser ut som Brev for Windows.
**Appen er frosset etter lansering:** ikke endre den uten at Tor ber om det.

- `DESIGN.md`: Tors valg. Les «GJELDER NÅ» først.
- `PARITET.md`: alt appen kan, avvikene fra Mac, og hva som ikke er prøvd på ekte.
- `../windows-felles/README.md`: vindu, oppdatering, stemme og innlogging, felles med de andre Windows-appene.

| Mappe | Innhold |
|---|---|
| `Almanakk.Core` | Motoren: kalender, kø, regler, tolking av tekst og tale. Ingen skjerm |
| `Almanakk.Core.Tests` | Testene av motoren |
| `Almanakk.App` | Skjermene. `Prove/` har prøvemodus |

## Bruk

- **Innlogging:** samme e-post og passord som i Gjøreliste. Google-kontoene følger med. En ny konto legges til i Brev på iPhone.
- **X skjuler appen i systemkurven.** Venstreklikk på ikonet gir hurtigfeltet og de neste sju dagene, høyreklikk gir «Avslutt».
- **Varsler** slås på i Innstillinger, Generelt. De ligger i Windows og kommer også når appen er lukket.
- **Uten nett** vises det som sist ble hentet, og endringer sendes når nettet er tilbake.
- **Kalenderfiler (.ics)** slippes i vinduet og åpnes i skjemaet.

## Bygge og prøve

```
dotnet publish almanakk-windows/Almanakk.App -c Release
dotnet test almanakk-windows/Almanakk.Core.Tests -c Release
```

Prøvemodus har oppdiktede data, egne mapper (`AlmanakkProve` og `AlmanakkBilde`) og ingen kall på nettet. Lenker og varsler
registreres ikke.

```
Almanakk.exe --prove
Almanakk.exe --prove --i-kurven --bilde maaned C:\sti\bilde.jpg 1100 800
Almanakk.exe --prove --i-kurven --selvtest C:\sti\svar.txt
```

`--selvtest` prøver tale, kø, angre, lagring, vedlegg, feilbanner og utlogging i de ekte skjermene. Den avslutter med 0 når alt er i orden.

`--bilde` krever de to andre. Vinduet ligger utenfor skjermen, tar aldri tastaturet, og appen avslutter selv.
Navnene på sidene står i `Almanakk.App/Prove/Bilder.cs`.
