-- Claude på veggen (Tor 28.12.2026 kl. 12.27 og 12.28): modell, tider og dagstak som han velger selv, uten nytt bygg.
--   Valgene ligger i raden «hjem.prove.rn.ki» i hjem_innstillinger og skrives av siden «Claude på veggen» på veggen.
--   Modellene han kan velge: public.hjem_ki_modell. Ny modell: én rad der og én i ki_pris. Ingen utlegging.
--   Tidene kjøres av minutt-tikket (hjem_regi_tikk), én gang per klokkeslett per dag, uansett hvor mange vegger som finnes.
-- Kjør med apply_migration «hjem_ki», FØR hjem-regi og hjem-flis legges ut. Prøver: bash supabase/tester/hjem-ki/kjor.sh
-- Angre: ta «hjem-regi» ut av minutt_tikk_kjor, og drop tabellene og funksjonene under.

alter table public.ki_pris add column if not exists dato date;
-- Kontrollert mot platform.claude.com/docs/en/about-claude/pricing 28.12.2026
insert into public.ki_pris (prefiks, inn, ut, cache_les, cache_skriv) values ('claude-sonnet-5-6', 2, 10, 0.10, 2.50), ('claude-opus-5-6', 4, 20, 0.20, 5) on conflict (prefiks) do nothing;
update public.ki_pris p set dato = '2026-12-28', inn = v.inn, ut = v.ut
  from (values ('claude-haiku-5-5', 0.10, 0.50), ('claude-sonnet-5-6', 2, 10), ('claude-opus-5-6', 4, 20)) v(prefiks, inn, ut) where p.prefiks = v.prefiks;

create table if not exists public.hjem_ki_modell (
  id text primary key check (id ~ '^claude-[a-z0-9-]{3,50}$'),
  navn text not null, under text not null default '',
  paa boolean not null default true,
  rekke int not null default 100,
  tving boolean not null default false,   -- tåler tool_choice «tool». Sonnet og Opus 5.6 avviser det (400), og tenker alltid først
  tenk int not null default 0,            -- tokens den trolig tenker per kall, til anslaget er målt. Betales som svar
  flis_tak int not null default 10 check (flis_tak between 1 and 60)   -- «Lag din egen flis» i døgnet
);
alter table public.hjem_ki_modell enable row level security;
drop policy if exists owner_all on public.hjem_ki_modell;
create policy owner_all on public.hjem_ki_modell for all to authenticated using (public.is_owner()) with check (public.is_owner());
insert into public.hjem_ki_modell (id, navn, under, rekke, tving, flis_tak, tenk) values
  ('claude-haiku-5-5', 'Haiku', 'Rask, og billigst', 1, true, 40, 0),
  ('claude-sonnet-5-6', 'Sonnet', 'Tenker mer over valgene', 2, false, 20, 1500),
  ('claude-opus-5-6', 'Opus', 'Grundigst, og dyrest', 3, false, 10, 2000)
on conflict (id) do nothing;
revoke all on public.hjem_ki_modell from anon;

create table if not exists public.hjem_ki_kjoring (
  id bigint generated always as identity primary key,
  hva text not null check (hva in ('regi', 'flis')),
  dag date, plan text,                    -- klokkeslettet, når databasen startet den
  laget timestamptz not null default now(), startet timestamptz, ferdig timestamptz,
  onsket text, brukt text, ok boolean, feil text
);
create unique index if not exists hjem_ki_kjoring_plan on public.hjem_ki_kjoring (hva, dag, plan) where plan is not null;
create index if not exists hjem_ki_kjoring_laget on public.hjem_ki_kjoring (hva, laget desc);
alter table public.hjem_ki_kjoring enable row level security;
revoke all on public.hjem_ki_kjoring from anon;
drop policy if exists owner_all on public.hjem_ki_kjoring;
create policy owner_all on public.hjem_ki_kjoring for all to authenticated using (public.is_owner()) with check (public.is_owner());

