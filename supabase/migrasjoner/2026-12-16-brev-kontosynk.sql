-- Brev kontosynk (Tor 16.12.2026): Brev for Windows henter kontolista fra serveren.
-- Kontoene og innloggingene ligger allerede her for Ekte push (brev_push_kontoer + Vault).
-- Nytt: SMTP, visningsnavn og farge, så Windows kan sende, og to funksjoner for å hente.

alter table public.brev_push_kontoer
  add column if not exists smtp_host text,
  add column if not exists smtp_port integer,
  add column if not exists visningsnavn text,
  add column if not exists farge integer;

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
                                 smtp_host, smtp_port, visningsnavn, farge)
  values (v_id, coalesce(p_konto->>'etikett',''), p_konto->>'epost', p_konto->>'type', p_konto->>'imap_host',
          coalesce((p_konto->>'imap_port')::int, 993), p_konto->>'brukernavn', v_sec,
          coalesce((p_konto->>'varsle')::boolean, false), coalesce((p_konto->>'lyd')::boolean, true),
          coalesce((p_konto->>'forhandsvisning')::boolean, true),
          p_konto->>'smtp_host', (p_konto->>'smtp_port')::int, p_konto->>'visningsnavn', (p_konto->>'farge')::int)
  on conflict (konto_id) do update set etikett = excluded.etikett, epost = excluded.epost, type = excluded.type,
    imap_host = excluded.imap_host, imap_port = excluded.imap_port, brukernavn = excluded.brukernavn,
    hemmelighet_id = excluded.hemmelighet_id, varsle = excluded.varsle, lyd = excluded.lyd,
    forhandsvisning = excluded.forhandsvisning,
    -- eldre iPhone-utgaver sender ikke de nye feltene: behold det som står
    smtp_host = coalesce(excluded.smtp_host, brev_push_kontoer.smtp_host),
    smtp_port = coalesce(excluded.smtp_port, brev_push_kontoer.smtp_port),
    visningsnavn = coalesce(excluded.visningsnavn, brev_push_kontoer.visningsnavn),
    farge = coalesce(excluded.farge, brev_push_kontoer.farge),
    feil = case when p_hemmelighet is not null then null else brev_push_kontoer.feil end,
    oppdatert = now();
end $function$;

-- Kontolista til Windows (bare eieren). IMAP-passordet følger med; Google-nøkkelen ALDRI –
-- Gmail får korte tilgangsnøkler fra Edge-funksjonen brev-google-tilgang.
create or replace function public.brev_kontoer_synk()
 returns table(konto_id uuid, etikett text, epost text, type text, imap_host text, imap_port integer,
               smtp_host text, smtp_port integer, brukernavn text, visningsnavn text, farge integer, passord text)
 language plpgsql
 security definer
 set search_path to 'public', 'vault'
as $function$
begin
  if not public.is_owner() then raise exception 'ikke tilgang'; end if;
  return query
    select k.konto_id, k.etikett, k.epost, k.type, k.imap_host, k.imap_port, k.smtp_host, k.smtp_port,
           k.brukernavn, k.visningsnavn, k.farge,
           case when k.type = 'gmail' then null else (select d.decrypted_secret from vault.decrypted_secrets d where d.id = k.hemmelighet_id) end
    from brev_push_kontoer k
    order by k.etikett;
end $function$;

-- Google-nøkkelen til en Gmail-konto – bare for Edge-funksjonen (service_role), aldri for appene.
create or replace function public.brev_google_hemmelighet(p_konto uuid)
 returns text
 language plpgsql
 security definer
 set search_path to 'public', 'vault'
as $function$
begin
  if coalesce((select auth.role()), '') <> 'service_role' then raise exception 'ikke tilgang'; end if;
  return (select d.decrypted_secret from brev_push_kontoer k join vault.decrypted_secrets d on d.id = k.hemmelighet_id
          where k.konto_id = p_konto and k.type = 'gmail');
end $function$;
