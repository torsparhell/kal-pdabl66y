-- Prøve av angringen i databasen (kontrollrunden 26.12.2026): kan en slettet rad hentes tilbake med oppskriften i supabase/README.md?
-- Lim hele fila inn i execute_sql («Supabase uten masing»), eller: psql -X -q -f supabase/sikkerhet/angre-prove.sql
-- Alt skjer i én transaksjon som rulles tilbake. Radene er oppdiktet (laget av kolonnetypene), ingen ekte rad røres, og Elisabeths tabeller er ikke med.
-- For hver tabell i public og budsjett med endringslogg: lag en rad, slett den, kjør backup.angre_sletting og sammenlign.
-- Så det samme for hver kobling som sletter videre (ON DELETE CASCADE): forelderen slettes, og begge hentes tilbake, forelderen først.
-- Svaret: ÅPENT = raden kom ikke tilbake som den var. «ikke prøvd» = det lot seg ikke lage en oppdiktet rad (regler i tabellen), ikke en feil i angringen.
begin;
set local statement_timeout = '110s';
create temp table svar (nr serial, tabell text, ok boolean, merknad text) on commit drop;

-- En oppdiktet rad: bare kolonnene som må ha en verdi, får en. Resten får standardverdien.
create function pg_temp.lag(t regclass, ekstra jsonb default '{}') returns jsonb language plpgsql as $f$
declare k record; rad jsonb := '{}'; v jsonb; kolonner text; ut jsonb;
begin
  for k in select a.attname, a.atttypid, ty.typcategory, ty.typname,
             (select format('select to_jsonb(%I) from %s limit 1', fa.attname, c.confrelid::regclass) from pg_constraint c
                join pg_attribute fa on fa.attrelid = c.confrelid and fa.attnum = c.confkey[1]
               where c.conrelid = t and c.contype = 'f' and c.conkey = array[a.attnum] limit 1) as fk,
             -- «slag in ('a','b')»: den første lovlige verdien
             (select to_jsonb((regexp_match(pg_get_constraintdef(c.oid), '''([^'']+)'''))[1]) from pg_constraint c
               where c.conrelid = t and c.contype = 'c' and c.conkey = array[a.attnum] limit 1) as lovlig
           from pg_attribute a join pg_type ty on ty.oid = a.atttypid
          where a.attrelid = t and a.attnum > 0 and not a.attisdropped and a.attgenerated = '' and a.attidentity = ''
            and a.attnotnull and not a.atthasdef and not ekstra ? a.attname::text
  loop
    if k.fk is not null then execute k.fk into v;
    else v := case when k.lovlig is not null and k.typcategory = 'S' then k.lovlig
                   when k.typname = 'uuid' then to_jsonb(gen_random_uuid())
                   when k.typname in ('json', 'jsonb') then '{}'::jsonb
                   when k.typcategory = 'S' then to_jsonb('k26-' || substr(md5(random()::text), 1, 12))
                   when k.typcategory = 'N' then to_jsonb(7654)
                   when k.typcategory = 'B' then to_jsonb(false)
                   when k.typcategory = 'D' then to_jsonb(now())
                   when k.typcategory = 'A' then '[]'::jsonb
                   when k.typcategory = 'E' then (select to_jsonb(enumlabel) from pg_enum where enumtypid = k.atttypid order by enumsortorder limit 1)
              end;
    end if;
    rad := rad || jsonb_build_object(k.attname, v);
  end loop;
  rad := rad || ekstra;
  if rad = '{}'::jsonb then
    execute format('insert into %s as x default values returning to_jsonb(x.*)', t) into ut;
  else
    select string_agg(format('%I', key), ',') into kolonner from jsonb_object_keys(rad) key;
    execute format('insert into %s as x (%s) select %s from jsonb_populate_record(null::%s, $1) returning to_jsonb(x.*)', t, kolonner, kolonner, t) using rad into ut;
  end if;
  return ut;
end $f$;

-- Vilkåret som finner raden igjen: primærnøkkelen, eller hele raden når tabellen ikke har noen.
create function pg_temp.hvor(t regclass) returns text language sql as $f$
  select coalesce((select string_agg(format('x.%1$I is not distinct from (jsonb_populate_record(null::%2$s, $1)).%1$I', a.attname, t), ' and ')
                     from pg_index i join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any(i.indkey) where i.indrelid = t and i.indisprimary),
                  'to_jsonb(x.*) = $1') $f$;

create function pg_temp.les(t regclass, rad jsonb) returns jsonb language plpgsql as $f$
declare ut jsonb;
begin
  execute format('select to_jsonb(x.*) from %s x where %s', t, pg_temp.hvor(t)) using rad into ut;
  return ut;
end $f$;

create function pg_temp.ulike(a jsonb, b jsonb) returns text language sql as $f$
  select case when b is null then 'raden kom ikke tilbake' else 'ulike kolonner: ' || (select string_agg(key, ', ') from jsonb_each(a) x where x.value is distinct from b->x.key) end $f$;

create temp view med_logg as
  select c.oid, c.oid::regclass as t, backup.nokkel(n.nspname, c.relname) as nokkel
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where c.relkind = 'r' and n.nspname in ('public', 'budsjett') and c.relname <> 'endringslogg'
     and c.relname !~ '^(elisabeth_|vaner_|trening_|symptomer_|hard75_|e[0-9]+_)'      -- Elisabeths: røres aldri
     and exists (select 1 from pg_trigger g where g.tgrelid = c.oid and not g.tgisinternal and g.tgfoid = 'public.logg_endring'::regproc
                    and g.tgenabled <> 'D' and (g.tgtype & 8) <> 0);

