-- Regnskap: KI-sjekkens kjøringer og billige sjekk (Tor 13.12.2026)
-- «Jeg håper den da kun kjører på nye ting» + «legg inn det på Forsiden sammen med rapporten
-- som sier når KI-sjekk har kjørt så jeg alltid ser det».
--
-- regnskap_ki_sjekk_start(kilde) kjøres FØRST i hver KI-sjekk. Den teller det som er nytt siden
-- forrige kjøring (nye bilag i Fiken-innboksen, nye e-postvedlegg, nye åpne banklinjer uten
-- kontoforslag, nye kjøp i Fiken). Er ingenting nytt, lagrer den selv en ferdig rad
-- («Ingenting nytt») og svarer nytt = false – da avslutter kjøringen.
-- regnskap_ki_sjekk_ferdig(id, oppsummering, funn) lagrer resultatet. Appen viser siste rad på Forsiden.

create table if not exists public.regnskap_ki_sjekk_kjoring (
  id bigint generated always as identity primary key,
  startet timestamptz not null default now(),
  ferdig timestamptz,
  kilde text not null default 'planlagt',
  noe_nytt boolean not null default false,
  nytt jsonb,
  oppsummering text,
  funn int not null default 0,
  maks_kjop bigint
);
alter table public.regnskap_ki_sjekk_kjoring enable row level security;
drop policy if exists owner_all on public.regnskap_ki_sjekk_kjoring;
create policy owner_all on public.regnskap_ki_sjekk_kjoring for all using (is_owner()) with check (is_owner());

