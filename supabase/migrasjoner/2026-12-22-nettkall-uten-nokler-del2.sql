-- Nøklene ut av pg_net-køen, del to (feiljakt fe-supabase-01, Tor sa ja 22.12.2026). Fortsetter 2026-12-22-nettkall-uten-nokler.sql.
-- Kjørt som migrasjonene under, i denne rekkefølgen, med prøve mellom.
-- Bygget om: gjoreliste_morgenhilsen_send, hjem_push_varsle, live_vekk, innsamling.kall, brev_si_forhand, fiken_bilag_sjekk, brev_lytter_borte,
-- brev_lytter_vekk, gjoreliste_stille_push_send, mote_sakreferat, politikk_hent_tikk, regnskap_epostindeks_kjor, minutt_tikk, arkiv.kjor og sju cron-jobber.
-- Ikke bygget om: claude_ha og claude_ha_x (ingen nøkkel fra Vault, bare den offentlige anon-nøkkelen og en engangskode).
-- ANGRE: hver funksjon/cron-kommando ligger i backup.config_arkiv, id 'funksjon-<navn>-for-nettkall-del2-2026-12-22' og 'cron-<jobb>-for-nettkall-del2-2026-12-22'.
-- Bare billetten som svikter: update backup.nettkall_tjeneste set direkte = false where tjeneste = '<navn>';  (da går kallet via «nettkall»)

-- ══ nettkall_uten_nokler_7_tjenester ══
-- Før-bilder av alt som bygges om i del to
insert into backup.config_arkiv (id, tekst, oppdatert, version)
select 'funksjon-' || n.nspname || '.' || p.proname || '-for-nettkall-del2-2026-12-22',
       pg_get_functiondef(p.oid) || E';\n-- acl: ' || coalesce(p.proacl::text, 'standard'), '2026-12-22 ko-supabase (fe-supabase-01 del 2)', 1
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where n.nspname || '.' || p.proname in ('public.gjoreliste_morgenhilsen_send','public.hjem_push_varsle','innsamling.live_vekk','innsamling.kall',
   'innsamling.brev_si_forhand','innsamling.fiken_bilag_sjekk','public.brev_lytter_borte','public.brev_lytter_vekk','public.gjoreliste_stille_push_send',
   'public.mote_sakreferat','public.politikk_hent_tikk','public.regnskap_epostindeks_kjor','public.minutt_tikk','arkiv.kjor','public.feiljakt_vakt',
   'backup.nettkall_send','public.nettkall_hent')
   and not exists (select 1 from backup.config_arkiv a where a.id = 'funksjon-' || n.nspname || '.' || p.proname || '-for-nettkall-del2-2026-12-22');
insert into backup.config_arkiv (id, tekst, oppdatert, version)
select 'cron-' || jobname || '-for-nettkall-del2-2026-12-22', command, '2026-12-22 ko-supabase (fe-supabase-01 del 2)', 1 from cron.job
 where command ~ 'decrypted_secret' and not exists (select 1 from backup.config_arkiv a where a.id = 'cron-' || jobname || '-for-nettkall-del2-2026-12-22');

-- Tjenestene som kan kalles med nøkkel: én rad per tjeneste. Bare navnet på nøkkelen i Vault, aldri verdien.
-- direkte = false: via Edge-funksjonen «nettkall» (bare ID i køen). direkte = true: rett til mottakeren med en engangsbillett
-- i hodet, som mottakeren bytter i nøkkelen (nettkall_billett_bruk). Direkte brukes for de hyppigste, så antall Edge-kall
-- ikke dobles (gratisplanen: 500 000 i måneden). Feiler det: sett direkte = false, så går kallet via «nettkall».
create table if not exists backup.nettkall_tjeneste (
  tjeneste text primary key,
  adresse text not null,
  hode text not null,
  nokkel_navn text not null,
  metode text not null default 'POST' check (metode in ('GET', 'POST')),
  forstavelse text not null default '',
  sti_monster text not null default '^$',
  direkte boolean not null default false
);
alter table backup.nettkall_tjeneste enable row level security;
revoke all on backup.nettkall_tjeneste from public, anon, authenticated, service_role, kjoring;
insert into backup.nettkall_tjeneste (tjeneste, adresse, hode, nokkel_navn, metode, forstavelse, sti_monster)
select v.t, case when v.t = 'fiken' then 'https:/'||'/api.fiken.no/api/v2/companies/lokomotivpersonalets-forening-oslo/'
                 else 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/' || v.a end, v.h, v.n, v.m, v.f, v.s
