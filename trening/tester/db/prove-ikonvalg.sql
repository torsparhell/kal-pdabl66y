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
update elisabeth_apper set levert = '1' where nokkel = 'e1'; select nekter($$select elisabeth_velg_ikon('11111111-1111-4111-8111-111111111111', 'e1', 'loft', 1)$$, 'ikon: ikke etter at appen er levert');
delete from auth.users where id = :v; select krev(count(*) = 0, 'ikon: slettes med kontoen') from elisabeth_ikoner where user_id = :v;
