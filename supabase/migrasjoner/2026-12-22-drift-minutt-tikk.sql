-- Drift 22.12.2026 (feiljakt yt-supabase-2): planlagte jobber gikk ca. 12 000 ganger i døgnet, og hver kjøring gir én ny rad
-- og fire oppdateringer i cron.job_run_details. Ni av jobbene som gikk hvert minutt eller annethvert minutt, er nå deler av
-- ÉN jobb, «minutt-tikk». Takten er den samme som før for hver del; det er bare antall cron-kjøringer som går ned
-- (10 080 -> 1 440 i døgnet for disse ni). brev-push er IKKE med: «Send senere» skal gå på minuttet og har egen jobb.
--
-- Hver del har egen feilfanging, så én del som feiler, stopper ikke de andre. Feilen føres i public.cron_tikk_feil, og
-- feiljakt_vakt melder den som før («cron-<delnavn>»). Gamle jobber: backup.config_arkiv,
-- id 'cron-jobber-for-2026-12-22-rett-oppsett-db'. Ny minutt-sjekk: legg den inn som en del her – ikke en ny cron-jobb.

create table if not exists public.cron_tikk_feil (
  id bigint generated always as identity primary key,
  tid timestamptz not null default now(),
  del text not null,
  feil text
);
alter table public.cron_tikk_feil enable row level security;
drop policy if exists owner_all on public.cron_tikk_feil;
create policy owner_all on public.cron_tikk_feil for all using (public.is_owner()) with check (public.is_owner());
revoke all on public.cron_tikk_feil from anon;

-- Én del av minutt-tikket. p_del = 'sql' tar alle delene uten nettkall; hver del med nettkall kjøres for seg, så prosedyren
-- minutt_tikk_kjor() kan spre dem i tid (se under).
drop function if exists public.minutt_tikk();
create or replace function public.minutt_tikk(p_del text default 'sql', p_minutt int default null)
returns text language plpgsql security definer set search_path to '' as $function$
declare
  m int := coalesce(p_minutt, extract(minute from now())::int);
  rolle text := coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb->>'role', '');
  n_feil int := 0;