from (values
  ('planlagt-start', 'planlagt-start', 'x-planlagt', 'claude_proxy_nokkel', 'POST', '', '^$'),
  ('gjoreliste-push', 'gjoreliste-push', 'x-gjoreliste-push', 'gjoreliste_push_nokkel', 'POST', '', '^$'),
  ('mote', 'mote/', 'x-mote-nokkel', 'mote_nokkel', 'POST', '', '^[a-z-]+$'),
  ('regnskap-kikonto', 'regnskap-kikonto', 'x-regnskap-nokkel', 'regnskap_mottak', 'POST', '', '^$'),
  ('fiken', '', 'authorization', 'fiken_api_token', 'GET', 'Bearer ', '^[A-Za-z]'),
  ('hjem-push', 'hjem-push', 'x-hjem-push', 'hjem_push_nokkel', 'POST', '', '^$'),
  ('epost-live', 'epost-live', 'x-innsamler', 'innsamler_nokkel', 'POST', '', '^$'),
  ('innsamler', 'innsamler', 'x-innsamler', 'innsamler_nokkel', 'POST', '', '^(/[a-z-]+)?$'),
  ('brev-si', 'brev-si', 'x-innsamler', 'innsamler_nokkel', 'POST', '', '^$'),
  ('brev-push', 'brev-push', 'x-brev-push', 'brev_push_cron', 'POST', '', '^$'),
  ('brev-spam', 'brev-spam', 'x-brev-push', 'brev_push_cron', 'POST', '', '^(\?kontroll=1)?$'),
  ('brev-vakt', 'brev-vakt', 'x-brev-push', 'brev_push_cron', 'POST', '', '^$'),
  ('teller-innboks', 'teller-innboks', 'x-brev-push', 'brev_push_cron', 'POST', '', '^$'),
  ('elisabeth-vakt', 'elisabeth-vakt', 'x-brev-push', 'brev_push_cron', 'POST', '', '^$'),
  ('innboks-skann', 'innboks-skann', 'x-nokkel', 'innboks_rydd', 'POST', '', '^$'),
  ('regnskap-live', 'regnskap-live', 'x-nokkel', 'innboks_rydd', 'POST', '', '^$'),
  ('mote-sakreferat', 'mote-sakreferat', 'x-mote-nokkel', 'mote_nokkel', 'POST', '', '^$'),
  ('politikk-hent', 'politikk-hent', 'x-planlagt', 'claude_proxy_nokkel', 'POST', '', '^$'),
  ('regnskap-epostindeks', 'regnskap-epostindeks', 'x-regnskap-nokkel', 'regnskap_mottak', 'POST', '', '^$'),
  ('budsjett-synk', 'budsjett/synk', 'x-budsjett-token', 'budsjett_app_token', 'POST', '', '^$'),
  ('arkiv-indekser', 'arkiv-indekser', 'x-arkiv', 'arkiv_nokkel', 'POST', '', '^$')
) v(t, a, h, n, m, f, s)
on conflict (tjeneste) do nothing;

create table if not exists backup.nettkall_billett (
  id uuid primary key default gen_random_uuid(),
  nokkel_navn text not null,
  laget timestamptz not null default now()
);
alter table backup.nettkall_billett enable row level security;
revoke all on backup.nettkall_billett from public, anon, authenticated, service_role, kjoring;

create or replace function backup.nettkall_send(p_tjeneste text, p_sti text, p_body jsonb, p_tidsgrense integer)
returns bigint language plpgsql security definer set search_path to '' as $f$
declare t backup.nettkall_tjeneste; v_id uuid; r bigint;
begin
  select * into t from backup.nettkall_tjeneste where tjeneste = p_tjeneste;
  if not found then raise exception 'nettkall_send: ukjent tjeneste %', p_tjeneste; end if;
  if coalesce(p_sti, '') !~ t.sti_monster then raise exception 'nettkall_send: ugyldig sti for %', p_tjeneste; end if;
  if t.direkte then
    delete from backup.nettkall_billett where laget < now() - interval '10 minutes';
    insert into backup.nettkall_billett (nokkel_navn) values (t.nokkel_navn) returning id into v_id;
    select net.http_post(url := t.adresse || coalesce(p_sti, ''),
      headers := jsonb_build_object('content-type', 'application/json', t.hode, 'engang:' || v_id),
      body := coalesce(p_body, '{}'::jsonb), timeout_milliseconds := p_tidsgrense) into r;
    return r;
  end if;
  delete from backup.nettkall_bestilling where laget < now() - interval '1 day';
  insert into backup.nettkall_bestilling (tjeneste, sti, body, tidsgrense)
    values (p_tjeneste, coalesce(p_sti, ''), p_body, p_tidsgrense) returning id into v_id;
  select net.http_post(
    url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/nettkall',
    headers := '{"content-type":"application/json"}'::jsonb,
    body := jsonb_build_object('id', v_id),
    timeout_milliseconds := p_tidsgrense + 5000) into r;
  return r;
