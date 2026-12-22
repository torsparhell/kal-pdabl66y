-- Mat (matlogg), 22.12.2026. Tors app: mat-ios (mat_maltider og mat_profil, bare Tor). Elisabeths app: mat-android (trening_data, app = 'mat',
-- samme regler som de andre appene hennes). Felles for begge er bare oppslagene: mat_matvarer (Matvaretabellen) og mat_varer (strekkoder).
-- mat_varer sier aldri hvem som skannet varen.

create table public.mat_matvarer (
  id text primary key,                       -- foodId i Matvaretabellen
  navn text not null,
  nokkelord text not null default '',
  gruppe text not null default '',
  per100 jsonb not null,                     -- kcal, protein, karbo, fett, mettet, fiber, sukker (sukkerarter), tilsatt, salt (g), jern (mg)
  porsjoner jsonb not null default '[]',     -- [{"navn":"skive","gram":40}]
  oppdatert timestamptz not null default now()
);
comment on table public.mat_matvarer is 'Matvaretabellen (Mattilsynet), CC BY 4.0. Oppdateres av mat_oppdater_tabell() den 2. hver måned.';
create index mat_matvarer_sok on public.mat_matvarer using gin ((lower(navn || ' ' || nokkelord)) extensions.gin_trgm_ops);

create table public.mat_varer (
  ean text primary key check (ean ~ '^[0-9]{8,14}$'),
  navn text not null check (length(navn) between 1 and 200),
  merke text,
  per100 jsonb not null,
  porsjon_g numeric,
  pakning_g numeric,
  kilde text not null check (kilde in ('kassalapp', 'openfoodfacts', 'pakke')),
  hentet timestamptz not null default now()
);
comment on table public.mat_varer is 'Varer slått opp på strekkode. Rader med kilde openfoodfacts er (c) Open Food Facts contributors, ODbL.';

create table public.mat_maltider (
  id uuid primary key default gen_random_uuid(),
  tid timestamptz not null default now(),
  tittel text not null default '',
  varer jsonb not null default '[]',
  kilde text not null default 'tekst',
  oppdatert timestamptz not null default now()
);
create index mat_maltider_tid on public.mat_maltider (tid desc);

create table public.mat_profil (
  id text primary key default 'tor',
  data jsonb not null default '{}',
  oppdatert timestamptz not null default now()
);

alter table public.mat_matvarer enable row level security;
alter table public.mat_varer enable row level security;
alter table public.mat_maltider enable row level security;
alter table public.mat_profil enable row level security;
create policy owner_all on public.mat_matvarer for all using (is_owner()) with check (is_owner());
create policy owner_all on public.mat_varer for all using (is_owner()) with check (is_owner());
create policy owner_all on public.mat_maltider for all using (is_owner()) with check (is_owner());
create policy owner_all on public.mat_profil for all using (is_owner()) with check (is_owner());

-- Henter hele Matvaretabellen. Skriver bare rader som er endret.
create function public.mat_oppdater_tabell() returns int
 language plpgsql security definer set search_path to ''
