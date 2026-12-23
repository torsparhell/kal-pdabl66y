-- Krever svar «t» på alt. Bare oppdiktede data.
create function krev(ok boolean, hva text) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FEIL: %', hva; end if; raise notice 'ok  %', hva; end $$;
\set u '''11111111-1111-4111-8111-111111111111'''
\set m1 '''00000000-0000-4000-8000-000000000001'''
\set m2 '''00000000-0000-4000-8000-000000000002'''
-- Sperren
select krev(bool_and(elisabeth_bygg_start('k' || n, case when n % 2 = 0 then 'vaner' else 'trening' end)), 'tolv bygg, begge kjedene til sammen') from generate_series(1, 12) n;
select krev(elisabeth_bygg_fullt(), 'fullt etter tolv');
select krev(not elisabeth_bygg_start('k13', 'vaner') and elisabeth_bygg_start('k3', 'trening'), 'nr. 13 venter, men en telt kjøring får levere');
select krev(count(*) = 12, 'den som venter, telles ikke') from elisabeth_bygg;
update vaner_oppsett set verdi = '{"maks":13}' where nokkel = 'bygg:grense'; select krev(not elisabeth_bygg_fullt(), 'tallet styres i databasen');
update vaner_oppsett set verdi = 'tull' where nokkel = 'bygg:grense'; select krev(elisabeth_bygg_fullt(), 'feilskrevet tall: tolv gjelder');
update vaner_oppsett set verdi = '{"maks":12,"morgen":5}' where nokkel = 'bygg:grense';
-- Døgnet begynner kl. 05 norsk tid: sett alle byggene til rett før og rett etter siste grense
create function grense() returns timestamptz language sql stable as $$ select (date_trunc('day', (now() at time zone 'Europe/Oslo') - interval '5 hours') + interval '5 hours') at time zone 'Europe/Oslo' $$;
update elisabeth_bygg set startet = grense() - interval '1 second'; select krev(not elisabeth_bygg_fullt(), 'neste morgen er det plass igjen');
update elisabeth_bygg set startet = grense(); select krev(elisabeth_bygg_fullt(), 'fra kl. 05 telles det i dag');
-- Nye apper
select krev(elisabeth_ny_app(:u, 'loft', '  Testapp «A»  ', 'oppdiktet ønske', 'oppdiktet formål', array[:m1]::uuid[], 'lovet') = 'e1', 'første app heter e1');
select krev(app_navn = 'Testapp A' and oppgave like 'Helt ny app. Den skal hete «Testapp A». oppdiktet%' and status = 'ny' and fra_app = 'loft', 'bestillingen') from elisabeth_onsker;
select krev(elisabeth_ny_app(:u, 'loft', 'testapp a', 'x', 'x', array[:m1]::uuid[], null) = 'e1' and (select count(*) = 1 from elisabeth_onsker), 'samme melding to ganger gir én bestilling');
select krev(elisabeth_ny_app(:u, 'vaner', 'Testapp A', 'mer', 'mer', array[:m2]::uuid[], null) = 'e1', 'mer til samme app');
select krev(count(*) = 2 and count(app_navn) = 1, 'tillegget er et vanlig ønske') from elisabeth_onsker;
select krev(elisabeth_ny_app(:u, 'mat', 'Testapp B', 'x', 'x', array[:m2]::uuid[], null) = 'e2', 'neste app heter e2');
do $$ begin perform elisabeth_ny_app(gen_random_uuid(), 'mat', 'x', 'x', 'x', null, null); raise exception 'FEIL: fremmed konto fikk bestille'; exception when others then if sqlerrm like 'FEIL%' then raise; end if; end $$;
select krev(elisabeth_appliste()->0->>'navn' = 'Testapp A' and elisabeth_appliste()->0->>'fra_app' = 'loft' and not (elisabeth_appliste()->0->>'klar')::boolean, 'applista');
update elisabeth_onsker set opprettet = now() - interval '2 hours';
select krev((elisabeth_vakt_data('hemmelig')->>'trening')::int = 0 and (elisabeth_fast_status()->>'onsker')::int = 0 and elisabeth_fast_status()->>'eldste' is null, 'vakta og morgensjekken ser ikke en app som ikke er opprettet');
-- Det Tor ser: verken navn, ord eller formål
select krev(string_agg(v::text, '') !~* 'testapp|oppdiktet|formål', 'lista til chatten er nøytral') from elisabeth_nye_apper_venter() v;
select krev(string_agg(a::text, '') !~* 'testapp|oppdiktet|formål', 'tabellen er nøytral') from elisabeth_apper a;
select elisabeth_nye_apper_varsle('hemmelig') as varslet \gset
select krev(case when extract(hour from now() at time zone 'Europe/Oslo') between 7 and 20 then :varslet = 2 and (select count(*) = 1 and bool_and(tekst || tittel !~* 'testapp|oppdiktet|formål') from push_logg) else :varslet = 0 end, 'ett nøytralt varsel, bare på dagtid');
select krev(elisabeth_nye_apper_varsle('hemmelig') = 0, 'ikke samme varsel igjen');
do $$ begin perform elisabeth_nye_apper_varsle('feil'); raise exception 'FEIL: varslet uten nøkkel'; exception when others then if sqlerrm like 'FEIL%' then raise; end if; end $$;
-- Klar
do $$ begin perform elisabeth_ny_app_klar('e1', 'https://eksempel.no'); raise exception 'FEIL: gal lenke'; exception when others then if sqlerrm like 'FEIL%' then raise; end if; end $$;
select elisabeth_ny_app_klar('e1', 'https://play.google.com/apps/internaltest/1');
select krev((elisabeth_vakt_data('hemmelig')->>'trening')::int = 2 and (elisabeth_fast_status()->>'onsker')::int = 2, 'nå ser vakta ønskene for e1, men ikke e2');
insert into trening_meldinger (user_id, rolle, status, app) values (:u, 'bruker', 'ny', 'e1'); insert into trening_data values (:u, 'e1', '{}');
do $$ begin insert into trening_data values (null, 'e1x', '{}'); raise exception 'FEIL: ugyldig app'; exception when check_violation then null; end $$;
select elisabeth_husk_endre(:u, 'e1', '{"legg_til":[{"tekst":"Vil ha store knapper"}]}'); select krev(count(*) = 1, 'huskelista virker i den nye appen') from elisabeth_husk where app = 'e1';
select krev((elisabeth_husk_endre(:u, 'loft', '{"legg_til":[{"tekst":"Liker blått","apper":["loft","mat"]}]}')->>'lagt')::int = 2, 'huskelista i de faste appene som før');
-- Tilgang
set role anon; insert into krasjrapporter values ('e1'), ('mat'); insert into app_feil values ('e12'), ('vaner');
do $$ begin insert into app_feil values ('tull'); raise exception 'FEIL: ukjent app i feilloggen'; exception when insufficient_privilege then null; end $$;
reset role;
select krev(bool_and(not has_function_privilege(r, p.oid, 'execute')), 'stengt for appene og kjøringene') from pg_proc p, unnest(array['anon','authenticated','kjoring']) r
  where p.proname in ('elisabeth_ny_app','elisabeth_appliste','elisabeth_nye_apper_varsle','elisabeth_nye_apper_venter','elisabeth_ny_app_klar','elisabeth_bygg_start','elisabeth_bygg_fullt');
select krev(bool_and(relrowsecurity), 'radtilgang på') from pg_class where relname in ('elisabeth_apper', 'elisabeth_bygg');