-- Øvre grense uansett hva som står i valgene (KI-sperra). To kall per kjøring når modellen svarer feil og Haiku tar over.
insert into public.ki_grense (funksjon, maks_time, maks_dogn, notat) values
  ('hjem-regi', 12, 30, 'Hjemme: Claude velger rekkefølgen i Smartflisa'), ('hjem-flis', 30, 90, 'Hjemme: Lag din egen flis')
on conflict (funksjon) do update set maks_time = excluded.maks_time, maks_dogn = excluded.maks_dogn, notat = excluded.notat;

insert into backup.nettkall_tjeneste (tjeneste, adresse, hode, nokkel_navn, metode, forstavelse, sti_monster, direkte)
select 'hjem-regi', 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/hjem-regi', 'x-hjem-push', 'hjem_push_nokkel', 'POST', '', '^$', true
where not exists (select 1 from backup.nettkall_tjeneste where tjeneste = 'hjem-regi');

-- Valgene, vasket. En modell som er tatt ut av lista, blir Haiku. De samme reglene som lesKiValg i hjem-rn/smart/regi/regi.ts.
create or replace function public.hjem_ki_valg() returns jsonb
language sql stable security definer set search_path to '' as $$
  with r as (select coalesce((select data->'v' from public.hjem_innstillinger where id = 'hjem.prove.rn.ki'), '{}'::jsonb) v),
  m as (select id from public.hjem_ki_modell where paa)
  select jsonb_build_object(
    'paa', coalesce(v->'paa' = 'true'::jsonb, false),
    'modell', coalesce((select id from m where id = v->>'modell'), 'claude-haiku-5-5'),
    'flisModell', coalesce((select id from m where id = v->>'flisModell'), 'claude-haiku-5-5'),
    'tider', case when jsonb_typeof(v->'tider') = 'array' then coalesce((select jsonb_agg(t order by t) from (
        select distinct x t from jsonb_array_elements_text(v->'tider') x where x ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' order by 1 limit 8) q), '[]'::jsonb)
      else '["06:00","15:00","19:30"]'::jsonb end)
  from r
$$;

create or replace function public.hjem_ki_tak(p_hva text) returns int
language sql stable security definer set search_path to '' as $$
  select case p_hva when 'regi' then jsonb_array_length(v->'tider') + 6
    else coalesce((select flis_tak from public.hjem_ki_modell where id = v->>'flisModell'), 10) end
  from (select public.hjem_ki_valg() v) q
$$;

-- Før et kall: er det lov, og med hvilken modell? p_id: kjøringen databasen selv startet.
create or replace function public.hjem_ki_start(p_hva text, p_id bigint default null) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare v jsonb := public.hjem_ki_valg(); m public.hjem_ki_modell; tak int; n int; k bigint;
begin
  if p_hva not in ('regi', 'flis') then raise exception 'hjem_ki_start: ukjent «%»', p_hva; end if;
  perform pg_advisory_xact_lock(hashtext('hjem_ki_' || p_hva));
  if p_hva = 'regi' and not (v->>'paa')::boolean then return jsonb_build_object('lov', false, 'grunn', 'av'); end if;
  tak := public.hjem_ki_tak(p_hva);
  select count(*) into n from public.hjem_ki_kjoring where hva = p_hva and startet > now() - interval '24 hours';
  if n >= tak then
    if p_id is not null then update public.hjem_ki_kjoring set ferdig = now(), ok = false, feil = 'dagstaket' where id = p_id and startet is null; end if;
    return jsonb_build_object('lov', false, 'grunn', 'tak', 'tak', tak);
  end if;
  select * into m from public.hjem_ki_modell where id = v->>(case p_hva when 'regi' then 'modell' else 'flisModell' end);
  if p_id is null then
    insert into public.hjem_ki_kjoring (hva, startet, onsket) values (p_hva, now(), m.id) returning id into k;
  else
    -- En kjøring startes bare én gang
    update public.hjem_ki_kjoring set startet = now(), onsket = m.id where id = p_id and hva = p_hva and startet is null returning id into k;
    if k is null then return jsonb_build_object('lov', false, 'grunn', 'brukt'); end if;
  end if;
  return jsonb_build_object('lov', true, 'id', k, 'modell', coalesce(m.id, 'claude-haiku-5-5'), 'tving', coalesce(m.tving, true), 'tak', tak, 'brukt', n + 1)
    || case when p_hva = 'regi' then jsonb_build_object('meldt', (select data->'v' from public.hjem_innstillinger where id = 'hjem.prove.rn.smart.kort')) else '{}'::jsonb end;
end $$;

create or replace function public.hjem_ki_ferdig(p_id bigint, p jsonb) returns void
language plpgsql security definer set search_path to '' as $$
declare h text;
begin
  update public.hjem_ki_kjoring set ferdig = now(), ok = coalesce((p->>'ok')::boolean, false), brukt = left(p->>'brukt', 60), feil = left(p->>'feil', 300)
    where id = p_id and startet is not null and ferdig is null returning hva into h;
  if h = 'regi' and p->'ok' = 'true'::jsonb and jsonb_typeof(p->'regi') = 'object' then
    insert into public.hjem_innstillinger (id, data, updated_at) values ('hjem.prove.rn.smart.regi', jsonb_build_object('v', p->'regi'), now())
      on conflict (id) do update set data = excluded.data, updated_at = excluded.updated_at;
  end if;
  delete from public.hjem_ki_kjoring where laget < now() - interval '40 days';
end $$;

-- Hvert minutt: er det et klokkeslett nå? Får 20 minutter på seg hvis databasen var nede. Den unike indeksen gjør at det bare skjer én gang.
create or replace function public.hjem_regi_tikk(p_naa timestamptz default now()) returns int
language plpgsql security definer set search_path to '' as $$
declare v jsonb := public.hjem_ki_valg(); lokal timestamp := p_naa at time zone 'Europe/Oslo'; t text; k bigint; n int := 0; naar timestamp;
begin
  if not (v->>'paa')::boolean then return 0; end if;
  for t in select jsonb_array_elements_text(v->'tider') loop
    -- Også klokkeslett rett før midnatt
    naar := lokal::date + t::time;
    if naar > lokal then naar := naar - interval '1 day'; end if;
    if lokal - naar < interval '20 minutes' then
      k := null;
      insert into public.hjem_ki_kjoring (hva, dag, plan) values ('regi', naar::date, t) on conflict do nothing returning id into k;
      if k is not null then perform backup.nettkall_send('hjem-regi', '', jsonb_build_object('kjoring', k), 120000); n := n + 1; end if;
    end if;
  end loop;
  return n;
end $$;

-- Engangsbilletten fra databasen, og bare den som hører til hjem-regi
create or replace function public.hjem_regi_billett(p_billett text) returns boolean
language sql security definer set search_path to '' as $$
  select coalesce(public.nettkall_billett_bruk(p_billett) = (select decrypted_secret from vault.decrypted_secrets where name = 'hjem_push_nokkel'), false)
$$;

-- Midten av de 20 siste kallene med modellen. Før det er tre: anslaget fra prøvene (hjem-rn/smart/prove) og det modellen trolig tenker.
-- ki_kall.ut er alt som betales som svar, også tenkingen.
create or replace function public.hjem_ki_tokens(p_modell text) returns jsonb
language sql stable security definer set search_path to '' as $$
  select jsonb_object_agg(h.hva, case when q.n >= 3 then jsonb_build_object('inn', q.inn, 'ut', q.ut, 'n', q.n)
      else jsonb_build_object('inn', h.inn, 'ut', h.ut + coalesce((select tenk from public.hjem_ki_modell where id = p_modell), 0), 'n', q.n) end)
    from (values ('regi', 'hjem-regi', /*regi-inn*/2200, /*regi-ut*/400), ('flis', 'hjem-flis', /*flis-inn*/3500, /*flis-ut*/900)) h(hva, funksjon, inn, ut)
    cross join lateral (select count(*) n, round(percentile_cont(0.5) within group (order by k.inn)) inn, round(percentile_cont(0.5) within group (order by k.ut)) ut
      from (select coalesce(inn, 0) + coalesce(cache_les, 0) + coalesce(cache_skriv, 0) inn, coalesce(ut, 0) ut from public.ki_kall
        where funksjon = h.funksjon and status = 200 and modell like p_modell || '%' order by tid desc limit 20) k) q
$$;

-- Det siden «Claude på veggen» viser
create or replace function public.hjem_ki_status() returns jsonb
language plpgsql stable security definer set search_path to '' as $$
begin
  if not coalesce(public.is_owner(), false) then raise exception 'bare for Tor'; end if;
  return jsonb_build_object(
    'modeller', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'navn', m.navn, 'under', m.under, 'inn', p.inn, 'ut', p.ut, 'dato', p.dato, 'tokens', public.hjem_ki_tokens(m.id)) order by m.rekke), '[]'::jsonb)
      from public.hjem_ki_modell m cross join lateral (select * from public.ki_pris p where m.id like p.prefiks || '%' order by length(p.prefiks) desc limit 1) p where m.paa),
    -- For modellen han har valgt til hver ting. Tallene for de andre står på hver modell.
    'tokens', jsonb_build_object('regi', public.hjem_ki_tokens(public.hjem_ki_valg()->>'modell')->'regi', 'flis', public.hjem_ki_tokens(public.hjem_ki_valg()->>'flisModell')->'flis'),
    'brukt', (select jsonb_object_agg(h, (select count(*) from public.hjem_ki_kjoring where hva = h and startet > now() - interval '24 hours')) from unnest(array['regi', 'flis']) h),
    'tak', jsonb_build_object('regi', public.hjem_ki_tak('regi'), 'flis', public.hjem_ki_tak('flis')),
    'siste', (select jsonb_build_object('tid', round(extract(epoch from coalesce(ferdig, startet, laget)) * 1000), 'ok', coalesce(ok, false), 'onsket', onsket, 'brukt', brukt, 'feil', feil)
      from public.hjem_ki_kjoring where hva = 'regi' and (ferdig is not null or laget < now() - interval '5 minutes') order by laget desc, id desc limit 1));