as $f$
declare c jsonb; n int; ny int;
begin
  perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '60000');
  select (h).content::jsonb into c from (select extensions.http_get('https:' || '/' || '/www.matvaretabellen.no/api/nb/foods.json') h) x where (h).status = 200;
  n := coalesce(jsonb_array_length(c->'foods'), 0);
  if n < 1500 then raise exception 'Matvaretabellen svarte med % matvarer', n; end if;
  create temp table _mat on commit drop as
  select f->>'foodId' id, f->>'foodName' navn,
         coalesce((select string_agg(k, ' ') from jsonb_array_elements_text(case when jsonb_typeof(f->'searchKeywords') = 'array' then f->'searchKeywords' else '[]' end) k), '') nokkelord,
         coalesce(f->>'foodGroupId', '') gruppe,
         jsonb_strip_nulls(jsonb_build_object('kcal', (f->'calories'->>'quantity')::numeric) || coalesce(
           (select jsonb_object_agg(m.til, (x->>'quantity')::numeric)
              from jsonb_array_elements(f->'constituents') x
              join (values ('Protein','protein'),('Karbo','karbo'),('Fett','fett'),('Mettet','mettet'),('Fiber','fiber'),('Mono+Di','sukker'),('Sukker','tilsatt'),('NaCl','salt'),('Fe','jern')) m(fra, til) on m.fra = x->>'nutrientId'
             where x ? 'quantity'), '{}')) per100,
         coalesce((select jsonb_agg(jsonb_build_object('navn', p->>'portionName', 'gram', (p->>'quantity')::numeric))
              from jsonb_array_elements(case when jsonb_typeof(f->'portions') = 'array' then f->'portions' else '[]' end) p where p->>'unit' = 'g'), '[]') porsjoner
    from jsonb_array_elements(c->'foods') f
   where f->'calories' ? 'quantity';
  insert into public.mat_matvarer as m (id, navn, nokkelord, gruppe, per100, porsjoner)
  select t.* from pg_temp._mat t
   where not exists (select 1 from public.mat_matvarer g where g.id = t.id and g.navn = t.navn and g.nokkelord = t.nokkelord and g.per100 = t.per100 and g.porsjoner = t.porsjoner)
  on conflict (id) do update set navn = excluded.navn, nokkelord = excluded.nokkelord, gruppe = excluded.gruppe, per100 = excluded.per100, porsjoner = excluded.porsjoner, oppdatert = now();
  get diagnostics ny = row_count;
  drop table pg_temp._mat;
  return ny;
end $f$;

-- Søk i Matvaretabellen. Navn som begynner med ordet og korte navn først, så «brød» gir vanlig brød og ikke «brødmiks med …».
create function public.mat_sok(p_q text, p_antall int default 12)
 returns table (id text, navn text, per100 jsonb, porsjoner jsonb, treff real)
 language sql stable security invoker set search_path to ''
as $f$
  with q as (select lower(btrim(left(p_q, 80))) q), ord as (select w from q, regexp_split_to_table(q.q, '[^[:alnum:]æøåéü%]+') w where length(w) > 1)
  select m.id, m.navn, m.per100, m.porsjoner,
         (coalesce((select avg(case when lower(m.navn || ' ' || m.nokkelord) like '%' || o.w || '%' then 1 else 0 end) from ord o), 0) * 2
          + extensions.word_similarity(q.q, lower(m.navn || ' ' || m.nokkelord)) + extensions.similarity(q.q, lower(m.navn))
          + case when lower(m.navn) like q.q || '%' or (' ' || lower(m.nokkelord) || ' ') like '% ' || q.q || ' %' then 0.6 else 0 end)::real treff
    from public.mat_matvarer m, q
   where q.q <> '' and (exists (select 1 from ord o where lower(m.navn || ' ' || m.nokkelord) like '%' || o.w || '%') or extensions.word_similarity(q.q, lower(m.navn || ' ' || m.nokkelord)) > 0.5)
   order by treff desc, length(m.navn), m.navn
   limit least(greatest(p_antall, 1), 40)
$f$;

-- Poeng i Gjøreliste: 5 per logget måltid, høyst 3 per dag. Bare det Tor selv logger i appen.
create function public.mat_poeng() returns trigger
 language plpgsql security definer set search_path to 'public', 'pg_temp'
as $f$
declare dag date; n int;
begin
  if not is_owner() then return null; end if;
  for dag in select distinct (x at time zone 'Europe/Oslo')::date from unnest(array[case when tg_op <> 'DELETE' then new.tid end, case when tg_op <> 'INSERT' then old.tid end]) x where x is not null loop
    select count(*) into n from mat_maltider where (tid at time zone 'Europe/Oslo')::date = dag;
    if n = 0 then
      delete from wins where id = 'mat-' || dag;
    else
      insert into wins as w (id, t, d, pts, src) values ('mat-' || dag, case when n = 1 then 'Logget 1 måltid' else 'Logget ' || n || ' måltider' end, dag, 5 * least(n, 3), 'mat')
      on conflict (id) do update set t = excluded.t, pts = excluded.pts where w.t is distinct from excluded.t or w.pts is distinct from excluded.pts;
    end if;
  end loop;
  return null;
