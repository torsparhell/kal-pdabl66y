-- Avskrift 22.12.2026 av funksjonene i databasen som dagsmålet bygger på (uten den nye modellen), pluss tomme tabeller med
-- bare kolonnene de bruker. Kun til testen. Endrer du en av funksjonene i databasen: hent teksten på nytt med
-- pg_get_functiondef() og bytt den ut her, så testen prøver det som faktisk kjører.
create schema auth; create schema innsamling;
do $$ begin create role authenticated; exception when duplicate_object then null; end $$;
do $$ begin create role anon; exception when duplicate_object then null; end $$;
create function auth.role() returns text language sql stable as $$ select null::text $$;
create function public.is_owner() returns boolean language sql stable as $$ select true $$;
create table config(id text primary key, tekst text, oppdatert text, version int default 1);
create table feiljakt_funn(nokkel text primary key, alvor text, tekst text);
create function public.feiljakt_meld(a text, b text, c text) returns void language sql as $$ insert into public.feiljakt_funn values (a, b, c) on conflict (nokkel) do update set tekst = excluded.tekst $$;
create table wins(id text primary key, t text, d date, pts int, src text, at timestamptz);
create table tasks(id text primary key, t text, w text, p text, c text, m int, i int, d date, s date, e int, mt text, after text,
  docs jsonb, src jsonb, done boolean default false, done_at timestamptz, dropped boolean default false, snooze date, star int, deleg text,
  deleg_at date, deleg_purr date, log jsonb, next date, note text, needs_triage boolean, origin text, reminder_id text,
  created_at timestamptz default now(), updated_at timestamptz, tody_synket text, weeks jsonb, kl text, imp smallint, frist date,
  score_juster jsonb, hast smallint, sted jsonb, dropped_at timestamptz, lang_bort date, lang_til date, gjort_av text);
create table innsamling.kalender(rolle text, kalender text, tittel text, start timestamp, slutt timestamp, heldag boolean default false,
  mitt_svar text, slettet boolean default false);

CREATE OR REPLACE FUNCTION public.teller_dag(p_opprettet timestamp with time zone, p_kart jsonb)
 RETURNS date
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when p_kart ? ((p_opprettet at time zone 'Europe/Oslo')::date)::text
               and p_opprettet >= (p_kart ->> ((p_opprettet at time zone 'Europe/Oslo')::date)::text)::timestamptz
              then (p_opprettet at time zone 'Europe/Oslo')::date + 1
              else (p_opprettet at time zone 'Europe/Oslo')::date end
$function$
;

CREATE OR REPLACE FUNCTION public.husarbeid_gjort(p_dag date)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- Husarbeid gjort en dag (Tor 15.12.2026): hurtigknapp-trykk uten oppgave (wins chore-*) + husarbeid-oppgaver
  -- (tody-/kjede-) gjort den dagen. Teller som oppgaver unna i dagsmålet, ikke i ajour-farten.
  -- Kjedebonusen er ikke et trykk (feiljakt 16.12.2026).
  -- Gjennomgang 21.12.2026: bare Tor (eller interne kall uten innlogging) får tallet
  select case when coalesce(auth.role(), '') in ('authenticated', 'anon') and not public.is_owner() then 0 else
         ((select count(*) from wins w where w.d = p_dag and w.id like 'chore-%' and coalesce(w.t,'') not like 'Hele kjeden: %')
        + (select count(*) from tasks t, jsonb_array_elements_text(coalesce(t.log,'[]'::jsonb)) x
           where t.id ~ '^(tody|kjede)-' and x = p_dag::text)
        + (select count(*) from tasks t where t.id ~ '^(tody|kjede)-' and coalesce(t.done,false)
           and (t.done_at at time zone 'Europe/Oslo')::date = p_dag and not coalesce(t.log,'[]'::jsonb) ? p_dag::text))::int end;
$function$
;

