-- slutt-tilgang-5 (22.12.2026): regnskap_regninger_sjekk() lager «betal …»-gjøremål av radene her. Kjøringene leser fremmed e-post
-- og skriver aldri i tabellen selv, så de får bare lese den. En lurt kjøring kan da ikke plante en falsk regning.
revoke insert, update, delete, truncate on public.regnskap_regninger from kjoring;
