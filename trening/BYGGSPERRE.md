# Nødbremsen på byggingen av Elisabeths apper

Hun har ingen vanlig byggegrense. Bremsen stopper bare en feil som går i ring: etter 30 kjøringer på et døgn (fra kl. 05, alle appene til sammen,
feilede medregnet) venter resten til neste morgen. Ønskene blir stående i kø, og `elisabeth-vakt` starter dem da. Hun får én rolig setning om det.

- Tallet: `update vaner_oppsett set verdi = '{"maks":40,"morgen":5}' where nokkel = 'bygg:grense';` Det gjelder med en gang.
- Hvor mange i dag: `select count(*) from elisabeth_bygg b, elisabeth_bygg_dogn() d where b.startet >= d.fra;`
- Svarer ikke databasen, bygges det som før.

## Legge ut (i denne rekkefølgen)
1. Kjør `supabase/migrasjoner/2026-12-23-elisabeth-byggsperre.sql` i prosjektet `oqdjxiokzjepznvhbvkn`. Den venter høyst 3 sekunder på en lås. Stopper den, er
   ingenting endret, og den kan kjøres på nytt. Dagens funksjoner merker ikke noe.
2. Flett grenen `elisabeth-sperre` til `main`, og push med `[skip ci]` i den siste commit-meldingen. Uten det legger `edge-utlegg.yml` ut noen av funksjonene av seg selv.
3. Legg ut funksjonene for hånd: Actions → «Edge-funksjoner → Supabase» → Run workflow, med
   `trening-agent,vaner-agent,trening-claude,vaner-claude,elisabeth-vakt` i feltet «funksjoner».
4. Se at `select elisabeth_bygg_status();` gir `fullt: false`, og at neste kjøring gir én rad i `elisabeth_bygg`.

## Angre (funksjonene først)
Er også nye apper (`trening/ny-app/`) lagt ut, må de angres **først**, etter `trening/ny-app/README.md`: de bygger på bremsen.

Haster det, holder det å heve tallet til 100000. Ellers:
1. `git revert` av commitene på `main`, med `[skip ci]`.
2. Legg ut de samme fem funksjonene for hånd som i punkt 3 over.
3. Først da: `supabase/migrasjoner/2026-12-23-elisabeth-byggsperre-angre.sql`.

Prøver (oppdiktede data, uten nett): `trening/tester/edge_test.ts`, `kjede_test.py`, `nokkel_test.py` og `bash trening/tester/db/kjor.sh`.