CREATE OR REPLACE FUNCTION public.dagsmal_lose(p_dag date DEFAULT ((now() AT TIME ZONE 'Europe/Oslo'::text))::date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with v as (select greatest(1, coalesce((select (tekst::jsonb->>'poeng_per_oppgave')::int from config where id = 'dagsmal-plan'), 35)) verdi),
  p as (select coalesce(sum(greatest(0, coalesce(w.pts, 15))), 0)::int poeng from wins w
        where w.d = p_dag and w.id !~ '^(spill-|utsatt-|brev-svar-|chore-|hjemme-)'),
  h as (select public.husarbeid_gjort(p_dag) n)
  select jsonb_build_object('poeng', p.poeng, 'verdi', v.verdi, 'husarbeid', h.n, 'oppgaver', p.poeng / v.verdi + h.n) from p, v, h
  where not (coalesce(auth.role(), '') = 'authenticated' and not public.is_owner());
$function$
;

CREATE OR REPLACE FUNCTION public.dagsmal_nadd_kart()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select tekst::jsonb from config where id = 'dagsmal-nadd'), '{}'::jsonb)
$function$
;

CREATE OR REPLACE FUNCTION public.dagsmal_for(p_inn bigint, p_dag date DEFAULT ((now() AT TIME ZONE 'Europe/Oslo'::text))::date)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select least(coalesce((j->>'maks')::int,20), greatest(coalesce((j->>'min')::int,6), p_inn::int + (j->>'ned')::int))
            + coalesce((j->>'lose')::int, 0)
       from (select tekst::jsonb j from config where id = 'dagsmal-plan') x where j->>'dag' = p_dag::text),
    least(20, greatest(8, p_inn::int + 5)));
$function$
;

create view public.gjoreliste_dag as  WITH t AS (
         SELECT tasks.id,
            tasks.t,
            tasks.w,
            tasks.p,
            tasks.c,
            tasks.m,
            tasks.i,
            tasks.d,
            tasks.s,
            tasks.e,
            tasks.mt,
            tasks.after,
            tasks.docs,
            tasks.src,
            tasks.done,
            tasks.done_at,
            tasks.dropped,
            tasks.snooze,
            tasks.star,
            tasks.deleg,
            tasks.deleg_at,
            tasks.deleg_purr,
            tasks.log,
            tasks.next,
            tasks.note,
            tasks.needs_triage,
            tasks.origin,
            tasks.reminder_id,
            tasks.created_at,
            tasks.updated_at,
            tasks.tody_synket,
            tasks.weeks,
            tasks.kl,
            tasks.imp,
            tasks.frist,
            tasks.score_juster,
            tasks.hast,
            tasks.sted,
            tasks.dropped_at,
            ((COALESCE(tasks.origin, ''::text) = 'tody'::text) OR (tasks.id ~~ 'tody%'::text) OR (tasks.tody_synket IS NOT NULL)) AS hus,
            ((tasks.created_at AT TIME ZONE 'Europe/Oslo'::text))::date AS inn_d,
                CASE
                    WHEN tasks.done THEN ((tasks.done_at AT TIME ZONE 'Europe/Oslo'::text))::date
                    ELSE NULL::date
                END AS gjort_d,
                CASE
                    WHEN tasks.dropped THEN ((tasks.dropped_at AT TIME ZONE 'Europe/Oslo'::text))::date
                    ELSE NULL::date
                END AS strok_d
           FROM tasks
        ), dager AS (
         SELECT (g.g)::date AS dag
           FROM generate_series(('2026-11-27'::date)::timestamp with time zone, (((now() AT TIME ZONE 'Europe/Oslo'::text))::date)::timestamp with time zone, '1 day'::interval) g(g)
        )
 SELECT dag,
    ( SELECT count(*) AS count
           FROM t
          WHERE ((NOT t.hus) AND (t.inn_d = dager.dag))) AS inn,
    ( SELECT count(*) AS count
           FROM t
          WHERE ((NOT t.hus) AND (t.gjort_d = dager.dag))) AS gjort,
    ( SELECT count(*) AS count
           FROM t
          WHERE ((NOT t.hus) AND (t.strok_d = dager.dag))) AS strok,
    ( SELECT count(*) AS count
           FROM t
          WHERE (t.hus AND (t.gjort_d = dager.dag))) AS husarbeid,
    ( SELECT count(*) AS count
           FROM t
          WHERE ((NOT t.hus) AND (t.inn_d <= dager.dag) AND (COALESCE(t.gjort_d, t.strok_d, '9999-01-01'::date) > dager.dag))) AS apne
   FROM dager;

