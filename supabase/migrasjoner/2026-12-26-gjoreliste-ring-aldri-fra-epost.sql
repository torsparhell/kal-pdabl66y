-- «Ring meg» (Tor 26.12.2026, «10: nei»): en e-post skal aldri slå på ringing av seg selv, heller ikke når den handler om
-- å hente en pakke (2026-12-25-gj-gjoreliste-ring-fra-fremmed-epost, del 2). E-post kjennes igjen på kildetypen (feltet k,
-- som koden vår setter), ikke på tekst avsenderen styrer. Oppgaver Tor skriver selv og meldinger virker som før, og
-- ringing han slår på selv, røres ikke (ring er da ikke null). Forrige utgave: 2026-12-26-gjoreliste-ring-bare-meldinger.sql.
create or replace function public.gjoreliste_ring_forslag() returns trigger
language plpgsql set search_path to 'public', 'pg_temp' as $$
declare
  kilde text := coalesce((select string_agg(lower(e->>'k'), ' ')
                            from jsonb_array_elements(case when jsonb_typeof(new.src) = 'array' then new.src else '[]'::jsonb end) e), '');
  tekst text := lower(coalesce(new.t,'') || ' ' || coalesce(new.w,'') || ' ' || coalesce(new.src::text,''));
begin
  if new.ring is null and kilde !~ 'e-?post' and (
       (kilde ~ '(melding|messenger|sms|signal|imessage)'
        and (tekst ~ '\mhusk' or (tekst ~ 'elisabeth' and tekst ~ '(skoop|søppel|ta med)')))
       or lower(coalesce(new.t,'')) ~ '(hent.*pakk|pakk.*(hent|kommet)|post i butikk)')
  then new.ring := true; end if;
  return new;
end $$;
