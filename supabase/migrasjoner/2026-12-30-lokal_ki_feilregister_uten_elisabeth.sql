-- Feiljakt 30.12.2026: filteret slapp gjennom Elisabeths apper (split_part ga 'mat' = Elisabeths Mat, 'loft-android', og funn under 'loft' som gjelder Android-appen hennes).
-- Nå: Tors Mat heter 'mat-tor'; 'mat', '*-android' for loft/mat, 'trening' og funn under 'loft' som nevner Android eller Elisabeth holdes utenfor.
create or replace function public.lokal_ki_feilregister(p_nokkel text) returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  if not exists (select 1 from public.lokal_ki_levernokkel where avtrykk = encode(sha256(convert_to(coalesce(p_nokkel,''),'UTF8')),'hex')) then raise exception 'ingen tilgang' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('nokkel', x.nokkel, 'app', x.app, 'kilde', x.kilde, 'alvor', x.alvor, 'status', x.status, 'dato', x.dato, 'tekst', public.lokal_ki_vask(left(x.tekst, 1500))) order by x.app, x.dato desc)
    from (select f.nokkel, f.app, f.kilde, f.alvor, f.status, f.forste::date dato, f.tekst from public.feiljakt_funn f
            where f.status in ('sett','ukontrollert','ny') and f.kilde not ilike 'sikkerhet%' and coalesce(f.kategori,'') not ilike '%sikkerhet%'
              and split_part(f.app, '-', 1) in ('gjoreliste','brev','almanakk','mote','regnskap','budsjett','jobb','hjem','loft','ro','handle','spill','mat','moonbum','lokal','ny1','tors')
              and f.app not in ('mat','mat-android','loft-android','trening')
              and not (split_part(f.app, '-', 1) in ('loft','mat') and (f.nokkel ilike '%android%' or f.tekst ilike '%android%' or f.tekst ilike '%elisabeth%'))
          union all select 'app_feil-' || a.id, a.app, 'appen', null, 'ikke sett på', a.tid::date, concat_ws(': ', a.sted, a.melding) from public.app_feil a
            where a.behandlet is null and a.fra_eier is true and split_part(a.app, '-', 1) in ('gjoreliste','brev','almanakk','mote','regnskap','budsjett','jobb','hjem','loft','ro','handle','spill','mat','ny1','tors')
              and a.app not in ('mat','mat-android','loft-android','trening')) x), '[]'::jsonb);
end $$;
revoke all on function public.lokal_ki_feilregister(text) from public; grant execute on function public.lokal_ki_feilregister(text) to anon;
