# Rulleliste: den felles lista
`fliser/rulleliste.tsx` brukes av alle fliser med liste. Den er koblet til Handleliste, Huskeliste og egne lister. De andre (Gjøreliste, Husarbeid, Almanakk, Brev, Nyheter) gjør slik:

```tsx
import { Rulleliste, RULLVALG, useRull } from './rulleliste';

const rull = useRull(p.valg);                    // øverst i flisa, alltid (det er en hook)
<Rulleliste rader={[{ id, rad: <Rad /> }]} rull={rull} gap={8} bunn="#1C1C1E" />
```
og `RULLVALG` i `valg` på flisa, rett før de felles valgene.

- Lista må ligge i en flate med fast høyde (`flex: 1`), rett i flisa og aldri inne i en annen rullende flate.
- `bunn` er fargen nederst i flisa som hex, til toningen. Utelates den, dempes raden som er kuttet.
- `n` på en rad: hvor mange ting den rommer, når lista har flere kolonner.
- `rest` («og N til») er **bare for Handleliste**. De andre viser antallet i overskriften.
- Får alt plass, rulles det ikke, uansett valg.
- Stor visning: bruk vanlig `ScrollView`. Den kan alltid rulles.
- `Rader` i `deler-kjente1.tsx` kan byttes direkte: `mellom` → `gap`, og `spalter` lages som rader på forhånd (se `iKolonner` i `kjente2/verktoy.tsx`).

## Bryteren i Innstillinger
«Rull i lister», av som standard, i raden `hjem.prove.rn.lister.rull`. Menyen melder den til flisene ved start og når den endres:
```ts
settKilde('lister', { status: 'klar', data: { rull } });
```
Uten kilden er rulling av. Broen kan overse ønsket om kilden `lister`: den kommer fra React Native selv.
Valget på flisa (`valg.rull`): `''` som i Innstillinger, `'paa'` eller `'av'`.
