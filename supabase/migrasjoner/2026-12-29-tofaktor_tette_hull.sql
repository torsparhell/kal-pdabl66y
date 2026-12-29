-- Tofaktor, forberedelse (Tor 29.12.2026): alt som slipper inn Tor, skal gå gjennom is_owner(), så kravet om kode eller
-- passkey senere kan slås på ett sted. Ingen endring i dag: is_owner() svarer ja for Tor som før.
-- Andre medlemmer av Gjøry berøres ikke.
create or replace function public.gjory_medlem() returns boolean
language sql stable security definer set search_path to ''
as $function$
  select exists (select 1 from public.gjory_medlemmer m where m.user_id = (select auth.uid()))
     and ((select auth.uid()) <> 'a875882e-05f2-43da-8960-53424d953480'::uuid or public.is_owner())
$function$;
alter policy owner_all on public.loft_tor_videobytte using (owner = auth.uid() and (select public.is_owner())) with check (owner = auth.uid() and (select public.is_owner()));
alter policy owner_all on public.loft_tor_videovurdering using (owner = auth.uid() and (select public.is_owner())) with check (owner = auth.uid() and (select public.is_owner()));
