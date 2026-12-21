-- Beløpet Haiku leste i et bilag (JSON fra innboks-skann: {"type":…,"totalbelop":…}). Tor 21.12.2026: tall plukket fra
-- teksten («800 til 1000 kr pr person» i et møtereferat) ga feil kobling. Totalbeløp → bare det. Oppsummering/annet uten
-- totalbeløp → ingen beløp (kobles ikke på beløp). Ellers null → regnskap_belop_i som før.
create or replace function public.regnskap_ai_belop(p text) returns numeric[]
language plpgsql immutable set search_path to '' as $$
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
end $$;


do $do$
declare d text;
begin
  d := pg_get_functiondef('public.regnskap_koble_beregn(boolean)'::regprocedure);
  if position($q$else regnskap_belop_i(coalesce(f.tekst,'') || ' ' || coalesce(s.tekst,'') || ' ' || coalesce(f.tlf_tekst,'')) end belop$q$ in d) = 0 or position($q$regnskap_belop_i(coalesce(v.tekst,'') || ' ' || coalesce(p.emne,'')), false$q$ in d) = 0 then raise exception 'fant ikke teksten i regnskap_koble_beregn'; end if;
  d := replace(replace(d, $q$else regnskap_belop_i(coalesce(f.tekst,'') || ' ' || coalesce(s.tekst,'') || ' ' || coalesce(f.tlf_tekst,'')) end belop$q$, $q$else coalesce(regnskap_ai_belop(s.ai), regnskap_belop_i(coalesce(f.tekst,'') || ' ' || coalesce(s.tekst,'') || ' ' || coalesce(f.tlf_tekst,''))) end belop$q$), $q$regnskap_belop_i(coalesce(v.tekst,'') || ' ' || coalesce(p.emne,'')), false$q$, $q$coalesce(regnskap_ai_belop(v.tekst), regnskap_belop_i(coalesce(v.tekst,'') || ' ' || coalesce(p.emne,''))), false$q$);
  execute d;
end $do$;
