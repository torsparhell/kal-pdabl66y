-- Kjøringene på API-kreditten, del 2 (Tor 20.12.2026: «fiks kredittvakta så den har alt den trenger», «gjør oppstarten
-- mer robust så den alltid får kjørt omtrent når den skal», «kalenderdelen skal alltid ha tilgang på de faste dokumentene»,
-- flytt Regnskap KI-sjekk, feilmeldingssjekken og mandagssjekken av nettsiden, timesjekken 07:11 flyttes).

-- 1. ALLE KI-KALL MED KOSTNAD: hver Edge-funksjons kiFetch og claude-proxy logger modell, tokens, status og feil her.
create table if not exists public.ki_kall (
  id bigserial primary key,
  tid timestamptz not null default now(),
  funksjon text not null,
  modell text,
  status int,
  inn bigint, ut bigint, cache_les bigint, cache_skriv bigint,
  kost_usd numeric(12,6),
  feiltype text,
  feil text
);
create index if not exists ki_kall_tid on public.ki_kall (tid desc);
alter table public.ki_kall enable row level security;
drop policy if exists owner_all on public.ki_kall;
create policy owner_all on public.ki_kall for all to authenticated using (is_owner()) with check (is_owner());

-- Listepriser per million tokens (Claude API, standard, desember 2026). Oppdateres når prisene endres.
create table if not exists public.ki_pris (
  prefiks text primary key,     -- modellnavnet starter med dette
  inn numeric not null, ut numeric not null, cache_les numeric not null, cache_skriv numeric not null,
  notat text
);
alter table public.ki_pris enable row level security;
drop policy if exists owner_all on public.ki_pris;
create policy owner_all on public.ki_pris for all to authenticated using (is_owner()) with check (is_owner());
insert into public.ki_pris values
  ('claude-haiku-5-5',  0.10,  0.50, 0.01, 0.125, 'opptil 100k tokens inn'),
  ('claude-sonnet-5-5', 2,    10,    0.10, 2.5,   null),
  ('claude-opus-5-5',   4,    20,    0.20, 5,     null),
  ('claude-fable-5-2',  8,    40,    0.20, 10,    'anslått ut fra cache-prisen 0,20 = 0,025x')
on conflict (prefiks) do update set inn = excluded.inn, ut = excluded.ut, cache_les = excluded.cache_les, cache_skriv = excluded.cache_skriv;

