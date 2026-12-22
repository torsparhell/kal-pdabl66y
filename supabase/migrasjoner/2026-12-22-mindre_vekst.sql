-- Databasen vokser mot 500 MB (22.12.2026). Det som kuttes er mellomlagre og doble bilder – ikke noe Tor har laget.
-- 1) Øyeblikksbildene (backup.oyeblikk, 107 MB): brev_si, ctx og feiljakt_funn fikk et helt nytt bilde hver gang en SQL NEVNTE navnet
--    (15 bilder av ctx på et døgn). Nå bare når SQL-en faktisk endrer eller sletter tabellen. Ellers gjelder ett bilde per 20 timer,
--    og endringsloggen har hver radendring i mellomtiden, så angringen er like god.
--    Kalenderens og GitHubs mellomlagre (kalender_kjente, git_commits) tas bare i det daglige bildet.
do $m$
declare d text := pg_get_functiondef('backup.ta_oyeblikk(text,text)'::regprocedure);
  a constant text := 'if bytes > 256 * 1024 and not nevnt and siste > now() - interval ''20 hours'' then continue; end if;';
  b constant text := '      select max(o.tatt) into siste from backup.oyeblikk o where o.tabell = k;';
begin
  if (length(d) - length(replace(d, a, ''))) <> length(a) or (length(d) - length(replace(d, b, ''))) <> length(b) then raise exception 'ta_oyeblikk er ikke som ventet'; end if;
  d := replace(d, a, $t$-- 22.12.2026: unntaket gjelder bare når SQL-en endrer eller sletter selve tabellen, ikke når den bare nevner navnet
          if bytes > 256 * 1024 and siste > now() - interval '20 hours'
             and not (for_ddl and sporring ~ ('(alter|drop)\s+table\s[^;]*\m' || regexp_replace(lower(r.relname), '([^a-z0-9_])', '\\\1', 'g') || '\M')) then continue; end if;$t$);
  d := replace(d, b, b || $t$
      if p_grunn <> 'daglig' and siste is not null and k in ('kalender_kjente', 'git_commits') then continue; end if;   -- mellomlagre: bare daglig$t$);
  execute d;
end $m$;

-- 2) Rene mellomlagre ryddes hver natt. Konteksten i brev_si skrives ikke til endringsloggen (hverken når den lages eller fjernes);
--    slettes en rad, ligger hele raden der som før.
do $m$
declare d text := pg_get_functiondef('public.logg_endring()'::regprocedure);
  a constant text := 'and n.key not in (''updated_at'',''sist_sett'');'; b constant text := 'v_endret := to_jsonb(new) - ''updated_at'';';
begin
  if (length(d) - length(replace(d, a, ''))) <> length(a) or (length(d) - length(replace(d, b, ''))) <> length(b) then raise exception 'logg_endring er ikke som ventet'; end if;
  d := replace(d, a, 'and n.key not in (''updated_at'',''sist_sett'') and not (v_tab = ''brev_si'' and n.key = ''kontekst'');');
  d := replace(d, b, b || E'\n    if v_tab = ''brev_si'' then v_endret := v_endret - ''kontekst''; end if;   -- mellomlager, brukes i ett døgn');
  execute d;
end $m$;
create or replace function backup.rydd_mellomlagre() returns jsonb language plpgsql security definer set search_path to '' as $$
declare a int; b int;
begin
  -- Loggen over spørringer til Fiken (adresse og status, ikke innhold). Svarene leses med en gang; en runde er ferdig på minutter.
  delete from fiken.foresporsel where behandlet and sendt < now() - interval '7 days';
  get diagnostics a = row_count;
  -- Konteksten forhåndssvarene i Brev ble laget av, brukes bare i ett døgn (brev-si/index.ts). Raden og svaret beholdes.
  update public.brev_si set kontekst = null where forhand and kontekst is not null and laget < now() - interval '2 days';
  get diagnostics b = row_count;
  return jsonb_build_object('fiken_foresporsler', a, 'brev_kontekst', b);
end $$;
revoke all on function backup.rydd_mellomlagre() from public;
select cron.schedule('rydd-mellomlagre', '23 3 * * *', 'select backup.rydd_mellomlagre()');
-- 3) Endringsloggen krympes som øyeblikksbildene, når de store, gamle radene (regnskap_kobling m.fl., ikke logget lenger) er ute etter 7 dager
select cron.schedule('krymp-endringslogg', '40 3 29 * *', 'vacuum full public.endringslogg');
