-- Arkiv («foreningens minne», prøve 21.12.2026): søk i foreningens dokumenter på to delte disker.
--
-- TETTE SKOTT: alt bor i skjemaet arkiv. Ingen fremmednøkler, views eller funksjoner her leser eller skriver
-- tabeller utenfor skjemaet, og ingenting utenfor skal lese arkiv.*. Skjemaet er ikke åpnet for anon/authenticated
-- (ingen USAGE), så det nås ikke fra API-et. Hele skjemaet + Edge-funksjonen arkiv-indekser skal kunne flyttes
-- til et eget prosjekt uendret. De eneste trådene ut av skjemaet:
--   1. arkiv.er_eier() → public.is_owner()            (hvem som får lese; byttes ved flytting)
--   2. arkiv.kjor()    → vault-nøkkelen «arkiv_nokkel» + pg_net (starter Edge-funksjonen)
--   3. Edge-funksjonen henter Google-innloggingen til kontoen som står i arkiv.oppsett (se index.ts, googleTilgang)
-- Skjemaet holdes utenfor backup/endringslogg (som innsamling og fiken): det er bare en kopi som kan hentes på nytt,
-- og dokumentteksten skal ikke renne over i public.endringslogg eller backup.oyeblikk.

create or replace function backup.brukerskjema() returns setof name
language sql stable security definer set search_path = '' as $$
  select nspname from pg_namespace
   where nspname not like 'pg\_%' and nspname not in
     ('information_schema','backup','auth','storage','realtime','supabase_functions','extensions',
      'graphql','graphql_public','pgsodium','pgsodium_masks','vault','net','cron',
      'supabase_migrations','pgbouncer','_realtime','_analytics','innsamling','fiken','arkiv')
$$;
revoke all on function backup.brukerskjema() from public, anon, authenticated;

create extension if not exists vector with schema extensions;

create schema if not exists arkiv;
revoke all on schema arkiv from public, anon, authenticated;

create or replace function arkiv.er_eier() returns boolean
language sql stable set search_path = '' as $$ select public.is_owner() $$;

-- Innstillinger (hvilken Google-konto, adressen til Edge-funksjonen, betydningssøk av/på). Ingen hemmeligheter.
create table if not exists arkiv.oppsett (
  nokkel text primary key,
  verdi text not null
);

-- Ett dokument per fil i Drive. status: ko → henter → ok | trenger_ocr | tom | for_stor | ikke_stottet | feil
create table if not exists arkiv.dokument (
  drive_id text primary key,
  disk text,
  tittel text,
  mime text,
  mappesti text,
  endret timestamptz,
  storrelse bigint,
  lenke text,
  tekst_tegn int,
  biter int,
  sider int,
  status text not null default 'ko',
  feil text,
  indeksert timestamptz,
  ms int,
  forsok int not null default 0,
  rekkefolge int,
  mulig_personsak boolean not null default false,  -- tittel eller mappe tyder på personopplysninger: leses som alt annet, men merkes så en senere agent kan sortere
  personsak_grunn text,
  lagt_i_ko timestamptz not null default now(),
  tsv tsvector
);
create index if not exists dokument_tsv on arkiv.dokument using gin (tsv);
create index if not exists dokument_personsak on arkiv.dokument (drive_id) where mulig_personsak;
create index if not exists dokument_ko on arkiv.dokument (rekkefolge, lagt_i_ko) where status = 'ko';

-- Teksten delt i biter på ca. 1 500 tegn. side = sidetall i PDF der biten starter (ellers null).
create table if not exists arkiv.bit (
  dokument text not null references arkiv.dokument (drive_id) on delete cascade,
  nr int not null,
  tekst text not null,
  side int,
  tsv tsvector,
  embedding extensions.vector(384),
  primary key (dokument, nr)
);
create index if not exists bit_tsv on arkiv.bit using gin (tsv);
create index if not exists bit_embedding on arkiv.bit using hnsw (embedding extensions.vector_cosine_ops);

