-- Feilregisteret 25.12.2026 (fiks-diverse).
-- 1) venner-start: samme beskjed kunne legges inn to ganger når funksjonen ble kalt to ganger samtidig (sjekk-så-sett-inn).
create unique index if not exists app_feil_venner_unik on public.app_feil ((detaljer->>'venner_id'))
  where app = 'Venneapper' and detaljer ? 'venner_id';

-- 2) «job startup timeout» 22.12 kl. 11:55: alle fire jobbene som startet i nøyaktig samme sekund, feilet. Tre av dem gikk fortsatt på
-- samme minutt hvert femte minutt (brev-vakt, politikk-hent, gjoreliste-si-hengende). Samme takt som før, men hvert sitt minutt.
select cron.alter_job(jobid, schedule => ny) from cron.job j join (values
  ('politikk-hent', '*/5 * * * *', '1-59/5 * * * *'), ('gjoreliste-si-hengende', '*/5 * * * *', '4-59/5 * * * *'),
  ('gjoreliste-stille-push', '*/10 * * * *', '6-59/10 * * * *')) v(navn, gammel, ny) on j.jobname = v.navn and j.schedule = v.gammel;

-- 3) Vakta melder ikke lenger det som alt har gått over av seg selv, og ikke tasks (alle som henter hele tabellen, gjør det side for
-- side: gjoreliste/index.html alleSider, Gjøreliste iPhone/Mac selectAlle; Hjem, Løft og Windows henter med filter. Kontrollert 25.12).
-- Resten av funksjonen er uendret; den hentes fra databasen, så ingenting nyere skrives over.
do $m$
declare d text := pg_get_functiondef('public.feiljakt_vakt()'::regprocedure); f text; par text[]; i int;
begin
  par := array[
    $a$array['tasks','wins',$a$, $a$array['wins',$a$,
    $a$where d.status = 'failed') feil, max($a$,
    $a$where d.status = 'failed' and not (d.return_message = 'job startup timeout' and s.siste_ok > d.start_time and s.timeouter < 3)) feil, max($a$,
    $a$where j.active group by 1 loop
    if r.feil > 0$a$,
    $a$-- 25.12.2026: én eller to «job startup timeout» som jobben selv har kommet over etterpå, er ikke en feil i jobben
           left join lateral (select max(x.start_time) filter (where x.status = 'succeeded') siste_ok,
                                     count(*) filter (where x.return_message = 'job startup timeout') timeouter
                                from cron.job_run_details x where x.jobid = j.jobid and x.start_time > now() - interval '24 hours') s on true
           where j.active group by 1 loop
    if r.feil > 0$a$,
    $a$from budsjett.synklogg where feil is not null and tid > now() - interval '24 hours'$q$$a$,
    $a$from budsjett.synklogg f where f.feil is not null and f.tid > now() - interval '24 hours'
      -- 25.12.2026: bare det som ikke har gått bra etterpå (banken svarer av og til feil én gang)
      and not exists (select 1 from budsjett.synklogg o where o.feil is null and o.tid > f.tid and o.kobling_id is not distinct from f.kobling_id
                       and (f.konto_id is null or o.konto_id = f.konto_id))$q$$a$];
  for i in 1..array_length(par, 1) by 2 loop
    f := d; d := replace(d, par[i], par[i + 1]);
    if d = f then raise exception 'fant ikke bit % i feiljakt_vakt', i; end if;
  end loop;
  execute d;
end $m$;
