-- Brev for Windows (Tor 18.12.2026):
-- 1) Samme e-post i flere kontoer: en konto kan ha «skjul dubletter i innboksen» (som hideInbox på iPhone/Mac).
--    Kolonnen følger kontoene til Windows. iPhone sender den ikke ennå, så den røres ikke når iPhone synker.
-- 2) «✦ Hva gjør vi med denne?» (Edge-funksjonen brev-si): hvert klikk, valgene Claude ga, veien Tor klikket
--    og hintene han lagret til i morgen. Morgenkjøringen lærer av det (config brev-laert) og bruker hintene.

alter table public.brev_push_kontoer add column if not exists skjul_innboks boolean;

create or replace function public.brev_push_konto(p_konto jsonb, p_hemmelighet text)
 returns void
 language plpgsql
 security definer
 set search_path to 'public', 'vault'
as $function$
declare v_id uuid := (p_konto->>'konto_id')::uuid; v_sec uuid;
begin
  if not public.is_owner() then raise exception 'ikke tilgang'; end if;
  select hemmelighet_id into v_sec from brev_push_kontoer where konto_id = v_id;
  if p_hemmelighet is not null and p_hemmelighet <> '' then
    if v_sec is null or not exists (select 1 from vault.secrets where id = v_sec) then
      v_sec := vault.create_secret(p_hemmelighet, 'brev-push-' || v_id::text);
    else
      perform vault.update_secret(v_sec, p_hemmelighet);
    end if;
  end if;
  insert into brev_push_kontoer (konto_id, etikett, epost, type, imap_host, imap_port, brukernavn, hemmelighet_id, varsle, lyd, forhandsvisning,
                                 smtp_host, smtp_port, visningsnavn, farge, skjul_innboks)
  values (v_id, coalesce(p_konto->>'etikett',''), p_konto->>'epost', p_konto->>'type', p_konto->>'imap_host',
          coalesce((p_konto->>'imap_port')::int, 993), p_konto->>'brukernavn', v_sec,
          coalesce((p_konto->>'varsle')::boolean, false), coalesce((p_konto->>'lyd')::boolean, true),
          coalesce((p_konto->>'forhandsvisning')::boolean, true),
          p_konto->>'smtp_host', (p_konto->>'smtp_port')::int, p_konto->>'visningsnavn', (p_konto->>'farge')::int,
          (p_konto->>'skjul_innboks')::boolean)
  on conflict (konto_id) do update set etikett = excluded.etikett, epost = excluded.epost, type = excluded.type,
    imap_host = excluded.imap_host, imap_port = excluded.imap_port, brukernavn = excluded.brukernavn,
    hemmelighet_id = excluded.hemmelighet_id, varsle = excluded.varsle, lyd = excluded.lyd,
    forhandsvisning = excluded.forhandsvisning,
    smtp_host = coalesce(excluded.smtp_host, brev_push_kontoer.smtp_host),
    smtp_port = coalesce(excluded.smtp_port, brev_push_kontoer.smtp_port),
    visningsnavn = coalesce(excluded.visningsnavn, brev_push_kontoer.visningsnavn),
    farge = coalesce(excluded.farge, brev_push_kontoer.farge),
    skjul_innboks = coalesce(excluded.skjul_innboks, brev_push_kontoer.skjul_innboks),
    feil = case when p_hemmelighet is not null then null else brev_push_kontoer.feil end,
    oppdatert = now();
end $function$;

drop function if exists public.brev_kontoer_synk();
create function public.brev_kontoer_synk()
 returns table(konto_id uuid, etikett text, epost text, type text, imap_host text, imap_port integer,
               smtp_host text, smtp_port integer, brukernavn text, visningsnavn text, farge integer, passord text,
               skjul_innboks boolean)
 language plpgsql
 security definer
 set search_path to 'public', 'vault'
as $function$
begin
  if not public.is_owner() then raise exception 'ikke tilgang'; end if;
  return query
    select k.konto_id, k.etikett, k.epost, k.type, k.imap_host, k.imap_port, k.smtp_host, k.smtp_port,
           k.brukernavn, k.visningsnavn, k.farge,
           case when k.type = 'gmail' then null else (select d.decrypted_secret from vault.decrypted_secrets d where d.id = k.hemmelighet_id) end,
           coalesce(k.skjul_innboks, false)
    from brev_push_kontoer k
    order by k.etikett;
end $function$;
grant execute on function public.brev_kontoer_synk() to authenticated;

-- Bryteren i Innstillinger → Kontoer på Windows
create or replace function public.brev_konto_skjul(p_konto uuid, p_skjul boolean)
 returns void language plpgsql security definer set search_path to 'public'
as $function$
begin
  if not public.is_owner() then raise exception 'ikke tilgang'; end if;
  update brev_push_kontoer set skjul_innboks = p_skjul, oppdatert = now() where konto_id = p_konto;
end $function$;
grant execute on function public.brev_konto_skjul(uuid, boolean) to authenticated;

-- sparhell.no videresendes til torsparhell-Gmail: samme oppsett som på iPhone/Mac
update public.brev_push_kontoer set skjul_innboks = true where imap_host = 'mail.sparhell.no' and skjul_innboks is null;

create table if not exists public.brev_si (
  id uuid primary key default gen_random_uuid(),
  message_id text,
  emne text,
  fra text,
  tale text,
  modell text,
  sekunder numeric,
  kost_usd numeric,
  svar jsonb,
  valgt jsonb,
  hint jsonb,
  hint_brukt timestamptz,
  laget timestamptz default now()
);
alter table public.brev_si enable row level security;
do $$ begin
  if not exists (select 1 from pg_policies where tablename='brev_si') then
    create policy owner_all on public.brev_si for all using (public.is_owner()) with check (public.is_owner());
  end if; end $$;
create index if not exists brev_si_laget on public.brev_si (laget desc);

insert into public.config (id, tekst, version)
values ('brev-laert', 'Det Claude har lært om hvordan Tor vil ha e-post behandlet i Brev (fylles av morgenkjøringen fra brev_si).', 1)
on conflict (id) do nothing;
