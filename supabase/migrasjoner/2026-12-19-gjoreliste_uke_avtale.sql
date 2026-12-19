-- Gjøreliste: ukevisning fra kalenderen i avtale- og kollisjonsoppgaver (Tor 19.12.2026)
alter table public.tasks add column if not exists avtale jsonb;
comment on column public.tasks.avtale is 'Avtale/kollisjon (Tor 19.12.2026): {dato:"ÅÅÅÅ-MM-DD", valg:[{id,tittel,tid}], valgt:id|null, forslag_dato?}. Vises med ukevisningen fra kalenderen i oppgaven.';
create or replace function public.gjoreliste_uke(fra date)
returns table(tittel text, start_tekst text, slutt_tekst text, kalender text)
language sql stable security definer set search_path = public as $$
  select distinct on (k.tittel, k.start_tekst) k.tittel, k.start_tekst, k.slutt_tekst, k.kalender_navn
  from kalender_kjente k
  where public.is_owner() and k.slettet is null and k.kalender_navn ilike 'Tor%'
    and left(k.start_tekst,10) >= fra::text and left(k.start_tekst,10) < (fra + 7)::text
  order by k.tittel, k.start_tekst
$$;
revoke all on function public.gjoreliste_uke(date) from public, anon;
grant execute on function public.gjoreliste_uke(date) to authenticated;
