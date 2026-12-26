-- Kontrollrunden 26.12.2026 (funn 2026-12-26-kontroll-sletting-1): angre virket ikke for tabeller der id er «generated always as identity»
-- (regnskap_kort, nettside_utkast, brev_ehf_regler, gjoreliste_ring_svar, knapp_svar og 15 til): Postgres nektet å sette inn den lagrede id-en.
-- «overriding system value» lar den lagrede raden komme tilbake med samme id. Prøve: supabase/sikkerhet/angre-prove.sql.
-- De gamle utgavene ligger i backup.config_arkiv, id funksjon-backup.<navn>-for-20261226-k26.
create or replace function backup.angre_sletting(p_tabell text, p_etter timestamp with time zone)
 returns integer
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare r record; n int := 0; m int; d record; k text; foer text := coalesce(current_setting('gjoremal.gjenoppretter', true), '');
begin
  select * into d from backup.del_nokkel(p_tabell);
  -- 12.12.2026: bare kolonner som ikke er generated (mote_saker.sok, vaner_meldinger.har_bilde)
  k := backup.vanlige_kolonner(d.s, d.t);
  perform set_config('gjoremal.gjenoppretter', 'ja', true);
  -- 22.12.2026: innholdet i Elisabeths rader ligger i backup.endringslogg_elisabeth
  -- Slettet flere ganger siden da: den nyeste utgaven av raden først
  -- 26.12.2026: overriding system value, så rader med id «generated always as identity» også kommer tilbake
  for r in select coalesce(e.endret, x.endret) as endret from public.endringslogg e left join backup.endringslogg_elisabeth x on x.id = e.id
            where e.tabell = p_tabell and e.handling = 'DELETE' and e.at >= p_etter order by e.id desc
  loop
    execute format('insert into %I.%I (%s) overriding system value select %s from jsonb_populate_record(null::%I.%I, $1) on conflict do nothing', d.s, d.t, k, k, d.s, d.t) using r.endret;
    get diagnostics m = row_count;
    n := n + m;
  end loop;
  perform set_config('gjoremal.gjenoppretter', foer, true);
  return n;
end $function$;

create or replace function backup.gjenopprett_tabell(p_tabell text, p_tid timestamp with time zone)
 returns integer
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare v jsonb; n int; d record; k text; pk text; likt text; sett text; foer text := coalesce(current_setting('gjoremal.gjenoppretter', true), '');
begin
  select * into d from backup.del_nokkel(p_tabell);
  -- Bilder fra før 22.12.2026 der bare titlene ble med (tasks, wins, events, meetings), kan ikke brukes
  select rader into v from backup.oyeblikk
   where tabell = p_tabell and tatt <= p_tid and coalesce(jsonb_typeof(rader->0), 'object') = 'object' order by tatt desc limit 1;
  if v is null then raise exception 'Fant ikke noe bilde av % før %', p_tabell, p_tid; end if;
  perform backup.ta_oyeblikk('før gjenoppretting', p_tabell);
  k := backup.vanlige_kolonner(d.s, d.t);
  select string_agg(format('%I', a.attname), ',' order by a.attnum), string_agg(format('b.%1$I = m.%1$I', a.attname), ' and ' order by a.attnum) into pk, likt
    from pg_catalog.pg_index i join pg_catalog.pg_attribute a on a.attrelid = i.indrelid and a.attnum = any(i.indkey)
   where i.indrelid = format('%I.%I', d.s, d.t)::regclass and i.indisprimary;
  if pk is null then raise exception '% har ingen primærnøkkel', p_tabell; end if;
  -- 26.12.2026: en kolonne som er «generated always as identity» kan ikke oppdateres, bare settes inn (overriding system value)
  select string_agg(format('%1$I = excluded.%1$I', a.attname), ', ' order by a.attnum) into sett from pg_catalog.pg_attribute a
   where a.attrelid = format('%I.%I', d.s, d.t)::regclass and a.attnum > 0 and not a.attisdropped and a.attgenerated = '' and a.attidentity <> 'a'
     and not format('%I', a.attname) = any(string_to_array(pk, ','));
  perform set_config('gjoremal.gjenoppretter', 'ja', true);
  execute format('delete from %I.%I m where not exists (select 1 from jsonb_populate_recordset(null::%I.%I, $1) b where %s)', d.s, d.t, d.s, d.t, likt) using v;
  execute format('insert into %I.%I as m (%s) overriding system value select %s from jsonb_populate_recordset(null::%I.%I, $1) on conflict (%s) %s', d.s, d.t, k, k, d.s, d.t, pk,
    case when sett is null then 'do nothing' else format('do update set %s where to_jsonb(m.*) is distinct from to_jsonb(excluded.*)', sett) end) using v;
  perform set_config('gjoremal.gjenoppretter', foer, true);
  execute format('select count(*) from %I.%I', d.s, d.t) into n;
  return n;
end $function$;
