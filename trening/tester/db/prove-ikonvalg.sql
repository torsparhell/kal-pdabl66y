-- Ikonvalget. Krever svar «t» på alt. Bare oppdiktede data. Kjøres etter migrasjonen, i en tom base.
create or replace function krev(ok boolean, hva text) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FEIL: %', hva; end if; raise notice 'ok  %', hva; end $$;
create or replace function nekter(sql text, hva text) returns void language plpgsql as $$ begin begin execute sql; exception when others then raise notice 'ok  %', hva; return; end; raise exception 'FEIL: %', hva; end $$;
\set u '''11111111-1111-4111-8111-111111111111'''
\set v '''22222222-2222-4222-8222-222222222222'''
\set m1 '''00000000-0000-4000-8000-000000000001'''
insert into auth.users values (:v); update vaner_oppsett set verdi = jsonb_build_array(:u, :v)::text where nokkel = 'onske_brukere';
select krev(elisabeth_appliste(:u) @> '{"paa": false, "lenke_fra": {}, "ikon_fra": {}}', 'ikon: bryteren er fortsatt av');
update vaner_oppsett set verdi = jsonb_set(verdi::jsonb, '{ikon_fra,loft}', '"0.32"')::text where nokkel = 'nye_apper';
update vaner_oppsett set verdi = jsonb_set(verdi::jsonb, '{paa}', 'true')::text where nokkel = 'nye_apper';
select krev(elisabeth_appliste(:u) @> '{"paa": true, "ikon_fra": {"loft": "0.32"}}', 'ikon: på, med setningene fra README');
insert into elisabeth_ikoner (user_id, fra_app, melding, nr, for_app, navn, bakgrunn, lag, mono, svg)
  select b, 'loft', :m1, n, 'oppdiktet', 'Testfigur', '#101020', '[{"d":"M1,1L2,2L3,1Z","farge":"#FFFFFF"}]', 'M1,1L2,2L3,1Z', 'x' from unnest(array[:u, :v]::uuid[]) b, generate_series(1, 3) n;
