-- Lageret av tomme skall (31.12.2026). Krever svar «t» på alt. Bare oppdiktede data.
create function krev(ok boolean, hva text) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FEIL: %', hva; end if; raise notice 'ok  skall: %', hva; end $$;
create function nekter(sql text, hva text) returns void language plpgsql as $$ begin begin execute sql; exception when others then raise notice 'ok  skall: %', hva; return; end; raise exception 'FEIL: %', hva; end $$;
create function l(n int) returns text language sql as $$ select 'https://play.google.com/apps/internaltest/' || n $$;
create function saker() returns text language sql as $$ select string_agg(sak, ',' order by sak) from public.elisabeth_vakt_saker where lost is null $$;
\set u '''11111111-1111-4111-8111-111111111111'''
\set m1 '''00000000-0000-4000-8000-000000000001'''
update vaner_oppsett set verdi = '{"paa":true}' where nokkel = 'nye_apper';
-- e3: en bestilling fra før, med eget skall under arbeid. Den skal aldri røres av noe under.
insert into elisabeth_apper (nokkel, nr, eier, navn) values ('e3', 3, :u, 'Fra før'); insert into elisabeth_onsker (user_id, app, fra_app, tekst) values (:u, 'e3', 'loft', 'x');
insert into elisabeth_reserver (nokkel, nr, navn_i_play, pakke, brukt, brukt_av, holdt_av) values ('e2', 2, 'Handle', 'no.sparhell.app04', now(), 'Handle', 'Handle'), ('e3', 3, 'Ny app', 'no.sparhell.app06', now(), 'bestilling', 'e3');
create table e3_for as select to_jsonb(a) a from elisabeth_apper a where nokkel = 'e3';
-- Et skall er bare ledig når alt er på plass
create table kall (n int); create function backup.nettkall_send(a text, b text, c jsonb, d int) returns bigint language sql as $$ insert into public.kall values (1) returning 1::bigint $$;
select krev(nokkel = 'e4' and pakke = 'no.sparhell.app08', 'neste skall får nøkkelen med en gang') from elisabeth_skall_nytt('no.sparhell.app08');
select krev(nokkel = 'e5' and pakke = 'no.sparhell.e5', 'og to får aldri den samme') from elisabeth_skall_nytt();
select nekter($$select elisabeth_skall_nytt('no.sparhell.app08')$$, 'samme pakke to ganger'); select nekter($$select elisabeth_skall_nytt('no.sparhell.app04')$$, 'pakka Handle bruker, kan ikke tas igjen');
select nekter($$update elisabeth_reserver set klar = now() where nokkel = 'e4'$$, 'tabellen nekter å merke et halvferdig skall som ledig');
select krev(elisabeth_skall_sett('e4', true, false) = 'mangler: den tomme appen i intern testing, testerlista, lenken', 'bare koden er ikke nok');
select nekter($$select elisabeth_skall_testere('e4', 'https://play.google.com/store/apps/x', 'Ny app')$$, 'gal lenke');
select krev(elisabeth_skall_testere('e4', l(4), 'Ny app') = 'mangler: den tomme appen i intern testing', 'testerlista før appen er ute er heller ikke nok');
select nekter($$select elisabeth_skall_testere('e5', l(4), 'Ny app')$$, 'samme lenke på to skall');
select krev((elisabeth_appliste(:u)->>'reserve')::boolean = false and (elisabeth_skall_status()->>'ledige')::int = 0, 'chatten får ikke vite om det ennå');
select krev(elisabeth_skall_sett('e4', true, true) = 'ledig', 'når alt er på plass, er det ledig'); select krev((elisabeth_appliste(:u)->>'reserve')::boolean, 'og da vet chatten det');
-- Bestillingen tar det, og lenken er ikke «sendt» før den er det
select krev(elisabeth_ny_app(:u, 'loft', 'Testapp A', 'x', 'x', array[:m1]::uuid[], null) = 'e4', 'bestillingen tar skallet');
select krev(klar is not null and lenke = l(4) and lenke_venter and lenke_sendt is null, 'med lenke, og den regnes ikke som sendt') from elisabeth_apper where nokkel = 'e4';
select krev(elisabeth_appliste(:u)->'apper' @> '[{"nokkel":"e4","lenke_mangler":true},{"nokkel":"e3","lenke_mangler":false}]', 'vakta ser hvem som mangler lenken, og e3 er ikke en av dem');
-- Tomt lager: bestillingen venter, meldes som sak, og går videre av seg selv
select krev(elisabeth_ny_app(:u, 'loft', 'Testapp B', 'x', 'x', null, null) = 'e6', 'tomt lager: bestillingen er lagret likevel');
insert into elisabeth_husk (user_id, app, linje) values (:u, 'e6', 'oppdiktet valg');
select krev((elisabeth_skall_status()->>'bestillinger_uten_skall')::int = 1 and (elisabeth_skall_status()->>'lag_nye')::int = 6, 'oversikten: én venter, ett er underveis, lag seks til');
select elisabeth_vakt_stopp() as x \gset
select krev(saker() = 'stopp:uten-skall:e6', 'vakta ser bestillingen uten lenke'); select elisabeth_vakt_stopp() as x \gset
select krev(count(*) = 1 and bool_and(melding !~* 'testapp|be claude|\mtor\M' and app = 'elisabeth-apper'), 'og melder den én gang i feilloggen, uten navn') from app_feil;
select krev(jsonb_array_length(elisabeth_vakt_apne()) = 1, 'morgensjekken ser den');
select elisabeth_skall_sett('e5', true, true) as x \gset
select krev(elisabeth_skall_testere('e5', l(5), 'Ny app') = 'ledig', 'neste skall blir ferdig');
select krev(navn = 'Testapp B' and klar is not null and lenke = l(5) and lenke_venter and nr = 5, 'og den som ventet, får det med en gang') from elisabeth_apper where nokkel = 'e5';
select krev((select count(*) = 1 from kall), 'og vakta sender lenken med en gang, ikke ved neste runde');
select krev(not exists (select 1 from elisabeth_apper where nokkel = 'e6') and (select count(*) = 1 from elisabeth_onsker where app = 'e5') and (select app = 'e5' from elisabeth_husk), 'ønsket og huskelista følger med');
select krev(not exists (select 1 from elisabeth_reserver where brukt is null), 'skallet er brukt'); select elisabeth_vakt_stopp() as x \gset
select krev(saker() is null and (select behandlet is not null from app_feil), 'saken lukkes av seg selv');
-- e3 er urørt av alt dette, og bygges ikke
select krev((select a from e3_for) = (select to_jsonb(a) from elisabeth_apper a where nokkel = 'e3'), 'e3 er nøyaktig som før'); update elisabeth_onsker set opprettet = now() - interval '2 hours';
select krev((elisabeth_vakt_data('hemmelig')->>'trening')::int = 2, 'vakta starter bygg for de to med skall, ikke for e3');
-- Det vakta skal oppdage
update elisabeth_apper set klar = now() - interval '7 hours', bestilt = now() - interval '7 hours' where nokkel in ('e4', 'e5'); update elisabeth_onsker set status = 'behandlet' where app = 'e5'; update elisabeth_apper set lenke_sendt = now() where nokkel = 'e5';
select nokkel from elisabeth_skall_nytt() \gset
update elisabeth_reserver set opprettet = now() - interval '2 days' where nokkel = :'nokkel';
insert into vaner_oppsett values ('vakt:logg', '{}', now() - interval '1 hour') on conflict (nokkel) do update set oppdatert = excluded.oppdatert; update vaner_oppsett set oppdatert = now() - interval '3 days' where nokkel = 'skall:lavt_siden';
select elisabeth_vakt_stopp() as x \gset
select krev(saker() = 'stopp:ikke-levert:e4,stopp:ikke-levert:e5,stopp:lager,stopp:lenke:e4,stopp:skall:' || :'nokkel' || ',stopp:uten-onske:e5,stopp:vakta', 'ikke levert, lenke som ikke kom fram, tapt ønske, halvferdig skall, tomt lager og vakta selv');
update app_feil set behandlet = now() - interval '2 days' where sted = 'vakt:stopp:vakta'; select elisabeth_vakt_stopp() as x \gset
select krev(count(*) = 2, 'står den et døgn etter at noen så på den, meldes den igjen') from app_feil where sted = 'vakt:stopp:vakta';
update elisabeth_apper set bestilt = now() - interval '25 hours' where nokkel = 'e3'; select elisabeth_vakt_stopp() as x \gset
select krev(saker() ~ 'stopp:eget-skall:e3', 'eget skall som aldri blir meldt klart'); update elisabeth_apper set levert = '1' where nokkel = 'e5'; select elisabeth_vakt_stopp() as x \gset
select krev(saker() ~ 'stopp:navn:e5' and saker() !~ 'ikke-levert:e5', 'navnet som ikke ble byttet, og levert er levert');
-- Innholdet sendt fra en chat: ett kall. Ingenting regnes som levert av kallet selv
truncate kall; select nekter($$select elisabeth_innhold_klart('e99')$$, 'ukjent app'); select nekter($$select elisabeth_innhold_klart('e3')$$, 'en app uten lenke');
select krev(elisabeth_innhold_klart('e4') like 'notert%', 'ett kall melder innholdet'); select krev((select innhold_sendt is not null and levert is null from elisabeth_apper where nokkel = 'e4') and (select count(*) = 1 from kall), 'innholdet er meldt, men ikke levert, og vakta kalles med en gang');
select krev(elisabeth_innhold_klart('e5') like 'levert fra før%', 'er den levert, skjer ingenting'); update elisabeth_apper set innhold_sendt = now() - interval '3 hours' where nokkel = 'e4'; select elisabeth_vakt_stopp() as x \gset
select krev(saker() ~ 'stopp:innhold:e4', 'bekrefter ikke Google utgaven, blir det en sak');
-- Hele cron-runden: svikter databasedelen, kalles Edge-funksjonen likevel
truncate kall;
select elisabeth_vakt_kjor(); alter table elisabeth_husk rename to borte; delete from elisabeth_apper; insert into elisabeth_apper (nokkel, nr, eier, navn) values ('e20', 20, :u, 'Testapp C');
insert into elisabeth_reserver (nokkel, nr, navn_i_play, pakke, lenke, klar, kode_paa_main, i_testing, testere) values ('e21', 21, 'Ny app', 'no.sparhell.app21', l(21), now(), now(), now(), now());
select elisabeth_vakt_kjor(); select krev((select count(*) = 2 from kall) and saker() ~ 'databasen', 'svikter én del, går resten, og det meldes'); alter table borte rename to elisabeth_husk; select elisabeth_vakt_kjor();
select krev(saker() !~ 'databasen' and (select nokkel = 'e21' from elisabeth_apper), 'og neste runde ordner det');
-- Ingen varsler til Tor, noe sted
select krev((select count(*) = 0 from push_logg), 'ingen varsler til Tor'); select krev(not exists (select 1 from pg_proc where proname ~ '^elisabeth_' and pronamespace = 'public'::regnamespace and prosrc ~* 'planlagt_push|be claude'), 'ingen av funksjonene kan sende dem');
-- Oppryddingen etter helhetstesten: skallet er tilbake, men ikke ledig før det er tømt, og bare prøveappens linjer i notatet er borte
create schema if not exists net; create table if not exists net._http_response (id bigint, content text);
insert into auth.users (id, email) values ('22222222-2222-4222-8222-222222222222', 'elisabeth-prove' || chr(64) || 'oppdiktet.invalid');
insert into elisabeth_reserver (nokkel, nr, navn_i_play, pakke, lenke, klar, kode_paa_main, i_testing, testere, brukt, brukt_av) values ('e30', 30, 'Ny app', 'no.sparhell.app30', l(30), now(), now(), now(), now(), now(), 'bestilling');
insert into elisabeth_apper (nokkel, nr, eier, navn) values ('e30', 30, '22222222-2222-4222-8222-222222222222', 'Testapp D');
insert into ctx (id, tekst) values ('p-elisabeth-trening', E'Fast\n31.12.2026 e3: ekte\n31.12.2026 e30: prøve\nBYGGFEIL e30: prøve\nSiste'), ('annet', 'e30') on conflict (id) do update set tekst = excluded.tekst;
select krev(elisabeth_prove_rydd() = '{"ryddet": true, "skall_som_ma_tommes": ["e30"]}', 'rydd: skallet går tilbake');
select krev(klar is null and brukt is null and testere is not null and lenke is not null, 'rydd: men er ikke ledig før det er tømt') from elisabeth_reserver where nokkel = 'e30';
select krev((select tekst from ctx where id = 'p-elisabeth-trening') = E'Fast\n31.12.2026 e3: ekte\nSiste' and (select tekst = 'e30' from ctx where id = 'annet'), 'rydd: bare prøveappens linjer er borte fra notatet');
select krev(elisabeth_prove_id() is null and exists (select 1 from elisabeth_apper where nokkel = 'e21'), 'rydd: kontoen er borte, og de andre appene er urørt');
-- Tilgang
select krev(bool_and(not has_function_privilege(r, p.oid, 'execute')), 'stengt for appene og kjøringene') from pg_proc p, unnest(array['anon','authenticated','kjoring']) r
  where p.pronamespace = 'public'::regnamespace and (p.proname ~ '^elisabeth_(skall|prove)_' or p.proname in ('elisabeth_vakt_sak','elisabeth_vakt_stopp','elisabeth_vakt_kjor','elisabeth_ny_app','elisabeth_appliste','elisabeth_innhold_klart'));
select krev(relrowsecurity and not has_table_privilege('anon', oid, 'select') and not has_table_privilege('kjoring', oid, 'select'), 'sakene er stengt') from pg_class where relname = 'elisabeth_vakt_saker';
