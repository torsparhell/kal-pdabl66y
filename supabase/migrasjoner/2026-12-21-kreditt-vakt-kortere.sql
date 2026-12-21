-- Tor 21.12.2026: varselet fra vakta for kjøringene på kreditt ble kuttet («brief nek…») fordi teksten klippes ved 290 tegn.
-- (1) kreditt_vakt samler problemene per type («3 feilet: ettermiddag, time, ki-sjekk; nektet tilgang: gjennomgang, brief; …»),
--     så alt får plass. Detaljene står fortsatt i data/kreditt_vakt_logg og i lista under varselet.
-- (2) Briefen ble nektet å telle gjoreliste_push_enheter (kjøringene har strammere tilgang fra gjennomgangen 21.12):
--     gjoreliste_push_enheter_antall() gir bare tallet, og instruks-brief bruker den.
-- Lagt inn med en do-blokk som byttet string_agg-linja i kreditt_vakt (se pg_get_functiondef for gjeldende tekst).
create or replace function public.gjoreliste_push_enheter_antall() returns integer
language sql stable security definer set search_path to 'public' as $$ select count(*)::int from gjoreliste_push_enheter $$;
revoke all on function public.gjoreliste_push_enheter_antall() from public, anon;
grant execute on function public.gjoreliste_push_enheter_antall() to kjoring, authenticated;
