-- Beskjed når noe vennene eller Tor har bestilt, ikke har gitt et livstegn på én time (Tor 23.12.2026). Klokka går fra siste livstegn, ikke fra bestillingen:
-- mange feilede runder på rad er ikke stans, for da jobbes det. Årsaken finner Edge-funksjonen venner-start
-- (stans.ts); her telles tiden. Tid i møte teller ikke. Én beskjed per stans, og ny når den har kommet i gang igjen og
-- stopper på nytt. Feiler det på samme måte igjen og igjen (ikke godkjent, kvote, butikken), er det samme stans. Bare en beskjed; ingenting stoppes.
create table if not exists public.venner_stans (app text primary key, spor text not null, minutter numeric not null default 0, sist timestamptz not null default now(), kode text, meldt text, jobbet boolean not null default false, liv timestamptz);
alter table public.venner_stans enable row level security; revoke all on public.venner_stans from public, anon, authenticated;

create or replace function public.venner_stans_oppdater(p jsonb, p_naa timestamptz default now()) returns integer language plpgsql security definer set search_path to '' as $f$
declare x jsonb; r public.venner_stans; n int := 0; samme text[] := array['feil','kvote','butikk','apple','dagen'];
begin
  perform pg_advisory_xact_lock(4715); -- to kall samtidig skal ikke gi to beskjeder
  delete from public.venner_stans s where not exists (select 1 from jsonb_array_elements(p) y where y->>'app' = s.app and y->>'spor' = s.spor);
  for x in select * from jsonb_array_elements(p) loop
    select * into r from public.venner_stans where app = x->>'app';
    if r.app is null then insert into public.venner_stans(app, spor, sist, liv) values (x->>'app', x->>'spor', p_naa, (x->>'liv')::timestamptz); continue; end if;
    -- høyst et kvarter om gangen: spørres det sjeldnere, vet vi ikke hva som skjedde imellom
    if (x->>'teller')::boolean then r.minutter := r.minutter + least(greatest(extract(epoch from p_naa - r.sist) / 60, 0), 15); end if;
    if (x->>'arbeid')::boolean then r.minutter := 0; r.jobbet := true; end if;
    if (x->>'liv')::timestamptz > coalesce(r.liv, '-infinity') then r.jobbet := true; r.liv := (x->>'liv')::timestamptz; r.minutter := case when (x->>'teller')::boolean then least(greatest(extract(epoch from p_naa - (x->>'liv')::timestamptz) / 60, 0), 15) else 0 end; end if;
    if (x->>'teller')::boolean and r.minutter >= 60 and (r.meldt is null or r.jobbet and (r.meldt <> x->>'kode' or not r.meldt = any(samme))) then
      insert into public.app_feil(tid, app, plattform, sted, melding, detaljer, fra_eier) values (p_naa, 'Venneapper', 'server', left(r.app, 40), left('Ingenting har skjedd på en time. ' || (x->>'tekst'), 300), jsonb_build_object('stans', x->>'kode'), false);
      r.meldt := x->>'kode'; r.jobbet := false; n := n + 1;
    end if;
    update public.venner_stans set minutter = r.minutter, sist = p_naa, kode = x->>'kode', meldt = r.meldt, jobbet = r.jobbet, liv = r.liv where app = r.app;
  end loop;
  return n;
end $f$;

-- Som venner_mac_ledig, men skiller møte fra en kalender som ikke svarer
create or replace function public.venner_kalender(p_minutter integer default 12) returns text language sql stable security definer set search_path to '' as $f$
  select case when public.venner_mac_ledig(p_minutter) then 'ledig'
    when not exists (select 1 from innsamling.kalendere where rolle = 'tor') or exists (select 1 from innsamling.kalendere where rolle = 'tor' and (feil is not null or sist_ok is null or sist_ok < now() - interval '1 hour')) then 'svarer_ikke' else 'mote' end $f$;
revoke all on function public.venner_stans_oppdater(jsonb, timestamptz), public.venner_kalender(integer) from public, anon, authenticated;
grant execute on function public.venner_stans_oppdater(jsonb, timestamptz), public.venner_kalender(integer) to service_role;
