-- kreditt_helse v2 (Tor 20.12.2026: «fiks så kredittvakta har alt den trenger»):
-- - kostnad fra kreditt_forbruk (alle Edge-funksjonene via ki_kall, ikke bare noen av dem)
-- - skippet målt mot planlagt_start_logg (robust oppstart), «hoppet» (vilkåret sa nei) teller ikke som skippet
-- - feil fra API-et: avvist pga. kreditt/fakturering (feil kreditt eller tom), 429 og andre feil per funksjon
-- - om nøkkelen faktisk trekker fra månedskreditten: siste avstemming mot Console (kreditt_avstemming) er ferske nok
create table if not exists public.kreditt_avstemming (
  id bigserial primary key,
  tid timestamptz not null default now(),
  console_brukt_usd numeric,        -- «brukt» av månedskreditten i Console
  console_saldo_usd numeric,        -- igjen av månedskreditten
  kjopt_saldo_usd numeric,          -- kjøpt saldo (skal IKKE gå ned så lenge månedskreditten har penger)
  logget_usd numeric,               -- det vi selv har logget i samme periode (kreditt_forbruk)
  kilde text,                       -- skjermbilde | nettleser
  notat text
);
alter table public.kreditt_avstemming enable row level security;
drop policy if exists owner_all on public.kreditt_avstemming;
create policy owner_all on public.kreditt_avstemming for all to authenticated using (is_owner()) with check (is_owner());

create or replace function public.kreditt_helse(p_dager int default 1)
returns jsonb language plpgsql security definer set search_path = public, innsamling as $$
declare
  o record; j record; t text; s timestamptz; p jsonb := '[]'::jsonb; l record;
  fra timestamptz := now() - make_interval(days => p_dager);
  periode_start date; periode_slutt date; brukt numeric; brukt_kjoringer numeric; brukt_live numeric; anslag numeric; n int;
  snitt7 numeric; a record;
