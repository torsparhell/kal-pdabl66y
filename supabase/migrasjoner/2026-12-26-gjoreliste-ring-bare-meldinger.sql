-- «Ring meg» slo seg på av seg selv for e-post fra hvem som helst (2026-12-25-gj-gjoreliste-ring-fra-fremmed-epost, del 1):
-- regelen for huskebeskjeder i meldinger lette i hele kilden (src), der også avsendernavnet, emnet og Message-ID-en til
-- en e-post står. En e-post med «signal» eller «sms» i navnet eller emnet og ordet «husk» fikk dermed telefonen til å ringe.
-- Nå ses det bare på hva slags kilde det er (feltet k, som koden vår setter): melding, Signal, Messenger, SMS, iMessage.
-- Den forrige utgaven står i 2026-12-23-gjoreliste-ring.sql.
-- IKKE endret (venter på Tor): titler om å hente pakke slår fortsatt på ringing uansett kilde, også fra e-post.
create or replace function public.gjoreliste_ring_forslag() returns trigger
language plpgsql set search_path to 'public', 'pg_temp' as $$
declare
  kilde text := coalesce((select string_agg(lower(e->>'k'), ' ')
                            from jsonb_array_elements(case when jsonb_typeof(new.src) = 'array' then new.src else '[]'::jsonb end) e), '');
  tekst text := lower(coalesce(new.t,'') || ' ' || coalesce(new.w,'') || ' ' || coalesce(new.src::text,''));
begin
  if new.ring is null and (
       (kilde ~ '(melding|messenger|sms|signal|imessage)'
        and (tekst ~ '\mhusk' or (tekst ~ 'elisabeth' and tekst ~ '(skoop|søppel|ta med)')))
       or lower(coalesce(new.t,'')) ~ '(hent.*pakk|pakk.*(hent|kommet)|post i butikk)')
  then new.ring := true; end if;
  return new;
end $$;