-- ===== 1. Én slettet rad per tabell =====
do $$
declare r record; foer jsonb; etter jsonb; n int; laget boolean;
begin
  for r in select * from med_logg order by nokkel loop
    laget := false;
    begin
      foer := pg_temp.les(r.t, pg_temp.lag(r.t));
      if foer is null then raise exception 'raden ble ikke lagret (en regel i tabellen tok den)'; end if;
      laget := true;
      execute format('delete from %s x where %s', r.t, pg_temp.hvor(r.t)) using foer;
      get diagnostics n = row_count;
      if n <> 1 then raise exception 'slettet % rader, ventet 1', n; end if;
      perform backup.angre_sletting(r.nokkel, now());
      etter := pg_temp.les(r.t, foer);
      insert into svar (tabell, ok, merknad) values (r.nokkel, etter is not distinct from foer, case when etter is distinct from foer then pg_temp.ulike(foer, etter) end);
    exception when others then
      insert into svar (tabell, ok, merknad) values (r.nokkel, case when laget then false end, left(sqlerrm, 200));
    end;
  end loop;
end $$;

-- ===== 2. Sletting som går videre (ON DELETE CASCADE) =====
do $$
declare r record; f jsonb; b jsonb; f2 jsonb; b2 jsonb; laget boolean;
begin
  for r in select p.t as forelder, p.nokkel as fn, c.t as barn, c.nokkel as bn, ba.attname::text as kol, fa.attname::text as ref
             from pg_constraint k join med_logg p on p.oid = k.confrelid join med_logg c on c.oid = k.conrelid
             join pg_attribute ba on ba.attrelid = k.conrelid and ba.attnum = k.conkey[1]
             join pg_attribute fa on fa.attrelid = k.confrelid and fa.attnum = k.confkey[1]
            where k.contype = 'f' and k.confdeltype = 'c' and array_length(k.conkey, 1) = 1 order by 2, 4
  loop
    laget := false;
    begin
      f := pg_temp.les(r.forelder, pg_temp.lag(r.forelder));
      b := pg_temp.les(r.barn, pg_temp.lag(r.barn, jsonb_build_object(r.kol, f->r.ref)));
      if f is null or b is null then raise exception 'radene ble ikke lagret'; end if;
      laget := true;
      execute format('delete from %s x where %s', r.forelder, pg_temp.hvor(r.forelder)) using f;
      if pg_temp.les(r.barn, b) is not null then raise exception 'barnet ble ikke slettet med forelderen'; end if;
      perform backup.angre_sletting(r.fn, now());
      perform backup.angre_sletting(r.bn, now());
      f2 := pg_temp.les(r.forelder, f); b2 := pg_temp.les(r.barn, b);
      insert into svar (tabell, ok, merknad) values (r.fn || ' → ' || r.bn, f2 is not distinct from f and b2 is not distinct from b,
        case when f2 is distinct from f then 'forelder: ' || pg_temp.ulike(f, f2) when b2 is distinct from b then 'barn: ' || pg_temp.ulike(b, b2) end);
    exception when others then
      insert into svar (tabell, ok, merknad) values (r.fn || ' → ' || r.bn, case when laget then false end, left(sqlerrm, 200));
    end;
  end loop;
end $$;

-- ===== 3. Hel tabell tilbake fra et øyeblikksbilde, for tabellene der databasen lager nummeret selv =====
do $$
declare r record; foer jsonb; etter jsonb; laget boolean;
begin
  for r in select m.* from med_logg m where pg_total_relation_size(m.oid) < 2 * 1024 * 1024 and m.nokkel <> 'krasjrapporter'      -- har en sperre mot mange rader på én gang
              and exists (select 1 from pg_attribute a where a.attrelid = m.oid and a.attidentity = 'a' and not a.attisdropped)
              and exists (select 1 from pg_index i where i.indrelid = m.oid and i.indisprimary) order by nokkel
  loop
    laget := false;
    begin
      foer := pg_temp.les(r.t, pg_temp.lag(r.t));
      if foer is null then raise exception 'raden ble ikke lagret'; end if;
      laget := true;
      perform backup.ta_oyeblikk('prøve', r.nokkel);
      execute format('delete from %s x where %s', r.t, pg_temp.hvor(r.t)) using foer;
      perform backup.gjenopprett_tabell(r.nokkel, clock_timestamp());
      etter := pg_temp.les(r.t, foer);
      insert into svar (tabell, ok, merknad) values ('hel tabell: ' || r.nokkel, etter is not distinct from foer, case when etter is distinct from foer then pg_temp.ulike(foer, etter) end);
    exception when others then
      insert into svar (tabell, ok, merknad) values ('hel tabell: ' || r.nokkel, case when laget then false end, left(sqlerrm, 200));
    end;
  end loop;
end $$;

-- Bare tabellnavn og feilmeldinger, aldri innhold.
select case when ok then 'ok' when ok is null then 'ikke prøvd' else 'ÅPENT' end resultat, count(*) antall,
       string_agg(tabell || coalesce(' (' || merknad || ')', ''), E'\n' order by nr) filter (where ok is not true) hvilke
  from svar group by 1 order by 1;
rollback;