select nekter($$insert into elisabeth_ikoner (user_id, fra_app, melding, nr, for_app, navn, bakgrunn, lag, mono, svg) select user_id, fra_app, melding, nr, for_app, navn, bakgrunn, lag, mono, svg from elisabeth_ikoner limit 1$$, 'ikon: samme tall to ganger');
select nekter($$insert into elisabeth_ikoner (user_id, fra_app, melding, nr, for_app, navn, bakgrunn, lag, mono, svg) select user_id, fra_app, melding, 9, for_app, navn, '"/><x', lag, mono, svg from elisabeth_ikoner limit 1$$, 'ikon: annet enn en farge');
set role authenticated; select set_config('test.uid', :u, false);
select krev(count(*) = 3 and bool_and(user_id = :u), 'ikon: hun ser bare sine egne') from elisabeth_ikoner;
select nekter($$update elisabeth_ikoner set app = 'e1'$$, 'ikon: appen kan ikke endre dem'); select nekter($$select elisabeth_velg_ikon('11111111-1111-4111-8111-111111111111', 'e1', 'loft', 1)$$, 'ikon: heller ikke via funksjonen');
set role anon; select nekter($$select * from elisabeth_ikoner$$, 'ikon: uten innlogging er de stengt'); reset role;
select nekter($$select elisabeth_ny_app_ikon('11111111-1111-4111-8111-111111111111', 'loft', 'Testapp A', 'x', 'x', array['00000000-0000-4000-8000-000000000001']::uuid[], null, 9)$$, 'ikon: ukjent tall');
select krev((select count(*) from elisabeth_apper) = 0 and (select count(*) from elisabeth_onsker) = 0, 'ikon: og da er ingenting bestilt');
select krev(elisabeth_ny_app_ikon(:u, 'loft', 'Testapp A', 'x', 'x', array[:m1]::uuid[], null, 2) = 'e1', 'ikon: bestilt med nr. 2');
select elisabeth_ny_app_ikon(:u, 'loft', 'Testapp A', 'x', 'x', array[:m1]::uuid[], null, 2);
select krev((select count(*) from elisabeth_onsker) = 1 and (select count(*) from elisabeth_ikoner where app is not null) = 1, 'ikon: den samme bestillingen én gang til endrer ingenting');
select krev(string_agg(user_id::text || nr, ',') = :u || '2', 'ikon: bare hennes nr. 2 hører til appen') from elisabeth_ikoner where app = 'e1';
select nekter($$select elisabeth_velg_ikon('22222222-2222-4222-8222-222222222222', 'e1', 'loft', 1)$$, 'ikon: en annen kan ikke bytte det');
select elisabeth_velg_ikon(:u, 'e1', 'loft', 3);
select krev((select nr = 3 from elisabeth_ikoner where app = 'e1') and (select lukket is not null from elisabeth_ikoner where user_id = :u and nr = 2), 'ikon: hun bytter før appen er kommet');
select krev(elisabeth_ny_app_ikon(:v, 'loft', 'Testapp B', 'x', 'x', null, null, null) = 'e2', 'ikon: uten tegning går bestillingen likevel');
-- Byttet mens det bygges
select krev((select count(*) from elisabeth_onsker where app = 'e1') = 1, 'ikon: før byggejobben har hentet det, trengs ikke noe nytt ønske');
update elisabeth_ikoner set mono = 'M' || nr || ',1L2,2L3,1Z';
select krev(elisabeth_hent_ikon('e1', '70')->>'mono' = 'M3,1L2,2L3,1Z' and elisabeth_hent_ikon('e2', '70') is null, 'ikon: byggejobben henter nr. 3');
select krev(elisabeth_velg_ikon(:u, 'e1', 'loft', 1, 'oppdiktet bytte') = 'bestilt', 'ikon: hun bytter til nr. 1 mens den bygger');
select krev(count(*) = 1 and bool_and(oppgave like 'Hun har valgt et nytt app-ikon%' and status = 'ny'), 'ikon: og byttet står i kø') from elisabeth_onsker where tekst = 'oppdiktet bytte';
select krev(elisabeth_hent_ikon('e1', '70')->>'mono' = 'M3,1L2,2L3,1Z', 'ikon: den samme kjøringen får fortsatt nr. 3');
select elisabeth_ikon_levert('e1', '70'); update elisabeth_apper set levert = '70' where nokkel = 'e1';
select krev(elisabeth_hent_ikon('e1', '71')->>'mono' = 'M1,1L2,2L3,1Z', 'ikon: neste kjøring får nr. 1, selv om appen er levert');
select elisabeth_ikon_levert('e1', '71'); select krev(elisabeth_hent_ikon('e1', '72') is null, 'ikon: og så er det ikke noe mer å legge inn');
insert into elisabeth_ikoner (user_id, fra_app, melding, nr, for_app, navn, bakgrunn, lag, mono, svg) values (:u, 'e1', :m1, 1, 'oppdiktet', 'Testfigur', '#101020', '[]', 'M9,1L2,2L3,1Z', 'x');
select krev(elisabeth_velg_ikon(:u, 'e1', 'e1', 1) = 'bestilt', 'ikon: nytt ikon på en app hun har, blir et ønske');
delete from auth.users where id = :v; select krev(count(*) = 0, 'ikon: slettes med kontoen') from elisabeth_ikoner where user_id = :v;
-- Loggen: rollen kjoring går forbi radtilgangen, så innholdet må aldri ligge der. Tors innlogging ser det samme.
create or replace function is_owner() returns boolean language sql stable as $$ select true $$;
do $$ begin perform backup.koble_vern(); perform backup.ta_oyeblikk('prøve', 'elisabeth_ikoner'); perform backup.ta_oyeblikk('daglig'); end $$;
select krev(not exists (select 1 from endringslogg where tabell = 'elisabeth_ikoner') and not exists (select 1 from backup.oyeblikk where tabell = 'elisabeth_ikoner') and not exists (select 1 from backup.endringslogg_elisabeth where tabell = 'elisabeth_ikoner'), 'ikon: verken endringslogg eller øyeblikksbilder');
select krev(exists (select 1 from endringslogg where tabell = 'elisabeth_apper') and exists (select 1 from backup.endringslogg_elisabeth where tabell = 'elisabeth_apper' and endret::text ~ 'Testapp A'), 'ikon: bestillingen kan angres, men innholdet er skilt ut');
set role kjoring; select krev(count(*) = 0, 'ikon: kjøringene ser verken navn, formål eller tegning') from endringslogg where endret::text ~* 'testapp|oppdiktet|testfigur';
select nekter($$select * from elisabeth_ikoner$$, 'ikon: tabellen er stengt for kjøringene'); reset role;
set role authenticated; select set_config('test.uid', gen_random_uuid()::text, false); select krev((select count(*) from endringslogg where tabell ~ 'elisabeth_(apper|ikoner)') = 0 and (select count(*) from elisabeth_ikoner) = 0, 'ikon: Tors innlogging ser ingenting'); reset role;
