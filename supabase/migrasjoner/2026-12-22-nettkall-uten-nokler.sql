-- Nøklene ut av pg_net-køen (feiljakt fe-supabase-01, Tor sa ja 22.12.2026).
-- Kjørt som migrasjonene nettkall_uten_nokler_1_bestilling … _6_fiken, én funksjon om gangen med prøve mellom.
--
-- Før: planlagt_start, planlagt_push, mote_send, fiken.les (og fiken.send, som les_grunn kaller) og regnskap_ki_konto_kjor
-- la kallet med nøkkelen i klartekst i net.http_request_queue. Den tabellen kan alle roller lese, også «kjoring».
-- Nå: funksjonen legger bestillingen i backup.nettkall_bestilling (lukket) og bare en engangs-ID i køen. Edge-funksjonen
-- «nettkall» (supabase/functions/nettkall) henter bestillingen og nøkkelen med public.nettkall_hent (bare service_role),
-- gjør kallet og sender svaret tilbake. Ingen forsinkelse, samme request-ID og samme svar i net._http_response som før.
-- Nye nettkall med nøkkel: se supabase/README.md. nettkall_send og nettkall_hent er erstattet i del to (…-del2.sql).
--
-- ANGRE: kjør teksten fra backup.config_arkiv, id 'funksjon-<skjema>.<navn>-for-nettkall-2026-12-22' (én per funksjon).

-- ══ nettkall_uten_nokler_1_bestilling ══
-- Før-bilder (hele funksjonsteksten og tilgangene)
insert into backup.config_arkiv (id, tekst, oppdatert, version)
select 'funksjon-' || n.nspname || '.' || p.proname || '-for-nettkall-2026-12-22',
       pg_get_functiondef(p.oid) || E';\n-- acl: ' || coalesce(p.proacl::text, 'standard'), '2026-12-22 ko-supabase (fe-supabase-01)', 1
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where n.nspname || '.' || p.proname in ('public.planlagt_start','public.planlagt_push','public.mote_send','public.regnskap_ki_konto_kjor','fiken.les','fiken.send')
   and not exists (select 1 from backup.config_arkiv a where a.id = 'funksjon-' || n.nspname || '.' || p.proname || '-for-nettkall-2026-12-22');

-- Bestillingene. Skjemaet backup er lukket for alle andre enn postgres (som backup.kjoring_okt). Raden slettes når den hentes.
create table if not exists backup.nettkall_bestilling (
  id uuid primary key default gen_random_uuid(),
  tjeneste text not null,
  sti text not null default '',
  body jsonb,
  tidsgrense integer not null,
  laget timestamptz not null default now()
);
alter table backup.nettkall_bestilling enable row level security;
revoke all on backup.nettkall_bestilling from public, anon, authenticated, service_role, kjoring;

-- Legger bestillingen og ber pg_net vekke Edge-funksjonen «nettkall» med bare ID-en. Sendes først når transaksjonen er lagret.
create or replace function backup.nettkall_send(p_tjeneste text, p_sti text, p_body jsonb, p_tidsgrense integer)
returns bigint language plpgsql security definer set search_path to '' as $f$
declare v_id uuid; r bigint;
begin
  if p_tjeneste is null or p_tjeneste not in ('planlagt-start','gjoreliste-push','mote','regnskap-kikonto','fiken') then
    raise exception 'nettkall_send: ukjent tjeneste';
  end if;
  if p_tjeneste = 'mote' and coalesce(p_sti, '') !~ '^[a-z-]+$' then raise exception 'nettkall_send: ugyldig handling'; end if;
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
revoke all on function backup.nettkall_send(text, text, jsonb, integer) from public, anon, authenticated, service_role, kjoring;

-- Henter og sletter bestillingen, med adresse og nøkkel. Bare Edge-funksjonen (service_role).
create or replace function public.nettkall_hent(p_id uuid)
returns jsonb language plpgsql security definer set search_path to '' as $f$
declare b record; v_url text; v_hode text; v_navn text; v_verdi text;
        v_vart constant text := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/';
begin
  delete from backup.nettkall_bestilling where id = p_id returning * into b;
  if not found then return null; end if;
  case b.tjeneste
    when 'planlagt-start' then v_url := v_vart || 'planlagt-start'; v_hode := 'x-planlagt'; v_navn := 'claude_proxy_nokkel';
    when 'gjoreliste-push' then v_url := v_vart || 'gjoreliste-push'; v_hode := 'x-gjoreliste-push'; v_navn := 'gjoreliste_push_nokkel';
    when 'mote' then v_url := v_vart || 'mote/' || b.sti; v_hode := 'x-mote-nokkel'; v_navn := 'mote_nokkel';
    when 'regnskap-kikonto' then v_url := v_vart || 'regnskap-kikonto'; v_hode := 'x-regnskap-nokkel'; v_navn := 'regnskap_mottak';
    when 'fiken' then v_url := 'https:/'||'/api.fiken.no/api/v2/companies/lokomotivpersonalets-forening-oslo/' || b.sti;
                      v_hode := 'authorization'; v_navn := 'fiken_api_token';
  end case;
  select decrypted_secret into v_verdi from vault.decrypted_secrets where name = v_navn;
  if v_verdi is null then raise exception 'nettkall_hent: nøkkelen % mangler', v_navn; end if;
  return jsonb_build_object('tjeneste', b.tjeneste, 'url', v_url, 'metode', case when b.tjeneste = 'fiken' then 'GET' else 'POST' end,
    'hode', v_hode, 'verdi', case when b.tjeneste = 'fiken' then 'Bearer ' else '' end || v_verdi,
    'body', b.body, 'tidsgrense', b.tidsgrense);
