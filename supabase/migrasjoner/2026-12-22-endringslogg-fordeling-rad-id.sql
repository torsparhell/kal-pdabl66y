-- budsjett.fordeling har hatt logg-trigger hele tiden, men tabellen har ingen id-kolonne: ved UPDATE sto bare beløpet
-- fra/til i endringsloggen, ikke hvilken kategori og måned (feiljakt 2026-12-22-ko-budsjett-12). Nå blir rad_id
-- «<kategori_id> <måned>» for tabeller uten id og k som har de to kolonnene. Alt annet i funksjonen er uendret.
-- Gammel funksjonstekst ligger i backup.config_arkiv (fn-logg_endring-2026-12-22).
insert into backup.config_arkiv (id, tekst, arkivert)
select 'fn-logg_endring-2026-12-22', pg_get_functiondef('public.logg_endring'::regproc), now()
where not exists (select 1 from backup.config_arkiv where id = 'fn-logg_endring-2026-12-22');

do $do$
declare d text := pg_get_functiondef('public.logg_endring'::regproc);
begin
  if position('kategori_id' in d) > 0 then return; end if;
  d := replace(d, $a$coalesce(to_jsonb(new)->>'id', to_jsonb(new)->>'k')$a$,
                  $b$coalesce(to_jsonb(new)->>'id', to_jsonb(new)->>'k', (to_jsonb(new)->>'kategori_id') || ' ' || (to_jsonb(new)->>'maned'))$b$);
  d := replace(d, $a$coalesce(to_jsonb(old)->>'id', to_jsonb(old)->>'k')$a$,
                  $b$coalesce(to_jsonb(old)->>'id', to_jsonb(old)->>'k', (to_jsonb(old)->>'kategori_id') || ' ' || (to_jsonb(old)->>'maned'))$b$);
  execute d;
end $do$;
