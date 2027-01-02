# Budsjett for Windows

Windows-utgaven av Budsjett (C#, WinUI 3). Den kan det samme som Mac-appen og ser ut som Brev for Windows.
**Appen er frosset etter lansering:** ikke endre den uten at Tor ber om det. **Unntak (Tor 26.12.2026):** til og med 3.1.2027 er den med i alt som endres i Budsjett på iPhone og Mac.

- `DESIGN.md`: Tors valg. Les «GJELDER NÅ» først.
- `PARITET.md`: alt appen skal kunne, hurtigtastene, talekommandoene og avvikene fra Mac.
- `../windows-felles/README.md`: vindu, oppdatering, stemme og innlogging, felles med de andre Windows-appene.

## Delene

| Mappe | Innhold |
|---|---|
| `Budsjett.Core` | Motoren: regning, kø, lagring, tolking av tale. Ingen skjerm |
| `Budsjett.Core.Tests` | Testene av motoren |
| `Budsjett.App` | Skjermene. `Sider/` har én fil per side, `Prove/` har prøvemodus |

## Bruk

- **Innlogging:** samme e-post og passord som i Gjøreliste.
- **Tallene ligger på PC-en** (Visning), ikke i skyen. Første gang: skriv «Adresse til PC-en» (står i `status.txt` i budsjettmappa og på iPhone) og trykk «Koble til».
- **Slipp inn:** Windows viser en tosifret kode. Åpne Budsjett på iPhone og trykk «Slipp inn Windows», så Face ID. «Bruk reservekoden» virker alltid, også uten iPhone.
- **Hvor ofte:** appen kan lukkes og åpnes uten ny godkjenning så lenge budsjettet er åpent på PC-en. Ny godkjenning etter «Lås etter» uten bruk (1 time fra start), etter «Lås nå», og når PC-programmet har startet på nytt.
- **X skjuler appen i systemkurven.** «Avslutt» ligger der.
- **BankID** åpnes i nettleseren. Når du er ferdig der, kommer appen fram igjen. Skjer det ikke, åpner du den selv, og kontoene hentes.
- **Uten kontakt med PC-en** vises ingen gamle tall etter omstart: de lagres ikke på disken. Endringer som ikke er sendt, venter kryptert og sendes når appen er låst opp igjen. Er PC-en ikke satt opp ennå, virker appen mot skyen som før.
- Filene på PC-en er kryptert for Windows-brukeren.

## Bygge og prøve

```
dotnet build budsjett-windows/Budsjett.App -c Release -p:Platform=x64
dotnet test budsjett-windows/Budsjett.Core.Tests -c Release
```

Prøvemodus har oppdiktede tall, egen mappe (`%LOCALAPPDATA%\BudsjettProve`) og ingen kall på nettet:

```
Budsjett.exe --prove
Budsjett.exe --i-kurven --selvtest C:\sti\resultat.txt
Budsjett.exe --i-kurven --bilde alle C:\sti\mappe
Budsjett.exe --i-kurven --bilde budsjett C:\sti\bilde.jpg 720x800
```

`--bilde` og `--selvtest` er alltid prøve. Vinduet ligger utenfor skjermen, tar aldri tastaturet, og appen avslutter selv.
Navnene på sidene står i `Budsjett.App/Prove/Bilder.cs`. `--bilde innlogging` viser innloggingen.
