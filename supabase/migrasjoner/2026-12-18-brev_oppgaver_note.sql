-- Brev: gjøremål-arket viser den grå linja (note) fra Gjøreliste (ønskeliste 18.12.2026)
CREATE OR REPLACE FUNCTION public.brev_oppgaver_for_epost(p_token text, p_mids text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public._brev_sjekk_token(p_token);
  return coalesce((
    select jsonb_agg(jsonb_build_object('mid', kilde->>'mid', 'id', t.id, 't', t.t, 'done', t.done, 'dropped', t.dropped, 'd', t.d,
                     'gjentar', t.e is not null, 'note', nullif(t.note, ''),
                     'pts', (case coalesce(t.i,0) when 2 then 30 when 1 then 20 else 10 end) + least(30, round(coalesce(t.m,0)/3.0)::int)))
      from public.tasks t, jsonb_array_elements(t.src) as kilde
     where kilde->>'mid' = any(p_mids)), '[]'::jsonb);
end; $function$;

CREATE OR REPLACE FUNCTION public.brev_oppgaver_for_traad(p_token text, p_thr text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public._brev_sjekk_token(p_token);
  return coalesce((
    select jsonb_agg(distinct jsonb_build_object('thr', substring(kilde->>'url' from 'thread-f:([0-9]+)'),
                     'id', t.id, 't', t.t, 'done', t.done, 'dropped', t.dropped, 'd', t.d, 'gjentar', t.e is not null,
                     'note', nullif(t.note, ''),
                     'pts', (case coalesce(t.i,0) when 2 then 30 when 1 then 20 else 10 end) + least(30, round(coalesce(t.m,0)/3.0)::int)))
      from public.tasks t, jsonb_array_elements(t.src) as kilde
     where substring(kilde->>'url' from 'thread-f:([0-9]+)') = any(p_thr)), '[]'::jsonb);
end; $function$;
