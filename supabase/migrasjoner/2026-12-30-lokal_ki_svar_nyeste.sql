-- Svaret til PC-en gjelder nyeste rad per jobb (laget), ikke høyeste runde:
-- «Send til Claude» leveres med runde 100+ og skjulte ellers senere svar.
create or replace function public.lokal_ki_svar(p_nokkel text, p_jobber text[])
 returns jsonb language plpgsql security definer set search_path to '' as $$
begin
  if not exists (select 1 from public.lokal_ki_levernokkel where avtrykk = encode(sha256(convert_to(coalesce(p_nokkel,''),'UTF8')),'hex')) then raise exception 'ingen tilgang' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('jobb', jobb, 'runde', runde, 'status', status, 'vurdering', vurdering, 'versjon', versjon))
    from (select distinct on (jobb) * from public.lokal_ki_forslag where jobb = any(p_jobber) order by jobb, laget desc) x), '[]'::jsonb);
end $$;
