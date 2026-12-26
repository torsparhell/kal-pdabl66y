-- Bare det regnskap_bilag_info() trenger. regnskap_ai_belop er skrevet av fra databasen 26.12.2026; de andre hjelperne er enkle
-- etterligninger (alle tall med øre i teksten, ingen datoer).
create role authenticated; create schema fiken; create schema innsamling;
create function public.is_owner() returns boolean language sql stable as $$ select true $$;
create table fiken.innboks (document_id bigint, navn text, beskrivelse text, opprettet timestamptz, ubrukt boolean default true);
create table fiken.innboks_skann (document_id bigint, tekst text, ai text);
create table public.regnskap_innboks_forklaring (document_id bigint, tekst text, tlf_tekst text, belop numeric, fest_kjop_id bigint, fest_bilag_id bigint);
create table innsamling.epost (id bigint, konto text, rolle text, dato timestamptz, emne text);
create table innsamling.vedlegg (id bigint, epost_id bigint, filnavn text, tekst text);
create table public.regnskap_vedlegg_vurdering (vedlegg_id bigint, hjemme boolean, fort_postering bigint);
create table public.regnskap_sendt (vedlegg_id bigint, svar text);
create table public.regnskap_bilag_rettet (nokkel text, dato date, type text);
create table public.regnskap_bilag_merke (nokkel text, tekst text, art text);
create table public.regnskap_kobling (kilde text, kilde_id bigint, mal text, dato date, laget timestamptz);
create table public.regnskap_uten_betaling (kilde text, kilde_id bigint, type text, person text);
create function public.regnskap_belop_i(p text) returns numeric[] language sql immutable as
  $$ select coalesce(array_agg(distinct replace(replace(m[1], ' ', ''), ',', '.')::numeric), '{}') from regexp_matches(coalesce(p, ''), '(\d[\d ]*,\d\d)', 'g') m $$;
create function public.regnskap_dato_i(p text, d date) returns date language sql immutable as $$ select null::date $$;
create function public.regnskap_ai_dato(p text, d date) returns date language sql immutable as $$ select null::date $$;
create function public.regnskap_ai_belop(p text) returns numeric[] language plpgsql immutable set search_path to '' as $f$
declare j jsonb; a int; b int;
begin
  if p is null then return null; end if;
  a := position('{' in p); b := length(p) - position('}' in reverse(p)) + 1;
  if a = 0 or b <= a then return null; end if;
  begin j := substring(p from a for b - a + 1)::jsonb; exception when others then return null; end;
  if jsonb_typeof(j) <> 'object' or not (j ? 'type') then return null; end if;
  if jsonb_typeof(j->'totalbelop') = 'number' and (j->>'totalbelop')::numeric > 0 then
    return array[abs((j->>'totalbelop')::numeric)];
  end if;
  if j->>'type' in ('oppsummering', 'annet') then return '{}'::numeric[]; end if;
  return null;
end $f$;
