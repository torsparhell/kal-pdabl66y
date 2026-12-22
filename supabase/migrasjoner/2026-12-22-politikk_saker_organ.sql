-- Møter → Politikk «Brukt i møter»: organet følger med, så vervene ikke blandes (feiljakt 2026-12-22-fl-mote-02).
-- Gammel funksjonstekst ligger i backup.config_arkiv (fn-politikk_saker-2026-12-22).
drop function if exists public.politikk_saker(text);
create function public.politikk_saker(p_tema text)
returns table(sak_id uuid, nr text, tittel text, mote_id uuid, mote_tittel text, start timestamptz, mitt_standpunkt text, organ text)
language sql stable set search_path to ''
as $$
  select s.id, s.nr, s.tittel, m.id, m.tittel, m.start, s.mitt_standpunkt, m.organ
  from public.mote_saker s join public.mote_moter m on m.id = s.mote_id, public.politikk_standpunkter t
  where t.tema = p_tema and m.arkivert is null
    and public.politikk_treffer(coalesce(s.tittel,'')||' '||coalesce(s.forslag,'')||' '||left(coalesce(s.tekst_md,''), 8000), t.sokeord, t.tema)
  order by m.start desc nulls last limit 30
$$;
revoke all on function public.politikk_saker(text) from public, anon;
grant execute on function public.politikk_saker(text) to authenticated, service_role;
