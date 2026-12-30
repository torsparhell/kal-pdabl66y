-- SLÅ PÅ TOFAKTOR-KRAVET FOR TOR. IKKE KJØRT. Ligger utenfor migrasjoner/ med vilje.
-- Kjøres først når: 1) alle appene er bygget og installert, 2) Tor har skannet QR-koden og logget inn på nytt overalt,
-- 3) prøven under viser at øktene i bruk er bekreftet. Slås av igjen med slaa-av.sql (ett kall, virker med en gang).
--
-- To lag:
--  a) Foran API-et: Tors bruker uten kode/passkey får 401. Uten dette får gamle apper tomme lister og 204 på endringer som
--     ikke ble lagret, og kaster køen (Møter-notater, gjøremål).
--  b) is_owner(): samme krav for Storage, Realtime og Edge-funksjonene.
begin;

create or replace function public.okt_bekreftet() returns boolean
language sql stable set search_path to ''
as $$
  select coalesce((select auth.jwt()) ->> 'aal', '') = 'aal2'
      or coalesce(jsonb_path_exists((select auth.jwt()), '$.amr[*] ? (@.method == "passkey")'), false)
$$;
comment on function public.okt_bekreftet() is 'Er innloggingen bekreftet med kode (aal2) eller passkey? Tofaktor, 29.12.2026.';
revoke all on function public.okt_bekreftet() from public;
grant execute on function public.okt_bekreftet() to anon, authenticated, service_role;

create or replace function public.is_owner() returns boolean
language sql stable set search_path to ''
as $$
  select coalesce(
    (select auth.uid()) = 'a875882e-05f2-43da-8960-53424d953480'::uuid
    and coalesce(((select auth.jwt())->'app_metadata'->>'vaner')::boolean, false) = false
    and public.okt_bekreftet(),
  false)
$$;

create or replace function public.api_forsjekk() returns void
language plpgsql stable set search_path to ''
as $$
begin
  if auth.uid() = 'a875882e-05f2-43da-8960-53424d953480'::uuid and not public.okt_bekreftet() then
    raise sqlstate 'PT401' using message = 'Logg inn på nytt med kode eller passkey', hint = 'tofaktor';
  end if;
end $$;
revoke all on function public.api_forsjekk() from public;
grant execute on function public.api_forsjekk() to anon, authenticated, service_role;

alter role authenticator set pgrst.db_pre_request = 'public.api_forsjekk';
commit;
notify pgrst, 'reload config';
