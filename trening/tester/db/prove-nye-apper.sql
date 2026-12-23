-- Nye apper. Krever svar «t» på alt. Bare oppdiktede data.
create function krev(ok boolean, hva text) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FEIL: %', hva; end if; raise notice 'ok  %', hva; end $$;
create function nekter(sql text, hva text) returns void language plpgsql as $$ begin begin execute sql; exception when others then raise notice 'ok  %', hva; return; end; raise exception 'FEIL: %', hva; end $$;
\set u '''11111111-1111-4111-8111-111111111111'''
\set v '''22222222-2222-4222-8222-222222222222'''
\set m1 '''00000000-0000-4000-8000-000000000001'''
\set m2 '''00000000-0000-4000-8000-000000000002'''
\set m3 '''00000000-0000-4000-8000-000000000003'''
insert into auth.users values (:v); update vaner_oppsett set verdi = jsonb_build_array(:u, :v)::text where nokkel = 'onske_brukere';
-- Bryteren
select krev(elisabeth_appliste(:u) = '{"paa": false, "apper": [], "lenke_fra": {}}', 'av fra start');
select nekter($$select elisabeth_ny_app('11111111-1111-4111-8111-111111111111', 'loft', 'A', 'x', 'x', null, null)$$, 'av: databasen tar ikke imot en bestilling');
update vaner_oppsett set verdi = 'tull' where nokkel = 'nye_apper'; select krev(not (elisabeth_appliste(:u)->>'paa')::boolean, 'feilskrevet bryter er av');
update vaner_oppsett set verdi = '{"paa":false,"lenke_fra":{}}' where nokkel = 'nye_apper';
update vaner_oppsett set verdi = jsonb_set(verdi::jsonb, '{lenke_fra,loft}', '"0.31"')::text where nokkel = 'nye_apper';
update vaner_oppsett set verdi = jsonb_set(verdi::jsonb, '{paa}', 'true')::text where nokkel = 'nye_apper';
select krev(elisabeth_appliste(:u) @> '{"paa": true, "lenke_fra": {"loft": "0.31"}}', 'på, med setningene fra README');
-- Bestilling
select krev(elisabeth_ny_app(:u, 'loft', '  Testapp «A»  ', 'oppdiktet ønske', 'oppdiktet formål', array[:m1]::uuid[], 'lovet') = 'e1', 'første app heter e1');
select krev(oppgave like 'Helt ny app. Den skal hete «Testapp A». oppdiktet%' and status = 'ny' and fra_app = 'loft', 'bestillingen') from elisabeth_onsker;
select krev(elisabeth_ny_app(:u, 'loft', 'testapp a', 'x', 'x', array[:m1]::uuid[], null) = 'e1' and (select count(*) = 1 from elisabeth_onsker), 'samme melding to ganger gir én bestilling');
select krev(elisabeth_ny_app(:u, 'vaner', 'Testapp A', 'mer', 'mer', array[:m2]::uuid[], null) = 'e1', 'mer til samme app');
select krev(count(*) = 2 and count(*) filter (where oppgave like 'Helt ny app%') = 1, 'tillegget er et vanlig ønske') from elisabeth_onsker;
select krev(elisabeth_ny_app(:v, 'mat', 'Testapp A', 'x', 'x', array[:m3]::uuid[], null) = 'e2', 'samme navn hos en annen er en annen app');
select nekter($$select elisabeth_ny_app(gen_random_uuid(), 'mat', 'x', 'x', 'x', null, null)$$, 'fremmed konto får ikke bestille');
select nekter($$select elisabeth_ny_app('11111111-1111-4111-8111-111111111111', 'mat', ' «» ', 'x', 'x', null, null)$$, 'uten navn blir ingenting bestilt');
-- Lista viser bare egne apper
select krev(jsonb_array_length(elisabeth_appliste(:u)->'apper') = 1 and elisabeth_appliste(:u)->'apper'->0 @> '{"nokkel": "e1", "navn": "Testapp A", "fra_app": "loft", "klar": false}', 'hun ser sin egen app');
select krev(elisabeth_appliste(:v)->'apper'->0->>'nokkel' = 'e2' and jsonb_array_length(elisabeth_appliste(:v)->'apper') = 1, 'en annen ser bare sin');
select krev(jsonb_array_length(elisabeth_appliste(null)->'apper') = 0 and jsonb_array_length(elisabeth_appliste(null, true)->'apper') = 2, 'uten bruker: ingenting, bortsett fra til byggejobben');
select nekter($$select elisabeth_husk_endre('11111111-1111-4111-8111-111111111111', 'e2', '{"legg_til":[{"tekst":"Vil ha store knapper"}]}')$$, 'huskelista til en annens app er stengt');
-- Nytt navn
select krev(elisabeth_app_navn(:u, 'e1', 'loft', 'Testapp C', 'oppdiktet', array[:m3]::uuid[], null) = 'endret', 'hun bytter navn');
select krev(elisabeth_app_navn(:u, 'e1', 'loft', 'Testapp C', 'oppdiktet', array[:m3]::uuid[], null) = 'uendret' and count(*) = 1, 'én gang') from elisabeth_onsker where oppgave like 'Appen skal hete «Testapp C»%';
select nekter($$select elisabeth_app_navn('22222222-2222-4222-8222-222222222222', 'e1', 'loft', 'x', 'x', null, null)$$, 'en annen kan ikke bytte navnet');
update elisabeth_onsker set opprettet = now() - interval '2 hours';
select krev((elisabeth_vakt_data('hemmelig')->>'trening')::int = 0 and (elisabeth_fast_status()->>'onsker')::int = 0 and elisabeth_fast_status()->>'eldste' is null, 'vakta og morgensjekken ser ikke en app som ikke er opprettet');
update vaner_oppsett set verdi = '{"maks":0,"morgen":5}' where nokkel = 'bygg:grense';
select krev(not elisabeth_bygg_si_fra('trening'), 'bremsen er på: ingen beskjed om i morgen for en app som ikke er opprettet');
update vaner_oppsett set verdi = '{"maks":30,"morgen":5}' where nokkel = 'bygg:grense';
-- Det Tor får
select krev(string_agg(nokkel || navn || hva, ',' order by nokkel) = 'e1Testapp Copprett,e2Testapp Aopprett', 'navnet står i lista til Google Play') from elisabeth_nye_apper_venter();
select krev(string_agg(v::text, '') !~* 'oppdiktet|formål', 'men aldri ønsket eller formålet') from elisabeth_nye_apper_venter() v;
select krev(string_agg(a::text, '') !~* 'oppdiktet|formål', 'heller ikke i tabellen') from elisabeth_apper a;
create function dagtid() returns boolean language sql as $$ select extract(hour from now() at time zone 'Europe/Oslo') between 7 and 20 $$;
select elisabeth_nye_apper_varsle('hemmelig') as varslet \gset
select krev(case when dagtid() then :varslet = 2 and (select count(*) = 1 and bool_and(tekst || tittel !~* 'testapp|oppdiktet|formål' and tekst like 'En ny app%') from push_logg) else :varslet = 0 end, 'ett nøytralt varsel uten navnet, bare på dagtid');
select krev(elisabeth_nye_apper_varsle('hemmelig') = 0, 'ikke samme varsel igjen'); select nekter($$select elisabeth_nye_apper_varsle('feil')$$, 'varsler ikke uten nøkkel');
-- Klar
select nekter($$select elisabeth_ny_app_klar('e1', 'https://eksempel.no', 'x')$$, 'gal lenke');
select elisabeth_ny_app_klar('e1', 'https://play.google.com/apps/internaltest/1', 'Testapp C');
select krev((elisabeth_vakt_data('hemmelig')->>'trening')::int = 3 and (elisabeth_fast_status()->>'onsker')::int = 3, 'nå ser vakta ønskene for e1, men ikke e2');
update vaner_oppsett set verdi = '{"maks":0,"morgen":5}' where nokkel = 'bygg:grense';
select krev(elisabeth_bygg_si_fra('trening'), 'når appen er opprettet, sier bremsen fra'); select krev((select count(*) from trening_meldinger where rolle = 'claude') + (select count(*) from vaner_meldinger where rolle = 'claude') = 1, 'med én setning');
update vaner_oppsett set verdi = '{"maks":30,"morgen":5}' where nokkel = 'bygg:grense'; delete from trening_meldinger; delete from vaner_meldinger; delete from vaner_oppsett where nokkel = 'bygg:sagt';
select krev(string_agg(nokkel, '') = 'e2', 'e1 er ferdig i Google Play') from elisabeth_nye_apper_venter();
select elisabeth_app_navn(:u, 'e1', 'e1', 'Testapp D', 'oppdiktet', null, null); truncate push_logg;
select krev(hva = 'bytt navn' and navn = 'Testapp D', 'navnet skal byttes i Google Play') from elisabeth_nye_apper_venter() where nokkel = 'e1';
select elisabeth_nye_apper_varsle('hemmelig') as varslet \gset
select krev(not dagtid() or (:varslet = 1 and (select tekst like 'Navnet på en av%' and tekst !~* 'testapp' from push_logg)), 'og Tor får beskjed uten navnet');
select krev(elisabeth_app_navn_byttet('e1', 'Testapp D') = 'ok', 'byttet'); select krev(count(*) = 1, 'og ferdig') from elisabeth_nye_apper_venter();
insert into trening_meldinger (user_id, rolle, status, app) values (:u, 'bruker', 'ny', 'e1'); insert into trening_data values (:u, 'e1', '{}');
select nekter($$insert into trening_data values (null, 'e1x', '{}')$$, 'ugyldig app');
select elisabeth_husk_endre(:u, 'e1', '{"legg_til":[{"tekst":"Vil ha store knapper"}]}'); select krev(count(*) = 1, 'huskelista virker i den nye appen') from elisabeth_husk where app = 'e1';
select krev((elisabeth_husk_endre(:u, 'loft', '{"legg_til":[{"tekst":"Liker blått","apper":["loft","mat"]}]}')->>'lagt')::int = 2, 'huskelista i de faste appene som før');
-- Tilgang
set role anon; insert into krasjrapporter values ('e1'), ('mat'); insert into app_feil values ('e12'), ('vaner');
do $$ begin insert into app_feil values ('tull'); raise exception 'FEIL: ukjent app i feilloggen'; exception when insufficient_privilege then null; end $$;
reset role;
select krev(count(*) = 9 * 3 and bool_and(not has_function_privilege(r, p.oid, 'execute')), 'stengt for appene og kjøringene') from pg_proc p, unnest(array['anon','authenticated','kjoring']) r
  where p.proname in ('elisabeth_ny_app','elisabeth_app_navn','elisabeth_appliste','elisabeth_nye_apper_varsle','elisabeth_nye_apper_venter','elisabeth_ny_app_klar','elisabeth_app_navn_byttet','elisabeth_nye_apper_bryter','elisabeth_rent_navn');
select krev(relrowsecurity, 'radtilgang på') from pg_class where relname = 'elisabeth_apper';