end $f$;

create or replace function public.nettkall_hent(p_id uuid)
returns jsonb language plpgsql security definer set search_path to '' as $f$
declare b backup.nettkall_bestilling; t backup.nettkall_tjeneste; v_verdi text;
begin
  delete from backup.nettkall_bestilling where id = p_id returning * into b;
  if not found then return null; end if;
  select * into strict t from backup.nettkall_tjeneste where tjeneste = b.tjeneste;
  select decrypted_secret into v_verdi from vault.decrypted_secrets where name = t.nokkel_navn;
  if v_verdi is null then raise exception 'nettkall_hent: nøkkelen % mangler', t.nokkel_navn; end if;
  return jsonb_build_object('tjeneste', b.tjeneste, 'url', t.adresse || b.sti, 'metode', t.metode, 'hode', t.hode,
    'verdi', t.forstavelse || v_verdi, 'body', b.body, 'tidsgrense', b.tidsgrense);
end $f$;

-- Bytter en engangsbillett i nøkkelen. Bare Edge-funksjonene (service_role). Virker én gang, i 10 minutter.
create or replace function public.nettkall_billett_bruk(p_billett text)
returns text language plpgsql security definer set search_path to '' as $f$
declare v_navn text; v text;
begin
  if p_billett is null or p_billett !~ '^engang:[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then return null; end if;
  delete from backup.nettkall_billett where id = substr(p_billett, 8)::uuid and laget > now() - interval '10 minutes' returning nokkel_navn into v_navn;
  if v_navn is null then return null; end if;
  select decrypted_secret into v from vault.decrypted_secrets where name = v_navn;
  return v;
end $f$;
revoke all on function public.nettkall_billett_bruk(text) from public, anon, authenticated, kjoring;
grant execute on function public.nettkall_billett_bruk(text) to service_role;

-- ══ nettkall_uten_nokler_8_triggere ══
-- Bytter bare selve nettkallet i gjeldende definisjon (andre agenter kan ha endret resten). Stopper hvis antallet kall ikke stemmer.
create or replace function backup.nettkall_bytt(p_funksjon regprocedure, p_nye text[])
returns void language plpgsql set search_path to '' as $f$
declare d text := pg_get_functiondef(p_funksjon); ut text := ''; a int; m text; i int := 0;
begin
  loop
    a := strpos(d, 'net.http_post(');
    exit when a = 0;
    i := i + 1;
    if i > cardinality(p_nye) then raise exception '%: flere nettkall enn ventet', p_funksjon; end if;
    m := substring(substr(d, a) from '^net\.http_post\(.*?timeout_milliseconds\s*:=\s*\d+\)');
    if m is null or m !~ 'decrypted_secret|nokkel' or length(m) > 700 then raise exception '%: uventet nettkall', p_funksjon; end if;
    ut := ut || left(d, a - 1) || p_nye[i];
    d := substr(d, a + length(m));
  end loop;
  if i <> cardinality(p_nye) then raise exception '%: fant % av % nettkall', p_funksjon, i, cardinality(p_nye); end if;
  execute ut || d;
end $f$;
revoke all on function backup.nettkall_bytt(regprocedure, text[]) from public, anon, authenticated, service_role, kjoring;

select backup.nettkall_bytt('public.gjoreliste_morgenhilsen_send()', array[$$backup.nettkall_send('gjoreliste-push', '', jsonb_build_object('dato', new.dato), 20000)$$]);
select backup.nettkall_bytt('public.hjem_push_varsle()', array[$$backup.nettkall_send('hjem-push', '', jsonb_build_object('tabell', TG_TABLE_NAME, 'rad', to_jsonb(new)), 20000)$$]);
select backup.nettkall_bytt('innsamling.live_vekk()', array[$$backup.nettkall_send('epost-live', '', '{}'::jsonb, 150000)$$]);

