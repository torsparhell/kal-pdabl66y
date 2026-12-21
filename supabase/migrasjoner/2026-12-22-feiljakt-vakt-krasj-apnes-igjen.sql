-- feiljakt_vakt (punkt 4a, 22.12.2026): et krasj-funn som er satt til «rettet», settes tilbake til «sett» med et datert notat
-- når samme app og plattform får samme TYPE rapport (crash/hang/diskWrite/cpu) i en nyere versjon. Før laget vakta bare en ny
-- nøkkel per versjon, så krasj-brev-mac-0.100 (215) sto som rettet mens samme diskWriteException kom i fem senere versjoner.
-- Typen til det gamle funnet leses av krasjrapportene for den versjonen; finnes de ikke lenger, åpnes funnet uansett type.
-- Prøvd 22.12 i en transaksjon som ble rullet tilbake: samme type i nyere versjon -> sett; annen type -> fortsatt rettet;
-- funn fra en nyere versjon enn rapporten -> fortsatt rettet. Gammel tekst: backup.config_arkiv
-- 'funksjon-public.feiljakt_vakt-for-2026-12-22-rett-oppsett-db'.
do $do$
declare d text; ny text; blokk text := $ny$  -- 4a) Krasj-funn som er satt til «rettet», åpnes igjen når samme type rapport kommer i en nyere versjon (22.12.2026).
  -- Stikkprøven av gamle rettinger: krasj-brev-mac-0.100 (215) ble lukket på commit, men samme diskWriteException kom i fem
  -- senere versjoner – vakta laget bare ny nøkkel, så det gamle funnet ble aldri åpnet. Typen til det gamle funnet leses av
  -- rapportene for den versjonen; finnes de ikke lenger, åpnes funnet uansett type.
  for r in select k.app, k.plattform, dt, max(substring(k.versjon from '\((\d+)\)')::int) bygg, max(k.versjon) versjon
             from krasjrapporter k, jsonb_object_keys(k.data) dt
            where k.opprettet > now() - interval '24 hours' and dt like '%Diagnostics'
            group by 1,2,3 loop
    update feiljakt_funn f
       set status = 'sett', sist = now(),
           notat = concat_ws(E'\n', nullif(f.notat, ''),
             format('%s: åpnet igjen av vakta – samme type rapport (%s) kom i en nyere versjon (%s) etter at funnet ble satt til rettet.',
                    to_char(now() at time zone 'Europe/Oslo', 'DD.MM.YYYY'), r.dt, r.versjon))
     where f.status = 'rettet' and f.nokkel like 'krasj-%'
       and left(f.nokkel, length(format('krasj-%s-%s', r.app, r.plattform))) = format('krasj-%s-%s', r.app, r.plattform)
       and coalesce(substring(f.nokkel from '\((\d+)\)'), substring(f.tekst from '\((\d+)\)'))::int < r.bygg
       and (not exists (select 1 from krasjrapporter g where g.app = r.app and g.plattform = r.plattform
                         and substring(g.versjon from '\((\d+)\)') = coalesce(substring(f.nokkel from '\((\d+)\)'), substring(f.tekst from '\((\d+)\)')))
            or exists (select 1 from krasjrapporter g, jsonb_object_keys(g.data) gt where g.app = r.app and g.plattform = r.plattform
                         and substring(g.versjon from '\((\d+)\)') = coalesce(substring(f.nokkel from '\((\d+)\)'), substring(f.tekst from '\((\d+)\)'))
                         and gt = r.dt));
  end loop;

$ny$;
begin
  select pg_get_functiondef('public.feiljakt_vakt()'::regprocedure) into d;
  if d not like '%4a) Krasj-funn%' then
    ny := replace(d, '  -- 4) Krasj og heng fra appene (MetricKit) siste døgn', blokk || '  -- 4) Krasj og heng fra appene (MetricKit) siste døgn');
    if ny = d then raise exception 'fant ikke stedet i feiljakt_vakt'; end if;
    execute ny;
  end if;
end $do$;