begin
  -- bare databasen selv (cron) – aldri via API-et
  if rolle in ('anon', 'authenticated') then raise exception 'minutt_tikk kan bare kjøres av databasen'; end if;

  if p_del = 'sql' then
    -- ── hvert minutt ──
  begin  -- planlagt-tikk: starter de planlagte kjøringene på GitHub
    perform public.planlagt_tikk();
  exception when others then
    insert into public.cron_tikk_feil (del, feil) values ('planlagt-tikk', left(sqlerrm, 500)); n_feil := n_feil + 1;
  end;

  begin  -- fiken-bilag-vent: bilag sendt til Fiken fra Brev skal ligge klart i Regnskap
    if exists (select 1 from innsamling.fiken_bilag_vent where ferdig is null) then
      perform innsamling.fiken_bilag_sjekk();
    end if;
  exception when others then
    insert into public.cron_tikk_feil (del, feil) values ('fiken-bilag-vent', left(sqlerrm, 500)); n_feil := n_feil + 1;
  end;

  begin  -- regnskap-koble
    perform public.regnskap_koble_ved_behov();
  exception when others then
    insert into public.cron_tikk_feil (del, feil) values ('regnskap-koble', left(sqlerrm, 500)); n_feil := n_feil + 1;
  end;

    if m % 2 = 1 then   -- oddetallsminutter (var «1-59/2 * * * *»)
    begin  -- brev-si-forhand
      perform innsamling.brev_si_forhand();
    exception when others then
      insert into public.cron_tikk_feil (del, feil) values ('brev-si-forhand', left(sqlerrm, 500)); n_feil := n_feil + 1;
    end;
    end if;
    if m = 7 then delete from public.cron_tikk_feil where tid < now() - interval '30 days'; end if;
  end if;

  -- ── deler med nettkall: én om gangen ──
  if p_del = 'innboks-skann-epost' and m % 2 = 1 then
    begin  -- innboks-skann-epost: les nye e-postvedlegg (bare når noe venter)
      if exists (select 1 from innsamling.vedlegg v left join public.regnskap_vedlegg_vurdering r on r.vedlegg_id = v.id
                  where v.mime ~* 'pdf|image' and coalesce(v.storrelse, 0) <= 4500000 and v.sti is not null
                    and ((length(regexp_replace(coalesce(v.tekst, ''), '<!--.*?-->', '', 'g')) < 40
                          and (v.ki_lest is null or (v.ki_feil is not null and v.ki_lest <= now() - interval '1 hour' and v.laget >= now() - interval '3 days'))
                          and (r.hjemme or (r.vedlegg_id is null and v.laget >= now() - interval '3 days' and coalesce(v.storrelse, 0) > 30000)))
                         or (v.sha256 is null and r.hjemme and (v.ki_feil is null or v.ki_lest <= now() - interval '1 day')))) then
        perform net.http_post(url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/innboks-skann',
          body := '{"modus":"epost","maks":15}'::jsonb,
          headers := jsonb_build_object('content-type','application/json','x-nokkel',(select decrypted_secret from vault.decrypted_secrets where name='innboks_rydd')),
          timeout_milliseconds := 150000);
      end if;
    exception when others then
      insert into public.cron_tikk_feil (del, feil) values ('innboks-skann-epost', left(sqlerrm, 500)); n_feil := n_feil + 1;
    end;
  end if;
  if p_del = 'brev-spam' and m % 2 = 0 then
    begin  -- brev-spam
      perform net.http_post(url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/brev-spam',
        headers := jsonb_build_object('content-type','application/json','x-brev-push',(select decrypted_secret from vault.decrypted_secrets where name='brev_push_cron')),
        body := '{}'::jsonb, timeout_milliseconds := 110000);
    exception when others then
      insert into public.cron_tikk_feil (del, feil) values ('brev-spam', left(sqlerrm, 500)); n_feil := n_feil + 1;
    end;
  end if;
  if p_del = 'teller-innboks' and m % 2 = 0 then
    begin  -- teller-innboks
      perform net.http_post(url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/teller-innboks',
        headers := jsonb_build_object('content-type','application/json','x-brev-push',(select decrypted_secret from vault.decrypted_secrets where name='brev_push_cron')),
        body := '{}'::jsonb, timeout_milliseconds := 30000);
    exception when others then
      insert into public.cron_tikk_feil (del, feil) values ('teller-innboks', left(sqlerrm, 500)); n_feil := n_feil + 1;
    end;
  end if;
  if p_del = 'innboks-skann-time' and m % 2 = 0 then
    begin  -- innboks-skann-time: les nye bilag i Fiken-innboksen (bare når noe venter)
      if exists (select 1 from fiken.innboks i where i.borte_siden is null
                  and not exists (select 1 from fiken.innboks_skann s where s.document_id = i.document_id)) then
        perform net.http_post(url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/innboks-skann',
          body := '{"modus":"innboks","maks":15}'::jsonb,
          headers := jsonb_build_object('content-type','application/json','x-nokkel',(select decrypted_secret from vault.decrypted_secrets where name='innboks_rydd')),
          timeout_milliseconds := 150000);
      end if;
    exception when others then
      insert into public.cron_tikk_feil (del, feil) values ('innboks-skann-time', left(sqlerrm, 500)); n_feil := n_feil + 1;
    end;
  end if;
  if p_del = 'fiken-les' then
  begin  -- fiken-les (sist, så låsen slippes med en gang tikket er ferdig)
    if pg_try_advisory_xact_lock(hashtext('fiken.les'))
       and (exists (select 1 from fiken.foresporsel where not behandlet) or exists (select 1 from fiken.ko)) then
      perform fiken.les();
    end if;
  exception when others then
    insert into public.cron_tikk_feil (del, feil) values ('fiken-les', left(sqlerrm, 500)); n_feil := n_feil + 1;
  end;
  end if;

  return case when n_feil = 0 then 'ok' else n_feil || ' del(er) feilet – se cron_tikk_feil' end;
end $function$;

revoke all on function public.minutt_tikk(text, int) from public, anon, authenticated;

