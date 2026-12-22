-- 22.12.2026: bryteren for hvilket repo som bygger Elisabeths apper (se trening/supabase/_felles/repo.ts og omkobling/ i elisabeth-apper).
-- Nekter mens en byggejobb har tilgang, så et ønske aldri bygges to ganger. Ønskene i kø røres ikke: repoet som tar over, bygger dem.
create or replace function public.elisabeth_bytt_repo(p_til text, p_tving boolean default false) returns jsonb
 language plpgsql security definer set search_path to '' as $$
declare fra text; i_gang int; i_ko int; n record;
begin
  if p_til is null or p_til not in ('kal-pdabl66y', 'elisabeth-apper') then return jsonb_build_object('ok', false, 'feil', 'ukjent repo'); end if;
  perform pg_advisory_xact_lock(hashtext('elisabeth_bytt_repo'));
  select coalesce((select verdi from public.vaner_oppsett where nokkel = 'bygg:repo'), 'kal-pdabl66y') into fra;
  select count(*) into i_gang from public.vaner_oppsett
   where nokkel in ('agent_nokkel', 'trening:agent_nokkel') and (verdi::jsonb->>'utloper')::numeric > extract(epoch from now()) * 1000;
  select (select count(*) from public.vaner_meldinger where rolle = 'bruker' and status = 'ny') + (select count(*) from public.trening_meldinger where rolle = 'bruker' and status = 'ny')
       + (select count(*) from public.elisabeth_onsker where status = 'ny') into i_ko;
  if fra = p_til then return jsonb_build_object('ok', true, 'fra', fra, 'til', p_til, 'i_ko', i_ko, 'uendret', true); end if;
  if i_gang > 0 and not coalesce(p_tving, false) then
    return jsonb_build_object('ok', false, 'feil', 'en byggejobb er i gang – prøv igjen når den er ferdig', 'fra', fra, 'i_ko', i_ko);
  end if;
  delete from public.vaner_oppsett where nokkel in ('agent_nokkel', 'trening:agent_nokkel', 'vakt:logg');
  insert into public.vaner_oppsett (nokkel, verdi, oppdatert) values ('bygg:repo', p_til, now())
    on conflict (nokkel) do update set verdi = excluded.verdi, oppdatert = now();
  return jsonb_build_object('ok', true, 'fra', fra, 'til', p_til, 'i_ko', i_ko);
end $$;
revoke all on function public.elisabeth_bytt_repo(text, boolean) from public, anon, authenticated;
grant execute on function public.elisabeth_bytt_repo(text, boolean) to service_role;

-- Navnet på repoet er ikke hemmelig. App-byggene i begge repoer spør før de sender noe til Google Play.
create or replace function public.elisabeth_bygg_repo() returns text language sql stable security definer set search_path to '' as $$
  select coalesce((select verdi from public.vaner_oppsett where nokkel = 'bygg:repo'), 'kal-pdabl66y')
$$;
revoke all on function public.elisabeth_bygg_repo() from public;
grant execute on function public.elisabeth_bygg_repo() to anon, authenticated, service_role;
