# Moonbum (Tors utgave av VoidLink)

Strømmeklient for Sunshine, bygd fra Tors fork: `torsparhell/VoidLink-previously-moonlight-zwm`, grenen `tor`.
Koden ligger i forken, ikke her. Her ligger bare `KILDE` (hvilken commit som bygges) og byggejobben `.github/workflows/voidlink-ios.yml`.

- Bundle-ID: `no.sparhell.moonbum`, navn på hjemskjermen «Moonbum».
- Bygger på MacBooken så lenge bryteren `BARE_MACBOOK` står på (Tor 2.1.2027: «Ja flytt moonbum til MacBook også»), ellers på GitHubs maskiner. For annen fremmed kode gjelder fortsatt: aldri på MacBooken. Se øverst i `BYGG-MACBOOK.md`.
- Endringene og ønskelista står i `tor/README.md` i forken. Status: ctx `p-voidlink` i Supabase.
- Ny versjon: push til `tor` i forken, sett `REF` (og eventuelt `VERSJON`) i `KILDE` og push hit.
- Prøvebygg uten opplasting (22.12.2026): `gh workflow run voidlink-ios.yml --ref <gren, aldri main> -f last_opp=false -f ref=<commit i forken>`. Bare byggejobben kjører, App Store-nøkkelen brukes ikke. Start det fra en annen gren enn `main`: `opplasting.py` regner et håndstartet bygg på `main` som en bestilt opplasting.
