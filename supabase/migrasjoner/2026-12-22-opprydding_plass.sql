-- Manuell opprydding av plass 22.12.2026 kl. 10:35 (Tor: «vurder en manuell opprydding nå?»). Kjørt for hånd, 401 → 331 MB.
-- Nattkopien fra kl. 10:09 var hentet tilbake uten avvik først. Elisabeths bilder og logg, Fiken, innsamling og arkiv er ikke rørt.
-- 1) 144 overflødige øyeblikksbilder (50 MB): bare tabeller med radlogg og bilder over 100 kB. Beholdt: det første og siste bildet hver dag
--    og de to nyeste. Hver enkelt endring ligger fortsatt i endringsloggen (7 dager), så angringen er like god.
with b as (select id, tabell, pg_column_size(rader)::bigint s, row_number() over (partition by tabell, tatt::date order by tatt) f,
    row_number() over (partition by tabell, tatt::date order by tatt desc) l, row_number() over (partition by tabell order by tatt desc) nyest from backup.oyeblikk)
delete from backup.oyeblikk o using b where b.id = o.id and b.s > 100000 and b.f > 1 and b.l > 1 and b.nyest > 2 and b.tabell !~ '^(vaner|trening|elisabeth)'
  and exists (select 1 from pg_trigger t where t.tgfoid = 'public.logg_endring'::regproc and t.tgenabled = 'O'
    and t.tgrelid = to_regclass(case when b.tabell like '%.%' then b.tabell else 'public.' || b.tabell end));
-- 2) 50 794 loggrader fra tre synktabeller som ikke logges lenger (radene regnes ut på nytt). Rader Tor selv har endret, er beholdt.
delete from public.endringslogg where tabell in ('regnskap_kobling', 'brev_push_laas', 'regnskap_uten_betaling') and aktor <> 'tor';
-- 3) Krymping, én tabell om gangen (kan ikke stå i en migrasjon – kjørt hver for seg):
--    vacuum (full, skip_locked) backup.oyeblikk;  budsjett.transaksjoner;  public.mote_dokumenter;  public.mote_saker;
--    Endringsloggen tar 5–6 sekunder og stopper alle apper som lagrer imens, så den går om natta i stedet:
select cron.alter_job(jobid, schedule := '40 3 23 * *', command := 'vacuum (full, skip_locked) public.endringslogg') from cron.job where jobname = 'krymp-endringslogg';
