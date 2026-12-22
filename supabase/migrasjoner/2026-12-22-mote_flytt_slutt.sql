-- Flyttes et møte til en ny tid («Endre møtet» i appene og artefakten skriver bare start), sto slutten og programmet igjen
-- på den gamle datoen: møtet ble aldri «Pågår nå», eller pågikk i flere uker (kontroll 2026-12-22-ko-mote-8).
-- Nå flyttes slutten like mye som starten, og programmet like mange dager – bare når de hørte til den gamle datoen og
-- ikke er endret i samme skriving. Gjelder alle som flytter et møte: appene, artefakten og Claude.
create or replace function public.mote_flytt_slutt() returns trigger
language plpgsql set search_path to '' as $$
declare
  v_gml timestamp := old.start at time zone 'Europe/Oslo';
  v_ny timestamp := new.start at time zone 'Europe/Oslo';
  v_dager int := v_ny::date - v_gml::date;
begin
  if old.slutt is not null and new.slutt is not distinct from old.slutt and old.slutt >= old.start then
    new.slutt := ((old.slutt at time zone 'Europe/Oslo') + (v_ny - v_gml)) at time zone 'Europe/Oslo';
  end if;
  if v_dager <> 0 and new.tidsplan is not distinct from old.tidsplan and jsonb_typeof(old.tidsplan) = 'array'
     and (select min(((p->>'tid')::timestamptz at time zone 'Europe/Oslo')::date) from jsonb_array_elements(old.tidsplan) p) = v_gml::date then
    new.tidsplan := (select jsonb_agg(case when p->>'tid' is null then p else jsonb_set(p, '{tid}', to_jsonb(to_char(
        ((((p->>'tid')::timestamptz at time zone 'Europe/Oslo') + make_interval(days => v_dager)) at time zone 'Europe/Oslo') at time zone 'UTC',
        'YYYY-MM-DD"T"HH24:MI:SS"Z"'))) end order by n)
      from jsonb_array_elements(old.tidsplan) with ordinality x(p, n));
  end if;
  return new;
exception when others then
  return new;   -- et program med en tid som ikke kan leses, skal aldri stoppe at møtet flyttes
end $$;
revoke all on function public.mote_flytt_slutt() from public, anon, authenticated;

drop trigger if exists mote_moter_flytt_slutt on public.mote_moter;
create trigger mote_moter_flytt_slutt before update of start on public.mote_moter
  for each row when (old.start is not null and new.start is not null and new.start is distinct from old.start)
  execute function public.mote_flytt_slutt();

-- Ett møte sto med slutt dagen før start etter at det ble flyttet: slutten settes til samme klokkeslett på riktig dag.
update public.mote_moter set slutt = slutt + (((start at time zone 'Europe/Oslo')::date - (slutt at time zone 'Europe/Oslo')::date) || ' days')::interval
 where slutt < start and (slutt at time zone 'Europe/Oslo')::time > (start at time zone 'Europe/Oslo')::time;