-- ══ nettkall_uten_nokler_9_resten_av_funksjonene ══
select backup.nettkall_bytt('innsamling.kall(text,jsonb)', array[$$backup.nettkall_send('innsamler', p_sti, p_body, 60000)$$]);
select backup.nettkall_bytt('innsamling.brev_si_forhand()', array[$$backup.nettkall_send('brev-si', '', jsonb_build_object('forhand', true, 'epost_id', r.epost_id), 100000)$$]);
select backup.nettkall_bytt('innsamling.fiken_bilag_sjekk()', array[$$backup.nettkall_send('innboks-skann', '', '{"modus":"innboks","maks":15}'::jsonb, 150000)$$]);
select backup.nettkall_bytt('public.brev_lytter_borte(text,uuid[])', array[$$backup.nettkall_send('brev-push', '', '{"kilde":"lytter-borte"}'::jsonb, 55000)$$]);
select backup.nettkall_bytt('public.brev_lytter_vekk(text)', array[$$backup.nettkall_send('brev-push', '', '{"kilde":"lytter"}'::jsonb, 55000)$$]);
select backup.nettkall_bytt('public.gjoreliste_stille_push_send()', array[$$backup.nettkall_send('gjoreliste-push', '', jsonb_build_object('stille', true, 'merke', v_merke), 20000)$$]);
select backup.nettkall_bytt('public.mote_sakreferat(text)', array[$$backup.nettkall_send('mote-sakreferat', '', jsonb_build_object('opptak_id', opptak), 30000)$$]);
select backup.nettkall_bytt('public.politikk_hent_tikk()', array[$$backup.nettkall_send('politikk-hent', '', '{}'::jsonb, 120000)$$]);
select backup.nettkall_bytt('public.regnskap_epostindeks_kjor(jsonb)', array[$$backup.nettkall_send('regnskap-epostindeks', '', p_body, 120000)$$]);
-- arkivet: adressen sto i arkiv.oppsett; den og nøkkelen settes nå på av «nettkall»
create or replace function arkiv.kjor(antall integer default 10, handling text default 'indekser'::text)
 returns bigint language plpgsql set search_path to '' as $function$
begin
  return backup.nettkall_send('arkiv-indekser', '', jsonb_build_object('handling', handling, 'antall', antall), 20000);
end $function$;

-- ══ nettkall_uten_nokler_10_minutt_tikk ══
do $$ begin
  if (select array_agg(m[1]) from regexp_matches(pg_get_functiondef('public.minutt_tikk(text,integer)'::regprocedure), 'functions/v1/([a-z-]+)''', 'g') m)
     is distinct from array['innboks-skann','brev-spam','teller-innboks','innboks-skann'] then raise exception 'minutt_tikk: uventet rekkefølge'; end if;
end $$;
select backup.nettkall_bytt('public.minutt_tikk(text,integer)', array[
  $$backup.nettkall_send('innboks-skann', '', '{"modus":"epost","maks":15}'::jsonb, 150000)$$,
  $$backup.nettkall_send('brev-spam', '', '{}'::jsonb, 110000)$$,
  $$backup.nettkall_send('teller-innboks', '', '{}'::jsonb, 30000)$$,
  $$backup.nettkall_send('innboks-skann', '', '{"modus":"innboks","maks":15}'::jsonb, 150000)$$]);

-- ══ nettkall_uten_nokler_11_cronjobbene ══
-- Bare nettkallet byttes; tidene og vilkårene er urørt. Stopper hvis kommandoen ikke er som ventet.
do $do$
declare r record; c text; n text; m text;
begin
  for r in select * from (values
      ('budsjett-banksynk',  $$backup.nettkall_send('budsjett-synk', '', '{}'::jsonb, 120000)$$),
      ('brev-push',          $$backup.nettkall_send('brev-push', '', '{}'::jsonb, 55000)$$),
      ('brev-vakt',          $$backup.nettkall_send('brev-vakt', '', '{}'::jsonb, 30000)$$),
      ('brev-spam-kontroll', $$backup.nettkall_send('brev-spam', '?kontroll=1', '{}'::jsonb, 140000)$$),
      ('elisabeth-vakt',     $$backup.nettkall_send('elisabeth-vakt', '', '{}'::jsonb, 30000)$$),
      ('regnskap-live',      $$backup.nettkall_send('regnskap-live', '', '{}'::jsonb, 150000)$$),
      ('innboks-skann-kjop', $$backup.nettkall_send('innboks-skann', '', '{"modus":"kjop","maks":15}'::jsonb, 150000)$$)) v(jobb, nytt) loop
    select command into strict c from cron.job where jobname = r.jobb;
    m := substring(c from '(net\.http_post\(.*timeout_milliseconds := \d+\))');
    if m is null or m !~ 'decrypted_secret' then raise exception '%: uventet kommando', r.jobb; end if;
    n := replace(c, m, r.nytt);
    if n ~ 'decrypted_secret|net\.http' then raise exception '%: ble ikke byttet', r.jobb; end if;
    perform cron.alter_job((select jobid from cron.job where jobname = r.jobb), command := n);
  end loop;
