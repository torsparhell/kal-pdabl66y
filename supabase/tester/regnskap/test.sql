-- Bilagsraden: beløpet. Oppdiktede bilag.
create function pg_temp.sjekk(ok boolean, hva text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FEIL: %', hva; end if; end $$;
create function pg_temp.rad(n text) returns jsonb language sql as
  $$ select r from jsonb_array_elements(public.regnskap_bilag_info()) r where r->>'nokkel' = n $$;

-- 1: kvittering med tre tall i teksten, og totalen lest av Haiku
insert into fiken.innboks (document_id, navn, opprettet) values (1, 'Kvittering.pdf', '2026-12-20');
insert into fiken.innboks_skann values (1, 'Lunsj 512,00 Mva 128,00 Sum 640,00', '{"type":"kvittering","totalbelop":640.00}');
-- 2: ett tall i teksten, ingenting lest av Haiku (som før)
insert into fiken.innboks (document_id, navn, opprettet) values (2, 'Bilag.pdf', '2026-12-20');
insert into fiken.innboks_skann values (2, 'Å betale 99,00', null);
-- 3: Tor har sjekket beløpet selv: det vinner over det Haiku leste
insert into fiken.innboks (document_id, navn, opprettet) values (3, 'Bilag.pdf', '2026-12-20');
insert into fiken.innboks_skann values (3, 'Sum 10,00 20,00', '{"type":"kvittering","totalbelop":30.00}');
insert into public.regnskap_innboks_forklaring (document_id, belop) values (3, 25);
-- 4: et møtereferat med tall i: Haiku sier «oppsummering», og da er det ikke noe beløp
insert into fiken.innboks (document_id, navn, opprettet) values (4, 'Referat.pdf', '2026-12-20');
insert into fiken.innboks_skann values (4, 'Vi bevilget 500,00', '{"type":"oppsummering"}');
-- 5: e-postvedlegg med flere tall, og totalen lest av Haiku (ligger i samme tekst)
insert into innsamling.epost values (9, 'kasserer' || chr(64) || 'test.invalid', 'innboks', now(), 'Faktura');
insert into innsamling.vedlegg values (5, 9, 'Faktura.pdf', 'Netto 800,00 Mva 200,00 {"type":"faktura","totalbelop":1000.00}');
insert into public.regnskap_vedlegg_vurdering values (5, true, null);

select pg_temp.sjekk((pg_temp.rad('innboks:1')->>'belop')::numeric = 640, 'totalen Haiku leste skal stå på raden når teksten har flere tall');
select pg_temp.sjekk(pg_temp.rad('innboks:1')->>'status' <> 'Finner ikke beløpet', 'raden skal ikke si «Finner ikke beløpet» når totalen er lest');
select pg_temp.sjekk((pg_temp.rad('innboks:2')->>'belop')::numeric = 99, 'ett tall i teksten virker som før');
select pg_temp.sjekk((pg_temp.rad('innboks:3')->>'belop')::numeric = 25, 'beløpet Tor har sjekket, vinner');
select pg_temp.sjekk(pg_temp.rad('innboks:4')->>'belop' is null, 'et referat har ikke noe beløp');
select pg_temp.sjekk((pg_temp.rad('epost:5')->>'belop')::numeric = 1000, 'e-postvedlegg: totalen Haiku leste skal stå på raden');
