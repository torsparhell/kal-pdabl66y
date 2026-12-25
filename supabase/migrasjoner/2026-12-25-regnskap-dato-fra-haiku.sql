-- Feiljakt 2026-12-25-regnskap-dato-fra-filnavn: koblingen, «Bilag uten betaling» og bilagsraden bruker datoen Haiku leste.
-- Kilden: regnskap-ios/supabase/sql/ (koble.sql, uten_betaling.sql, bilag_info.sql). create or replace beholder rettighetene.
-- regnskap_koble_beregn() ble sammenlignet før og etter (også med p_alle): 89 rader begge veier, ingen forskjell.
-- Datoen Haiku leste i et skannet bilag (feltet «dato» i samme JSON som regnskap_ai_belop). Den vinner over datoer plukket
-- fra teksten, der filnavnet («Skann 2026-12-08.pdf») og lesedagen også står (feiljakt 2026-12-25-regnskap-dato-fra-filnavn).
-- Samme grenser som regnskap_dato_i: høyst 400 dager før og én dag etter at bilaget kom inn. Ellers null.
create or replace function public.regnskap_ai_dato(p text, p_ref date) returns date
language plpgsql immutable set search_path to '' as $$
declare m text[]; d date;
begin
  m := regexp_match(coalesce(p,''), '"dato"\s*:\s*"(\d{4})-(\d{2})-(\d{2})"');
  if m is null then return null; end if;
  begin d := make_date(m[1]::int, m[2]::int, m[3]::int); exception when others then return null; end;
  if d between p_ref - 400 and p_ref + 1 then return d; end if;
  return null;
end $$;
revoke all on function public.regnskap_ai_dato(text, date) from public;
grant execute on function public.regnskap_ai_dato(text, date) to authenticated, kjoring;

do $do$
declare d text;
begin
  d := pg_get_functiondef('public.regnskap_koble_beregn(boolean)'::regprocedure);
  if position($q$           f.belop fbelop
      from fiken.innboks i$q$ in d) = 0 then raise exception 'fant ikke teksten i regnskap_koble_beregn(boolean)'; end if;
  d := replace(d, $q$           f.belop fbelop
      from fiken.innboks i$q$, $q$           f.belop fbelop,
           case when regnskap_dato_i(f.tekst, i.opprettet::date) is null then regnskap_ai_dato(s.ai, i.opprettet::date) end aidato
      from fiken.innboks i$q$);
  if position($q$false, null::text, null::numeric
      from innsamling.epost p$q$ in d) = 0 then raise exception 'fant ikke teksten i regnskap_koble_beregn(boolean)'; end if;
  d := replace(d, $q$false, null::text, null::numeric
      from innsamling.epost p$q$, $q$false, null::text, null::numeric,
           regnskap_ai_dato(v.tekst, p.dato::date)
      from innsamling.epost p$q$);
  if position($q$b.kilde || ':' || b.id), regnskap_dato_i(b.tekst, b.mottatt)) tdato$q$ in d) = 0 then raise exception 'fant ikke teksten i regnskap_koble_beregn(boolean)'; end if;
  d := replace(d, $q$b.kilde || ':' || b.id), regnskap_dato_i(b.tekst, b.mottatt)) tdato$q$, $q$b.kilde || ':' || b.id), b.aidato, regnskap_dato_i(b.tekst, b.mottatt)) tdato$q$);
  execute d;
  d := pg_get_functiondef('public.regnskap_uten_betaling_merk()'::regprocedure);
  if position($q$           f.fest_kjop_id, f.fest_bilag_id
$q$ in d) = 0 then raise exception 'fant ikke teksten i regnskap_uten_betaling_merk()'; end if;
  d := replace(d, $q$           f.fest_kjop_id, f.fest_bilag_id
$q$, $q$           f.fest_kjop_id, f.fest_bilag_id,
           case when regnskap_dato_i(f.tekst, i.opprettet::date) is null then regnskap_ai_dato(s.ai, i.opprettet::date) end aidato
$q$);
  if position($q$x.kilde || ':' || x.id), regnskap_dato_i(x.tekst, x.mottatt), x.mottatt) d$q$ in d) = 0 then raise exception 'fant ikke teksten i regnskap_uten_betaling_merk()'; end if;
  d := replace(d, $q$x.kilde || ':' || x.id), regnskap_dato_i(x.tekst, x.mottatt), x.mottatt) d$q$, $q$x.kilde || ':' || x.id), x.aidato, regnskap_dato_i(x.tekst, x.mottatt), x.mottatt) d$q$);
  execute d;
  d := pg_get_functiondef('public.regnskap_bilag_info()'::regprocedure);
  if position($q$coalesce(f.tekst,'') || ' ' || coalesce(i.navn,'') || ' '$q$ in d) = 0 then raise exception 'fant ikke teksten i regnskap_bilag_info()'; end if;
  d := replace(d, $q$coalesce(f.tekst,'') || ' ' || coalesce(i.navn,'') || ' '$q$, $q$coalesce(f.tekst,'') || ' ' || (case when i.navn ~ '^\d{1,2}\.\d{1,2}\.\d{4}-\d{1,2}:\d{2}$' then '' else coalesce(i.navn,'') end) || ' '$q$);
  if position($q$(f.fest_kjop_id is not null or f.fest_bilag_id is not null) fest
$q$ in d) = 0 then raise exception 'fant ikke teksten i regnskap_bilag_info()'; end if;
  d := replace(d, $q$(f.fest_kjop_id is not null or f.fest_bilag_id is not null) fest
$q$, $q$(f.fest_kjop_id is not null or f.fest_bilag_id is not null) fest,
           case when regnskap_dato_i(f.tekst, i.opprettet::date) is null then regnskap_ai_dato(s.ai, i.opprettet::date) end aidato
$q$);
  if position($q$false, g.fort_postering is not null
$q$ in d) = 0 then raise exception 'fant ikke teksten i regnskap_bilag_info()'; end if;
  d := replace(d, $q$false, g.fort_postering is not null
$q$, $q$false, g.fort_postering is not null,
           regnskap_ai_dato(v.tekst, p.dato::date)
$q$);
  if position($q$coalesce(b.rettet_dato, regnskap_dato_i(b.tekst, b.kom_inn::date)) dato$q$ in d) = 0 then raise exception 'fant ikke teksten i regnskap_bilag_info()'; end if;
  d := replace(d, $q$coalesce(b.rettet_dato, regnskap_dato_i(b.tekst, b.kom_inn::date)) dato$q$, $q$coalesce(b.rettet_dato, b.aidato, regnskap_dato_i(b.tekst, b.kom_inn::date)) dato$q$);
  execute d;
end $do$;
