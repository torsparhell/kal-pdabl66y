-- Endringsloggen og angre-vernet slik de er i databasen 23.12.2026 (avskrift av funksjonene, uten data). Uten dette så prøvene aldri at en ny
-- tabell får logging av seg selv, og at det hun velger da kan leses av Tor og kjøringene.
alter role kjoring bypassrls;
create schema backup; revoke all on schema backup from public;
create table public.endringslogg (id bigint generated always as identity primary key, at timestamptz not null default now(), tabell text, rad_id text, handling text, aktor text, epost text, endret jsonb);
create table backup.oyeblikk (id bigint generated always as identity primary key, tatt timestamptz not null default now(), grunn text, tabell text, rader jsonb);
create table backup.endringslogg_elisabeth (id bigint primary key, at timestamptz not null, tabell text not null, handling text not null, endret jsonb);
create table public.forrige_kjoring (startet timestamptz);
CREATE OR REPLACE FUNCTION backup.nokkel(s name, t name)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'backup', 'public'
AS $function$ select case when s = 'public' then t::text else s || '.' || t end $function$
;

CREATE OR REPLACE FUNCTION backup.brukerskjema()
 RETURNS SETOF name
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select nspname from pg_namespace
   where nspname not like 'pg\_%' and nspname not in
     ('information_schema','backup','auth','storage','realtime','supabase_functions','extensions',
      'graphql','graphql_public','pgsodium','pgsodium_masks','vault','net','cron',
      'supabase_migrations','pgbouncer','_realtime','_analytics','innsamling','fiken','arkiv')
$function$
;

CREATE OR REPLACE FUNCTION backup.skill_ut_elisabeth()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  insert into backup.endringslogg_elisabeth (id, at, tabell, handling, endret) values (new.id, new.at, new.tabell, new.handling, new.endret);
  new.endret := null;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.logg_endring()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  claims jsonb := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
  v_aktor text := case
    when claims is null then 'claude'
    when claims->>'role' = 'authenticated' then 'tor'
    else 'tody-skript' end;
  v_endret jsonb; v_id text;
  v_tab text := case when tg_table_schema = 'public' then tg_table_name else tg_table_schema || '.' || tg_table_name end;
begin
  if tg_op = 'UPDATE' then
    -- sist_sett er et «livstegn» som Almanakk-synken skriver på hver rad hver runde (19.12.2026: 109 000 loggrader/døgn) – ikke en ekte endring
    select jsonb_object_agg(n.key,
             case when octet_length(n.value::text) > 2000
                  then jsonb_build_object('fra', o.value, 'til_utelatt_tegn', octet_length(n.value::text))
                  else jsonb_build_object('fra', o.value, 'til', n.value) end) into v_endret
      from jsonb_each(to_jsonb(new)) n join jsonb_each(to_jsonb(old)) o using (key)
     where n.value is distinct from o.value and n.key not in ('updated_at','sist_sett') and not (v_tab = 'brev_si' and n.key = 'kontekst');
    if v_endret is null then return null; end if;
    v_id := coalesce(to_jsonb(new)->>'id', to_jsonb(new)->>'k', (to_jsonb(new)->>'kategori_id') || ' ' || (to_jsonb(new)->>'maned'));
  elsif tg_op = 'INSERT' then
    v_endret := to_jsonb(new) - 'updated_at';
    if v_tab = 'brev_si' then v_endret := v_endret - 'kontekst'; end if;   -- mellomlager, brukes i ett døgn
    v_id := coalesce(to_jsonb(new)->>'id', to_jsonb(new)->>'k', (to_jsonb(new)->>'kategori_id') || ' ' || (to_jsonb(new)->>'maned'));
  else
    v_endret := to_jsonb(old);
    v_id := coalesce(to_jsonb(old)->>'id', to_jsonb(old)->>'k', (to_jsonb(old)->>'kategori_id') || ' ' || (to_jsonb(old)->>'maned'));
  end if;
  insert into public.endringslogg (tabell, rad_id, handling, aktor, epost, endret)
  values (v_tab, v_id, tg_op, v_aktor, claims->>'email', v_endret);
  return null;
end; $function$
;

