-- Brev (Tor 26.12.2026, «11: ja»): e-post planlagt med «Send senere» vises i Utboks på både iPhone og Mac, og kan stoppes,
-- rettes og sendes nå fra begge. Raden i brev_planlagt er det ene stedet e-posten ligger, og hver handling tar raden i ÉN
-- setning, så verken serveren (brev_planlagt_hent) eller den andre enheten også kan sende den:
--   «Send nå»  → brev_planlagt_send_na: serveren sender i neste minutt (enheten sender aldri selv).
--   «Slett»    → brev_planlagt_stopp, og Angre → brev_planlagt_stopp_angre.
--   «Rediger»  → brev_planlagt_ta: raden blir «tatt» av denne enheten, og e-posten med vedlegg (pakke) kommer tilbake.
-- Raden blir stående som «stoppet» eller «tatt» i 14 dager, så den andre enheten ser hva som skjedde og aldri sender den
-- gamle utgaven. Samme enhet kan spørre om igjen (svaret kom ikke fram) og får det samme svaret.
alter table public.brev_planlagt
  add column if not exists pakke text,          -- e-posten slik Brev kan åpne den igjen (med vedlegg), fra enheten som planla
  add column if not exists tatt_av text,        -- enheten som stoppet eller tok den
  add column if not exists tatt timestamptz,
  add column if not exists status_for text;     -- status før den ble stoppet (Angre setter den tilbake)
alter table public.brev_planlagt drop constraint if exists brev_planlagt_status_check;
alter table public.brev_planlagt add constraint brev_planlagt_status_check
  check (status = any (array['venter','sender','sendt','feil','stoppet','tatt']));

create or replace function public.brev_planlagt_send_na(p_id uuid) returns text
language plpgsql security definer set search_path to 'public', 'pg_temp' as $$
declare s text;
begin
  if not public.is_owner() then raise exception 'ikke tilgang'; end if;
  update brev_planlagt set send_at = now() where id = p_id and status = 'venter';
  if found then return 'ok'; end if;
  select status into s from brev_planlagt where id = p_id;
  return coalesce(s, 'borte');
end $$;

create or replace function public.brev_planlagt_stopp(p_id uuid, p_enhet text) returns text
language plpgsql security definer set search_path to 'public', 'pg_temp' as $$
declare s text;
begin
  if not public.is_owner() then raise exception 'ikke tilgang'; end if;
  if coalesce(p_enhet, '') = '' then raise exception 'mangler enhet'; end if;
  update brev_planlagt set status_for = case when status = 'stoppet' then status_for else status end,
      status = 'stoppet', tatt_av = p_enhet, tatt = now()
    where id = p_id and (status in ('venter', 'feil') or (status = 'stoppet' and tatt_av = p_enhet));
  if found then return 'ok'; end if;
  select status into s from brev_planlagt where id = p_id;
  return coalesce(s, 'borte');
end $$;

create or replace function public.brev_planlagt_stopp_angre(p_id uuid, p_enhet text) returns text
language plpgsql security definer set search_path to 'public', 'pg_temp' as $$
declare s text;
begin
  if not public.is_owner() then raise exception 'ikke tilgang'; end if;
  update brev_planlagt set status = coalesce(status_for, 'venter'), status_for = null, tatt_av = null, tatt = null
    where id = p_id and status = 'stoppet' and tatt_av = p_enhet and raw is not null;
  if found then return 'ok'; end if;
  select status into s from brev_planlagt where id = p_id;
  -- Alt satt tilbake av et tidligere forsøk der svaret forsvant
  if s in ('venter', 'feil') then return 'ok'; end if;
  return coalesce(s, 'borte');
end $$;

create or replace function public.brev_planlagt_ta(p_id uuid, p_enhet text) returns jsonb
language plpgsql security definer set search_path to 'public', 'pg_temp' as $$
declare r public.brev_planlagt;
begin
  if not public.is_owner() then raise exception 'ikke tilgang'; end if;
  if coalesce(p_enhet, '') = '' then raise exception 'mangler enhet'; end if;
  update brev_planlagt set status = 'tatt', tatt_av = p_enhet, tatt = now(), raw = null
    where id = p_id and pakke is not null and (status in ('venter', 'feil') or (status = 'tatt' and tatt_av = p_enhet))
    returning * into r;
  if found then return jsonb_build_object('tatt', true, 'pakke', r.pakke); end if;
  select * into r from brev_planlagt where id = p_id;
  if not found then return jsonb_build_object('tatt', false, 'status', 'borte'); end if;
  return jsonb_build_object('tatt', false,
    'status', case when r.pakke is null and r.status in ('venter', 'feil') then 'uten_pakke' else r.status end);
end $$;

revoke all on function public.brev_planlagt_send_na(uuid), public.brev_planlagt_stopp(uuid, text),
  public.brev_planlagt_stopp_angre(uuid, text), public.brev_planlagt_ta(uuid, text) from public, anon;
grant execute on function public.brev_planlagt_send_na(uuid), public.brev_planlagt_stopp(uuid, text),
  public.brev_planlagt_stopp_angre(uuid, text), public.brev_planlagt_ta(uuid, text) to authenticated, service_role;

-- Sendt: innholdet trengs ikke lenger, heller ikke pakken
create or replace function public.brev_planlagt_ferdig(p_nokkel text, p_id uuid, p_feil text) returns void
language plpgsql security definer set search_path to 'public', 'vault', 'pg_temp' as $$
begin
  if p_nokkel is null or p_nokkel <> (select decrypted_secret from vault.decrypted_secrets where name = 'brev_push_cron') then
    raise exception 'feil nøkkel';
  end if;
  if p_feil is null then
    update brev_planlagt set status = 'sendt', feil = null, raw = null, pakke = null, sendt = now() where id = p_id;
  else
    update brev_planlagt set status = case when forsok >= 5 then 'feil' else 'venter' end,
      feil = p_feil, send_at = case when forsok >= 5 then send_at else now() + interval '2 minutes' end where id = p_id;
  end if;
end $$;

-- Stoppet og tatt: innholdet bort etter ett døgn, raden etter 14 dager (som sendt)
create or replace function public.brev_planlagt_rydd() returns void
language sql security definer set search_path to 'public', 'pg_temp' as $$
  delete from brev_planlagt where status = 'sendt' and sendt < now() - interval '14 days';
  update brev_planlagt set raw = null, pakke = null
    where status in ('stoppet', 'tatt') and tatt < now() - interval '1 day' and (raw is not null or pakke is not null);
  delete from brev_planlagt where status in ('stoppet', 'tatt') and tatt < now() - interval '14 days';
$$;
