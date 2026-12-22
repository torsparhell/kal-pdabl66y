-- Tor 22.12.2026 kl. 09:01: «rett dagsmålet slik du beskriver». Kontroll 22.12.2026 (migreringen heter dagsmal_husarbeid_en_gang). Dagsmålet på serveren regnes likt med appene:
-- 1) gjoreliste_status() talte husarbeid to ganger: «ut» fikk med husarbeid_gjort() 15.12, men dagsmal_lose()->'oppgaver' hadde
--    det fra før. 18.12 ga det 45 i stedet for 38 unna, 19.12 21 i stedet for 13. Serveren kunne derfor sette dagsmålet som nådd for
--    tidlig (config «dagsmal-nadd», som gjør nye oppgaver til morgendagens), og tallet på app-ikonet ble for lavt.
-- 2) «Lagt bort» (wins utsatt-*) teller som én unna i dagsmålet i appene (Tor 19.12.2026), men gikk her inn som løse poeng.
--    Nå én hver, også i _brev_poeng_status(). Fortsatt ikke i ajour.
-- 3) dagsmal_beregn() regnet snittet av løse poeng med hjemme-bonusen og «lagt bort», som ikke teller som løse poeng noe sted.
-- Ajour, inn, åpne og netto er uendret. Endringene gjøres i den gjeldende teksten og stopper hvis den ikke er som ventet.
-- Angre: bytt om «fra» og «til» under og kjør på nytt.
do $m$
declare
  r record; d text;
begin
  -- gjoreliste_status endres i flere steg og er først gyldig etter det siste; den prøves til slutt
  set local check_function_bodies = off;
  for r in select * from (values
    ('dagsmal_lose', '^(spill-|brev-svar-|chore-|hjemme-)', '^(spill-|utsatt-|brev-svar-|chore-|hjemme-)'),
    ('dagsmal_beregn', '^(spill-|brev-svar-|chore-)', '^(spill-|utsatt-|brev-svar-|chore-|hjemme-)'),
    ('_brev_poeng_status', '(select count(*) from w where id like ''brev-svar-%'')',
       '(select count(*) from w where id like ''brev-svar-%'' or id like ''utsatt-%'')'),
    ('gjoreliste_status', 'from p, k, idag, sum7, apne, innst, lose, mal', 'from p, k, idag, sum7, apne, innst, lose, mal, unna'),
    ('gjoreliste_status', 'lose as (select public.dagsmal_lose(p.dag) j from p),',
       'lose as (select public.dagsmal_lose(p.dag) j from p),
-- Unna i dagsmålet, likt appene: husarbeid én gang (er med både i ut og i lose), «lagt bort» som én hver (wins utsatt-*)
unna as (select idag.ut - idag.bort + (lose.j->>''oppgaver'')::int - (lose.j->>''husarbeid'')::int
           + (select count(*) from public.wins w where w.d = p.dag and w.id like ''utsatt-%'') n from idag, lose, p),'),
    ('gjoreliste_status', '''lukket'', idag.ut + (lose.j->>''oppgaver'')::int,', '''lukket'', unna.n,'),
    ('gjoreliste_status', 'mal.m - (idag.ut - idag.bort + (lose.j->>''oppgaver'')::int)', 'mal.m - unna.n')
  ) v(navn, fra, til) loop
    select pg_get_functiondef(p.oid) into strict d from pg_proc p
      where p.pronamespace = 'public'::regnamespace and p.proname = r.navn;
    if (length(d) - length(replace(d, r.fra, ''))) / length(r.fra) <> 1 then
      raise exception '% er ikke som ventet: «%»', r.navn, r.fra;
    end if;
    execute replace(d, r.fra, r.til);
  end loop;
  perform public.gjoreliste_status();
end $m$;
