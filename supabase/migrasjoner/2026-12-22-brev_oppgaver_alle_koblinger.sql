-- Brev viste poengmerket bare på e-post der gjøremålets kilde (src) hadde Message-ID. Gjøremål laget av epost-live har
-- koblingen i tasks_epost, så halvparten av e-postene i innboksen manglet merket (Tor 22.12.2026, nyttårsfesten).
-- Nå brukes begge. Egen videresending til seg selv («Vs: …») får gjøremålet fra originalen. Åpne gjøremål kommer først.
-- gjentar = Brev huker ikke av selv: også når en annen e-post for samme gjøremål fortsatt ligger i innboksen
-- (innsamling.epost_arkivert krysser av når den siste er arkivert).
create or replace function public.brev_oppgaver_for_epost(p_token text, p_mids text[])
 returns jsonb language plpgsql security definer set search_path to ''
as $function$
begin
  perform public._brev_sjekk_token(p_token);
  return coalesce((
    with k as (
      select kilde->>'mid' mid, t.id
        from public.tasks t, jsonb_array_elements(case when jsonb_typeof(t.src) = 'array' then t.src else '[]'::jsonb end) kilde
       where kilde->>'mid' = any(p_mids)
      union
      select te.message_id, te.task_id from public.tasks_epost te where te.message_id = any(p_mids)
      union
      select e.message_id, te.task_id
        from innsamling.epost e
        join innsamling.epost o on o.dato between e.dato - interval '14 days' and e.dato and o.message_id <> e.message_id
         and lower(regexp_replace(o.emne, '^\s*((re|sv|vs|fwd?|vb)\s*:\s*)+', '', 'i')) = lower(regexp_replace(e.emne, '^\s*((vs|fwd?|vb)\s*:\s*)+', '', 'i'))
        join public.tasks_epost te on te.message_id = o.message_id
        join public.tasks t on t.id = te.task_id and not coalesce(t.done, false) and not coalesce(t.dropped, false)
       where e.message_id = any(p_mids) and e.emne ~* '^\s*(vs|fwd?|vb)\s*:' and length(e.emne) > 9
         and e.behandlet_notat like 'live: egen e-post%'
    )
    select jsonb_agg(jsonb_build_object('mid', k.mid, 'id', t.id, 't', t.t, 'done', t.done, 'dropped', t.dropped, 'd', t.d,
                     'gjentar', (t.e is not null or t.id = 'norgespris-2027' or exists (
                        select 1 from public.tasks_epost x join innsamling.epost xe on xe.message_id = x.message_id
                         where x.task_id = t.id and x.message_id <> k.mid and xe.rolle = 'innboks' and coalesce(xe.i_innboks, false))),
                     'note', nullif(t.note, ''),
                     'pts', (case coalesce(t.i,0) when 2 then 30 when 1 then 20 else 10 end) + least(30, round(coalesce(t.m,0)/3.0)::int))
                     order by coalesce(t.dropped, false), coalesce(t.done, false), t.created_at desc)
      from k join public.tasks t on t.id = k.id), '[]'::jsonb);
end; $function$;