CREATE OR REPLACE FUNCTION public.regnskap_ki_sjekk_start(p_kilde text DEFAULT 'planlagt'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'fiken', 'innsamling'
AS $function$
declare
  siste timestamptz;
  siste_kjop bigint;
  n_innboks int; n_epost int; n_bank int; n_kjop int; n_venter int;
  maks bigint;
  ny_id bigint;
  alt jsonb;
begin
  select coalesce(max(startet), now() - interval '4 days') into siste from regnskap_ki_sjekk_kjoring where ferdig is not null;
  select max(maks_kjop) into siste_kjop from regnskap_ki_sjekk_kjoring;
  select max(purchase_id) into maks from fiken.kjop;

  select count(*) into n_innboks from fiken.innboks_ubrukt where forst_sett > siste;
  select count(*) into n_epost from innsamling.vedlegg v
    join regnskap_vedlegg_vurdering r on r.vedlegg_id = v.id and r.hjemme
    where greatest(v.laget, r.vurdert_at) > siste;
  select count(*) into n_bank from jsonb_array_elements(regnskap_ki_konto_grunnlag()->'linjer') l
    where not exists (select 1 from regnskap_ki_konto k where k.linje_id = (l->>'id')::bigint)
      and not exists (select 1 from regnskap_ki_sett s where s.linje_id = l->>'id');
  select count(*) into n_kjop from fiken.kjop where siste_kjop is not null and purchase_id > siste_kjop;

  -- Det live lot stå (ventelista Tor ser i appen) er også «nytt»: ellers skrev en kjøring «Ingenting nytt», og lista ble
  -- tømt uten at noe var sjekket (feiljakt 2026-12-22-fe-regnskap-10).
  select count(*) into n_venter from regnskap_grundig_venter();

  alt := jsonb_build_object('siden', siste, 'innboks', n_innboks, 'epost', n_epost,
                            'banklinjer', n_bank, 'kjop', n_kjop, 'kjop_over', siste_kjop, 'venter', n_venter);

  if n_innboks + n_epost + n_bank + n_kjop + n_venter = 0 then
    insert into regnskap_ki_sjekk_kjoring (kilde, ferdig, noe_nytt, nytt, oppsummering, maks_kjop)
      values (p_kilde, now(), false, alt, 'Ingenting nytt', maks);
    return alt || jsonb_build_object('nytt', false);
  end if;

  insert into regnskap_ki_sjekk_kjoring (kilde, noe_nytt, nytt, maks_kjop)
    values (p_kilde, true, alt, maks) returning id into ny_id;
  return alt || jsonb_build_object('nytt', true, 'kjoring_id', ny_id);
end $function$;

-- (gammel utgave med tre parametre – databasen har fire, se supabase/migrasjoner/2026-12-21-regnskap-grundig-ki-sjekk.sql)
create or replace function public.regnskap_ki_sjekk_ferdig(p_id bigint, p_oppsummering text, p_funn int default 0)
returns void language sql security definer set search_path to 'public' as $$
  update regnskap_ki_sjekk_kjoring set ferdig = now(), oppsummering = left(p_oppsummering, 120), funn = coalesce(p_funn, 0)
  where id = p_id;
$$;

-- Det appen leser: siste ferdige kjøring
create or replace function public.regnskap_ki_sjekk_siste()
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select to_jsonb(k) from (
    select ferdig, kilde, noe_nytt, oppsummering, funn
    from regnskap_ki_sjekk_kjoring where is_owner() and ferdig is not null order by ferdig desc limit 1) k;
$$;

revoke all on function public.regnskap_ki_sjekk_start(text) from public, anon, authenticated;   -- bare den planlagte oppgaven (postgres) kaller den (feiljakt 13.12.2026)
revoke all on function public.regnskap_ki_sjekk_ferdig(bigint, text, int) from public, anon, authenticated;
grant execute on function public.regnskap_ki_sjekk_siste() to authenticated;

-- Feiljakt 2026-12-13-regnskap-ki-aldri-ny: linjer KI-sjekken har sett men ikke foreslått konto for (kikonto fyller den)
create table if not exists public.regnskap_ki_sett (linje_id text primary key, sett timestamptz not null default now());
alter table public.regnskap_ki_sett enable row level security;
drop policy if exists owner_all on public.regnskap_ki_sett;
create policy owner_all on public.regnskap_ki_sett for all using (is_owner()) with check (is_owner());

-- Nye bilag fra appen (alternativ e, 21.12.2026): hent Fiken-innboksen nå og kjør reglene. Haiku leser (innboks-skann,
-- hver 2. min) og live foreslår kobling. Starter IKKE lenger KI-sjekken (Opus-agent per opplasting, ca. 0,26 USD).
-- Svarer 'ki': 'startet' fordi lesingen og live-forslaget kommer av seg selv innen et par minutter.
CREATE OR REPLACE FUNCTION public.regnskap_nye_bilag_sjekk()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
-- Etter «Nytt bilag» i appen. Koblingen kjøres IKKE inne i appens kall (8 s grense; den tok over 8 s i 5 av 189 kjøringer,
-- og da ble også innbokshentingen rullet tilbake) – den bare merkes, og cron regnskap-koble kjører den innen ett minutt
-- (samme løsning som 13.12.2026 for regnskap_bilag_finn). Feiljakt 2026-12-22-fe-regnskap-14.
begin
  if not is_owner() then raise exception 'Ikke tilgang'; end if;
  perform fiken.hent_innboks();
  perform regnskap_koble_merk();
  return jsonb_build_object('koblet', null, 'ki', 'startet');
end $function$;
revoke all on function public.regnskap_nye_bilag_sjekk() from public, anon;
grant execute on function public.regnskap_nye_bilag_sjekk() to authenticated;

-- ───────── Hentet uendret fra databasen 22.12.2026 (feiljakt 2026-12-22-fe-regnskap-06) ─────────
-- regnskap_ki_sjekk_grunnlag, regnskap_live_kandidater, regnskap_grundig_venter og regnskap_ki_status fantes bare i
-- databasen eller i en eldre utgave i supabase/migrasjoner/2026-12-21-regnskap-grundig-ki-sjekk.sql (uten dublettsjekken).
-- Denne fila er fasit for dem fra nå. regnskap_ki_sjekk_ferdig har fire parametre i databasen (se samme migrasjon).

CREATE OR REPLACE FUNCTION public.regnskap_ki_sjekk_grunnlag(p_siden timestamp with time zone, p_kjop_over bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
-- Bare det nye og uløste, kort, i ÉN spørring, så KI-sjekken slipper å lete seg fram med mange oppslag
-- (Tor 18.12.2026: kvotebruken). Banklinjer er «nye» når KI-kontoforslaget ikke har sett dem.
-- Det som står på ventelista for grundig KI-sjekk (regnskap_grundig_venter) er med uansett alder (feiljakt 2026-12-22-fe-regnskap-10).
with gv as materialized (select kilde, kilde_id from public.regnskap_grundig_venter())
select jsonb_build_object(
  'innboks', coalesce((select jsonb_agg(jsonb_build_object(
      'id', u.document_id, 'navn', coalesce(n.navn, u.navn), 'navn_fra', n.kilde, 'opprettet', u.opprettet::date,
      'belop', f.belop, 'les', left(coalesce(s.ai, f.tlf_tekst, s.tekst, ''), 400)) order by u.forst_sett)
    from fiken.innboks_ubrukt u
    left join public.regnskap_vedlegg_navn n on n.nokkel = 'innboks:' || u.document_id
    left join public.regnskap_innboks_forklaring f on f.document_id = u.document_id
    left join fiken.innboks_skann s on s.document_id = u.document_id
   where (u.forst_sett > p_siden or exists (select 1 from gv where gv.kilde = 'innboks' and gv.kilde_id = u.document_id::text)) and f.fest_kjop_id is null and f.fest_bilag_id is null
     and not exists (select 1 from public.regnskap_kobling k where k.kilde = 'innboks' and k.kilde_id::text = u.document_id::text)
     and not exists (select 1 from public.regnskap_kobling_claude k where k.kilde = 'innboks' and k.kilde_id::text = u.document_id::text)), '[]'),
  'epost', coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'fil', v.filnavn, 'les', left(coalesce(v.tekst, ''), 400)))
    from innsamling.vedlegg v join public.regnskap_vedlegg_vurdering r on r.vedlegg_id = v.id and r.hjemme
   where (greatest(v.laget, r.vurdert_at) > p_siden or exists (select 1 from gv where gv.kilde = 'epost' and gv.kilde_id = v.id::text)) and r.fort_postering is null and not public.regnskap_epost_dublett(v.id::text)
     and not exists (select 1 from public.regnskap_kobling k where k.kilde in ('epost','gmail') and k.kilde_id::text = v.id::text)
     and not exists (select 1 from public.regnskap_kobling_claude k where k.kilde in ('epost','gmail') and k.kilde_id::text = v.id::text)), '[]'),
  'banklinjer', coalesce((select jsonb_agg(jsonb_build_object('id', b.linje_id, 'konto', b.konto, 'dato', b.dato, 'belop', b.belop,
      'tekst', left(concat_ws(' · ', b.tittel, b.mottaker, b.tekst), 160)) order by b.dato)
    from public.regnskap_banklinjer b
    left join public.regnskap_banklinjer_status st on st.linje_id = b.linje_id
   where not coalesce(b.ignorert, false) and st.fort_id is null
     and not exists (select 1 from public.regnskap_ki_konto kk where kk.linje_id = b.linje_id)
     and not exists (select 1 from public.regnskap_kobling k where k.mal = 'banklinje' and k.mal_id::text = b.linje_id::text)
     and not exists (select 1 from public.regnskap_kobling_claude k where k.mal = 'banklinje' and k.mal_id::text = b.linje_id::text)), '[]'),
  'kurskjop', coalesce((select jsonb_agg(jsonb_build_object('id', k.purchase_id, 'dato', k.dato, 'belop', k.belop,
      'tekst', (select string_agg(l->>'description', ' | ') from jsonb_array_elements(k.data->'lines') l),
      'fil', k.data->'purchaseAttachments'->0->>'filename', 'gjelder', g.kilde, 'kurs_ref', g.kurs_ref,
      'tor_bekreftet', (select jsonb_agg(jsonb_build_object('kurs', b.kurs_tittel, 'kategori', b.kategori)) from public.regnskap_kurs_kjop_bekreftet b where b.kjop_id = k.purchase_id)))
    from fiken.kjop k left join public.regnskap_kurs_gjelder g on g.purchase_id = k.purchase_id
   where p_kjop_over is not null and k.purchase_id > p_kjop_over and g.fra is null
     and exists (select 1 from jsonb_array_elements(k.data->'lines') l where l->>'account' = '6864')), '[]'),
  'nye_koblinger', coalesce((select jsonb_agg(jsonb_build_object('kilde', k.kilde, 'kilde_id', k.kilde_id, 'mal', k.mal,
      'mal_id', k.mal_id, 'belop', k.belop, 'grunn', left(coalesce(k.grunn, ''), 120)))
    from public.regnskap_kobling k where k.laget > p_siden), '[]')
)
where public.is_owner() or auth.uid() is null
$function$;