-- Filer som ikke er lest av TEKNISKE grunner (for stor, filtype som ikke støttes) eller fordi de ligger utenfor diskene (nektet).
-- Personvern gir IKKE hopp (eieren 21.12.2026): slike filer leses og merkes med dokument.mulig_personsak.
create table if not exists arkiv.hoppet_over (
  drive_id text primary key,
  disk text,
  tittel text,
  mappesti text,
  mime text,
  endret timestamptz,
  grunn text not null,
  tid timestamptz not null default now()
);

-- Mappenavn (for mappesti), så hver mappe bare slås opp én gang i Drive.
create table if not exists arkiv.mappe (
  id text primary key,
  navn text,
  forelder text,
  disk text,
  hentet timestamptz not null default now()
);

-- Én rad per fil som er forsøkt. Ingen titler eller innhold.
create table if not exists arkiv.kjoringslogg (
  id bigint generated always as identity primary key,
  tid timestamptz not null default now(),
  kjede uuid,
  ledd int,
  handling text,
  drive_id text,
  status text,
  ms int,
  biter int,
  tegn int,
  feil text
);
create index if not exists kjoringslogg_tid on arkiv.kjoringslogg (tid);

do $$
declare t text;
begin
  foreach t in array array['oppsett','dokument','bit','hoppet_over','mappe','kjoringslogg'] loop
    execute format('alter table arkiv.%I enable row level security', t);
    execute format('drop policy if exists owner_all on arkiv.%I', t);
    execute format('create policy owner_all on arkiv.%I for all using (arkiv.er_eier()) with check (arkiv.er_eier())', t);
    execute format('revoke all on arkiv.%I from public, anon, authenticated', t);
  end loop;
end $$;

-- Legger filer i køen (eller tilbake i køen). Selve lesingen gjør Edge-funksjonen.
create or replace function arkiv.legg_i_ko(ider text[]) returns int
language sql set search_path = '' as $$
  with inn as (
    insert into arkiv.dokument (drive_id, status, rekkefolge)
    select i, 'ko', o::int from unnest(ider) with ordinality u(i, o)
    where i ~ '^[A-Za-z0-9_-]{10,80}$' and not exists (select 1 from arkiv.hoppet_over h where h.drive_id = i and h.grunn like 'nektet%')
    on conflict (drive_id) do update set status = 'ko', rekkefolge = excluded.rekkefolge, lagt_i_ko = now()
    returning 1)
  select count(*)::int from inn
$$;

-- Starter Edge-funksjonen: «les de neste N fra køen» (kjeder seg selv videre, én fil per kall).
-- handling: 'indekser' (standard) eller 'embed' (betydningsvektorer for biter som mangler).
create or replace function arkiv.kjor(antall int default 10, handling text default 'indekser') returns bigint
language plpgsql set search_path = '' as $$
declare adr text; nokkel text; id bigint;
begin
  select verdi into adr from arkiv.oppsett where oppsett.nokkel = 'funksjon_adresse';
  select decrypted_secret into nokkel from vault.decrypted_secrets where name = 'arkiv_nokkel';
  if adr is null or nokkel is null then raise exception 'arkiv: funksjon_adresse eller arkiv_nokkel mangler'; end if;
  select net.http_post(url := adr, body := jsonb_build_object('handling', handling, 'antall', antall),
    headers := jsonb_build_object('content-type', 'application/json', 'x-arkiv', nokkel), timeout_milliseconds := 20000) into id;
  return id;
end $$;

-- Forkortelser som skal treffe det lange ordet også («FU» finner «Forretningsutvalgsmøte»). kort = ordet slik ordboka lagrer det (små bokstaver).
create table if not exists arkiv.forkortelse (
  kort text primary key,
  lang text not null
);
alter table arkiv.forkortelse enable row level security;
drop policy if exists owner_all on arkiv.forkortelse;
create policy owner_all on arkiv.forkortelse for all using (arkiv.er_eier()) with check (arkiv.er_eier());
revoke all on arkiv.forkortelse from public, anon, authenticated;
insert into arkiv.forkortelse values ('fu', 'forretningsutvalg') on conflict do nothing;