CREATE OR REPLACE FUNCTION public.gjoreliste_status(p_dag date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
with p as (select coalesce(p_dag, (now() at time zone 'Europe/Oslo')::date) as dag),
k as (select public.dagsmal_nadd_kart() as kart),
g as (select t.* from public.tasks t where t.id !~ '^(tody|kjede)-'),
dager as (
  select s.dd::date as dag,
    -- Nye etter at dagsmålet var nådd teller som neste dags (Tor 17.12.2026)
    (select count(*) from g, k where public.teller_dag(g.created_at, k.kart) = s.dd::date and coalesce(g.origin,'') <> 'oppdelt')
    + (select count(*) from g, p p2 where g.lang_til = s.dd::date and g.lang_til <= p2.dag
        and not ((coalesce(g.done,false) or coalesce(g.dropped,false)) and (g.done_at at time zone 'Europe/Oslo')::date < g.lang_til)) as inn,
    (select count(*) from g where (coalesce(g.done,false) or coalesce(g.dropped,false))
        and (g.done_at at time zone 'Europe/Oslo')::date = s.dd::date and not coalesce(g.log,'[]'::jsonb) ? s.dd::date::text)
    + (select count(*) from g, jsonb_array_elements_text(coalesce(g.log,'[]'::jsonb)) x where x = s.dd::date::text)
    + (select count(*) from public.wins w where w.id like 'brev-svar-%' and w.d = s.dd::date)
    + public.husarbeid_gjort(s.dd::date)
    + (select count(*) from g where g.lang_bort = s.dd::date) as ut,
    (select count(*) from g where g.lang_bort = s.dd::date) as bort
  from p, generate_series(p.dag - 14, p.dag, '1 day') s(dd)),
idag as (select dager.* from dager, p where dager.dag = p.dag),
lose as (select public.dagsmal_lose(p.dag) j from p),
-- Unna i dagsmålet, likt appene: husarbeid én gang (er med både i ut og i lose), «lagt bort» som én hver (wins utsatt-*)
unna as (select idag.ut - idag.bort + (lose.j->>'oppgaver')::int - (lose.j->>'husarbeid')::int
           + (select count(*) from public.wins w where w.d = p.dag and w.id like 'utsatt-%') n from idag, lose, p),
sum7 as (select sum(inn) filter (where dager.dag > p.dag - 7) inn7, sum(ut) filter (where dager.dag > p.dag - 7) ut7,
                (sum((case when dager.dag = p.dag then 7 else 8 - (p.dag - dager.dag) end) * (ut - inn)) filter (where dager.dag >= p.dag - 7))::numeric / 28 netto
         from dager, p),
apne_alle as (select g.created_at from g, p where g.e is null and not coalesce(g.done,false) and not coalesce(g.dropped,false)
      and not (g.lang_bort is not null and g.snooze = g.lang_til and g.lang_til > p.dag)),
apne as (select count(*) filter (where public.teller_dag(a.created_at, k.kart) <= p.dag or a.created_at is null) n,
                count(*) filter (where public.teller_dag(a.created_at, k.kart) > p.dag) etter
         from apne_alle a, k, p),
innst as (select coalesce((select (c.tekst)::jsonb from public.config c where c.id = 'gjoreliste-innstillinger'), '{}'::jsonb) j),
mal as (select public.dagsmal_for(idag.inn, p.dag) m from idag, p)
select jsonb_build_object(
  'dag', p.dag, 'inn', idag.inn,
  'lukket', unna.n,
  'lukket_ekte', idag.ut, 'lose_poeng', (lose.j->>'poeng')::int, 'lose_oppgaver', (lose.j->>'oppgaver')::int,
  'mal', mal.m,
  'nadd_tid', k.kart ->> p.dag::text,
  'etter_mal', apne.etter,
  -- Tallet på app-ikonet, regnet likt med appen (lagt bort lenge teller ikke som gjort der)
  'merke', case when coalesce(innst.j #>> '{spill,dagsmal}', 'auto') = 'av' or coalesce(innst.j #>> '{spill,merke}', 'auto') = 'av' then 0
                else greatest(0, mal.m - unna.n) end,
  'apne', apne.n, 'inn7', sum7.inn7, 'ut7', sum7.ut7, 'netto14', round(sum7.netto, 1),
  -- Ekte ajour (Tor 15.12.2026): åpne / vektet (unna + husarbeid − inn) siste 7 dager (i går 7 … 1) + i dag (7), delt på 28; null = bunken vokser («N/A»).
  -- Oppgaver som kom etter at dagsmålet var nådd, er holdt utenfor (de hører til i morgen, Tor 17.12.2026)
  'ajour', case when apne.n = 0 then p.dag when sum7.netto <= 0 then null
                else p.dag + ceil(apne.n / sum7.netto)::int end,
  'dagsmal', coalesce(innst.j #>> '{spill,dagsmal}', 'auto') <> 'av',
  'ajour_vis', coalesce(innst.j #>> '{spill,ajour}', 'auto') <> 'av')
from p, k, idag, sum7, apne, innst, lose, mal, unna
$function$
;

CREATE OR REPLACE FUNCTION public.dagsmal_beregn(p_dag date DEFAULT ((now() AT TIME ZONE 'Europe/Oslo'::text))::date, p_tving boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  k jsonb; gml jsonb; apne int; kap numeric; inn_snitt numeric; e_inn numeric;
  ned_fart numeric; delmal_fart numeric := 0; ned numeric; ajour date; i_gar record;
  lett boolean := false; r record; behov int := 0; res jsonb; neste_delmal date; neste_antall int;
  spre int; verdi int; lose_snitt numeric; lose int;
  kap14 numeric; inn14 numeric; ajour_fart numeric;
begin
  select tekst::jsonb into gml from config where id = 'dagsmal-plan';
  if not p_tving and gml is not null and gml->>'dag' = p_dag::text then return gml; end if;
  select tekst::jsonb into k from config where id = 'dagsmal-knotter';
  spre := coalesce((k->>'spre_forfalte_dager')::int, 3);

  create temp table if not exists _dm(id text, forfall date) on commit drop;
  delete from _dm;
  insert into _dm
  select id, case when f is null then null when f < p_dag then p_dag + spre - 1 else f end
  from (
    select t.id,
      coalesce(t.frist,
               (k->'prosjekt_frister'->>t.p)::date,
               case when t.d > (t.created_at at time zone 'Europe/Oslo')::date and t.d >= p_dag then t.d end) f
    from tasks t
    where not coalesce(t.done,false) and not coalesce(t.dropped,false) and t.e is null
      and not (coalesce(t.origin,'') = 'tody' or t.id like 'tody%' or t.tody_synket is not null)
      and not (t.lang_bort is not null and t.snooze = t.lang_til and t.lang_til > p_dag)
  ) x;
  select count(*) into apne from _dm;

  for r in select forfall f, count(*) n from _dm where forfall is not null
           and forfall <= p_dag + 45 group by 1 order by 1 loop
    behov := behov + r.n;
    if behov::numeric / (r.f - p_dag + 1) > delmal_fart then
      delmal_fart := behov::numeric / (r.f - p_dag + 1); neste_delmal := r.f; neste_antall := behov;
    end if;
  end loop;

  select coalesce(avg(gjort + strok), 8), coalesce(avg(inn), 10) into kap, inn_snitt
  from gjoreliste_dag where dag between p_dag - 7 and p_dag - 1 and dag > '2026-11-27';
  kap := least((k->>'kapasitet_maks')::numeric, greatest((k->>'kapasitet_min')::numeric, kap * (k->>'strekk')::numeric));
  e_inn := least(inn_snitt, (k->>'forventet_inn_maks')::numeric);

  ned_fart := greatest((k->>'min_ned')::numeric, kap - e_inn);
  ned := greatest(ned_fart, delmal_fart);

  -- Ajour-farten (Tor 15.12.2026): som bunke-farten, men over 14 hele dager og uten frist-press,
  -- så datoen ikke hopper av én stor eller dårlig dag.
  select coalesce(avg(gjort + strok), 8), coalesce(avg(inn), 10) into kap14, inn14
  from gjoreliste_dag where dag between p_dag - 14 and p_dag - 1 and dag > '2026-11-27';
  kap14 := least((k->>'kapasitet_maks')::numeric, greatest((k->>'kapasitet_min')::numeric, kap14 * (k->>'strekk')::numeric));
  ajour_fart := greatest((k->>'min_ned')::numeric, kap14 - least(inn14, (k->>'forventet_inn_maks')::numeric));
  ajour := p_dag + ceil(apne / ajour_fart)::int;

  select * into i_gar from gjoreliste_dag where dag = p_dag - 1;
  if gml is not null and gml->>'dag' = (p_dag - 1)::text and i_gar is not null
     and (i_gar.gjort + i_gar.strok) < 0.5 * (i_gar.inn + (gml->>'ned')::int) then
    lett := true;
    ned := greatest((k->>'min_ned')::numeric, ned * (k->>'lett_dag_faktor')::numeric);
  end if;
  ned := ned + coalesce((k->>'justering')::numeric, 0);

  select round(avg(coalesce(imp,3)*10 + least(20,coalesce(hast,0))
                   + least(10, greatest(0, (done_at at time zone 'Europe/Oslo')::date - (created_at at time zone 'Europe/Oslo')::date) / 2.0)))
    into verdi
  from tasks where coalesce(done,false) and not coalesce(dropped,false) and done_at > now() - interval '14 days'
    and id !~ '^(tody|kjede)-' and coalesce(origin,'') not in ('tody','kjede','oppdelt');
  verdi := least(coalesce((k->>'poeng_per_oppgave_maks')::int, 50), greatest(coalesce((k->>'poeng_per_oppgave_min')::int, 20), coalesce(verdi, 35)));
  select coalesce(avg(lp / verdi + public.husarbeid_gjort(dag)), 0) into lose_snitt from (
    select s.dd::date dag, coalesce((select sum(greatest(0, coalesce(w.pts,15))) from wins w
                where w.d = s.dd::date and w.id !~ '^(spill-|utsatt-|brev-svar-|chore-|hjemme-)'), 0)::int lp
    from generate_series(p_dag - 7, p_dag - 1, '1 day') s(dd) where s.dd::date >= '2026-12-03') x;
  lose := least(coalesce((k->>'lose_maks')::int, 10), floor(lose_snitt * coalesce((k->>'lose_faktor')::numeric, 1))::int);

  res := jsonb_build_object(
    'dag', p_dag, 'ned', greatest(1, round(ned))::int,
    'min', (k->>'min')::int, 'maks', (k->>'maks')::int, 'ajour', ajour, 'ajour_fart', round(ajour_fart, 2),
    'lose', lose, 'poeng_per_oppgave', verdi,
    'grunnlag', jsonb_build_object('apne', apne, 'kapasitet', round(kap,1), 'forventet_inn', round(e_inn,1),
       'bunke_fart', round(ned_fart,1), 'delmal_fart', round(delmal_fart,1), 'trangeste_delmal', neste_delmal,
       'delmal_antall', neste_antall, 'lett_dag', lett, 'lose_snitt', round(lose_snitt,1), 'laget', now()));
  insert into config(id, tekst, oppdatert, version) values ('dagsmal-plan', res::text, now()::text, 1)
  on conflict (id) do update set tekst = excluded.tekst, oppdatert = excluded.oppdatert, version = config.version + 1;
  return res;
end $function$
;