begin
  select * into o from kreditt_oppsett where id = 1;

  -- 1. SKIPPET: hver fast tid skal ha en start i planlagt_start_logg og en kjøring i kreditt_kjoring innen 60 min
  for j in select * from planlagt_jobb where aktiv loop
    foreach t in array j.tider loop
      for s in select ((d::date + t::time) at time zone 'Europe/Oslo')
               from generate_series((fra at time zone 'Europe/Oslo')::date, (now() at time zone 'Europe/Oslo')::date, interval '1 day') d loop
        continue when s < greatest(fra, coalesce(j.aktiv_fra, fra)) or s > now() - interval '60 minutes';
        continue when j.dager is not null and not (extract(isodow from s at time zone 'Europe/Oslo')::int = any(j.dager));
        select * into l from planlagt_start_logg g where g.jobb = j.jobb and g.slot = s;
        continue when l.status = 'hoppet';
        if not exists (select 1 from kreditt_kjoring k where k.jobb = j.jobb and k.startet between s - interval '5 minutes' and s + interval '60 minutes') then
          p := p || jsonb_build_object('type', 'skippet', 'jobb', j.jobb, 'tid', to_char(s at time zone 'Europe/Oslo', 'DD.MM HH24:MI'),
            'hva', coalesce('start: ' || l.status || coalesce(' (' || l.notat || ')', ''), 'aldri startet'));
        end if;
      end loop;
    end loop;
  end loop;
  -- Avkryssingen: minst én per dag (BRIEF starter den, 09:23 er reserve)
  for s in select generate_series(date_trunc('day', fra at time zone 'Europe/Oslo'), date_trunc('day', now() at time zone 'Europe/Oslo'), interval '1 day') loop
    if (s + interval '10 hours') at time zone 'Europe/Oslo' between fra and now()
       and exists (select 1 from planlagt_jobb where jobb = 'avkryss' and aktiv and aktiv_fra < (s at time zone 'Europe/Oslo'))
       and not exists (select 1 from kjoringer where type = 'avkryss' and (startet at time zone 'Europe/Oslo')::date = s::date) then
      p := p || jsonb_build_object('type', 'skippet', 'jobb', 'avkryss', 'tid', to_char(s, 'DD.MM'), 'hva', 'ingen avkryssing den dagen');
    end if;
  end loop;

  -- 2. FEILET eller HENGT
  for j in select jobb, startet, status, left(feil, 160) feil from kreditt_kjoring
           where startet > fra and status is distinct from 'ok' and status is distinct from 'tom'
             and (status is not null or startet < now() - interval '50 minutes') loop
    p := p || jsonb_build_object('type', coalesce(nullif(j.status, ''), 'hengt'), 'jobb', j.jobb,
      'tid', to_char(j.startet at time zone 'Europe/Oslo', 'DD.MM HH24:MI'), 'feil', j.feil);
  end loop;
  for j in select type, startet, status, left(coalesce(ikke_sjekket::text, rapport), 160) hva from kjoringer
           where startet > fra and type in (select jobb from planlagt_jobb)
             and (status in ('delvis', 'feilet') or (status = 'pågår' and startet < now() - interval '1 hour')) loop
    p := p || jsonb_build_object('type', 'kjoring-' || j.status, 'jobb', j.type, 'tid', to_char(j.startet at time zone 'Europe/Oslo', 'DD.MM HH24:MI'), 'feil', j.hva);
  end loop;

  -- 3. API-FEIL: avvist pga. kreditt/fakturering er alvorlig (nøkkelen trekker fra feil sted, eller kreditten er tom)
  for j in select funksjon, count(*) n, max(tid) siste, left(max(feil), 160) feil from ki_kall
           where tid > fra and status >= 400 and (feil ilike '%credit%' or feil ilike '%billing%' or feil ilike '%balance%' or feiltype ilike '%billing%')
           group by 1 loop
    p := p || jsonb_build_object('type', 'kreditt-avvist', 'jobb', j.funksjon, 'tid', to_char(j.siste at time zone 'Europe/Oslo', 'DD.MM HH24:MI'),
      'hva', j.n || ' kall avvist av API-et pga. kreditt/fakturering', 'feil', j.feil);
  end loop;
  for j in select funksjon, count(*) n, count(*) filter (where status = 429) n429, left(max(feil), 120) feil from ki_kall
           where tid > fra and status >= 400 and not (coalesce(feil, '') ilike any (array['%credit%', '%billing%', '%balance%'])) and feiltype is distinct from 'ki_sperre'
           group by 1 having count(*) >= 3 loop
    p := p || jsonb_build_object('type', 'api-feil', 'jobb', j.funksjon, 'hva', j.n || ' feilede kall (' || j.n429 || ' av dem 429)', 'feil', j.feil);
  end loop;

  -- 4. GLEMT
  select count(*) into n from innsamling.ubehandlet where dato < now() - interval '24 hours';
  if n > 0 then p := p || jsonb_build_object('type', 'glemt', 'hva', n || ' e-poster ubehandlet i over et døgn'); end if;
  select count(*) into n from tasks where needs_triage and not coalesce(done, false) and not coalesce(dropped, false) and created_at < now() - interval '12 hours';
  if n > 0 then p := p || jsonb_build_object('type', 'glemt', 'hva', n || ' gjøremål ikke triagert på over 12 timer'); end if;
  select count(*) into n from innsamling.beeper where not fra_meg and behandlet_at is null and tid < now() - interval '24 hours' and tid > now() - interval '7 days';
  if n > 0 then p := p || jsonb_build_object('type', 'glemt', 'hva', n || ' meldinger (Beeper) ubehandlet i over et døgn'); end if;
  select count(*) into n from innsamling.drive where behandlet_at is null and not fast and hentet_at < now() - interval '48 hours';
  if n > 0 then p := p || jsonb_build_object('type', 'glemt', 'hva', n || ' Drive-dokumenter ikke gått gjennom på to døgn'); end if;
  select count(*) into n from innsamling.drive_faste f where not exists (select 1 from innsamling.drive d where d.id = f.id and d.tekst is not null);
  if n > 0 then p := p || jsonb_build_object('type', 'glemt', 'hva', n || ' faste Drive-dokumenter mangler tekst (kalenderdelen får ikke lest dem)'); end if;
  for j in select del, navn, left(feil, 120) feil from innsamling.helse where feil is not null or sist_ok < now() - interval '3 hours' loop
    p := p || jsonb_build_object('type', 'innsamler', 'hva', j.del || ' ' || j.navn, 'feil', coalesce(j.feil, 'ikke hentet på over 3 timer'));
  end loop;

  -- 5. KREDITT: forbruk i perioden og anslag
  periode_start := case when extract(day from (now() at time zone 'Europe/Oslo')) >= o.fornyes_dag
    then date_trunc('month', now() at time zone 'Europe/Oslo')::date + (o.fornyes_dag - 1)
    else (date_trunc('month', now() at time zone 'Europe/Oslo') - interval '1 month')::date + (o.fornyes_dag - 1) end;
  periode_slutt := (periode_start + interval '1 month')::date;
  select coalesce(sum(kost_usd) filter (where kilde like 'kjoring:%'), 0), coalesce(sum(kost_usd) filter (where kilde not like 'kjoring:%'), 0)
    into brukt_kjoringer, brukt_live from kreditt_forbruk where tid >= periode_start;
  brukt := brukt_kjoringer + brukt_live;
  select coalesce(sum(kost_usd), 0) / 7 into snitt7 from kreditt_forbruk where tid > now() - interval '7 days';
  anslag := brukt + snitt7 * greatest(0, periode_slutt - (now() at time zone 'Europe/Oslo')::date);
  if anslag > o.mnd_kreditt_usd * o.varsle_andel then
    p := p || jsonb_build_object('type', 'kreditt', 'hva', format('Anslag %s av %s USD før %s (brukt %s)',
      round(anslag), o.mnd_kreditt_usd, to_char(periode_slutt, 'DD.MM'), round(brukt, 1)));
  end if;
  for j in select k.jobb, k.startet, k.kost_usd, x.snitt from kreditt_kjoring k
           join (select jobb, avg(kost_usd) snitt from kreditt_kjoring where startet > now() - interval '14 days' and kost_usd > 0.05 group by jobb) x using (jobb)
           where k.startet > fra and k.kost_usd > greatest(1, 2.5 * x.snitt) loop
    p := p || jsonb_build_object('type', 'dyr', 'jobb', j.jobb, 'tid', to_char(j.startet at time zone 'Europe/Oslo', 'DD.MM HH24:MI'),
      'hva', format('%s USD (snitt %s)', round(j.kost_usd, 2), round(j.snitt, 2)));
  end loop;

  -- 6. RETT KREDITT: avstemming mot Console høyst 10 dager gammel, og kjøpt saldo uendret
  select * into a from kreditt_avstemming order by tid desc limit 1;
  if a is null or a.tid < now() - interval '10 days' then
    p := p || jsonb_build_object('type', 'avstemming', 'hva', 'ikke stemt av mot Console på over 10 dager (ukesjekken eller en chat gjør det)');
  elsif (select kjopt_saldo_usd from kreditt_avstemming where kjopt_saldo_usd is not null order by tid limit 1) > a.kjopt_saldo_usd + 0.01 then
    p := p || jsonb_build_object('type', 'kreditt-feil', 'hva', format('Kjøpt saldo har gått ned (til %s USD) – noe trekker fra feil pott', a.kjopt_saldo_usd));
  end if;

  return jsonb_build_object(
    'problemer', p,
    'tall', jsonb_build_object(
      'periode', to_char(periode_start, 'DD.MM') || '–' || to_char(periode_slutt, 'DD.MM'),
      'kreditt_usd', o.mnd_kreditt_usd,
      'brukt_usd', round(brukt, 2),
      'brukt_kjoringer_usd', round(brukt_kjoringer, 2),
      'brukt_live_usd', round(brukt_live, 2),
      'snitt_per_dogn_usd', round(snitt7, 2),
      'anslag_periode_usd', round(anslag, 0),
      'per_kilde', (select jsonb_object_agg(kilde, u) from (select kilde, round(sum(kost_usd), 2) u from kreditt_forbruk where tid >= periode_start group by 1) x),
      'siste_avstemming', case when a is null then null else jsonb_build_object('tid', to_char(a.tid at time zone 'Europe/Oslo', 'DD.MM HH24:MI'),
          'console_brukt', a.console_brukt_usd, 'logget', a.logget_usd) end));
end $$;
