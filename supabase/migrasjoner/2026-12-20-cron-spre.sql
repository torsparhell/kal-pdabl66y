-- Cron: «job startup timeout» 19.12.2026 kl. 12:25 og 14:35 UTC – alle åtte jobbene som startet i samme minutt
-- (:x5: fire hvert-minutt-jobber, brev-vakt, epost-live, regnskap-live og brev-si-forhand) feilet samtidig.
-- De to tyngste (kaller Edge-funksjoner) flyttes bort fra hele 5- og 10-minutter. Intervallet er som før.
--   epost-live:    */5     → 3-59/5   (3, 8, 13 …)
--   regnskap-live: 5-55/10 → 9-59/10  (9, 19, 29 …) – ikke 7-57/10: der går innsamler-epost (2-59/5), og :17 er
--                  fullt fra før (mote-vakt, backup-oyeblikk).
-- Etterpå starter høyst 6 jobber i minuttene som feilet (:x5), mot 8 før.
-- Angre: samme kall med '*/5 * * * *' og '5-55/10 * * * *'.
select cron.alter_job(job_id := (select jobid from cron.job where jobname = 'epost-live'), schedule := '3-59/5 * * * *');
select cron.alter_job(job_id := (select jobid from cron.job where jobname = 'regnskap-live'), schedule := '9-59/10 * * * *');

-- fiken-bilag-vent står som den er (hvert minutt). Med tom kø gjør den bare ett oppslag (where exists …) og ingen
-- ting annet, og funksjonen regner i hele minutter (første henting 1 min etter sending, så hvert 2. minutt). Går
-- jobben hvert 2. minutt, glipper «2 minutter siden sist» på millisekunder og hentingen blir hvert 4. minutt – da
-- kommer bilaget senere inn i Regnskap enn Tor ba om 18.12.2026.
