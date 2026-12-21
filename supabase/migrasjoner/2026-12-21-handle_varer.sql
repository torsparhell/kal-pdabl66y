-- Handle (delt dagligvareliste, Tor 21.12.2026: «Bygg handlelista med 3A»). Migreringen heter handle_varer.
-- Angre: drop function public.handle_varer(integer); drop policy handle_delt on public.hjem_liste;
--
-- 1) Varene som er kjøpt før, til «Pleier å kjøpe» og forslag mens man skriver.
--    IKKE security definer: funksjonen kjører med rettighetene til den som kaller, så radtilgangen (RLS) på hjem_liste
--    bestemmer hva som telles. Ikke-innloggede (anon) kan ikke kjøre den.
create or replace function public.handle_varer(antall integer default 200)
returns table (tekst text, ganger integer, sist timestamptz, paa_lista boolean)
language sql stable security invoker set search_path to 'public'
as $f$
  select (array_agg(btrim(l.tekst) order by l.created_at desc))[1] as tekst,   -- skrivemåten som ble brukt sist
         count(*)::integer as ganger,
         max(l.created_at) as sist,
         bool_or(not l.done) as paa_lista
    from hjem_liste l
   where l.liste = 'handle' and btrim(l.tekst) <> ''
   group by lower(btrim(l.tekst))
   order by count(*) desc, max(l.created_at) desc
   limit greatest(1, least(coalesce(antall, 200), 500));
$f$;
revoke all on function public.handle_varer(integer) from public, anon;
grant execute on function public.handle_varer(integer) to authenticated;

-- 2) Elisabeths tilgang – FORBEREDT, IKKE SLÅTT PÅ. Policyen slipper bare til kontoer som har merket
--    app_metadata.handle = true, og bare til rader med liste = 'handle' (aldri huskelista, beskjeder, bil eller dør –
--    de har fortsatt bare owner_all). Ingen konto har merket i dag, så ingenting er åpnet.
--    app_metadata kan ikke settes av brukeren selv, bare med tjenestenøkkelen / SQL.
--    Slå på (når Tor har sagt hvilken konto):
--      update auth.users set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb) || '{"handle": true}'::jsonb
--       where email = '<kontoen hennes>';
--    Slå av: samme med '{"handle": false}', eller drop policy handle_delt on public.hjem_liste;
create policy handle_delt on public.hjem_liste
  for all to authenticated
  using (liste = 'handle' and coalesce(((select auth.jwt()) -> 'app_metadata' ->> 'handle')::boolean, false))
  with check (liste = 'handle' and coalesce(((select auth.jwt()) -> 'app_metadata' ->> 'handle')::boolean, false));