end $do$;

-- ══ feiljakt_vakt_nettkall_og_dbanslag ══
-- Fast sjekk: ingen databasefunksjon eller cron-jobb skal legge en nøkkel i pg_net-køen (alle roller kan lese den).
create or replace function public.feiljakt_vakt_nettkall()
returns integer language plpgsql set search_path to 'public' as $f$
declare r record; n int := 0;
  nett constant text := 'net\.http_(post|get|delete)|net\."http_|http_request_queue';
  nokkel constant text := 'decrypted_secret|vault\.|authorization|bearer|apikey|api_key|token|n[oø]kkel|secret|passord|hemmelig|''x-[a-z-]+''';
begin
  for r in
    select 'funksjon' slag, n.nspname || '.' || p.proname navn, regexp_replace(p.prosrc, '--[^\n]*|/\*.*?\*/', '', 'g') kode
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where p.prokind in ('f', 'p') and n.nspname not in ('net', 'extensions', 'pg_catalog', 'information_schema', 'supabase_functions')
       and p.prosrc ~* 'net\."?http_|http_request_queue'
       -- nettkall_send: selve veien (bare ID eller engangsbillett). nettkall_bytt: verktøyet. kjoring_rydd_nettkall: rydder køen.
       -- claude_ha/claude_ha_x: ingen hemmelig nøkkel, bare den offentlige anon-nøkkelen og en kode som virker én gang i 5 minutter.
       and n.nspname || '.' || p.proname not in ('backup.nettkall_send', 'backup.nettkall_bytt', 'public.kjoring_rydd_nettkall',
         'public.feiljakt_vakt_nettkall', 'public.claude_ha', 'public.claude_ha_x')
    union all
    select 'cron-jobb', coalesce(jobname, jobid::text), regexp_replace(command, '--[^\n]*|/\*.*?\*/', '', 'g') from cron.job
  loop
    if r.kode ~* nett and r.kode ~* nokkel then
      perform feiljakt_meld('nokkel-i-nettkall-' || r.navn, 'hoy',
        format('Databasens %s %s sender et nettkall med nøkkel gjennom pg_net. Køen net.http_request_queue kan leses av alle roller, også kjøringene som leser e-post. '
            || 'Bruk backup.nettkall_send(tjeneste, sti, body, tidsgrense) i stedet, og legg tjenesten inn i backup.nettkall_tjeneste (se supabase/README.md).', r.slag, r.navn));
      update feiljakt_funn set app = 'supabase', kategori = 'sikkerhet' where nokkel = 'nokkel-i-nettkall-' || r.navn and app is null;
      n := n + 1;
    end if;
  end loop;
  return n;
end $f$;
revoke all on function public.feiljakt_vakt_nettkall() from public, anon, authenticated, kjoring;

