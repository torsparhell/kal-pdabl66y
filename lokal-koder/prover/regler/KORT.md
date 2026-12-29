# Reglene til Tor, kort
Appen er til Tor og skal føles som en av Apples egne apper på iPhone Duo. Den ytre skjermen er bred og lav (466 × 678 pt), så høyden er knapp.
1. **Systemets egne deler:** TabView, NavigationStack, List, Form, toolbar, sheet, `.refreshable`, `ContentUnavailableView`. Aldri egne linjer øverst eller nederst (`safeAreaInset`), egne tilbakeknapper eller flytende pluss-knapp.
2. **Knapper i verktøylinja** har både symbol og tittel (`Label`). Lag-ny-knappen er uthevet og ligger nederst i søylen: `ToolbarItem(placement: .bottomBar)` med `.borderedProminent`. Slett og annet som ikke kan angres, ligger øverst.
3. **Hver handling har en synlig knapp.** Sveip og langt trykk kommer i tillegg, aldri i stedet for.
4. **Aldri «…».** Ingen tekst kuttes (`lineLimit(1)`, `truncationMode`), og ingen prikker i tekst eller knapper. Få plass til hele teksten, eller skriv den kortere.
5. **Ingen bokser som må trykkes bort.** Gjør handlingen med en gang, og vis en liten boble nederst med «Angre» i 5–6 sekunder. Aldri «OK», «Ja» eller «Fortsett» alene på en knapp.
6. **Autolagring:** alt som skrives, lagres med en gang. «Avbryt» lagrer ingenting.
7. **Hver rad fører til noe han kan gjøre**, og sier hvem, hva og når. En rad er høyst to linjer. Hovedhandlingen synes uten å rulle.
8. **Hvert trykk gir svar med en gang**, også haptikk (`sensoryFeedback`) når noe blir gjort eller angret.
9. **Ikke rødt** på ting som skal gjøres. Systemfarger, systemskrift med Dynamic Type (aldri `.font(.system(size:))`), `.monospacedDigit()` på tall, SF Symbols og ikke tegn som ✓ eller ★. Mørk modus skal virke.
10. **Vennlig og motiverende:** vis framgang og det som er gjort, ikke store tall over det som gjenstår. Tomme lister sier hva som skjer og hva han kan gjøre.
11. Bruk `Button`, ikke `onTapGesture`. Ikke `asyncAfter`, `UIScreen.main` eller skjult navigasjonslinje.
`prov.sh` kjører også en designsjekk. Den stopper på de vanligste bruddene, men den ser ikke alt.