-- Tekst før den går til ordboka: alt som ikke er bokstaver eller tall blir mellomrom. «7-2025.pdf» og «7-2025» blir da like
-- («7» og «2025»), og bindestrek i et spørsmål betyr ikke «ikke». Brukes både når biter lagres og når det søkes.
create or replace function arkiv.norm(t text) returns text
language sql immutable set search_path = '' as $$ select regexp_replace(coalesce(t, ''), '[^[:alnum:]§%&+]+', ' ', 'g') $$;

-- SØK. Det eneste framtidige chatter trenger: select * from arkiv.sok('spørsmål');
-- Blander ordsøk (norsk ordbok: alle ordene, noen av ordene, starten av sammensatte ord, treff i tittel)
-- og – når arkiv.oppsett «betydning» = 'på' – betydningssøk (gte-small, vektoren til spørsmålet hentes fra Edge-funksjonen).
-- Én rad per dokument, beste bit som utdrag. poeng 0–100. treff sier hva som ga treffet.
create or replace function arkiv.sok(sporsmal text, antall int default 8)
returns table (tittel text, dato date, utdrag text, lenke text, poeng numeric, disk text, mappesti text, side int, treff text, mulig_personsak boolean)
language plpgsql set search_path = '' as $$
declare
  q_alle tsquery; q_noen tsquery; termer tsquery[]; n_termer int;
  v extensions.vector(384); adr text; nokkel text; svar text; kode int;
