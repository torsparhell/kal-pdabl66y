-- Reserven: en tom app som ligger klar (23.12.2026). Krever svar «t» på alt. Bare oppdiktede data.
create function krev(ok boolean, hva text) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FEIL: %', hva; end if; raise notice 'ok  reserve: %', hva; end $$;
create function nekter(sql text, hva text) returns void language plpgsql as $$ begin begin execute sql; exception when others then raise notice 'ok  reserve: %', hva; return; end; raise exception 'FEIL: %', hva; end $$;
create function dagtid() returns boolean language sql as $$ select extract(hour from now() at time zone 'Europe/Oslo') between 7 and 20 $$;
create function som(u text, app text) returns jsonb language plpgsql as $$ declare j jsonb; begin perform set_config('test.uid', u, true); set local role authenticated; j := public.elisabeth_app_status(app); reset role; return j; end $$;
\set u '''11111111-1111-4111-8111-111111111111'''
\set v '''22222222-2222-4222-8222-222222222222'''
\set m1 '''00000000-0000-4000-8000-000000000001'''
\set m2 '''00000000-0000-4000-8000-000000000002'''
insert into auth.users values (:v); update vaner_oppsett set verdi = jsonb_build_array(:u, :v)::text where nokkel = 'onske_brukere';
-- Bryteren er av: en reserve kan lages, men ingenting kan bestilles, og ingen får beskjed
select krev(not (elisabeth_appliste(:u)->>'reserve')::boolean and nokkel = 'e1' and pakke = 'no.sparhell.e1' and klare = 0, 'ingen fra start, neste er e1') from elisabeth_reserve_neste();
select krev(elisabeth_nye_apper_varsle('hemmelig') = 0 and (select count(*) = 0 from push_logg), 'av: ingen beskjed om at den mangler');
select nekter($$select elisabeth_reserve_klar('e2', 'https://play.google.com/apps/internaltest/2', 'Ny app')$$, 'nøkkelen må være den neste');
select nekter($$select elisabeth_reserve_klar('e1', 'https://eksempel.no/1', 'Ny app')$$, 'gal lenke');
select krev(elisabeth_reserve_klar('e1', 'https://play.google.com/apps/internaltest/1', 'Ny app') like 'ok%', 'e1 legges inn'); select krev((elisabeth_appliste(:u)->>'reserve')::boolean, 'og ligger klar');
select krev(jsonb_array_length(elisabeth_appliste(null, true)->'apper') = 0 and (select count(*) = 0 from elisabeth_nye_apper_venter()), 'den er ingens app: byggejobben og lista til Tor ser den ikke');
select nekter($$select elisabeth_ny_app('11111111-1111-4111-8111-111111111111', 'loft', 'A', 'x', 'x', null, null)$$, 'av: databasen tar ikke imot en bestilling');
select krev(som(:u, 'e1') is null, 'en ubrukt reserve sier ingenting til noen');
-- På: bestillingen tar reserven
update vaner_oppsett set verdi = jsonb_set(verdi::jsonb, '{paa}', 'true')::text where nokkel = 'nye_apper';
select krev(elisabeth_nye_apper_varsle('hemmelig') = 0, 'en ligger klar: ingen beskjed');
select krev(elisabeth_ny_app(:u, 'loft', 'Testapp A', 'oppdiktet', 'oppdiktet formål', array[:m1]::uuid[], null) = 'e1', 'hun får e1');
select krev(elisabeth_appliste(:u) @> '{"reserve": false, "apper": [{"nokkel": "e1", "navn": "Testapp A", "klar": true, "lenke": "https://play.google.com/apps/internaltest/1", "levert": null, "apnet": false}]}', 'klar til å lastes ned med en gang');
update elisabeth_onsker set opprettet = now() - interval '2 hours';
select krev((elisabeth_vakt_data('hemmelig')->>'trening')::int = 1, 'og vakta starter byggejobben');
select krev(elisabeth_ny_app(:u, 'loft', 'testapp a', 'x', 'x', array[:m1]::uuid[], null) = 'e1', 'samme melding to ganger'); select krev(count(*) = 1, 'gir én bestilling') from elisabeth_onsker;
select krev(elisabeth_ny_app(:u, 'loft', 'Testapp A', 'mer', 'mer', array[:m2]::uuid[], null) = 'e1', 'mer til samme app før den er levert'); select krev((select count(*) = 2 from elisabeth_onsker) and (select count(*) = 1 from elisabeth_apper), 'blir et ønske til, ikke en ny app');
-- Uten reserve går det som før
select krev(elisabeth_ny_app(:v, 'mat', 'Testapp B', 'x', 'x', null, null) = 'e2', 'ingen reserve: neste er e2'); select krev(elisabeth_appliste(:v)->'apper'->0 @> '{"klar": false, "lenke": null}', 'og den må opprettes først');
select krev(nokkel = 'e3', 'nøkkelen brukes aldri igjen') from elisabeth_reserve_neste();
-- Det den tomme appen viser
select krev(som(:v, 'e1') is null and som('', 'e1') is null, 'en annen, eller uten innlogging, får ikke vite noe');
select krev(apnet is null, 'og det teller ikke som åpnet') from elisabeth_apper where nokkel = 'e1';
select krev(som(:u, 'e1') = '{"navn": "Testapp A", "status": "bestilt"}', 'hun ser navnet og «bestilt»'); select krev((select apnet is not null from elisabeth_apper where nokkel = 'e1') and elisabeth_appliste(:u)->'apper'->0 @> '{"apnet": true}', 'og at hun åpnet den, er notert');
do $$ declare s text; begin foreach s in array array['lages', 'kontroll', 'sendes'] loop update elisabeth_apper set steg = s where nokkel = 'e1'; perform krev(som('11111111-1111-4111-8111-111111111111', 'e1')->>'status' = s, s); end loop; end $$;
select nekter($$update elisabeth_apper set steg = 'tull' where nokkel = 'e1'$$, 'ukjent steg');
-- Tor får beskjed om den neste, uten navn og formål, og om navnet bare når byggejobben ikke fikk byttet det
select krev(string_agg(nokkel || hva, ',') = 'e2opprett', 'navnet på e1 er ikke noe han må gjøre mens den lages') from elisabeth_nye_apper_venter();
select elisabeth_nye_apper_varsle('hemmelig') as n \gset
select krev(not dagtid() or (:n = 1 and (select count(*) = 1 and bool_and(tekst like 'En ny app%') from push_logg)), 'først den som må opprettes'); truncate push_logg;
select elisabeth_nye_apper_varsle('hemmelig') as n \gset
select krev(not dagtid() or (:n = 1 and (select bool_and(tekst like 'Det ligger ingen tom app%' and tekst !~* 'testapp|formål') from push_logg)), 'så at det ikke ligger noen klar');
select krev(elisabeth_nye_apper_varsle('hemmelig') = 0, 'ikke samme beskjed igjen');
select krev(elisabeth_reserve_klar('e3', 'https://play.google.com/apps/internaltest/3', 'Ny app') like 'ok%', 'neste reserve på plass'); select krev(not exists (select 1 from vaner_oppsett where nokkel = 'nye_apper:reserve_varslet'), 'og beskjeden nullstilt');
update elisabeth_apper set levert = '1' where nokkel = 'e1';
select krev(som(:u, 'e1')->>'status' = 'klar', 'levert er klar'); select krev((select count(*) = 1 from elisabeth_nye_apper_venter()), 'navnet meldes ikke mens noe er i kø');
update elisabeth_onsker set status = 'behandlet' where app = 'e1'; select krev((select hva = 'bytt navn' from elisabeth_nye_apper_venter() where nokkel = 'e1'), 'sto navnet igjen etterpå, må det byttes for hånd');
select krev(elisabeth_app_navn_byttet('e1', 'Testapp A') = 'ok', 'byttet av byggejobben'); select krev((select count(*) = 1 from elisabeth_nye_apper_venter()), 'ingenting å gjøre');
select krev(elisabeth_ny_app(:u, 'loft', 'Testapp A', 'x', 'x', null, null) = 'e3', 'samme navn etter at den er levert, er en ny app');
-- Tilgang
select krev(bool_and(not has_function_privilege(r, p.oid, 'execute')), 'stengt for appene og kjøringene') from pg_proc p, unnest(array['anon','authenticated','kjoring']) r
  where p.proname in ('elisabeth_reserve_neste','elisabeth_reserve_klar','elisabeth_neste_nr','elisabeth_navn_star_igjen','elisabeth_ny_app','elisabeth_appliste','elisabeth_nye_apper_varsle','elisabeth_nye_apper_venter');
select krev(not has_function_privilege('anon', 'elisabeth_app_status(text)', 'execute') and not has_function_privilege('kjoring', 'elisabeth_app_status(text)', 'execute') and has_function_privilege('authenticated', 'elisabeth_app_status(text)', 'execute'), 'statusen er bare for innloggede');
select krev(relrowsecurity and not has_table_privilege('anon', oid, 'select') and not has_table_privilege('kjoring', oid, 'select'), 'tabellen er stengt') from pg_class where relname = 'elisabeth_reserver';
