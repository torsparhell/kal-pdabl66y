-- Vakt for kjøringene på API-kreditten (Tor 20.12.2026: «sørg for at vi nå jevnlig sjekker hvordan dette faktisk funker –
-- blir noe glemt eller skippet? er det noe som ikke går som det skal? har vi nok credits eller er det noe som bruker for mye?»).
-- Bruker ingen Claude-kvote. Daglig: kreditt_vakt() varsler bare når noe er galt. Ukentlig: oppsettsjekken leser kreditt_helse(7).

-- Når en jobb ble flyttet til kreditten (så tider før det ikke regnes som skippet)
alter table public.planlagt_jobb add column if not exists aktiv_fra timestamptz;
create or replace function public.planlagt_jobb_aktiv_fra() returns trigger language plpgsql as $$
begin if new.aktiv and not coalesce(old.aktiv, false) then new.aktiv_fra := now(); end if; return new; end $$;
drop trigger if exists planlagt_jobb_aktiv_fra on public.planlagt_jobb;
create trigger planlagt_jobb_aktiv_fra before insert or update of aktiv on public.planlagt_jobb for each row execute function public.planlagt_jobb_aktiv_fra();

create table if not exists public.kreditt_oppsett (
  id int primary key default 1 check (id = 1),
  mnd_kreditt_usd numeric not null default 200,   -- Ultra: 200 USD i måneden (Max: 100)
  fornyes_dag int not null default 10,             -- kreditten fornyes den 10. hver måned
  varsle_andel numeric not null default 0.85       -- varsle når anslaget for perioden passerer 85 %
);
insert into public.kreditt_oppsett (id) values (1) on conflict do nothing;
alter table public.kreditt_oppsett enable row level security;
drop policy if exists owner_all on public.kreditt_oppsett;
create policy owner_all on public.kreditt_oppsett for all to authenticated using (is_owner()) with check (is_owner());

create table if not exists public.kreditt_vakt_logg (
  id bigserial primary key,
  tid timestamptz not null default now(),
  problemer jsonb,
  tall jsonb,
  varslet boolean not null default false
);
alter table public.kreditt_vakt_logg enable row level security;
drop policy if exists owner_all on public.kreditt_vakt_logg;
create policy owner_all on public.kreditt_vakt_logg for all to authenticated using (is_owner()) with check (is_owner());

create or replace function public.kreditt_helse(p_dager int default 1)
returns jsonb language plpgsql security definer set search_path = public, innsamling as $$
declare
  o record; j record; t text; slot timestamptz; p jsonb := '[]'::jsonb;
  fra timestamptz := now() - make_interval(days => p_dager);
  periode_start date; periode_slutt date; brukt numeric; brukt_kjoringer numeric; brukt_live numeric; anslag numeric; n int;