CREATE OR REPLACE FUNCTION public.regnskap_live_kandidater(p_belop numeric, p_dato date, p_for text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
select case when p_for = 'bilag' then jsonb_build_object(
  'banklinjer', coalesce((select jsonb_agg(x) from (select b.linje_id id, b.konto, b.dato, b.belop,
       left(concat_ws(' · ', b.tittel, b.mottaker, b.tekst), 120) tekst
     from public.regnskap_banklinjer b left join public.regnskap_banklinjer_status st on st.linje_id = b.linje_id
     where not coalesce(b.ignorert, false) and st.fort_id is null
       and (p_dato is null or b.dato between p_dato - 45 and p_dato + 45)
       and (p_belop is null or abs(abs(b.belop) - abs(p_belop)) < 1)
     order by abs(b.dato - coalesce(p_dato, b.dato)) limit 20) x), '[]'),
  'kjop', coalesce((select jsonb_agg(x) from (select k.purchase_id id, k.dato, k.belop, k.leverandor,
       left((select string_agg(l->>'description', ' | ') from jsonb_array_elements(k.data->'lines') l), 120) tekst
     from fiken.kjop k
     where jsonb_array_length(coalesce(k.data->'purchaseAttachments','[]')) = 0
       and (p_dato is null or k.dato between p_dato - 45 and p_dato + 45)
       and (p_belop is null or abs(abs(k.belop) - abs(p_belop)) < 1)
     order by abs(k.dato - coalesce(p_dato, k.dato)) limit 20) x), '[]'))
else jsonb_build_object(
  'innboks', coalesce((select jsonb_agg(x) from (select u.document_id id, coalesce(n.navn, u.navn) navn, u.opprettet::date dato, f.belop,
       left(coalesce(s.ai, s.tekst, ''), 200) les
     from fiken.innboks_ubrukt u
     left join public.regnskap_vedlegg_navn n on n.nokkel = 'innboks:' || u.document_id
     left join public.regnskap_innboks_forklaring f on f.document_id = u.document_id
     left join fiken.innboks_skann s on s.document_id = u.document_id
     where f.fest_kjop_id is null and f.fest_bilag_id is null
       and (p_dato is null or u.opprettet::date between p_dato - 60 and p_dato + 30)
       and (f.belop is null or p_belop is null or abs(abs(f.belop) - abs(p_belop)) < 1)
     order by (f.belop is not null) desc, abs(u.opprettet::date - coalesce(p_dato, u.opprettet::date)) limit 20) x), '[]'),
  'epost', coalesce((select jsonb_agg(x) from (select v.id, v.filnavn navn, v.laget::date dato, left(coalesce(v.tekst, ''), 200) les
     from innsamling.vedlegg v join public.regnskap_vedlegg_vurdering r on r.vedlegg_id = v.id and r.hjemme
     where r.fort_postering is null and not public.regnskap_epost_dublett(v.id::text) and (p_dato is null or v.laget::date between p_dato - 60 and p_dato + 30)
       and not exists (select 1 from public.regnskap_kobling k where k.kilde in ('epost','gmail') and k.kilde_id::text = v.id::text)
     order by abs(v.laget::date - coalesce(p_dato, v.laget::date)) limit 15) x), '[]'))
end
where public.is_owner() or auth.uid() is null
$function$;

CREATE OR REPLACE FUNCTION public.regnskap_grundig_venter()
 RETURNS TABLE(kilde text, kilde_id text, ferdig timestamp with time zone, navn text, hvorfor text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'fiken', 'innsamling'
AS $function$
  with g as (select coalesce(max(startet), '-infinity'::timestamptz) t from regnskap_ki_sjekk_kjoring where ferdig is not null)
  select l.kilde, l.kilde_id, l.ferdig,
         case l.kilde
           when 'innboks' then coalesce((select n.navn from regnskap_vedlegg_navn n where n.nokkel = 'innboks:' || l.kilde_id),
                                        (select i.navn from fiken.innboks i where i.document_id::text = l.kilde_id), 'Bilag i Fiken-innboksen')
           when 'epost' then coalesce((select n.navn from regnskap_vedlegg_navn n where n.nokkel = 'epost:' || l.kilde_id),
                                      (select v.filnavn from innsamling.vedlegg v where v.id::text = l.kilde_id), 'E-postvedlegg')
           else coalesce((select concat_ws(' · ', to_char(b.dato, 'FMDD.FMMM'), coalesce(b.tittel, b.mottaker), to_char(abs(b.belop), 'FM999G999D00') || ' kr')
                            from regnskap_banklinjer b where b.linje_id::text = l.kilde_id), 'Banklinje') end,
         case when l.feil is not null then 'Live-sjekken feilet' else 'Live fant ingen sikker kobling' end
    from regnskap_live_ko l, g
   where l.ferdig is not null and l.ferdig > g.t and coalesce(l.resultat, '') <> 'koblet'
     and not exists (select 1 from regnskap_kobling k where (k.kilde = l.kilde and k.kilde_id::text = l.kilde_id)
                                                         or (l.kilde = 'banklinje' and k.mal = 'banklinje' and k.mal_id::text = l.kilde_id))
     and case l.kilde
           when 'innboks' then exists (select 1 from fiken.innboks_ubrukt u where u.document_id::text = l.kilde_id)
                           and not exists (select 1 from regnskap_innboks_forklaring f where f.document_id::text = l.kilde_id
                                            and (f.fest_kjop_id is not null or f.fest_bilag_id is not null))
           when 'epost' then exists (select 1 from regnskap_vedlegg_vurdering r where r.vedlegg_id::text = l.kilde_id and r.hjemme and r.fort_postering is null) and not regnskap_epost_dublett(l.kilde_id)
           else exists (select 1 from regnskap_banklinjer_status b where b.linje_id::text = l.kilde_id
                         and not coalesce(b.ignorert, false) and b.fort_id is null)
         end
   order by l.ferdig;
$function$;

CREATE OR REPLACE FUNCTION public.regnskap_ki_status()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with k as (select max(coalesce(ferdig, startet)) t from regnskap_ki_kjoring where feil is null and ferdig is not null),
       b as (select ferdig t, oppsummering from regnskap_ki_sjekk_kjoring where ferdig is not null order by ferdig desc limit 1),
       d as (select ferdig t, oppsummering, detaljer from regnskap_ki_sjekk_kjoring where ferdig is not null and noe_nytt order by ferdig desc limit 1),
       v as (select * from regnskap_grundig_venter())
  select jsonb_build_object(
    'sist', extract(epoch from greatest((select t from k), (select t from b)))::bigint,
    'billig', extract(epoch from (select t from b))::bigint,
    'dyr', extract(epoch from (select t from d))::bigint,
    'oppsummering', (select oppsummering from b),
    'dyr_oppsummering', (select oppsummering from d),
    'jobber', exists(select 1 from regnskap_ki_kjoring where ferdig is null and startet > now() - interval '5 minutes')
              or exists(select 1 from regnskap_ki_sjekk_kjoring where ferdig is null and startet > now() - interval '30 minutes'),
    'feil', (select feil from regnskap_ki_kjoring where ferdig is not null order by id desc limit 1),
    'live_sist', extract(epoch from (select max(ferdig) from regnskap_live_ko))::bigint,
    'live_venter', (select count(*) from regnskap_live_ko where ferdig is null and (resultat is distinct from 'feil' or forsok < 3)),
    'grundig_sist', extract(epoch from (select t from d))::bigint,
    'grundig_oppsummering', (select oppsummering from d),
    'grundig_detaljer', coalesce((select detaljer from d), '[]'::jsonb),
    'grundig_jobber', regnskap_grundig_kjorer(),
    'grundig_auto', extract(epoch from (select min(ferdig) + interval '30 minutes' from v))::bigint,
    'venter', coalesce((select jsonb_agg(jsonb_build_object('navn', navn, 'hvorfor', hvorfor)) from v), '[]'::jsonb),
    'leser', (select count(*) from fiken.innboks i where i.borte_siden is null and i.ubrukt
                and not exists (select 1 from fiken.innboks_skann s where s.document_id = i.document_id))
           + (select count(*) from innsamling.vedlegg x join regnskap_vedlegg_vurdering r on r.vedlegg_id = x.id and r.hjemme
               where x.mime ~* 'pdf|image' and x.ki_lest is null
                 and coalesce(x.storrelse, 0) <= 4500000 and x.sti is not null
                 and length(regexp_replace(coalesce(x.tekst, ''), '<!--.*?-->', '', 'g')) < 40)
           + (select count(*) from regnskap_live_ko where ferdig is null and (resultat is distinct from 'feil' or forsok < 3)))
  where public.is_owner();
$function$;

revoke all on function public.regnskap_grundig_venter() from public, anon, authenticated;
grant execute on function public.regnskap_grundig_venter() to kjoring;
revoke all on function public.regnskap_live_kandidater(numeric, date, text) from public, anon;
grant execute on function public.regnskap_live_kandidater(numeric, date, text) to authenticated, kjoring;
revoke all on function public.regnskap_ki_status() from public, anon;
grant execute on function public.regnskap_ki_status() to authenticated, kjoring;