end $f$;
create trigger mat_poeng after insert or delete or update of tid on public.mat_maltider for each row execute function public.mat_poeng();
insert into public.poeng_regler (kilde, type, poeng, hvor, uke_antall, uke_poeng, merknad, oppdatert)
values ('Måltider logget (Mat)', 'andre ting', '5 per måltid, høyst 15 per dag', 'wins mat-<dato> (trigger mat_poeng)', 0, 0, 'Bare det Tor selv logger i Mat for iPhone. Slettes måltidet, går poengene tilbake.', '2026-12-22');

-- Elisabeths Mat: samme tabeller som de andre appene hennes. 'felles' = det som gjelder alle appene hennes (tema).
alter table public.trening_data drop constraint trening_data_app_check, add constraint trening_data_app_check check (app in ('loft','hard75','symptomer','mat','felles'));
alter table public.trening_meldinger drop constraint trening_meldinger_app_check, add constraint trening_meldinger_app_check check (app in ('loft','hard75','symptomer','mat'));
alter table public.elisabeth_onsker drop constraint elisabeth_onsker_app_check, add constraint elisabeth_onsker_app_check check (app in ('vaner','loft','hard75','symptomer','mat'));
alter table public.elisabeth_onsker drop constraint elisabeth_onsker_fra_app_check, add constraint elisabeth_onsker_fra_app_check check (fra_app in ('vaner','loft','hard75','symptomer','mat'));
alter table public.elisabeth_husk drop constraint elisabeth_husk_app_check, add constraint elisabeth_husk_app_check check (app in ('vaner','loft','hard75','symptomer','mat'));

-- Funksjonene som har applista i seg: bytt bare lista, resten er uendret.
do $d$
declare d text; e text;
begin
  d := pg_get_functiondef('public.elisabeth_husk_endre'::regproc);
  e := replace(d, $q$array['vaner', 'loft', 'hard75', 'symptomer']$q$, $q$array['vaner', 'loft', 'hard75', 'symptomer', 'mat']$q$);
  if e = d then raise exception 'husk: fant ikke applista'; end if; execute e;
  d := pg_get_functiondef('public.elisabeth_vakt_data'::regproc);
  e := replace(d, $q$app in ('loft','hard75','symptomer')$q$, $q$app in ('loft','hard75','symptomer','mat')$q$);
  if e = d then raise exception 'vakt: fant ikke applista'; end if; execute e;
end $d$;

-- Krasjrapporter og feillogg: «mat-tor» er Tors app, «mat» er Elisabeths.
do $d$
declare p record; u text;
begin
  for p in select policyname, tablename, with_check w from pg_policies where (tablename, policyname) in (('krasjrapporter','krasj_inn'),('app_feil','feil_inn')) loop
    u := replace(p.w, $q$'handle'::text$q$, $q$'handle'::text, 'mat'::text, 'mat-tor'::text$q$);
    if u = p.w then raise exception '%: fant ikke applista', p.policyname; end if;
    execute format('alter policy %I on public.%I with check (%s)', p.policyname, p.tablename, u);
  end loop;
end $d$;

insert into public.vaner_oppsett (nokkel, verdi) values
 ('mat:siste_versjon', '0.1.0'),
 ('mat:det_appen_har', 'Matlogg: logg med bilde, tekst, strekkode eller et ofte spist måltid. Protein, fiber, sukker, karbo og fett per dag, egne mål, kalorier skjult til hun slår dem på. Kalender, mønstre, tema (også felles for alle appene) og tre ikoner.')
on conflict (nokkel) do nothing;

insert into public.ki_grense (funksjon, maks_time, maks_dogn, notat) values ('mat', 60, 200, 'Mat: tolker mat fra tekst og bilde (Tor og Elisabeth)') on conflict (funksjon) do nothing;

select cron.schedule('mat-matvaretabellen', '20 3 2 * *', 'select public.mat_oppdater_tabell()');