do $do$
declare d text := pg_get_functiondef('public.feiljakt_vakt()'::regprocedure); n text; a int; b int;
begin
  -- (a) anslaget for databasestørrelsen
  a := strpos(d, '  select (max(db_bytes) - min(db_bytes))::numeric / nullif(max(dag) - min(dag), 0) into snitt');
  b := strpos(d, '  -- 3) Planlagte databasejobber som feiler');
  if a = 0 or b < a or b - a > 1500 then raise exception 'vakta: fant ikke størrelsesanslaget'; end if;
  n := left(d, a - 1) || $x$  -- 22.12.2026: bare det faste innholdet regnes som vekst. Øyeblikksbildene slettes etter 3 dager og endringsloggen etter 7, og
  -- plassen brukes om igjen. Median per dag, så én travel dag (arkivet ble fylt med 88 MB 21.–22.12) ikke gir «full om 8 dager».
  select percentile_cont(0.5) within group (order by y.d) into snitt
    from (select (x.fast - lag(x.fast) over (order by x.dag))::numeric / (x.dag - lag(x.dag) over (order by x.dag)) d
            from (select dag, db_bytes - coalesce(backup_bytes, 0) - coalesce(endringslogg_bytes, 0) fast
                    from feiljakt_storrelse where dag > current_date - 15) x) y where y.d is not null;
  declare bilder bigint := pg_total_relation_size('backup.oyeblikk'); frigjores bigint;
  begin
    -- bildene legger seg på ca. tre ganger det siste døgnet; resten blir ledig (fila krympes den 25. hver måned)
    select greatest(0, bilder - 3 * coalesce(sum(pg_column_size(o.rader)), 0)) into frigjores from backup.oyeblikk o where o.tatt > now() - interval '24 hours';
    dager := case when snitt > 0 then (grense - db + frigjores) / snitt end;
    if dager < 60 or db > grense * 0.7 then
      perform feiljakt_meld('db-storrelse', case when dager < 21 or db > grense * 0.9 then 'hoy' else 'middels' end,
        format('Databasen er %s av 500 MB (gratisgrensen, blir skrivebeskyttet). Det faste innholdet vokser ca. %s per dag (median siste 14 dager)%s. '
            || 'Øyeblikksbildene (%s) slettes etter 3 dager og endringsloggen (%s) etter 7, og plassen brukes om igjen; ca. %s av bildene blir ledig.',
               pg_size_pretty(db), pg_size_pretty(greatest(coalesce(snitt, 0), 0)::bigint),
               case when dager is not null then format(' – holder i ca. %s dager', round(dager)) else '' end,
               pg_size_pretty(bilder), pg_size_pretty(pg_total_relation_size('public.endringslogg')), pg_size_pretty(frigjores)));
      funn := funn + 1;
    end if;
  end;

$x$ || substr(d, b);
  -- (b) nøkkelsjekken, ved siden av sjekken av åpne funksjoner
  a := strpos(n, '  -- 6) Lørdag: minn Tor på gammel kode');
  if a = 0 or strpos(n, 'feiljakt_vakt_nettkall') > 0 then raise exception 'vakta: fant ikke stedet for nøkkelsjekken'; end if;
  n := left(n, a - 1) || $x$  -- 5c) Nøkler i nettkall (22.12.2026, fe-supabase-01): en ny funksjon eller cron-jobb skal aldri legge en nøkkel i pg_net-køen
  begin
    funn := funn + feiljakt_vakt_nettkall();
  exception when others then
    perform feiljakt_meld('vakt-nettkall-feilet', 'middels', 'Vakta fikk ikke sjekket nettkallene: ' || sqlerrm);
  end;

$x$ || substr(n, a);
  execute n;
end $do$;

-- ══ feiljakt_vakt_nettkall_retting ══
do $do$
declare d text := pg_get_functiondef('public.feiljakt_vakt_nettkall()'::regprocedure); n text;
begin
  -- «nokkel» er også en kolonne i feiljakt_funn
  n := replace(d, '  nett constant text', '  m_nett constant text');
  n := replace(n, '  nokkel constant text', '  m_nokkel constant text');
  n := replace(n, 'r.kode ~* nett and r.kode ~* nokkel then', 'r.kode ~* m_nett and r.kode ~* m_nokkel then');
  if n !~ 'r\.kode ~\* m_nett and r\.kode ~\* m_nokkel' or n !~ 'm_nokkel constant' then raise exception 'uventet tekst'; end if;
  execute n;
  d := pg_get_functiondef('public.feiljakt_vakt()'::regprocedure);
  n := replace(d, $x$plassen brukes om igjen; ca. %s av bildene blir ledig.',$x$, $x$plassen brukes om igjen%s.',$x$);
  n := replace(n, $x$pg_size_pretty(frigjores)));$x$, $x$case when frigjores > 10 * 1048576 then '; ca. ' || pg_size_pretty(frigjores) || ' av bildene blir ledig' else '' end));$x$);
  if n = d or n !~ 'av bildene blir ledig'' else' then raise exception 'vakta: uventet tekst'; end if;
  execute n;
end $do$;

-- ══ nettkall_uten_nokler_12_direkte ══
-- De fire hyppigste (ca. 4 900 av 6 500 kall i døgnet) går rett til mottakeren med engangsbillett. Slått på én om gangen 22.12.2026.
update backup.nettkall_tjeneste set direkte = true where tjeneste in ('teller-innboks', 'brev-spam', 'innsamler', 'brev-push');
drop function if exists backup.nettkall_bytt(regprocedure, text[]);   -- hjelpeverktøyet er ikke i bruk mer;