end $$;

revoke all on function public.hjem_ki_valg(), public.hjem_ki_tak(text), public.hjem_ki_tokens(text), public.hjem_ki_start(text, bigint), public.hjem_ki_ferdig(bigint, jsonb), public.hjem_regi_tikk(timestamptz), public.hjem_regi_billett(text), public.hjem_ki_status() from public, anon, authenticated;
grant execute on function public.hjem_ki_start(text, bigint), public.hjem_ki_ferdig(bigint, jsonb), public.hjem_regi_billett(text) to service_role;
grant execute on function public.hjem_ki_status() to authenticated;

-- En egen del i minutt-tikket. Den gjeldende teksten hentes fra databasen og får bare denne delen lagt til.
do $$
declare d text; f text := 'if p_del = ''brev-spam'' and m % 2 = 0 then';
begin
  d := pg_get_functiondef('public.minutt_tikk(text,integer)'::regprocedure);
  if position('hjem-regi' in d) = 0 then
    if (length(d) - length(replace(d, f, ''))) / length(f) <> 1 then raise exception 'minutt_tikk er endret: fant ikke stedet'; end if;
    execute replace(d, f, 'if p_del = ''hjem-regi'' then
    begin  -- hjem-regi: klokkeslettene for Claude på veggen
      perform public.hjem_regi_tikk();
    exception when others then
      insert into public.cron_tikk_feil (del, feil) values (''hjem-regi'', left(sqlerrm, 500)); n_feil := n_feil + 1;
    end;
  end if;
  ' || f);
  end if;
  d := pg_get_functiondef('public.minutt_tikk_kjor()'::regprocedure);
  if position('hjem-regi' in d) = 0 then
    if (length(d) - length(replace(d, '''fiken-les''', ''))) / length('''fiken-les''') <> 2 then raise exception 'minutt_tikk_kjor er endret: fant ikke stedet'; end if;
    execute replace(d, '''fiken-les''', '''hjem-regi'', ''fiken-les''');
  end if;
end $$;
