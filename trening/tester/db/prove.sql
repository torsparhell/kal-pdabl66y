-- Krever svar «t» på alt. Bare oppdiktede data.
create function krev(ok boolean, hva text) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FEIL: %', hva; end if; raise notice 'ok  %', hva; end $$;
create function fullt() returns boolean language sql as $$ select (elisabeth_bygg_status()->>'fullt')::boolean $$;
create function tall(k text) returns int language sql as $$ select (elisabeth_fast_status()->>k)::int $$;
\set u '''11111111-1111-4111-8111-111111111111'''
-- Nødbremsen
select krev(not fullt() and (select count(*) = 0 from elisabeth_bygg), 'tomt fra start');
select krev(bool_and(elisabeth_bygg_start('k' || n, case when n % 2 = 0 then 'vaner' else 'trening' end)), 'tretti kjøringer, begge kjedene til sammen') from generate_series(1, 30) n;
select krev(fullt(), 'bremsen er på etter tretti');
select krev(not elisabeth_bygg_start('k31', 'vaner') and elisabeth_bygg_start('k3', 'trening'), 'nr. 31 venter, men en telt kjøring får levere');
select krev(count(*) = 30, 'den som venter, telles ikke') from elisabeth_bygg;
update vaner_oppsett set verdi = '{"maks":31}' where nokkel = 'bygg:grense'; select krev(not fullt(), 'tallet styres i databasen');
update vaner_oppsett set verdi = 'tull' where nokkel = 'bygg:grense'; select krev(fullt(), 'feilskrevet tall: tretti gjelder');
update vaner_oppsett set verdi = '{"maks":30,"morgen":5}' where nokkel = 'bygg:grense';
select krev(bool_and((fra at time zone 'Europe/Oslo')::time = '05:00' and (til at time zone 'Europe/Oslo')::time = '05:00'), 'døgnet går fra kl. 05 til 05, også når klokka stilles')
  from unnest(array['2026-12-24 04:59+01', '2027-03-28 12:00+02', '2027-10-31 12:00+01', '2027-01-01 00:30+01']::timestamptz[]) t, elisabeth_bygg_dogn(t);
select krev(fra = '2026-12-23 05:00+01', 'kl. 04:59 hører til dagen før') from elisabeth_bygg_dogn('2026-12-24 04:59+01');
select krev(elisabeth_bygg_status()->>'naar' = case when extract(hour from now() at time zone 'Europe/Oslo') < 5 then 'senere på morgenen' else 'i morgen tidlig' end, 'navnet på neste morgen');
-- Morgensjekken: ønsker som venter på bremsen, står ikke fast
insert into vaner_meldinger (user_id, rolle, status, oppgave, tekst, opprettet) values (:u, 'bruker', 'ny', 'x', 'oppdiktet', now() - interval '3 days');
insert into trening_meldinger (user_id, rolle, status, oppgave, tekst, app, opprettet) values (:u, 'bruker', 'ny', 'x', 'oppdiktet', 'loft', now() - interval '3 days');
insert into elisabeth_onsker (user_id, app, fra_app, tekst, opprettet) values (:u, 'mat', 'hard75', 'oppdiktet', now() - interval '2 days');
select krev(tall('vaner') = 0 and tall('trening') = 0 and tall('onsker') = 0 and elisabeth_fast_status()->>'eldste' is null, 'på bremsen nå: ingenting står fast');
update elisabeth_bygg set startet = (select fra from elisabeth_bygg_dogn()) - interval '1 second';
select krev(not fullt(), 'neste morgen er det plass igjen');
select krev((elisabeth_fast_status()->>'eldste')::timestamptz = (select fra from elisabeth_bygg_dogn()), 'på bremsen i går: tiden telles fra kl. 05');
select krev(tall('vaner') = (now() > (select fra from elisabeth_bygg_dogn()) + interval '90 minutes')::int, 'og først etter halvannen time derfra står det fast');
delete from elisabeth_bygg;
select krev(tall('vaner') = 1 and tall('trening') = 1 and tall('onsker') = 1 and (elisabeth_fast_status()->>'eldste')::timestamptz < now() - interval '2 days', 'uten bremsen er alt som før');
-- Beskjeden når bremsen slår inn etter at hun fikk svar
select krev(not elisabeth_bygg_si_fra('trening'), 'ingen beskjed uten bremsen');
insert into elisabeth_bygg select 'n' || n, 'vaner', now() from generate_series(1, 30) n;
select krev(elisabeth_bygg_si_fra('trening'), 'beskjeden blir sendt');
select krev(not elisabeth_bygg_si_fra('trening') and not elisabeth_bygg_si_fra('vaner'), 'én gang i døgnet');
select krev(count(*) = 1 and min(app) = 'hard75' and min(status) = 'behandlet' and min(tekst) ~ '^Jeg tar en pause med byggingen nå, så det som står i kø, begynner jeg på (i morgen tidlig|senere på morgenen)\.$', 'i chatten hun skrev i sist, én setning') from trening_meldinger where rolle = 'claude';
update vaner_oppsett set oppdatert = now() - interval '2 days' where nokkel = 'bygg:sagt';
select krev(elisabeth_bygg_si_fra('vaner'), 'neste døgn får hun vite det igjen');
select krev(count(*) = 1, 'og i Vaner') from vaner_meldinger where rolle = 'claude';
update vaner_oppsett set oppdatert = now() - interval '2 days' where nokkel = 'bygg:sagt'; select elisabeth_bygg_sagt();
select krev(not elisabeth_bygg_si_fra('vaner'), 'har live-svaret sagt det, sies det ikke igjen');
delete from vaner_oppsett where nokkel = 'bygg:sagt'; update vaner_meldinger set status = 'behandlet'; select krev(not elisabeth_bygg_si_fra('vaner'), 'ingenting i kø, ingen beskjed');
-- Tilgang
select krev(bool_and(not has_function_privilege(r, p.oid, 'execute')), 'stengt for appene og kjøringene') from pg_proc p, unnest(array['anon','authenticated','kjoring']) r where p.proname like 'elisabeth\_bygg\_%';
select krev(relrowsecurity, 'radtilgang på') from pg_class where relname = 'elisabeth_bygg';
