-- SLÅ AV TOFAKTOR-KRAVET (nødbryter hvis Tor er stengt ute av appene). Virker med en gang, ingen appbygg.
begin;
alter role authenticator reset pgrst.db_pre_request;
create or replace function public.is_owner() returns boolean
language sql stable set search_path to ''
as $$
  select coalesce(
    (select auth.uid()) = 'a875882e-05f2-43da-8960-53424d953480'::uuid
    and coalesce(((select auth.jwt())->'app_metadata'->>'vaner')::boolean, false) = false,
  false)
$$;
commit;
notify pgrst, 'reload config';
