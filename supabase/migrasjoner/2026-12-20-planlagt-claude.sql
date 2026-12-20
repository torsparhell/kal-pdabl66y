-- Faste kjøringer på API-kreditten i stedet for abonnementet (Tor 20.12.2026, ctx plan-kreditt-kjoringer).
-- pg_cron → planlagt_tikk() → Edge planlagt-start → GitHub workflow planlagt-claude.yml → Agent SDK via Edge claude-proxy.

-- Nøkkelen workflowen bruker mot claude-proxy og planlagt-start (hentes med Management API, aldri i repoet).
do $$
begin
  if not exists (select 1 from vault.secrets where name = 'claude_proxy_nokkel') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'claude_proxy_nokkel', 'claude-proxy og planlagt-start');
  end if;
end $$;

create or replace function public.claude_proxy_sjekk(p_nokkel text)
returns boolean language sql security definer set search_path = public, vault as $$
  select coalesce(length(p_nokkel) >= 32 and p_nokkel = (select decrypted_secret from vault.decrypted_secrets where name = 'claude_proxy_nokkel'), false)
$$;

-- Hvilke jobber som går på kreditten, og når (Oslo-tid). aktiv = false: kjøres ikke (den gamle planlagte oppgaven tar den).
create table if not exists public.planlagt_jobb (
  jobb text primary key,
  aktiv boolean not null default false,
  tider text[] not null,          -- 'HH:MI' i Europe/Oslo
  modell text not null,
  notat text
);
alter table public.planlagt_jobb enable row level security;
drop policy if exists owner_all on public.planlagt_jobb;
create policy owner_all on public.planlagt_jobb for all to authenticated using (is_owner()) with check (is_owner());

insert into public.planlagt_jobb (jobb, aktiv, tider, modell, notat) values
  ('time',        false, array['07:11','13:11','19:11'], 'claude-sonnet-5-5', 'Timesjekk gjøreliste'),
  ('innboks',     false, array['04:41'],                 'claude-sonnet-5-5', 'Daglig gjennomgang del 1 – Outlook og IMAP faller bort på kreditten'),
  ('kalender',    false, array['05:41'],                 'claude-sonnet-5-5', 'Daglig gjennomgang del 2'),
  ('brief',       false, array['06:41'],                 'claude-sonnet-5-5', 'Daglig gjennomgang del 3 – starter avkryss til slutt'),
  ('ettermiddag', false, array['15:41'],                 'claude-sonnet-5-5', 'Daglig gjennomgang del 4'),
  ('avkryss',     false, array['09:23'],                 'claude-opus-5-5',   'Avkryssing – reserve 09:23, ellers startet av brief')
on conflict (jobb) do nothing;

-- Kostlogg: én rad per kjøring (skrives av workflowen).
create table if not exists public.kreditt_kjoring (
  id bigserial primary key,
  jobb text not null,
  startet timestamptz not null default now(),
  ferdig timestamptz,
  modell text,
  status text,                    -- ok | feilet
  kost_usd numeric(10,4),
  input_tokens bigint, output_tokens bigint, cache_les bigint, cache_skriv bigint,
  turer int,
  github_kjoring text,
  feil text
);
alter table public.kreditt_kjoring enable row level security;
drop policy if exists owner_all on public.kreditt_kjoring;
create policy owner_all on public.kreditt_kjoring for all to authenticated using (is_owner()) with check (is_owner());

-- Start en jobb nå (brukes av cron, og av BRIEF for å starte avkryss).
create or replace function public.planlagt_start(p_jobb text)
returns bigint language plpgsql security definer set search_path = public, extensions, vault as $$
declare r bigint;
begin
  if not exists (select 1 from public.planlagt_jobb where jobb = p_jobb) then raise exception 'ukjent jobb %', p_jobb; end if;
  select net.http_post(
    url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/planlagt-start',
    headers := jsonb_build_object('content-type','application/json','x-planlagt',
      (select decrypted_secret from vault.decrypted_secrets where name = 'claude_proxy_nokkel')),
    body := jsonb_build_object('jobb', p_jobb),
    timeout_milliseconds := 20000) into r;
  return r;
end $$;

-- Kalles av cron kl. :11, :23 og :41 hver time; starter aktive jobber som har denne Oslo-tiden.
create or replace function public.planlagt_tikk()
returns text language plpgsql security definer set search_path = public as $$
declare naa text := to_char(now() at time zone 'Europe/Oslo', 'HH24:MI'); j record; ut text := '';
begin
  for j in select jobb from public.planlagt_jobb where aktiv and naa = any(tider) loop
    perform public.planlagt_start(j.jobb);
    ut := ut || j.jobb || ' ';
  end loop;
  return nullif(trim(ut), '');
end $$;

-- Varsel til Tors telefon (erstatter PushNotification i kjøringene på kreditten).
create or replace function public.planlagt_push(p_tekst text, p_tittel text default 'Gjøreliste')
returns bigint language plpgsql security definer set search_path = public, extensions, vault as $$
declare r bigint;
begin
  select net.http_post(
    url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/gjoreliste-push',
    headers := jsonb_build_object('content-type','application/json','x-gjoreliste-push',
      (select decrypted_secret from vault.decrypted_secrets where name = 'gjoreliste_push_nokkel')),
    body := jsonb_build_object('varsel', jsonb_build_object('tittel', left(p_tittel, 80), 'tekst', left(p_tekst, 300))),
    timeout_milliseconds := 20000) into r;
  return r;
end $$;

-- Sammendrag til Kvotebruk og ukesjekker.
create or replace function public.kreditt_status(p_dager int default 7)
returns jsonb language sql security definer set search_path = public as $$
  select jsonb_build_object(
    'dager', p_dager,
    'sum_usd', coalesce(round(sum(kost_usd), 2), 0),
    'per_jobb', coalesce((select jsonb_object_agg(jobb, x) from (
        select jobb, jsonb_build_object('n', count(*), 'usd', round(sum(kost_usd), 2), 'feilet', count(*) filter (where status <> 'ok')) x
        from public.kreditt_kjoring where startet > now() - make_interval(days => p_dager) group by jobb) s), '{}'::jsonb))
  from public.kreditt_kjoring where startet > now() - make_interval(days => p_dager)
$$;

select cron.unschedule('planlagt-tikk') where exists (select 1 from cron.job where jobname = 'planlagt-tikk');
select cron.schedule('planlagt-tikk', '11,23,41 * * * *', $c$select public.planlagt_tikk()$c$);