begin
  select * into o from kreditt_oppsett where id = 1;

  -- 1. SKIPPET: hver aktiv jobb skal ha en kjøring innen 25 min etter hver fast tid (slutt før nå - 50 min, så pågående ikke teller)
  for j in select * from planlagt_jobb where aktiv loop
    foreach t in array j.tider loop
      for slot in
        select ((d::date + t::time) at time zone 'Europe/Oslo')
        from generate_series((fra at time zone 'Europe/Oslo')::date, (now() at time zone 'Europe/Oslo')::date, interval '1 day') d
      loop
        if slot between greatest(fra, j.aktiv_fra) and now() - interval '50 minutes'
           and not exists (select 1 from kreditt_kjoring k where k.jobb = j.jobb and k.startet between slot - interval '5 minutes' and slot + interval '25 minutes') then
          p := p || jsonb_build_object('type', 'skippet', 'jobb', j.jobb, 'tid', to_char(slot at time zone 'Europe/Oslo', 'DD.MM HH24:MI'));
        end if;
      end loop;
    end loop;
  end loop;
  -- Avkryssingen startes av BRIEF: én per dag når brief er på kreditten
  if exists (select 1 from planlagt_jobb where jobb = 'brief' and aktiv and aktiv_fra < now() - interval '1 day') then
    for slot in select generate_series(date_trunc('day', fra at time zone 'Europe/Oslo'), date_trunc('day', now() at time zone 'Europe/Oslo'), interval '1 day') loop
      if (slot + interval '10 hours') at time zone 'Europe/Oslo' between fra and now()
         and not exists (select 1 from kjoringer where type = 'avkryss' and (startet at time zone 'Europe/Oslo')::date = slot::date) then
        p := p || jsonb_build_object('type', 'skippet', 'jobb', 'avkryss', 'tid', to_char(slot, 'DD.MM'));
      end if;
    end loop;
  end if;

  -- 2. FEILET eller HENGT
  for j in select jobb, startet, status, left(feil, 160) feil from kreditt_kjoring
           where startet > fra and (status is distinct from 'ok') and (status is not null or startet < now() - interval '50 minutes') loop
    p := p || jsonb_build_object('type', coalesce(nullif(j.status, ''), 'hengt'), 'jobb', j.jobb,
      'tid', to_char(j.startet at time zone 'Europe/Oslo', 'DD.MM HH24:MI'), 'feil', j.feil);
  end loop;
  -- Kjøringene selv sa «delvis»/«feilet», eller ble aldri ferdige
  for j in select type, startet, status, left(coalesce(ikke_sjekket::text, rapport), 160) hva from kjoringer
           where startet > fra and type in (select jobb from planlagt_jobb)
             and (status in ('delvis', 'feilet') or (status = 'pågår' and startet < now() - interval '1 hour')) loop
    p := p || jsonb_build_object('type', 'kjoring-' || j.status, 'jobb', j.type, 'tid', to_char(j.startet at time zone 'Europe/Oslo', 'DD.MM HH24:MI'), 'feil', j.hva);
  end loop;

  -- 3. GLEMT: ting som skulle vært tatt, men blir liggende
  select count(*) into n from innsamling.ubehandlet where dato < now() - interval '24 hours';
  if n > 0 then p := p || jsonb_build_object('type', 'glemt', 'hva', n || ' e-poster ubehandlet i over et døgn'); end if;
  select count(*) into n from tasks where needs_triage and not coalesce(done, false) and not coalesce(dropped, false) and created_at < now() - interval '12 hours';
  if n > 0 then p := p || jsonb_build_object('type', 'glemt', 'hva', n || ' gjøremål ikke triagert på over 12 timer'); end if;
  select count(*) into n from innsamling.beeper where not fra_meg and behandlet_at is null and tid < now() - interval '24 hours' and tid > now() - interval '7 days';
  if n > 0 then p := p || jsonb_build_object('type', 'glemt', 'hva', n || ' meldinger (Beeper) ubehandlet i over et døgn'); end if;
  select count(*) into n from innsamling.drive where behandlet_at is null and hentet_at < now() - interval '48 hours';
  if n > 0 then p := p || jsonb_build_object('type', 'glemt', 'hva', n || ' Drive-dokumenter ikke gått gjennom på to døgn'); end if;
  for j in select del, navn, left(feil, 120) feil from innsamling.helse where feil is not null or sist_ok < now() - interval '3 hours' loop
    p := p || jsonb_build_object('type', 'innsamler', 'hva', j.del || ' ' || j.navn, 'feil', coalesce(j.feil, 'ikke hentet på over 3 timer'));
  end loop;

  -- 4. KREDITT: forbruk i perioden (fra siste fornyelse) og anslag for hele perioden
  periode_start := case when extract(day from (now() at time zone 'Europe/Oslo')) >= o.fornyes_dag
    then date_trunc('month', now() at time zone 'Europe/Oslo')::date + (o.fornyes_dag - 1)
    else (date_trunc('month', now() at time zone 'Europe/Oslo') - interval '1 month')::date + (o.fornyes_dag - 1) end;
  periode_slutt := (periode_start + interval '1 month')::date;
  select coalesce(sum(kost_usd), 0) into brukt_kjoringer from kreditt_kjoring where startet >= periode_start;
  select coalesce((select sum(kost_usd) from regnskap_live_ko where lagt_inn >= periode_start), 0)
       + coalesce((select sum(kost_usd) from innsamling.live_ko where lagt_inn >= periode_start), 0) into brukt_live;
  brukt := brukt_kjoringer + brukt_live;
  -- Anslag: snittet per døgn de siste 7 dagene (eller siden start) ganget med dagene som er igjen
  anslag := brukt + (
    (select coalesce(sum(kost_usd), 0) from kreditt_kjoring where startet > now() - interval '7 days')
    + coalesce((select sum(kost_usd) from regnskap_live_ko where lagt_inn > now() - interval '7 days'), 0)
    + coalesce((select sum(kost_usd) from innsamling.live_ko where lagt_inn > now() - interval '7 days'), 0)
  ) / least(7, greatest(1, extract(epoch from now() - (select coalesce(min(startet), now() - interval '1 day') from kreditt_kjoring)) / 86400))
    * greatest(0, periode_slutt - (now() at time zone 'Europe/Oslo')::date);
  if anslag > o.mnd_kreditt_usd * o.varsle_andel then
    p := p || jsonb_build_object('type', 'kreditt', 'hva', format('Anslag %s av %s USD før %s (brukt %s)',
      round(anslag), o.mnd_kreditt_usd, to_char(periode_slutt, 'DD.MM'), round(brukt, 1)));
  end if;
  -- Enkeltkjøringer som kostet over 2,5× snittet for jobben (og over 1 USD)
  for j in select k.jobb, k.startet, k.kost_usd, s.snitt from kreditt_kjoring k
           join (select jobb, avg(kost_usd) snitt from kreditt_kjoring where startet > now() - interval '14 days' and kost_usd is not null group by jobb) s using (jobb)
           where k.startet > fra and k.kost_usd > greatest(1, 2.5 * s.snitt) loop
    p := p || jsonb_build_object('type', 'dyr', 'jobb', j.jobb, 'tid', to_char(j.startet at time zone 'Europe/Oslo', 'DD.MM HH24:MI'),
      'hva', format('%s USD (snitt %s)', round(j.kost_usd, 2), round(j.snitt, 2)));
  end loop;

  return jsonb_build_object(
    'problemer', p,
    'tall', jsonb_build_object(
      'periode', to_char(periode_start, 'DD.MM') || '–' || to_char(periode_slutt, 'DD.MM'),
      'kreditt_usd', o.mnd_kreditt_usd,
      'brukt_usd', round(brukt, 2),
      'brukt_kjoringer_usd', round(brukt_kjoringer, 2),
      'brukt_live_usd', round(brukt_live, 2),
      'anslag_periode_usd', round(anslag, 0),
      'per_jobb', (public.kreditt_status(greatest(p_dager, 7)))->'per_jobb',
      'merk', 'Brukt teller ikke API-kall som ikke logger kostnad (mote-vakt, brev-stemme o.l.)'));
