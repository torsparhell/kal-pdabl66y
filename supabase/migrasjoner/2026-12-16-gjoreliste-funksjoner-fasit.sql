-- Feiljakt 16.12.2026: fasit for gjøreliste-funksjonene slik de ligger i databasen nå.
-- Migrasjonene 2026-12-15-ajour-ekte, -ajour-vektet-7-dager, -husarbeid-i-ajour, -husarbeid-teller-som-oppgave og
-- -legg-bort-lenge-og-strykegrunn var bare kommentarer, og 2026-12-15-ajour-rolig.sql har eldre utgaver. Denne fila er nyest.
-- husarbeid_gjort: se 2026-12-16-husarbeid-uten-kjedebonus.sql.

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
                where w.d = s.dd::date and w.id !~ '^(spill-|brev-svar-|chore-)'), 0)::int lp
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

CREATE OR REPLACE FUNCTION public.dagsmal_lose(p_dag date DEFAULT ((now() AT TIME ZONE 'Europe/Oslo'::text))::date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with v as (select greatest(1, coalesce((select (tekst::jsonb->>'poeng_per_oppgave')::int from config where id = 'dagsmal-plan'), 35)) verdi),
  p as (select coalesce(sum(greatest(0, coalesce(w.pts, 15))), 0)::int poeng from wins w
        where w.d = p_dag and w.id !~ '^(spill-|brev-svar-|chore-)'),
  h as (select public.husarbeid_gjort(p_dag) n)
  select jsonb_build_object('poeng', p.poeng, 'verdi', v.verdi, 'husarbeid', h.n, 'oppgaver', p.poeng / v.verdi + h.n) from p, v, h;
$function$
;

CREATE OR REPLACE FUNCTION public.gjoreliste_status(p_dag date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
with p as (select coalesce(p_dag, (now() at time zone 'Europe/Oslo')::date) as dag),
g as (select t.* from public.tasks t where t.id !~ '^(tody|kjede)-'),
dager as (
  select s.dd::date as dag,
    (select count(*) from g where (g.created_at at time zone 'Europe/Oslo')::date = s.dd::date and coalesce(g.origin,'') <> 'oppdelt')
    + (select count(*) from g, p p2 where g.lang_til = s.dd::date and g.lang_til <= p2.dag
        and not ((coalesce(g.done,false) or coalesce(g.dropped,false)) and (g.done_at at time zone 'Europe/Oslo')::date < g.lang_til)) as inn,
    (select count(*) from g where (coalesce(g.done,false) or coalesce(g.dropped,false))
        and (g.done_at at time zone 'Europe/Oslo')::date = s.dd::date and not coalesce(g.log,'[]'::jsonb) ? s.dd::date::text)
    + (select count(*) from g, jsonb_array_elements_text(coalesce(g.log,'[]'::jsonb)) x where x = s.dd::date::text)
    + (select count(*) from public.wins w where w.id like 'brev-svar-%' and w.d = s.dd::date)
    + public.husarbeid_gjort(s.dd::date)
    + (select count(*) from g where g.lang_bort = s.dd::date) as ut
  from p, generate_series(p.dag - 14, p.dag, '1 day') s(dd)),
idag as (select dager.* from dager, p where dager.dag = p.dag),
lose as (select public.dagsmal_lose(p.dag) j from p),
sum7 as (select sum(inn) filter (where dager.dag > p.dag - 7) inn7, sum(ut) filter (where dager.dag > p.dag - 7) ut7,
                (sum((case when dager.dag = p.dag then 7 else 8 - (p.dag - dager.dag) end) * (ut - inn)) filter (where dager.dag >= p.dag - 7))::numeric / 28 netto
         from dager, p),
apne as (select count(*) n from g, p where g.e is null and not coalesce(g.done,false) and not coalesce(g.dropped,false)
      and not (g.lang_bort is not null and g.snooze = g.lang_til and g.lang_til > p.dag)),
innst as (select coalesce((select (c.tekst)::jsonb from public.config c where c.id = 'gjoreliste-innstillinger'), '{}'::jsonb) j)
select jsonb_build_object(
  'dag', p.dag, 'inn', idag.inn,
  'lukket', idag.ut + (lose.j->>'oppgaver')::int,
  'lukket_ekte', idag.ut, 'lose_poeng', (lose.j->>'poeng')::int, 'lose_oppgaver', (lose.j->>'oppgaver')::int,
  'mal', public.dagsmal_for(idag.inn, p.dag),
  'apne', apne.n, 'inn7', sum7.inn7, 'ut7', sum7.ut7, 'netto14', round(sum7.netto, 1),
  -- Ekte ajour (Tor 15.12.2026): åpne / vektet (unna + husarbeid − inn) siste 7 dager (i går 7 … 1) + i dag (7), delt på 28; null = bunken vokser («N/A»)
  'ajour', case when apne.n = 0 then p.dag when sum7.netto <= 0 then null
                else p.dag + ceil(apne.n / sum7.netto)::int end,
  'dagsmal', coalesce(innst.j #>> '{spill,dagsmal}', 'auto') <> 'av',
  'ajour_vis', coalesce(innst.j #>> '{spill,ajour}', 'auto') <> 'av')
from p, idag, sum7, apne, innst, lose
$function$
;