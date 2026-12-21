-- Drift 22.12.2026 (feiljakt yt-supabase-1 og -3): sikkerhetskopiene og endringsloggen skrev det samme flere ganger.
-- Gamle funksjonstekster: backup.config_arkiv, id 'funksjon-…-for-2026-12-22-rett-oppsett-db'.
--
-- 1) backup.ta_oyeblikk
--    Før: hver ALTER TABLE (også på en helt ny, tom tabell) og hver tredje time tok en hel kopi av alle endrede tabeller under
--    2 MB. ctx ble kopiert 20 ganger i døgnet, brev_si 17, feiljakt_funn 16 – 59 MB «før alter table» på tre dager.
--    Nå:
--    * «før alter table / drop table»: bare tabellene som er nevnt i SQL-en som kjøres (det er de som kan bli ødelagt).
--      Nevner SQL-en ingen tabell ved navn (DDL inne i en funksjon), gjelder reglene under for alle tabellene.
--    * Tabeller med endringslogg leses ikke i det hele tatt når loggen ikke har noen endring siden forrige bilde.
--    * Tabeller over 256 kB med endringslogg (ctx, brev_si, feiljakt_funn …) får høyst ett bilde per 20 timer når de ikke
--      er nevnt – endringsloggen har hver radendring i mellomtiden (7 dager).
--    * «daglig» (03:47), «truncate» og «før gjenoppretting» er som før: nattbildet tar alt som er endret.
--    Oppbevaringen er uendret (Tor 4.12.2026): 3 dager, 2 dager for bilder over 2 MB, endringsloggen 7 dager.
create or replace function backup.ta_oyeblikk(p_grunn text default 'planlagt', p_tabell text default null)
returns integer language plpgsql security definer set search_path to '' as $function$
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
             and not (s.nspname = 'public' and c.relname = 'endringslogg')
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
          if bytes > 256 * 1024 and not nevnt and siste > now() - interval '20 hours' then continue; end if;
        end if;
      end if;
    end if;
    execute format('select coalesce(jsonb_agg(to_jsonb(t)), ''[]''::jsonb) from %I.%I t', r.nspname, r.relname) into v;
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
end $function$;

-- 2) logg_endring: en stor tekst som endres, ble lagret to ganger (fra og til). ctx alene: 15 MB på 7 dager.
--    Nå lagres «til» bare for verdier opp til 2000 tegn. For større verdier står bare «fra» (det angring trenger) og
--    «til_utelatt_tegn» (lengden). Den nye verdien står i tabellen, eller som «fra» i neste endring av samme rad.
create or replace function public.logg_endring()
returns trigger language plpgsql security definer set search_path to '' as $function$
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
     where n.value is distinct from o.value and n.key not in ('updated_at','sist_sett');
    if v_endret is null then return null; end if;
    v_id := coalesce(to_jsonb(new)->>'id', to_jsonb(new)->>'k');
  elsif tg_op = 'INSERT' then
    v_endret := to_jsonb(new) - 'updated_at';
    v_id := coalesce(to_jsonb(new)->>'id', to_jsonb(new)->>'k');
  else
    v_endret := to_jsonb(old);
    v_id := coalesce(to_jsonb(old)->>'id', to_jsonb(old)->>'k');
  end if;
  insert into public.endringslogg (tabell, rad_id, handling, aktor, epost, endret)
  values (v_tab, v_id, tg_op, v_aktor, claims->>'email', v_endret);
  return null;
end; $function$;

-- 3) Doble logg-triggere: sju tabeller hadde både «logg_endring» og «<tabell>_logg» og logget hver endring to ganger.
--    «<tabell>_logg» er den backup.koble_vern() lager og kjenner igjen; den andre fjernes.
do $$
declare r record;
begin
  for r in select t.tgrelid::regclass as tab from pg_trigger t
            where t.tgfoid = 'public.logg_endring'::regproc and not t.tgisinternal and t.tgname = 'logg_endring'
              and exists (select 1 from pg_trigger u where u.tgrelid = t.tgrelid and not u.tgisinternal
                           and u.tgfoid = t.tgfoid and u.tgname <> 'logg_endring')
  loop
    execute format('drop trigger logg_endring on %s', r.tab);
  end loop;
end $$;