end $$;

-- Daglig vakt kl. 10:05 og 20:05 (Oslo). Varsler bare ved nye problemer, aldri det samme to ganger på rad.
create or replace function public.kreditt_vakt()
returns jsonb language plpgsql security definer set search_path = public as $$
declare h jsonb; forrige jsonb; tekst text; n int;
begin
  if to_char(now() at time zone 'Europe/Oslo', 'HH24') not in ('10', '20') then return null; end if;
  h := kreditt_helse(1);
  select problemer into forrige from kreditt_vakt_logg order by id desc limit 1;
  n := jsonb_array_length(h->'problemer');
  if n > 0 and h->'problemer' is distinct from forrige then
    select string_agg(coalesce(x->>'jobb', '') || ' ' || coalesce(x->>'type', '') || coalesce(' ' || (x->>'tid'), '') || coalesce(': ' || (x->>'hva'), ''), '; ')
      into tekst from jsonb_array_elements(h->'problemer') x;
    perform planlagt_push(left(n || ' ting å se på: ' || tekst, 290), 'Kjøringene på kreditt');
    insert into kreditt_vakt_logg (problemer, tall, varslet) values (h->'problemer', h->'tall', true);
  else
    insert into kreditt_vakt_logg (problemer, tall, varslet) values (h->'problemer', h->'tall', false);
  end if;
  delete from kreditt_vakt_logg where tid < now() - interval '60 days';
  return h;
end $$;

select cron.unschedule('kreditt-vakt') where exists (select 1 from cron.job where jobname = 'kreditt-vakt');
select cron.schedule('kreditt-vakt', '5 * * * *', $c$select public.kreditt_vakt()$c$);
