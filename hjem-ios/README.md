# Hjem – iPhone og iPad

Native SwiftUI-app for hjem-huben. Samme data som nettsiden `hjem/` (Supabase-tabellene `hjem_liste`, `hjem_beskjed`, `hjem_innstillinger`).

- Bundle-ID: `no.sparhell.hjem` · Workflow: `hjem-ios.yml` · Universell (iPhone + iPad)
- iPhone: én liste (vær, husk i dag, beskjeder, handle-/huskeliste)
- iPad: tre kolonner med stor klokke. «Veggskjerm» i Innstillinger holder skjermen på
- Beskjeder tegnes med PencilKit (Apple Pencil eller finger) og lagres i det felles strekformatet, så Android og nettsiden kan vise dem
- Været fra MET Norway, posisjonen lagres én gang i `hjem_innstillinger` (`sted`)
- Henter nytt hvert 20. sekund mens appen er åpen

Appen er laget i App Store Connect under navnet «bumhjem» (29.11.2026). På hjemskjermen heter den «Hjem».

## Uten nett (0.2)
- Siste lister, beskjeder og posisjon lagres på enheten (`hjem-cache.json`) og vises med en gang appen åpnes.
- Nye ting, avkrysninger, sletting og beskjeder lagres først på enheten og legges i en kø som sendes når nettet er tilbake (hver gang appen henter, hvert 20. sekund).
- Feiler hentingen, vises raden «Uten nett» / «Får ikke kontakt» øverst med hvor gamle dataene er og hvor mange endringer som venter.

## Veggskjerm på iPad (30.11.2026)
iPaden viser store fliser: klokke, vær, husk i dag, siste beskjed, kalender (i dag og i morgen) og handleliste. Kalenderen hentes fra Google med nøklene på serveren (`VeggKalender`), og kalenderne velges bak blyanten på flisa.

## Veggen på iPhone Duo (28.12.2026)
Åpnes telefonen, viser den indre skjermen den samme veggen som iPaden, krympet. Flyttes en flis på den ene, flyttes den på den andre (`VeggSynk`, rader «hjem.vegg.…» i `hjem_innstillinger`, sanntid i `VeggSynk.lytt`). iPaden legger inn første utgave, så den må ha åpnet den nye versjonen én gang. Hver iPad har sin egen vegg (`Vegger.swift`, rader «hjem.vegger.<id>.…»), og telefonen velger hvilken den viser.

## Google Foto i bildeflisa (27.12.2026)
- Hold på flisa, blyanten, «Kilde: Google Foto», «Velg bilder i Google Foto». Valget gjøres i Googles egen velger (høyst 500 bilder) og lastes ned til iPaden. Nye bilder i et album kommer ikke av seg selv: velg på nytt.
- Krever «Google Photos Picker API» slått på i Google Cloud-prosjektet, med tilgangen `photospicker.mediaitems.readonly` på samtykkeskjermen.
- Samsung Galleri har ikke noe API iPaden kan bruke. Derfor sender Hjem på Android albumet selv:

## Telefonen i bildeflisa (27.12.2026)
- Hold på flisa, blyanten, «Kilde: Telefonen». Albumet velges på telefonen (Hjem på Android → Innstillinger → «Album til veggen»).
- Bildene ligger i den private Storage-bøtta `hjem-veggbilder` og lastes ned til iPaden (hvert 5. minutt mens flisa vises). Det som tas ut av albumet, slettes også på iPaden.

## Spotify-flisa (28.12.2026)
- Styrer Spotify-appen på den samme skjermen med Spotifys iOS SDK (`github.com/spotify/ios-sdk`, låst til 5.0.1 med revisjon). Krever Spotify-appen installert og logget inn, og Premium på kontoen som eier koblingen.
- Koblingen lages hos Spotify (developer.spotify.com, Dashboard, Create app). Redirect URI: `no.sparhell.hjem.spotify://svar`. Bundle ID: `no.sparhell.hjem`. Kryss av for iOS og Web API. Andre enn eieren må legges inn under User Management.
- Client ID legges i `hjem_innstillinger`, raden `spotify`: `{"v": {"klient": "<Client ID>"}}`. Appen finner den selv, uten ny versjon. Client secret skal aldri lagres noe sted.
- Spillelistene: OAuth med PKCE per profil, `GET /v1/me/playlists`, tilgangene `playlist-read-private playlist-read-collaborative app-remote-control`. Nøklene ligger i nøkkelringen. Innloggingen varer i 180 dager.

## Varsler (0.3, 2.12.2026)
- Innstillinger → Varsler → «Nye beskjeder og ting på listene» (på som standard på iPhone, av på iPad/veggskjerm).
- Telefonen lagrer push-tokenet og hvem som bruker den i `hjem_push_enheter`. Triggerne `hjem_push_beskjed` og `hjem_push_liste` kaller Edge-funksjonen `hjem-push` (kode i `supabase/functions/hjem-push/`), som sender med APNs (samme nøkler som Brev).
- Beskjeder varsles til den de er til (eller alle andre enn avsenderen når de er til «Alle»). Listeting varsles til alle andre enn den som la dem til. Ingen banner mens appen er åpen.
