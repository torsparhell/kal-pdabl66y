-- Sluttkontroll 22.12.2026 (slutt-server-1 og -2): angringen virket ikke for gjøremålene.
-- 1) Øyeblikksbildene av tasks, wins, events og meetings hadde bare TITLENE. Tabellene har en kolonne som heter t, og to_jsonb(t) ga
--    kolonnen, ikke raden. Endringsloggen (rad for rad, 7 dager) og nattkopien hadde hele tiden hele radene.
-- 2) gjenopprett_tabell slettet alle radene først. Da forsvant også det som henger på dem (mote_moter → alle sakene og dokumentene,
--    tasks → koblingene). Nå slettes bare rader som ikke er i bildet, resten settes tilbake der de står.
-- 3) angre_sletting av et gjøremål gikk gjennom sjekken for samme sak, så det kunne bli lagt på et annet i stedet for å komme tilbake.
--    Den telte det likevel som hentet. Nå slås sjekken av under angring, og tallet er det som faktisk kom tilbake.
do $m$
declare d text := pg_get_functiondef('backup.ta_oyeblikk(text,text)'::regprocedure);
  a constant text := 'select coalesce(jsonb_agg(to_jsonb(t)), ''''[]''''::jsonb) from %I.%I t';
begin
  if length(d) - length(replace(d, a, '')) <> length(a) then raise exception 'ta_oyeblikk er ikke som ventet'; end if;
  execute replace(d, a, 'select coalesce(jsonb_agg(to_jsonb(hele_raden.*)), ''''[]''''::jsonb) from %I.%I hele_raden');
end $m$;

create or replace function backup.angre_sletting(p_tabell text, p_etter timestamptz)
returns int language plpgsql security definer set search_path to '' as $$
declare r record; n int := 0; m int; d record; k text; foer text := coalesce(current_setting('gjoremal.gjenoppretter', true), '');
begin
  select * into d from backup.del_nokkel(p_tabell);
  -- 12.12.2026: bare kolonner som ikke er generated (mote_saker.sok, vaner_meldinger.har_bilde)
  k := backup.vanlige_kolonner(d.s, d.t);
  perform set_config('gjoremal.gjenoppretter', 'ja', true);
  -- 22.12.2026: innholdet i Elisabeths rader ligger i backup.endringslogg_elisabeth
  -- Slettet flere ganger siden da: den nyeste utgaven av raden først
  for r in select coalesce(e.endret, x.endret) as endret from public.endringslogg e left join backup.endringslogg_elisabeth x on x.id = e.id
            where e.tabell = p_tabell and e.handling = 'DELETE' and e.at >= p_etter order by e.id desc
  loop
    execute format('insert into %I.%I (%s) select %s from jsonb_populate_record(null::%I.%I, $1) on conflict do nothing', d.s, d.t, k, k, d.s, d.t) using r.endret;
    get diagnostics m = row_count;
    n := n + m;
  end loop;
  perform set_config('gjoremal.gjenoppretter', foer, true);
  return n;
end $$;

create or replace function backup.gjenopprett_tabell(p_tabell text, p_tid timestamptz)
returns int language plpgsql security definer set search_path to '' as $$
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
  select string_agg(format('%1$I = excluded.%1$I', a.attname), ', ' order by a.attnum) into sett from pg_catalog.pg_attribute a
   where a.attrelid = format('%I.%I', d.s, d.t)::regclass and a.attnum > 0 and not a.attisdropped and a.attgenerated = '' and not format('%I', a.attname) = any(string_to_array(pk, ','));
  perform set_config('gjoremal.gjenoppretter', 'ja', true);
  execute format('delete from %I.%I m where not exists (select 1 from jsonb_populate_recordset(null::%I.%I, $1) b where %s)', d.s, d.t, d.s, d.t, likt) using v;
  execute format('insert into %I.%I as m (%s) select %s from jsonb_populate_recordset(null::%I.%I, $1) on conflict (%s) %s', d.s, d.t, k, k, d.s, d.t, pk,
    case when sett is null then 'do nothing' else format('do update set %s where to_jsonb(m.*) is distinct from to_jsonb(excluded.*)', sett) end) using v;
  perform set_config('gjoremal.gjenoppretter', foer, true);
  execute format('select count(*) from %I.%I', d.s, d.t) into n;
  return n;
end $$;
revoke all on function backup.angre_sletting(text, timestamptz), backup.gjenopprett_tabell(text, timestamptz) from public, anon, authenticated;

-- Under gjenoppretting skal gjøremålet tilbake akkurat som det var
do $m$
declare d text := pg_get_functiondef('public.skip_duplicate_task()'::regprocedure);
  a constant text := E'begin\n  if coalesce(new.done, false) or coalesce(new.dropped, false) then return new; end if;';
begin
  if position('gjoremal.gjenoppretter' in d) > 0 then return; end if;
  if length(d) - length(replace(d, a, '')) <> length(a) then raise exception 'skip_duplicate_task er ikke som ventet'; end if;
  execute replace(d, a, E'begin\n  if coalesce(current_setting(''gjoremal.gjenoppretter'', true), '''') = ''ja'' then return new; end if;   -- angring og gjenoppretting (backup.*)' || substr(a, 6));
end $m$;

select backup.ta_oyeblikk('hele rader', x) from unnest(array['tasks', 'wins', 'events', 'meetings']) x;
