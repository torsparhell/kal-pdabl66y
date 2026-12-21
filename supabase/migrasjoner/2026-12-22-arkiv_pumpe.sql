-- Arkiv: pumpa som holder indekseringen i gang (22.12.2026).
-- Hvorfor: kjeden i Edge-funksjonen dør når arbeideren blir drept på CPU-grensen (en tung PDF tar da med seg de andre
-- filene som leses i samme arbeider). Pumpa starter korte kall så lenge det ligger noe i køen, legger avbrutte filer
-- tilbake (høyst tre forsøk), og STOPPER når databasen passerer plassgrensa.
-- Bruk:  select arkiv.pumpe_start();   stopper seg selv når køen er tom eller plassen er brukt.   select arkiv.pumpe_stopp();
create or replace function arkiv.pumpe(samtidig int default 8, grense_mb int default 440)
returns text language plpgsql set search_path = '' as $$
declare aktive int; ko int; mb numeric; n int := 0;
begin
  update arkiv.dokument set status = case when forsok >= 3 then 'feil' else 'ko' end,
         feil = 'avbrutt (tid, minne eller CPU-grense i Edge)', rekkefolge = null, lagt_i_ko = now()
   where status = 'henter' and indeksert < now() - interval '150 seconds';
  select count(*) into ko from arkiv.dokument where status = 'ko';
  select count(*) into aktive from arkiv.dokument where status = 'henter' and indeksert > now() - interval '20 seconds';   -- eldre = trolig drept, opptar ikke plass
  mb := round(pg_database_size(current_database()) / 1048576.0, 1);
  if mb >= grense_mb then
    if not exists (select 1 from arkiv.dokument where status = 'henter') then
      insert into arkiv.kjoringslogg (handling, status, feil) values ('pumpe', 'stopp_plass', mb || ' MB, ' || ko || ' i kø');
      perform arkiv.pumpe_stopp();
    end if;
    return 'stopp: plass ' || mb || ' MB';
  end if;
  if ko = 0 then
    if not exists (select 1 from arkiv.dokument where status = 'henter') then
      insert into arkiv.kjoringslogg (handling, status, feil) values ('pumpe', 'ferdig', mb || ' MB');
      perform arkiv.pumpe_stopp();
    end if;
    return 'tom kø';
  end if;
  while n < least(samtidig - aktive, ko) loop
    perform arkiv.kjor(2);
    n := n + 1;
  end loop;
  return 'startet ' || n || ', aktive ' || aktive || ', kø ' || ko || ', ' || mb || ' MB';
end $$;

create or replace function arkiv.pumpe_stopp() returns void language sql set search_path = '' as $$
  select cron.unschedule(jobid) from cron.job where jobname = 'arkiv-pumpe';
$$;

create or replace function arkiv.pumpe_start(samtidig int default 8, grense_mb int default 440) returns bigint language sql set search_path = '' as $$
  select cron.schedule('arkiv-pumpe', '5 seconds', format('select arkiv.pumpe(%s, %s)', samtidig, grense_mb));
$$;

revoke all on function arkiv.pumpe(int, int), arkiv.pumpe_stopp(), arkiv.pumpe_start(int, int) from public, anon, authenticated;
