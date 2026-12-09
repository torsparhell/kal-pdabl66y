-- Regnskap: hold egne svar-e-poster uten vedlegg unna innboksen (Tor 9.12.2026).
-- Tor svarte «Sv: …» i en tråd han før hadde videresendt til Fikens bilagsadresse, og bilagsadressen ble med på kopi.
-- Fiken gjorde e-postteksten om til «Sv: <emne>.pdf» i innboksen – et duplikat uten bilag.
-- Et innboksbilag regnes som slikt støy når det finnes en e-post i kasserer-postkassen (innsamling.epost) som
--   * er sendt av Tor (kasserer@), til eller kopi til bilag.fiken.no, uten vedlegg,
--   * har emne som er et svar (Sv:/Re:/Svar:) og samme navn som PDF-en,
--   * er sendt fra 15 min før til 2 min etter at Fiken laget bilaget,
--   * og ligger i en tråd der en tidligere e-post alt er sendt til Fiken.
-- Bilaget skjules bare i Regnskap (fiken.innboks_ubrukt); det slettes ikke i Fiken.

create or replace function fiken.er_svarstoy(p_filnavn text, p_opprettet timestamptz)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from innsamling.epost e
     where e.fra like 'kasserer' || chr(64) || '%'
       and (coalesce(e.til,'') || ' ' || coalesce(e.kopi,'')) ilike '%bilag.fiken.no%'
       and coalesce(e.vedlegg_antall, 0) = 0
       and e.emne ~* '^\s*(sv|re|svar)\s*:'
       and e.dato between p_opprettet - interval '15 minutes' and p_opprettet + interval '2 minutes'
       and lower(regexp_replace(e.emne, '[^[:alnum:]]', '', 'g'))
           = lower(regexp_replace(regexp_replace(p_filnavn, '\.pdf$', '', 'i'), '[^[:alnum:]]', '', 'g'))
       and exists (select 1 from innsamling.epost f
                    where f.trad = e.trad and f.dato < e.dato
                      and (coalesce(f.til,'') || ' ' || coalesce(f.kopi,'')) ilike '%bilag.fiken.no%')
  )
$$;

create or replace view fiken.innboks_ubrukt as
 select document_id, navn, beskrivelse, filnavn, opprettet, forst_sett, url
   from fiken.innboks
  where ubrukt
    and not fiken.er_svarstoy(filnavn, opprettet)
  order by opprettet desc;

-- Endret samme dag (Tor 9.12.2026: «Gi heller beskjed i Regnskap så jeg kan review»):
-- bilaget skjules ikke lenger og slettes ikke av seg selv. Det vises i innboksen med en forklaring,
-- og Tor sletter det fra Fiken med sveip i Regnskap (angre-boble i 6 sekunder før det slettes).
-- (Den automatiske slettingen fiken.rydd_svarstoy() med cron-jobben fiken-rydd-svarstoy er fjernet.)
create or replace view fiken.innboks_ubrukt as
 select document_id, navn, beskrivelse, filnavn, opprettet, forst_sett, url
   from fiken.innboks
  where ubrukt
  order by opprettet desc;
drop function if exists fiken.rydd_svarstoy();

-- I regnskap_data(): 'forklaring' = coalesce(<forklaringen som før>,
--   case when fiken.er_svarstoy(filnavn, opprettet) then '<forklaring om svar uten vedlegg>' end), og 'svarstoy' = true/false.