begin
  if sporsmal is null or btrim(sporsmal) = '' then return; end if;
  sporsmal := arkiv.norm(sporsmal);
  antall := least(greatest(coalesce(antall, 8), 1), 50);
  q_alle := websearch_to_tsquery('norwegian', sporsmal);
  select array_agg(((quote_literal(l) || case when length(l) >= 5 then ':*' else '' end)
      || case when l ~ '^[1-9]$' then ' | ' || quote_literal('0' || l) when l ~ '^0[1-9]$' then ' | ' || quote_literal(right(l, 1)) else '' end   -- «3-2021» finner «03-2021» og omvendt (22.12.2026)
      || coalesce((select string_agg(' | ' || quote_literal(x) || ':*', '') from arkiv.forkortelse f,
           unnest(tsvector_to_array(to_tsvector('norwegian', f.lang))) x where f.kort = l), ''))::tsquery)
    into termer from unnest(tsvector_to_array(to_tsvector('norwegian', sporsmal))) l;
  if termer is null then  -- bare stoppord: søk på ordene som de står
    select array_agg(quote_literal(l)::tsquery) into termer from unnest(tsvector_to_array(to_tsvector('simple', sporsmal))) l;
  end if;
  n_termer := coalesce(array_length(termer, 1), 0);
  if n_termer > 0 then
    select string_agg(t::text, ' | ')::tsquery into q_noen from unnest(termer) t;
  end if;

  if exists (select 1 from arkiv.oppsett o where o.nokkel = 'betydning' and o.verdi = 'på') then
    begin
      select o.verdi into adr from arkiv.oppsett o where o.nokkel = 'funksjon_adresse';
      select decrypted_secret into nokkel from vault.decrypted_secrets where name = 'arkiv_nokkel';
      perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '6000');
      select h.status, h.content into kode, svar from extensions.http((
        'POST', adr, array[extensions.http_header('x-arkiv', nokkel)], 'application/json',
        jsonb_build_object('handling', 'sporsmal', 'tekst', left(sporsmal, 1000))::text)::extensions.http_request) h;
      if kode = 200 then v := ((svar::jsonb) -> 'embedding')::text::extensions.vector(384); end if;
    exception when others then v := null;  -- betydningssøket er nede: lever ordsøk
    end;
  end if;

  return query
  with ordbit as (
    select b.dokument, b.nr, b.side, b.tekst,
           (select count(*) from unnest(termer) t where b.tsv @@ t)::numeric / n_termer as dekning,
           ts_rank_cd(b.tsv, q_noen, 1) as rang,
           (q_alle is not null and numnode(q_alle) > 0 and b.tsv @@ q_alle) as alle
    from arkiv.bit b
    where q_noen is not null and b.tsv @@ q_noen
  ), ordbit2 as (
    select o.*, (o.dekning * o.dekning * 2 + least(o.rang, 1) + case when o.alle then 1 else 0 end) as p from ordbit o
  ), orddok as (
    select o.dokument, max(o.p) as p, count(*) as n,
           (array_agg(o.nr order by o.p desc, o.nr))[1] as beste
    from ordbit2 o group by o.dokument
  ), tittel as (
    select d.drive_id as dokument,
           (select count(*) from unnest(termer) t where ts_filter(d.tsv, '{a}') @@ t)::numeric / n_termer as dekning,
           (select count(*) from unnest(termer) t where d.tsv @@ t)::numeric / n_termer as sti_dekning
    from arkiv.dokument d
    where q_noen is not null and d.tsv @@ q_noen and d.status <> 'ko'
  ), ord as (
    select coalesce(o.dokument, t.dokument) as dokument, o.beste,
           (coalesce(o.p, 0) + 0.2 * ln(1 + coalesce(o.n, 0)) + 5 * power(coalesce(t.dekning, 0), 3) + 0.5 * coalesce(t.sti_dekning, 0))::numeric as p,
           o.dokument is not null as i_tekst, coalesce(t.dekning, 0) > 0 as i_tittel
    from orddok o full join tittel t on t.dokument = o.dokument
  ), vekbit as (
    select b.dokument, b.nr, (b.embedding operator(extensions.<=>) v) as avstand
    from arkiv.bit b where v is not null and b.embedding is not null
    order by b.embedding operator(extensions.<=>) v limit 40
  ), vekdok as (
    select k.dokument, min(k.avstand)::numeric as avstand, (array_agg(k.nr order by k.avstand))[1] as beste from vekbit k group by k.dokument
  ), samlet as (
    -- ord_n: 0–1 for ordtreffet (9 = alle ordene i både tittel og tekst; tittelen veier mest). vek_n: 0–1 for likhet i betydning (0,80 → 0, 0,90 → 1).
    select coalesce(o.dokument, k.dokument) as dokument,
           coalesce(o.beste, k.beste) as beste,
           least(coalesce(o.p, 0) / 9.0, 1) as ord_n,
           case when k.dokument is null then 0 else least(greatest((1 - k.avstand - 0.80) / 0.10, 0), 1) end as vek_n,
           case when o.dokument is not null and k.dokument is not null then 'ord + betydning'
                when o.dokument is null then 'betydning'
                when o.i_tekst and o.i_tittel then 'tittel + tekst'
                when o.i_tittel then 'bare tittel'
                when o.i_tekst then 'tekst' else 'bare mappenavn' end as treff
    from ord o full join vekdok k on k.dokument = o.dokument
  ), poengsatt as (
    select s.*, round(100 * case when v is null then s.ord_n else 0.75 * s.ord_n + 0.25 * s.vek_n end, 1) as poeng from samlet s
  )
  select d.tittel, d.endret::date,
         case when b.tekst is null then
                case d.status when 'trenger_ocr' then '(skannet – innholdet er ikke lest ennå)'
                              when 'ok' then '' else '(innholdet er ikke lest: ' || d.status || ')' end
              when q_noen is not null and b.tsv @@ q_noen then
                ts_headline('norwegian', b.tekst, q_noen, 'MaxWords=45, MinWords=20, MaxFragments=2, FragmentDelimiter=" [...] ", StartSel=«, StopSel=»')
              else left(regexp_replace(b.tekst, '\s+', ' ', 'g'), 300) end,
         d.lenke,
         s.poeng,
         d.disk, d.mappesti, b.side, s.treff, d.mulig_personsak
  from poengsatt s
  join arkiv.dokument d on d.drive_id = s.dokument
  left join arkiv.bit b on b.dokument = s.dokument and b.nr = s.beste
  where s.poeng > 0
  order by s.poeng desc, d.endret desc nulls last
  limit antall;
end $$;

revoke all on all functions in schema arkiv from public, anon, authenticated;
alter default privileges in schema arkiv revoke all on tables from public, anon, authenticated;
alter default privileges in schema arkiv revoke execute on functions from public, anon, authenticated;
