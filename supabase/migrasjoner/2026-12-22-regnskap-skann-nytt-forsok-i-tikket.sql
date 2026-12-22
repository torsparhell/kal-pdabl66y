-- Feiljakt 2026-12-22-fe-regnskap-07: vilkåret for innboks-skann-time ble flyttet inn i minutt_tikk (2026-12-22-drift-minutt-tikk.sql)
-- med den gamle teksten (bare bilag helt uten rad). Bilag der lesingen feilet, skal også starte funksjonen (nytt forsøk hver
-- time i tre døgn – samme utvalg som Edge-funksjonen innboks-skann bruker). Gammel tekst: backup.config_arkiv «fn-minutt_tikk-2026-12-22-b».
do $do$
declare d text; m text := 'if exists \(select 1 from fiken\.innboks i where i\.borte_siden is null\s+and not exists \(select 1 from fiken\.innboks_skann s where s\.document_id = i\.document_id\)\) then';
begin
  d := pg_get_functiondef('public.minutt_tikk(text, integer)'::regprocedure);
  if regexp_count(d, m) <> 1 then raise exception 'minutt_tikk: fant ikke vilkåret én gang (%)', regexp_count(d, m); end if;
  d := regexp_replace(d, m, 'if exists (select 1 from fiken.innboks i left join fiken.innboks_skann s on s.document_id = i.document_id
                  where i.borte_siden is null and (s.document_id is null or (s.feil is not null and s.feil <> ''for stor for AI''
                    and coalesce(s.sist_forsokt, s.skannet) <= now() - interval ''1 hour'' and s.skannet >= now() - interval ''3 days''))) then');
  execute d;
end $do$;
