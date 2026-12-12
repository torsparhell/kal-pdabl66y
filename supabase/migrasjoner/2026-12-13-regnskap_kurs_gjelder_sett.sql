-- Tor 13.12.2026: datoen kjøpet gjelder kan rettes i appen (feltet «Gjelder» på kjøpssiden).
-- Det Tor setter vinner: lesingen fra bilagene gjør «on conflict do nothing».
create or replace function public.regnskap_kurs_gjelder_sett(p_kjop bigint, p_fra date, p_til date)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  insert into public.regnskap_kurs_gjelder (purchase_id, fra, til, kilde)
  values (p_kjop, p_fra, greatest(p_fra, coalesce(p_til, p_fra)), 'satt av deg i appen')
  on conflict (purchase_id) do update set fra = excluded.fra, til = excluded.til, kilde = excluded.kilde, lest = now();
end $$;
-- «fiken-bilag-<dato>-<ms>.jpg» er opplastingsdagen, ikke kvitteringsdagen: les dem på nytt
delete from public.regnskap_kurs_gjelder where kilde like 'filnavnet «fiken-bilag-%';
