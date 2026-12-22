# Moonbum (Tors utgave av VoidLink)

Strømmeklient for Sunshine, bygd fra Tors fork: `torsparhell/VoidLink-previously-moonlight-zwm`, grenen `tor`.
Koden ligger i forken, ikke her. Her ligger bare `KILDE` (hvilken commit som bygges) og byggejobben `.github/workflows/voidlink-ios.yml`.

- Bundle-ID: `no.sparhell.moonbum`, navn på hjemskjermen «Moonbum».
- Bygges bare på GitHubs maskiner, aldri på MacBooken (koden kommer utenfra).
- Endringene og ønskelista står i `tor/README.md` i forken. Status: ctx `p-voidlink` i Supabase.
- Ny versjon: push til `tor` i forken, sett `REF` (og eventuelt `VERSJON`) i `KILDE` og push hit.
- Prøvebygg uten opplasting (22.12.2026): `gh workflow run voidlink-ios.yml --ref <gren, aldri main> -f last_opp=false -f ref=<commit i forken>`. Bare byggejobben kjører, App Store-nøkkelen brukes ikke. Start det fra en annen gren enn `main`: `opplasting.py` regner et håndstartet bygg på `main` som en bestilt opplasting.
