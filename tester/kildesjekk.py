#!/usr/bin/env python3
"""Vern mot at koblinger i skjermene faller ut igjen (kontrollrunden 26.12.2026). Skjermene kan ikke kjøres i testene,
så her sjekkes selve kildekoden: hver regel er en feil Tor har hatt, og linja som retter den.

    python3 tester/kildesjekk.py            (rot: repoet)      python3 tester/kildesjekk.py <annen rot>
Avslutter med 1 og sier hva som mangler."""
import pathlib, re, sys

ROT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parents[1])
REGLER = [
    ("hjem-mac/HjemMac/HovedVindu.swift",
     r"\.onDisappear \{ store\.beskjedSynes\(b\.id, false\) \}\s*(//[^\n]*\s*)*\.id\(b\.id\)",
     "Hjem Mac, Oversikt: ny beskjed mens siden står åpen merkes «Sett» (.id(b.id) etter onDisappear)"),
    ("hjem-mac/HjemMac/MenylinjeOgInnstillinger.swift",
     r"\.onDisappear \{ store\.beskjedSynes\(b\.id, false\) \}\s*(//[^\n]*\s*)*\.id\(b\.id\)",
     "Hjem Mac, menylinja: ny beskjed mens vinduet står åpent merkes «Sett» (.id(b.id) etter onDisappear)"),
    ("gjoreliste-mac/GjorelisteMac/MacViews.swift",
     r"private func plakatArk\(_ id: String\) -> some View \{[\s\S]{0,1200}?\.modifier\(LeggBortDatoArk\(\)\)",
     "Gjøreliste Mac: «Velg dato» virker i oppgavearket over plakaten (LeggBortDatoArk på arket)"),
    ("gjoreliste-mac/GjorelisteMac/MacViews.swift",
     r"\.modifier\(LeggBortDatoArk\(aktiv: plakatOppgave == nil\)\)",
     "Gjøreliste Mac: hovedvinduet viser ikke datovelgeren mens oppgavearket over plakaten er åpent"),
    ("gjoreliste-mac/GjorelisteMac/MacViews.swift",
     r"\.opacity\(felt == \.tittel \? 0 : 1\)[\s\S]{0,900}?\.focused\(\$felt, equals: \.tittel\)[\s\S]{0,6000}?\.focused\(\$felt, equals: \.notat\)",
     "Gjøreliste Mac: hele tittelen står mens Tor skriver i notatet (tittel og notat har hvert sitt fokus)"),
    ("gjoreliste-mac/GjorelisteMac/MacViews.swift",
     r"willTerminateNotification\)\) \{ _ in\s*if let n = gjeldende \{ lagreTekst\(n, straks: true\) \}",
     "Gjøreliste Mac: ⌘Q mens Tor skriver i tittelen eller notatet lagrer teksten rett i køen på disk"),
    ("gjoreliste-mac/GjorelisteMac/GjorelisteMacApp.swift",
     r"willTerminateNotification\)\) \{ _ in\s*store\.skrivForAvslutning\(\)",
     "Gjøreliste Mac: ⌘Q skriver lista og køen til disk før appen lukkes"),
    ("brev-ios/Brev/Views/ComposeView.swift",
     r"\.onChange\(of: fase\) \{ _, ny in\s*if ny != \.active, hasContent, !sendt, !borte, !lukketMedKnapp \{ LocalDrafts\.lagreIBakgrunnen\(context\) \}",
     "Brev iPhone: kladden skrives med en gang ved appbytte, ikke først 1,5 s etter siste tastetrykk"),
    ("brev-mac/BrevMac/MacComposeView.swift",
     r"willTerminateNotification\)\) \{ _ in\s*if !ferdig, !borte, hasContent \{ LocalDrafts\.save\(LocalDraft\(context\)\) \}",
     "Brev Mac: ⌘Q rett etter siste tastetrykk skriver kladden før appen lukkes"),
    ("hjem-android/app/src/main/java/no/sparhell/hjem/Skjermer.kt",
     r"DisposableEffect\(b\.id\) \{ m\.beskjedSynes\(b\.id, true\); onDispose \{ m\.beskjedSynes\(b\.id, false\) \} \}",
     "Hjem Android: bare beskjeder på skjermen merkes «Sett»"),
    ("loft-ios/Loft/Lager.swift",
     r"func slett\(_ o: Okt\) \{[\s\S]{0,900}?opplasting\[o\.id\]\?\.cancel\(\)[\s\S]{0,400}?slettISkyen\(o\.id\)",
     "Løft: en slettet økt kommer ikke tilbake (den utsatte opplastingen stoppes før økta slettes i skyen)"),
    ("loft-ios/Loft/Lager.swift",
     r"guard Regn\.visHentefeil\(automatisk: !tving, urlKode: \(error as\? URLError\)\?\.errorCode\) else \{ return \}\s*visFeil\(error, sted: \"hent\"\)",
     "Løft: tatt fram uten dekning gir ikke feilbanner (Regn.visHentefeil avgjør, prøvd i loft-ios/tester)"),
    ("loft-ios/Loft/Lager.swift",
     r"sistHentet = Date\(\)\s*(//[^\n]*\s*)*if feil\?\.sted == \"hent\" \{ feil = nil \}",
     "Løft: banneret om at hentingen feilet, tas bort når neste henting går bra"),
    ("hjem-mac/HjemMac/ListerOgBeskjeder.swift",
     r"private func slettValgte\(\) \{[\s\S]{0,400}?let rader = store\.liste\.filter \{ valgt\.contains\(\$0\.id\) \}[\s\S]{0,120}?await store\.slett\(rader\)",
     "Hjem Mac: flere valgte rader slettes samlet, så Angre henter alle tilbake (Angrebunke, prøvd i tester/Tester/Hjem)"),
]
feil = 0
for fil, monster, hva in REGLER:
    sti = ROT / fil
    tekst = sti.read_text(encoding="utf-8") if sti.exists() else ""
    if re.search(monster, tekst):
        print("✓", hva)
    else:
        print("✗", hva, f"({fil})")
        feil = 1
sys.exit(feil)
