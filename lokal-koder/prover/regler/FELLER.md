# Vanlige feller i SwiftUI
Gå gjennom lista når skjermene er skrevet. Testene dine oppdager ikke alle disse.
1. **To knapper i samme rad i en List** utløses begge når raden trykkes. Gi hver knapp `.buttonStyle(.borderless)` eller `.plain`, eller bruk NavigationLink for raden og en `.borderless`-knapp for handlingen.
2. **Tall i Text får tusenskille:** `Text("\(2026)")` blir «2 026». Skriv årstall med `Text(String(aar))` eller `Text(verbatim:)`.
3. **En Button som rad gjør all tekst blå.** Bruk NavigationLink, eller sett `.foregroundStyle(.primary)` på teksten og `.buttonStyle(.plain)`.
4. **Lagre og Avbryt i et skjema** hører hjemme i verktøylinja: `ToolbarItem(placement: .confirmationAction)` og `.cancellationAction`.
5. **Grafer med faste bredder** går utenfor skjermen. Bruk Swift Charts, eller regn ut bredden fra plassen som finnes. 31 dager får ikke hvert sitt tall under.
6. **`.overlay` og bobler** kan dekke en knapp, og de blir stående hvis ingenting fjerner dem. Fjern dem med `.task(id:)` og `try? await Task.sleep`.
7. **Noe som ligger over en List i en VStack** mister marger og bakgrunn. Legg det inn i lista som en egen seksjon.
8. **`.refreshable { Task { … } }`** er ferdig med en gang. Bruk `await` direkte.
9. **Datoer vises på norsk:** «29. desember 2026», aldri «2026-12-29».
10. **`@State` som settes fra en parameter,** følger ikke med når parameteren endres.