CREATE OR REPLACE FUNCTION backup.ta_oyeblikk(p_grunn text DEFAULT 'planlagt'::text, p_tabell text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r record; n int := 0; v jsonb; k text; stor boolean; forrige text;
  bytes bigint; siste timestamptz; har_logg boolean; nevnt boolean;
  for_ddl boolean := p_grunn like 'før %' and p_tabell is null;
  sporring text := lower(coalesce(current_query(), ''));
  noen_nevnt boolean := false; sist_endret jsonb;
begin
  if for_ddl then
    select exists (select 1 from pg_class c join pg_namespace s on s.oid = c.relnamespace
                    where s.nspname in (select backup.brukerskjema()) and c.relkind = 'r'
                      and sporring ~ ('\m' || regexp_replace(lower(c.relname), '([^a-z0-9_])', '\\\1', 'g') || '\M'))
      into noen_nevnt;
  end if;
  for r in select s.nspname, c.relname, c.oid from pg_class c join pg_namespace s on s.oid = c.relnamespace
           where s.nspname in (select backup.brukerskjema()) and c.relkind = 'r'
             and not (s.nspname = 'public' and c.relname in ('endringslogg', 'elisabeth_husk'))
  loop
    k := backup.nokkel(r.nspname, r.relname);
    if p_tabell is not null and k <> p_tabell then continue; end if;
    bytes := pg_total_relation_size(r.oid);
    stor := bytes > 2 * 1024 * 1024;
    if p_tabell is null then
      nevnt := for_ddl and noen_nevnt
               and sporring ~ ('\m' || regexp_replace(lower(r.relname), '([^a-z0-9_])', '\\\1', 'g') || '\M');
      if for_ddl and noen_nevnt and not nevnt then continue; end if;
      select max(o.tatt) into siste from backup.oyeblikk o where o.tabell = k;
      if p_grunn <> 'daglig' and siste is not null and k in ('kalender_kjente', 'git_commits') then continue; end if;   -- mellomlagre: bare daglig
      if stor then
        if p_grunn = 'planlagt' then continue; end if;
        if for_ddl and siste > now() - interval '6 hours' then continue; end if;
      end if;
      if p_grunn <> 'daglig' and siste is not null then
        har_logg := exists (select 1 from pg_trigger t where t.tgrelid = r.oid and not t.tgisinternal
                             and t.tgfoid = 'public.logg_endring'::regproc and t.tgenabled <> 'D');
        if har_logg then
          -- ingen radendring i loggen siden forrige bilde: ikke les tabellen
          -- (ett oppslag i loggen for alle tabellene, hentet første gang det trengs – ikke ett per tabell)
          if sist_endret is null then
            select coalesce(jsonb_object_agg(x.tabell, x.m), '{}'::jsonb) into sist_endret
              from (select e.tabell, max(e.at) m from public.endringslogg e where e.at > now() - interval '4 days' group by 1) x;
          end if;
          if siste > now() - interval '4 days' and coalesce((sist_endret->>k)::timestamptz, '-infinity') <= siste then continue; end if;
          -- stor, ofte endret tabell: høyst ett bilde per 20 timer; endringsloggen har resten rad for rad
          -- 22.12.2026: unntaket gjelder bare når SQL-en endrer eller sletter selve tabellen, ikke når den bare nevner navnet
          if bytes > 256 * 1024 and siste > now() - interval '20 hours'
             and not (for_ddl and sporring ~ ('(alter|drop)\s+table\s[^;]*\m' || regexp_replace(lower(r.relname), '([^a-z0-9_])', '\\\1', 'g') || '\M')) then continue; end if;
        end if;
      end if;
    end if;
    execute format('select coalesce(jsonb_agg(to_jsonb(hele_raden.*)), ''[]''::jsonb) from %I.%I hele_raden', r.nspname, r.relname) into v;
    -- 12.12.2026 (feiljakt db-storrelse): hopp over tabellen når innholdet er likt siste øyeblikksbilde
    select md5(o.rader::text) into forrige from backup.oyeblikk o where o.tabell = k order by o.tatt desc limit 1;
    if forrige is not null and forrige = md5(v::text) then continue; end if;
    insert into backup.oyeblikk (grunn, tabell, rader) values (p_grunn, k, v);
    n := n + 1;
  end loop;
  if p_grunn in ('planlagt', 'daglig') then
    -- Tor 4.12.2026: trenger lite angre-historikk – 3 dager (store tabeller 2 dager), og endringsloggen 7 dager
    delete from backup.oyeblikk where tatt < now() - interval '3 days';
    delete from public.endringslogg where at < now() - interval '7 days';
    delete from backup.oyeblikk o where tatt < now() - interval '2 days'
       and octet_length(o.rader::text) > 2 * 1024 * 1024;
  end if;
  return n;
end $function$
;

CREATE OR REPLACE FUNCTION backup.foer_truncate()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin perform backup.ta_oyeblikk('truncate', backup.nokkel(tg_table_schema, tg_table_name)); return null; end $function$
;

CREATE OR REPLACE FUNCTION backup.koble_vern()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r record;
begin
  for r in select c.oid, s.nspname, c.relname from pg_class c join pg_namespace s on s.oid = c.relnamespace
           where s.nspname in (select backup.brukerskjema()) and c.relkind = 'r'
             and not (s.nspname = 'public' and c.relname = 'endringslogg')
             -- Puls- og synktabeller (gjennomgang 21.12.2026): ca. 55 000 loggrader i uka uten angre-verdi. Øyeblikksbildene dekker dem.
             and not (s.nspname = 'public' and c.relname in ('elisabeth_husk', 'brev_push_laas', 'regnskap_kobling', 'regnskap_uten_betaling'))
  loop
    if not exists (select 1 from pg_trigger t where t.tgrelid = r.oid and not t.tgisinternal
                   and t.tgfoid = 'public.logg_endring'::regproc) then
      execute format('create trigger %I after insert or update or delete on %I.%I for each row execute function public.logg_endring()', r.relname || '_logg', r.nspname, r.relname);
    end if;
    if not exists (select 1 from pg_trigger t where t.tgrelid = r.oid and t.tgname = r.relname || '_truncvern') then
      execute format('create trigger %I before truncate on %I.%I for each statement execute function backup.foer_truncate()', r.relname || '_truncvern', r.nspname, r.relname);
    end if;
  end loop;
end $function$
;

CREATE OR REPLACE FUNCTION backup.etter_ddl()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform backup.koble_vern();
exception when others then null;
end $function$
;

CREATE OR REPLACE FUNCTION backup.foer_ddl()
 RETURNS event_trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform backup.ta_oyeblikk('før ' || lower(tg_tag));
exception when others then null;
end $function$
;
create trigger skill_ut_elisabeth before insert on public.endringslogg for each row when (new.tabell = any (array['vaner_data'::text, 'trening_data'::text, 'vaner_meldinger'::text, 'trening_meldinger'::text, 'elisabeth_onsker'::text, 'vaner_oppsett'::text]) and new.endret is not null) execute function backup.skill_ut_elisabeth();
alter table public.endringslogg enable row level security; grant all on public.endringslogg to authenticated; grant select on public.endringslogg to kjoring;
create policy owner_all on public.endringslogg for all to authenticated using (is_owner() and tabell <> all (array['vaner_data'::text, 'trening_data'::text, 'vaner_meldinger'::text, 'trening_meldinger'::text, 'elisabeth_onsker'::text, 'vaner_oppsett'::text])) with check (is_owner() and tabell <> all (array['vaner_data'::text, 'trening_data'::text, 'vaner_meldinger'::text, 'trening_meldinger'::text, 'elisabeth_onsker'::text, 'vaner_oppsett'::text]));
create view public.tors_endringer with (security_invoker=on) as select id, at, tabell, rad_id, handling, aktor, epost, endret from public.endringslogg e
  where aktor = 'tor' and tabell <> all (array['vaner_data'::text, 'trening_data'::text, 'vaner_meldinger'::text, 'trening_meldinger'::text, 'elisabeth_onsker'::text, 'vaner_oppsett'::text]) and at > coalesce((select startet from public.forrige_kjoring), now() - interval '1 day') order by at;
select backup.koble_vern();
create event trigger backup_foer_ddl on ddl_command_start when tag in ('DROP TABLE', 'ALTER TABLE', 'DROP SCHEMA') execute function backup.foer_ddl();
create event trigger backup_etter_ddl on ddl_command_end when tag in ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO') execute function backup.etter_ddl();
