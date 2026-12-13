# Gjøreliste for Mac

Mac-utgaven av Gjøreliste (Tor 2.12.2026). Den deler data- og logikkoden med iPhone-appen
(`gjoreliste-ios/Gjoreliste/API.swift`, `Ko.swift`, `Score.swift`, `Store.swift`, `Krasjrapport.swift` og `Shared/WidgetShared.swift`),
mens skjermene er egne Mac-skjermer i `GjorelisteMac/`.

- **Tre kolonner som Påminnelser:** poengtoppen og listene (I dag, Gjøremål, Husarbeid, Senere i dag, Lagt bort, Gjort (i dag øverst, så historikken), Venter, prosjekter) | oppgavene | oppgaven.
- **Samme lister, score, viktighet og innstillinger** som iPhone og nettsiden (lagret i Supabase).
- **Dra og slipp** oppgaver til en liste i sidepanelet: legg bort («Ikke nå»), hent tilbake, huk av eller bytt prosjekt.
- **Sveip med to fingre** på styreflaten: til venstre stryker, til høyre «Ikke nå» (eller «Hent tilbake» i «Lagt bort»).
- **Høyreklikk** en oppgave: gjort, ikke nå / hent tilbake, viktighet, flytt til prosjekt, kopier tekst, stryk.
- **Husarbeid-kjedene** (oppvask, klesvask, søppel) som menyer i verktøylinja og i menyen Husarbeid.
- **Angre-boble** nederst, og ⌘Z.
- **Del-menyen** (12.12.2026): «Gjøreliste» i Del-menyen i Safari, Notater, Mail osv. gjør en lenke eller tekst til en ny oppgave (målet `GjorelisteMacDel`, samme kø som iPhone-utvidelsen). Oppgaven dukker opp når Gjøreliste kommer fram.
- **Søk** i alle oppgavene, også gjort og strøket (⌘F), som på iPhone og nettsiden.
- **Innstillinger** (⌘,): lista, standard viktighet, hvor mye frist/hast/venting teller, historikk for husarbeid, kontoer.

Hurtigtaster: ⌘N ny oppgave (⌘↩ gjort med en gang, ⌥↩ neste), ⌘↩ gjort, ⌘T ikke nå, ⌥⌘↑ hev og ⌥⌘↓ demp, ⌘F søk,
⌥⌘S viktig for meg, ⌘⌫ stryk, ⌘Z angre, ⌘R oppdater, ⌘1–7 listene (⌘6 Gjort, ⌘7 Venter).

Påminnelser synkes ikke fra Mac-en (det gjør iPhone-appen), så oppgavene ikke blir doble.
Bundle-ID er den samme som iPhone-appen (`no.sparhell.gjoreliste`), så Mac-utgaven er samme app i App Store Connect.
Bygges av `.github/workflows/gjoreliste-mac.yml`.