-- Nettkallene spres i tid (22.12.2026, feiljakt yt-supabase-5): pg_net sender alt som er lagt i kø i samme transaksjon, i samme
-- sekund, og navneoppslaget (DNS) hang når brev-push og tre kall fra tikket startet i sekund :00 – 3–8 tidsavbrudd i timen.
-- Prosedyren avslutter transaksjonen (commit) etter hver del og venter to sekunder før neste nettkall:
-- :00 SQL-delene (og brev-push i sin egen jobb), :02 første nettkall, :04, :06, og til slutt fiken-les.
-- Den må være en vanlig prosedyre (ikke security definer, ingen SET) for å få lov til å gjøre commit; cron kjører den som postgres.
create or replace procedure public.minutt_tikk_kjor()
language plpgsql as $prosedyre$
declare m int := extract(minute from clock_timestamp())::int; d text;
begin
  perform public.minutt_tikk('sql', m);
  commit;
  foreach d in array (case when m % 2 = 1 then array['innboks-skann-epost', 'fiken-les']
                           else array['brev-spam', 'teller-innboks', 'innboks-skann-time', 'fiken-les'] end) loop
    perform pg_catalog.pg_sleep(2);
    perform public.minutt_tikk(d, m);
    commit;
  end loop;
end $prosedyre$;
revoke all on procedure public.minutt_tikk_kjor() from public, anon, authenticated;

-- Bytt jobbene: ni ut, én inn.
select cron.unschedule(jobname) from cron.job
 where jobname in ('planlagt-tikk', 'fiken-bilag-vent', 'regnskap-koble', 'fiken-les', 'brev-si-forhand',
                   'innboks-skann-epost', 'brev-spam', 'teller-innboks', 'innboks-skann-time');
select cron.schedule('minutt-tikk', '* * * * *', 'call public.minutt_tikk_kjor()');

-- cron.job_run_details: ryddejobben (3 dager) var laget 21.12 og hadde aldri gått. Beholdes, men kjøres nå hver 6. time.
select cron.schedule('rydd-cron-historikk', '17 */6 * * *', $$delete from cron.job_run_details where end_time < now() - interval '3 days'$$);

-- feiljakt_vakt (punkt 3) og dbhelse_status: ta med delene i minutt-tikket som har feilet.
do $$
declare d text; ny text;
begin
  select pg_get_functiondef('public.feiljakt_vakt()'::regprocedure) into d;
  if d not like '%cron_tikk_feil%' then
    ny := replace(d, E'  -- 4) Krasj og heng fra appene',
      E'  -- 3b) Deler av minutt-tikket som har feilet (22.12.2026: ni minuttjobber er slått sammen til én; feilene føres i cron_tikk_feil)\n'
      || E'  for r in select t.del, count(*) feil, max(t.feil) msg from public.cron_tikk_feil t where t.tid > now() - interval ''24 hours'' group by 1 loop\n'
      || E'    perform feiljakt_meld(''cron-'' || r.del, ''hoy'', format(''Databasejobben %s (del av minutt-tikk) feilet %s ganger siste døgn: %s'', r.del, r.feil, r.msg));\n'
      || E'    funn := funn + 1;\n'
      || E'  end loop;\n\n'
      || E'  -- 4) Krasj og heng fra appene');
    if ny = d then raise exception 'fant ikke stedet i feiljakt_vakt'; end if;
    execute ny;
  end if;
  select pg_get_functiondef('public.dbhelse_status()'::regprocedure) into d;
  if d not like '%cron_tikk_feil%' then
    ny := replace(d, E'    ''cron_feil_7d'',',
      E'    ''tikk_feil_7d'', (select coalesce(jsonb_object_agg(del, n),''{}''::jsonb) from (\n'
      || E'        select del, count(*) n from public.cron_tikk_feil where tid > now()-interval ''7 days'' group by 1) t),\n'
      || E'    ''cron_feil_7d'',');
    if ny = d then raise exception 'fant ikke stedet i dbhelse_status'; end if;
    execute ny;
  end if;
end $$;

-- Plassen etter gamle øyeblikksbilder gis ikke tilbake av seg selv (Postgres bruker den om igjen, men fila krymper ikke).
-- Én gang i måneden, natt til den 25. kl. 03:30 UTC, pakkes backup.oyeblikk (låser bare den tabellen noen sekunder).
-- Første gang 25.12.2026 – da er bildene fra før 22.12 gått ut på tid (3 dager).
select cron.schedule('krymp-backup', '30 3 25 * *', 'vacuum full backup.oyeblikk');