end $f$;
revoke all on function public.nettkall_hent(uuid) from public, anon, authenticated, kjoring;
grant execute on function public.nettkall_hent(uuid) to service_role;

-- ══ nettkall_uten_nokler_2_planlagt_start ══
create or replace function public.planlagt_start(p_jobb text)
 returns bigint
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  if not exists (select 1 from public.planlagt_jobb where jobb = p_jobb) then raise exception 'ukjent jobb %', p_jobb; end if;
  -- nøkkelen settes på av Edge-funksjonen «nettkall», ikke her (fe-supabase-01)
  return backup.nettkall_send('planlagt-start', '', jsonb_build_object('jobb', p_jobb), 20000);
end $function$;

-- ══ nettkall_uten_nokler_3_planlagt_push ══
create or replace function public.planlagt_push(p_tekst text, p_tittel text default 'Gjøreliste'::text, p_kilde text default 'planlagt'::text, p_detaljer jsonb default null::jsonb, p_task_id text default null::text)
 returns bigint
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare v bigint;
begin
  insert into public.gjoreliste_varsler (tittel, tekst, task_id, kilde, detaljer)
    values (coalesce(left(p_tittel, 80), 'Gjøreliste'), p_tekst, p_task_id, coalesce(p_kilde, 'planlagt'), p_detaljer)
    returning id into v;
  -- nøkkelen settes på av Edge-funksjonen «nettkall», ikke her (fe-supabase-01)
  return backup.nettkall_send('gjoreliste-push', '',
    jsonb_build_object('varsel', jsonb_build_object('tittel', left(p_tittel, 80), 'tekst', left(p_tekst, 300),
      'varsel_id', v, 'task_id', p_task_id, 'kilde', coalesce(p_kilde, 'planlagt'))), 20000);
end $function$;

-- ══ nettkall_uten_nokler_4_mote_send ══
create or replace function public.mote_send(handling text, body jsonb)
 returns bigint
 language sql
 security definer
 set search_path to ''
as $function$
  -- nøkkelen settes på av Edge-funksjonen «nettkall», ikke her (fe-supabase-01)
  select backup.nettkall_send('mote', handling, body, 300000)
$function$;

-- ══ nettkall_uten_nokler_5_regnskap_ki_konto_kjor ══
create or replace function public.regnskap_ki_konto_kjor(p_kilde text default 'claude'::text, p_bare_nye boolean default false)
 returns bigint
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  -- nøkkelen settes på av Edge-funksjonen «nettkall», ikke her (fe-supabase-01)
  return backup.nettkall_send('regnskap-kikonto', '', jsonb_build_object('kilde', p_kilde, 'bare_nye', p_bare_nye), 150000);
end $function$;

-- ══ nettkall_uten_nokler_6_fiken ══
create or replace function fiken.send(p_runde bigint, p_endepunkt text, p_sti text, p_side integer default 0)
 returns bigint
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare v_req bigint;
begin
  -- nøkkelen settes på av Edge-funksjonen «nettkall», ikke her (fe-supabase-01)
  v_req := backup.nettkall_send('fiken', p_sti || case when p_sti like '%?%' then '&' else '?' end || 'page=' || p_side, null, 30000);
  insert into fiken.foresporsel(req_id, runde, endepunkt, sti, side) values (v_req, p_runde, p_endepunkt, p_sti, p_side);
  return v_req;
end $function$;

-- fiken.les: bare tre steder endres; resten av teksten er urørt. Stopper hvis teksten ikke er som ventet.
do $do$
declare d text := pg_get_functiondef('fiken.les()'::regprocedure); n text; a int; b int;
begin
  a := strpos(d, '        select decrypted_secret into v_tok');
  b := strpos(d, 'timeout_milliseconds := 30000);');
  if a = 0 or b < a then raise exception 'fiken.les: fant ikke nettkallet'; end if;
  n := left(d, a - 1)
    || $x$        -- nøkkelen settes på av Edge-funksjonen «nettkall», ikke her (fe-supabase-01)
        v_req := backup.nettkall_send('fiken', k.sti || case when k.sti like '%?%' then '&' else '?' end || 'page=' || k.side, null, 30000);$x$
    || substr(d, b + length('timeout_milliseconds := 30000);'));
  if strpos(n, 'v_req bigint; v_tok text;') = 0 or strpos(n, 'if r.status_code = 429 or r.status_code is null then') = 0 then
    raise exception 'fiken.les: uventet tekst';
  end if;
  n := replace(n, 'v_req bigint; v_tok text;', 'v_req bigint;');
  -- 5xx fra mellomleddet (eller Fiken) prøves igjen, slik et kall uten svar alltid har blitt
  n := replace(n, 'if r.status_code = 429 or r.status_code is null then', 'if r.status_code is null or r.status_code in (429, 502, 503, 504, 546) then');
  execute n;
end $do$;