create or replace function public.ki_kall_logg(p jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare pr record; m text := p->>'modell'; u jsonb := coalesce(p->'usage', '{}'::jsonb);
begin
  select * into pr from ki_pris where m like prefiks || '%' order by length(prefiks) desc limit 1;
  insert into ki_kall (funksjon, modell, status, inn, ut, cache_les, cache_skriv, kost_usd, feiltype, feil)
  values (left(coalesce(p->>'funksjon', '?'), 60), m, (p->>'status')::int,
    (u->>'input_tokens')::bigint, (u->>'output_tokens')::bigint,
    (u->>'cache_read_input_tokens')::bigint, (u->>'cache_creation_input_tokens')::bigint,
    case when pr is null or u = '{}'::jsonb then null else
      (coalesce((u->>'input_tokens')::numeric, 0) * pr.inn + coalesce((u->>'output_tokens')::numeric, 0) * pr.ut
       + coalesce((u->>'cache_read_input_tokens')::numeric, 0) * pr.cache_les
       + coalesce((u->>'cache_creation_input_tokens')::numeric, 0) * pr.cache_skriv) / 1e6 end,
    left(p->>'feiltype', 80), left(p->>'feil', 400));
end $$;
revoke all on function public.ki_kall_logg(jsonb) from public, anon, authenticated;
grant execute on function public.ki_kall_logg(jsonb) to service_role;

-- Alt som går på API-kreditten, én rad per kostnad. Edge-funksjonene telles fra ki_kall når den har data; før det
-- fra de gamle tabellene (som bare dekket noen av dem). Kjøringene (claude-proxy) telles fra kreditt_kjoring.
create or replace view public.kreditt_forbruk with (security_invoker = true) as
with start as (select coalesce(min(tid) filter (where kost_usd is not null and funksjon <> 'claude-proxy'), 'infinity'::timestamptz) t from public.ki_kall)
select 'kjoring:' || jobb kilde, startet tid, kost_usd from public.kreditt_kjoring where kost_usd is not null
union all select funksjon, tid, kost_usd from public.ki_kall where kost_usd is not null and funksjon <> 'claude-proxy'
union all select 'regnskap-live', lagt_inn, kost_usd from public.regnskap_live_ko, start where kost_usd is not null and lagt_inn < start.t
union all select 'epost-live', lagt_inn, kost_usd from innsamling.live_ko, start where kost_usd is not null and lagt_inn < start.t
union all select 'epost-live', lagt_inn, kost_usd from innsamling.live_triage, start where kost_usd is not null and lagt_inn < start.t
union all select 'epost-live', lagt_inn, kost_usd from innsamling.live_beeper, start where kost_usd is not null and lagt_inn < start.t
union all select 'epost-live', lagt_inn, kost_usd from innsamling.live_hjelp, start where kost_usd is not null and lagt_inn < start.t
union all select 'epost-live', lagt_inn, kost_usd from innsamling.live_arkiv, start where kost_usd is not null and lagt_inn < start.t
union all select 'brev-si', laget, kost_usd from public.brev_si, start where kost_usd is not null and laget < start.t
union all select 'gjoreliste-si', laget, kost_usd from public.gjoreliste_si, start where kost_usd is not null and laget < start.t;

-- 2. FASTE DRIVE-DOKUMENTER: hentes av innsamleren uansett når de sist ble endret (kalenderdelen trenger dem alltid).
create table if not exists innsamling.drive_faste (
  id text primary key,
  navn text not null,
  hvorfor text
);
alter table innsamling.drive_faste enable row level security;
insert into innsamling.drive_faste (id, navn, hvorfor) values
  ('1O4XnNuyAuZzOQphisKqujcUIhm_IujaH-tVQ_emJe4A', 'Handlingsplan 2026', 'foreningens handlingsplan – kalenderdelen punkt 4 (ÅRET)'),
  ('1QIO0mNL69eG_JrY1UJiKDKpFQjDAFTLxxIpIB8Sh8qk', 'Årshjul og handlingsplan – status og forslag til saker (nov 2026)', 'foreningens årshjul – kalenderdelen punkt 4 (ÅRET)')
on conflict (id) do nothing;
alter table innsamling.drive add column if not exists fast boolean not null default false;

-- 3. ROBUST OPPSTART: én rad per jobb og fast tid. Tikket går hvert minutt og starter alt som har passert de siste
-- 40 minuttene og ikke er startet ennå (også når cron har hoppet over minuttet). Feiler starten, prøves den igjen
-- (høyst 3 ganger, med 3 minutters mellomrom). Startet den, men GitHub-kjøringen kom aldri i gang innen 20 min: ny start.
create table if not exists public.planlagt_start_logg (
  jobb text not null,
  slot timestamptz not null,
  status text not null,            -- sendt | ok | hoppet (vilkåret sa nei) | gitt_opp
  forsok int not null default 0,
  sist_forsok timestamptz,
  request_id bigint,
  notat text,
  primary key (jobb, slot)
);
alter table public.planlagt_start_logg enable row level security;
drop policy if exists owner_all on public.planlagt_start_logg;
create policy owner_all on public.planlagt_start_logg for all to authenticated using (is_owner()) with check (is_owner());

alter table public.planlagt_jobb add column if not exists vilkar text;
comment on column public.planlagt_jobb.vilkar is 'SQL som gir true/false: jobben startes bare når den sier true (f.eks. bare når det finnes feilmeldinger). null = alltid.';
alter table public.kreditt_kjoring add column if not exists sluttekst text;

create or replace function public.planlagt_tikk()
returns text language plpgsql security definer set search_path = public as $$
declare
  j record; t text; s timestamptz; l record; ok boolean; r bigint; ut text := '';
  idag date := (now() at time zone 'Europe/Oslo')::date;
begin
  for j in select * from planlagt_jobb where aktiv loop
    foreach t in array j.tider loop
      for s in select ((d::date + t::time) at time zone 'Europe/Oslo') from (values (idag - 1), (idag)) v(d) loop
        continue when s > now() or s < now() - interval '40 minutes' or s < coalesce(j.aktiv_fra, '-infinity');
        continue when j.dager is not null and not (extract(isodow from s at time zone 'Europe/Oslo')::int = any(j.dager));
        select * into l from planlagt_start_logg where jobb = j.jobb and planlagt_start_logg.slot = s;
        if l is null then
          if j.vilkar is not null then
            begin execute 'select (' || j.vilkar || ')::boolean' into ok;
            exception when others then ok := true; end;   -- vilkåret feiler: kjør heller enn å hoppe over
            if not coalesce(ok, false) then
              insert into planlagt_start_logg (jobb, slot, status, notat) values (j.jobb, s, 'hoppet', 'vilkåret sa nei');
              continue;
            end if;
          end if;
          r := planlagt_start(j.jobb);
          insert into planlagt_start_logg (jobb, slot, status, forsok, sist_forsok, request_id) values (j.jobb, s, 'sendt', 1, now(), r);
          ut := ut || j.jobb || ' ';
        elsif l.status = 'sendt' then
          -- svarte Edge-funksjonen 200?
          if exists (select 1 from net._http_response h where h.id = l.request_id and h.status_code = 200) then
            update planlagt_start_logg set status = 'ok' where jobb = j.jobb and planlagt_start_logg.slot = s;
          elsif l.sist_forsok < now() - interval '3 minutes' then
            if l.forsok >= 3 then
              update planlagt_start_logg set status = 'gitt_opp', notat = 'startet ikke etter 3 forsøk' where jobb = j.jobb and planlagt_start_logg.slot = s;
            else
              r := planlagt_start(j.jobb);
              update planlagt_start_logg set forsok = forsok + 1, sist_forsok = now(), request_id = r where jobb = j.jobb and planlagt_start_logg.slot = s;
              ut := ut || j.jobb || '(igjen) ';
            end if;
          end if;
        elsif l.status = 'ok' and l.forsok < 3 and l.sist_forsok < now() - interval '20 minutes'
              and not exists (select 1 from kreditt_kjoring k where k.jobb = j.jobb and k.startet >= l.sist_forsok - interval '1 minute') then
          -- Edge sa ok, men GitHub-kjøringen kom aldri i gang
          r := planlagt_start(j.jobb);
          update planlagt_start_logg set status = 'sendt', forsok = forsok + 1, sist_forsok = now(), request_id = r,
            notat = 'GitHub startet ikke – prøvde igjen' where jobb = j.jobb and planlagt_start_logg.slot = s;
          ut := ut || j.jobb || '(github igjen) ';
        end if;
      end loop;
    end loop;
  end loop;
  delete from planlagt_start_logg where planlagt_start_logg.slot < now() - interval '60 days';
  return nullif(trim(ut), '');
end $$;

select cron.unschedule('planlagt-tikk') where exists (select 1 from cron.job where jobname = 'planlagt-tikk');
select cron.schedule('planlagt-tikk', '* * * * *', $c$select public.planlagt_tikk()$c$);

-- 4. JOBBENE: timesjekken 07:11 → 10:11 (den gikk en halvtime etter briefen og fant nesten aldri noe nytt).
update public.planlagt_jobb set tider = array['10:11','13:11','19:11'] where jobb = 'time';
insert into public.planlagt_jobb (jobb, aktiv, tider, modell, notat, dager, vilkar) values
  ('nettside', true, array['08:11'], 'claude-sonnet-5-5', 'Mandagssjekk av oslo.lokmann.no (WP-CLI via lekmann wp.yml)', array[1], null),
  ('ki-sjekk', true, array['20:41'], 'claude-opus-5-5', 'Regnskap: KI-sjekk (ukentlig reserve), flyttet fra planlagt oppgave', array[5], null),
  ('feilmeldinger', true, array['07:33'], 'claude-opus-5-5', 'Nye feilmeldinger i appene og Elisabeths byggejobber – skriptet sjekker først (gratis) og starter Claude bare når det finnes noe',
    null, null)
on conflict (jobb) do nothing;
