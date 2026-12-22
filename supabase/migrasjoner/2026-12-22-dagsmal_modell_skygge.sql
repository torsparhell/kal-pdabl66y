-- Tor 22.12.2026 kl. 09:16: «finnes det ikke noe bedre mer kompleks formel her? … en lengre periode si 14 dager for antall
-- oppgaver inn og ut, men … en kortere periode for å se på hvor mange jeg løser per dag … ta hensyn til at jeg trolig ikke
-- får gjort så mange oppgaver i helg som i ukedag, på julaften som på hverdag eller på togkjøringsdag som på kontordag …
-- og så en struktur for å fange opp større mønster på sikt». Migreringen heter dagsmal_modell_skygge.
--
-- NY MODELL I SKYGGE. dagsmal_beregn() regner som før, og kaller til slutt dagsmal_skygge(), som regner den nye modellen og
-- lagrer begge i dagsmal_dager. Det Tor ser er uendret til config dagsmal-knotter har "modell": "ny". Da legges det nye målet
-- i config dagsmal-plan (min = maks, lose), som iPhone, Mac, nettsiden, widgetene og Brev alt leser – ingen appendring.
-- Tilbake: "modell": "gammel". Feiler den nye, brukes den gamle planen.
--
-- Formålet (Tor 22.12. kl. 09:25): «dagsmålet skal jo ikke settes ut i fra hvor flink jeg var dagen før? Den skal settes så jeg blir
-- ajour på et fornuftig tidspunkt … så jeg holder tritt med livet mitt og ikke havner uttapp og den skal motivere og hjelpe meg».
-- 1. Behovet setter målet: (bunken + ventet nye fram til ajour-datoen) / (summen av dagtypefaktorene fram til da) = en kontordag.
--    Nye ventes ut fra 14 dager. Frister kan heve det. En vanlig dag får sin andel (faktoren); en rolig dag flyttes til de andre.
-- 2. Ajour-datoen velges så en kontordag krever høyst `andel` (0,75) av det han pleier, og holdes fast. Den flyttes ut først når
--    kravet går over `tak` (0,9), og hentes inn når det kan gjøres uten at målet stiger. Så gir en god dag en tidligere dato, ikke
--    et høyere mål, og en dårlig periode gir en senere dato, ikke en vegg. Tidligst `horisont_min` (10) dager fram.
--    Kommer det inn mer enn han rekker de neste 120 dagene, finnes ingen dato: da er målet det realistiske taket, og sier det som det er.
--    Prøvd bakover 28.11–21.12: 0,65/0,8 og 0,75/0,9 ble nådd like mange dager (19 av 24), så det høyeste ble valgt.
-- 3. Tempoet er bare realitetssjekken: snitt med halveringstid 14 dager, trukket mot et lengre snitt. Avkryssinger i bunker
--    (minst 5 med høyst 60 sekunder mellom) veier 0,75 her – og bare her (Tor kl. 09:24: «kan få telle litt mindre men ikke
--    ignorer de»). I dagsmålet, ajour og poengene teller de fullt.
-- Alt i «unna» slik appene teller: husarbeid én gang, lagt bort én hver, løse poeng. Ajour i appene er urørt (ekte, samme dag).
-- Angre: slett blokken «Ny modell» i dagsmal_beregn(), funksjonene dagsmal_skygge/_regn/_resultat/_laer/_dagtype/_faktor/_helligdag og de to tabellene.

create table if not exists public.dagsmal_dager (
  dag date primary key,
  dagtype text not null,
  dagtype_fast text,                    -- settes for hånd når kalenderen tar feil; går foran
  inn int, gjoremal int, svar int, husarbeid int, lose int, utsatt int,
  unna int,                             -- summen av de fem, likt «lukket» i gjoreliste_status()
  bunke int,                            -- av disse: krysset av i bunker (veier 0,75 i tempoet, ellers fullt)
  avvik int,                            -- gjoreliste_status().lukket − unna. Skal være 0 (husarbeid talt to ganger gir > 0)
  ferdig boolean not null default false,
  etterfylt boolean not null default false,  -- regnet i ettertid (22.12.2026), ikke natta før
  apne int, innstrom numeric, tempo numeric, faktor numeric, forventet numeric,
  kontormal numeric,                    -- målet på en kontordag; dagens mål er dette × faktoren
  plan_ajour date,                      -- datoen målet siktes mot (null = det kommer inn mer enn han rekker)
  mal_ny int, mal_gammel int, nadd_ny boolean, nadd_gammel boolean,
  vist text not null default 'gammel',
  plan_gammel jsonb, grunnlag jsonb,
  updated_at timestamptz not null default now()
);
alter table public.dagsmal_dager enable row level security;
drop policy if exists owner_all on public.dagsmal_dager;
create policy owner_all on public.dagsmal_dager for all to authenticated using (public.is_owner()) with check (public.is_owner());

create table if not exists public.dagsmal_faktorer (
  art text not null,                    -- dagtype (unna), inn (nye oppgaver) eller ukedag (1–7)
  navn text not null,
  start numeric not null,
  styrke numeric,                       -- startanslaget veier som så mange dager; null = fast (kontor er målestokken)
  faktor numeric not null,
  n int not null default 0,
  updated_at timestamptz not null default now(),
  primary key (art, navn)
);
alter table public.dagsmal_faktorer enable row level security;
drop policy if exists owner_all on public.dagsmal_faktorer;
create policy owner_all on public.dagsmal_faktorer for all to authenticated using (public.is_owner()) with check (public.is_owner());

insert into public.dagsmal_faktorer(art, navn, start, styrke, faktor)
select a, n, s, k, s from (values
  ('dagtype','kontor',1.0,null::numeric), ('dagtype','hverdag',0.6,4), ('dagtype','mote',0.4,4), ('dagtype','tog',0.35,4),
  ('dagtype','helg',0.3,4), ('dagtype','ferie',0.25,4), ('dagtype','helligdag',0.12,4),
  ('inn','kontor',1.0,6), ('inn','hverdag',1.0,6), ('inn','mote',1.0,6), ('inn','tog',0.9,6),
  ('inn','helg',0.9,6), ('inn','ferie',0.8,6), ('inn','helligdag',0.4,6),
  ('ukedag','1',1,12), ('ukedag','2',1,12), ('ukedag','3',1,12), ('ukedag','4',1,12), ('ukedag','5',1,12), ('ukedag','6',1,12), ('ukedag','7',1,12)
) v(a, n, s, k) on conflict do nothing;

-- Norske helligdager og aftenene som i praksis er fri (julaften, nyttårsaften, påskeaften, pinseaften)
create or replace function public.dagsmal_helligdag(p_dag date) returns boolean
language sql immutable set search_path to '' as $f$
  with a as (select extract(year from p_dag)::int y),
  b as (select y, y % 19 a, y / 100 b, y % 100 c from a),
  c as (select y, a, b, c, (19 * a + b - b / 4 - (b - (b + 8) / 25 + 1) / 3 + 15) % 30 h from b),
  d as (select y, a, h, (32 + 2 * (b % 4) + 2 * (c / 4) - h - c % 4) % 7 l from c),
  e as (select y, h, l, (a + 11 * h + 22 * l) / 451 m from d),
  p as (select make_date(y, (h + l - 7 * m + 114) / 31, (h + l - 7 * m + 114) % 31 + 1) paske from e)
  select to_char(p_dag, 'MM-DD') in ('01-01','05-01','05-17','12-24','12-25','12-26','12-31')
      or p_dag - paske in (-3, -2, -1, 0, 1, 39, 48, 49, 50) from p;
$f$;

-- Dagtypen fra Tors egne kalendere (rolle «tor»), aldri fra andres. Laveste kapasitet går foran.
create or replace function public.dagsmal_dagtype(p_dag date) returns text
language sql stable security definer set search_path to '' as $f$
  with k as (
    select tittel, start, slutt, heldag, kalender, (kalender ilike '%jobbkalender%') jobb,
           tittel ~* '(kontordag|frikjøp)' kontor
    from innsamling.kalender
    where rolle = 'tor' and not coalesce(slettet, false) and coalesce(mitt_svar, '') <> 'declined'
      and slutt > p_dag - 1 and start < p_dag + 1 and tittel !~ '^\s*\('
  ), t as (
    select
      -- På jobb i toget minst tre timer mellom 06 og 22, eller minst fem timer natta før
      coalesce(bool_or(jobb and not heldag and not kontor and slutt - start >= interval '4 hours' and (
          least(slutt, p_dag + time '22:00') - greatest(start, p_dag + time '06:00') >= interval '3 hours'
       or least(slutt, p_dag + time '08:00') - greatest(start, p_dag - 1 + time '22:00') >= interval '5 hours')), false) tog,
      -- Ferie: ordet i en heldagshendelse, eller en egen heldagshendelse over minst tre dager som ikke er et møte
      coalesce(bool_or(heldag and start < p_dag + 1 and slutt > p_dag and (
          tittel ~* '\m(ferie|sommerferie|vinterferie|høstferie|avspasering)\M'
       or (not jobb and slutt - start >= interval '3 days' and tittel !~* '(møte|konferanse|samling|kurs|seminar|landsmøte)'))), false) ferie,
      coalesce(bool_or(kontor and tittel !~* 'søkt' and start < p_dag + 1 and slutt > p_dag), false) kontor,
      coalesce(bool_or(kontor and start < p_dag + 1 and slutt > p_dag), false) kontor_sokt,
      -- Møtetimer mellom 08 og 17, der overlappende møter telles én gang
      (select coalesce(sum(extract(epoch from upper(r) - lower(r))) / 3600, 0) from unnest((
         select range_agg(tsrange(greatest(k2.start, p_dag + time '08:00'), least(k2.slutt, p_dag + time '17:00'))) from k k2
         where not k2.jobb and not k2.kontor and k2.start < p_dag + time '17:00' and k2.slutt > p_dag + time '08:00'
           and (k2.tittel ~* '(møte|konferanse|samling|kurs|seminar|jernbaneforum)'
                or (k2.kalender ilike '%kasserer%' and not k2.heldag and k2.slutt - k2.start >= interval '3 hours'))
       )) r) motetimer
    from k
  )
  select case
    when public.dagsmal_helligdag(p_dag) then 'helligdag'
    when t.ferie then 'ferie'
    when extract(isodow from p_dag) >= 6 then 'helg'
    when t.tog and not t.kontor then 'tog'
    when t.motetimer >= 3 then 'mote'
    when t.kontor or t.kontor_sokt then 'kontor'
    else 'hverdag' end
  from t;
$f$;

create or replace function public.dagsmal_faktor(p_art text, p_navn text) returns numeric
language sql stable security definer set search_path to '' as $f$
  select coalesce((select faktor from public.dagsmal_faktorer where art = p_art and navn = p_navn), 1);
$f$;

-- Lærer faktorene av ferdige dager før p_dag. Nyere dager veier mest (halvert per 120 dager), så mønstre kan endre seg.
create or replace function public.dagsmal_laer(p_dag date) returns void
language plpgsql security definer set search_path to '' as $f$
begin
  update public.dagsmal_faktorer f set faktor = round(x.ny, 3), n = x.n, updated_at = now()
  from (
    select f2.art, f2.navn, coalesce(l.n, 0) n,
      case when f2.styrke is null then f2.start
           else (f2.start * f2.styrke + coalesce(l.s, 0)) / (f2.styrke + coalesce(l.w, 0)) end ny
    from public.dagsmal_faktorer f2
    left join lateral (
      select count(*) n, sum(v.w) w, sum(v.w * v.r) s from (
        select power(0.5, (p_dag - d.dag) / 120.0)::numeric w,
          case f2.art when 'dagtype' then least(2, (d.unna - 0.25 * d.bunke) / d.tempo)
                      when 'inn' then least(3, d.inn / d.innstrom)
                      else least(2, (d.unna - 0.25 * d.bunke) / greatest(d.forventet, 1)) end r
        from public.dagsmal_dager d
        where d.ferdig and d.dag < p_dag and d.tempo > 0 and d.innstrom > 0
          and case when f2.art = 'ukedag' then extract(isodow from d.dag)::text = f2.navn
                   else coalesce(d.dagtype_fast, d.dagtype) = f2.navn end) v
    ) l on true
  ) x
  where f.art = x.art and f.navn = x.navn and (f.faktor, f.n) is distinct from (round(x.ny, 3), x.n);
end $f$;

-- Det som faktisk ble gjort en dag, talt post for post. Husarbeid én gang.
create or replace function public.dagsmal_resultat(p_dag date) returns jsonb
language sql stable security definer set search_path to '' as $f$
  with st as (select public.gjoreliste_status(p_dag) j),
  d as (select
    (select count(*) from public.tasks g where g.id !~ '^(tody|kjede)-' and (coalesce(g.done,false) or coalesce(g.dropped,false))
        and (g.done_at at time zone 'Europe/Oslo')::date = p_dag and not coalesce(g.log,'[]'::jsonb) ? p_dag::text)
    + (select count(*) from public.tasks g, jsonb_array_elements_text(coalesce(g.log,'[]'::jsonb)) x
        where g.id !~ '^(tody|kjede)-' and x = p_dag::text) gjoremal,
    (select count(*) from public.wins w where w.d = p_dag and w.id like 'brev-svar-%') svar,
    public.husarbeid_gjort(p_dag) husarbeid,
    (select count(*) from public.wins w where w.d = p_dag and w.id like 'utsatt-%') utsatt,
    (select (l->>'poeng')::int / greatest(1, (l->>'verdi')::int) from public.dagsmal_lose(p_dag) l) lose,
    -- Bunker: minst fem avkryssinger etter hverandre med høyst 60 sekunder mellom. Ikke det serveren krysset av for ham.
    (select coalesce(sum(b.n) filter (where b.n >= 5), 0) from (
       select count(*) n from (
         select sum(ny) over (order by tid, id) g from (
           select id, tid, case when tid - lag(tid) over (order by tid, id) <= interval '60 seconds' then 0 else 1 end ny from (
             select t.id, t.done_at tid from public.tasks t where (coalesce(t.done,false) or coalesce(t.dropped,false))
               and (t.done_at at time zone 'Europe/Oslo')::date = p_dag and lower(coalesce(t.gjort_av, 'tor')) = 'tor'
             union all select w.id, w.at from public.wins w where w.d = p_dag and w.id like 'chore-%' and w.at is not null
               and coalesce(w.t, '') not like 'Hele kjeden: %') a) b1) b2 group by g) b) bunke)
  select jsonb_build_object('inn', (st.j->>'inn')::int, 'gjoremal', gjoremal, 'svar', svar, 'husarbeid', husarbeid, 'lose', lose,
    'utsatt', utsatt, 'bunke', bunke, 'unna', gjoremal + svar + husarbeid + lose + utsatt,
    'avvik', (st.j->>'lukket')::int - (gjoremal + svar + husarbeid + lose + utsatt)) from d, st;
$f$;

-- Selve regnestykket, uten tabeller, så det kan prøves med hva som helst. p_f/p_fi = dagtypefaktorene (unna/nye) fra og med i dag.
-- p_forrige_mal/p_forrige_dager = gårsdagens kontormål og dager igjen til datoen da. p_frister = [{"dager": 3, "antall": 5}, …], samlet antall.
-- Svar: kontormal, dager til ajour-datoen (null = nås ikke), og hvorfor.
create or replace function public.dagsmal_regn(p_apne numeric, p_inn numeric, p_tempo numeric, p_del numeric, p_f numeric[], p_fi numeric[],
    p_forrige_mal numeric, p_forrige_dager int, p_frister jsonb, p_knott jsonb) returns jsonb
language plpgsql immutable set search_path to '' as $f$
declare
  andel numeric := coalesce((p_knott->>'andel')::numeric, 0.75); tak numeric := coalesce((p_knott->>'tak')::numeric, 0.9);
  kmin int := coalesce((p_knott->>'horisont_min')::int, 10); maks numeric := coalesce((p_knott->>'maks')::numeric, 40);
  rekker numeric := least(p_tempo, maks / tak); krav numeric[]; sf numeric := 0; si numeric := 0; i int; g numeric; d int; hvorfor text; fr jsonb; gf numeric := 0;
  sum_f numeric[];
begin
  -- krav[i] = det en kontordag må gi for at bunken er tom om i dager (i = 1 er i dag)
  for i in 1 .. array_length(p_f, 1) loop
    sf := sf + p_f[i]; si := si + p_fi[i]; sum_f[i] := sf;
    krav[i] := (p_apne + p_inn * si) / (p_del * greatest(sf, 0.1));
  end loop;
  if p_forrige_mal is not null and p_forrige_dager is not null then
    d := least(greatest(p_forrige_dager - 1, kmin), array_length(p_f, 1)); g := krav[d]; hvorfor := 'holder datoen';
    if g > tak * rekker then
      -- Mer enn han rekker: datoen flyttes så lite som mulig ut
      select min(j) into i from generate_series(d, array_length(p_f, 1)) j where krav[j] <= (andel + tak) / 2 * rekker;
      d := i; hvorfor := 'datoen flyttet ut';
    else
      -- Kan datoen komme minst tre dager nærmere uten at målet stiger?
      select min(j) into i from generate_series(kmin, d - 3) j where krav[j] <= least(andel * rekker, greatest(p_forrige_mal, g));
      if i is not null then d := i; hvorfor := 'datoen hentet inn'; end if;
    end if;
  else
    select min(j) into d from generate_series(kmin, array_length(p_f, 1)) j where krav[j] <= case when p_forrige_mal is null then andel * rekker else least((andel + tak) / 2 * rekker, 1.05 * p_forrige_mal) end;
    hvorfor := 'ny dato';
  end if;
  if d is null then
    -- Behovet er større enn det han rekker: så mye som er realistisk. Stiger høyst 5 % om dagen, så én god dag ikke hever det mye
    g := least((andel + tak) / 2 * rekker, coalesce(1.05 * p_forrige_mal, andel * rekker)); hvorfor := 'ingen dato';
  else g := krav[d]; end if;
  for fr in select * from jsonb_array_elements(coalesce(p_frister, '[]'::jsonb)) loop
    i := greatest(1, (fr->>'dager')::int + 1);
    if i <= array_length(p_f, 1) then gf := greatest(gf, (fr->>'antall')::numeric / (p_del * greatest(sum_f[i], 0.1))); end if;
  end loop;
  if gf > g then g := least(gf, tak * rekker); hvorfor := hvorfor || ', frist'; end if;
  return jsonb_build_object('kontormal', round(g, 2), 'dager', d, 'hvorfor', hvorfor, 'krav_frist', round(gf, 1), 'andel_av_tempo', round(g / greatest(p_tempo, 1), 2));
end $f$;

-- Regner den nye modellen for én dag og lagrer raden. p_gammel = planen fra den gamle formelen.
create or replace function public.dagsmal_skygge(p_dag date default (now() at time zone 'Europe/Oslo')::date,
    p_gammel jsonb default null, p_etterfyll boolean default false) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare
  k jsonb; n jsonb; start_tempo numeric; start_inn numeric; halv numeric; dtype text; r record; e jsonb; lang numeric; v_tempo numeric;
  v_inn numeric; del_ekte numeric; v_apne int; f numeric; fu numeric; ff numeric[]; fi numeric[]; forrige record; frister jsonb; sv jsonb;
  pk numeric; mal int; bunke numeric; aj date; i int; v_lose int; rad jsonb; gm int;
begin
  select tekst::jsonb into k from config where id = 'dagsmal-knotter';
  n := coalesce(k->'ny', '{}'::jsonb);
  start_tempo := coalesce((n->>'start_tempo')::numeric, 20); start_inn := coalesce((n->>'start_inn')::numeric, 15);
  halv := coalesce((n->>'tempo_halvering')::numeric, 14);

  -- 1) Gjør ferdig de siste dagene (tre, fordi noe kan være ført i etterkant), og lær av dem
  for r in select d.dag, d.mal_ny, d.plan_gammel p from dagsmal_dager d where d.dag between p_dag - 3 and p_dag - 1 loop
    e := dagsmal_resultat(r.dag);
    gm := least((r.p->>'maks')::int, greatest((r.p->>'min')::int, (e->>'inn')::int + (r.p->>'ned')::int)) + coalesce((r.p->>'lose')::int, 0);
    update dagsmal_dager d set inn = (e->>'inn')::int, gjoremal = (e->>'gjoremal')::int, svar = (e->>'svar')::int,
      husarbeid = (e->>'husarbeid')::int, lose = (e->>'lose')::int, utsatt = (e->>'utsatt')::int, bunke = (e->>'bunke')::int,
      unna = (e->>'unna')::int, avvik = (e->>'avvik')::int, ferdig = true, mal_gammel = gm,
      nadd_ny = (e->>'unna')::int >= r.mal_ny, nadd_gammel = (e->>'unna')::int >= gm, updated_at = now()
    where d.dag = r.dag and (d.ferdig, d.unna, d.inn, d.avvik, d.bunke, d.mal_gammel, d.nadd_ny)
      is distinct from (true, (e->>'unna')::int, (e->>'inn')::int, (e->>'avvik')::int, (e->>'bunke')::int, gm, (e->>'unna')::int >= r.mal_ny);
  end loop;
  perform dagsmal_laer(p_dag);

  -- 2) Realitetssjekken: hva en kontordag pleier å gi. Og det som ventes inn (14 dager), og hvor mye av «unna» som er gjøremål fra bunken
  with h as (
    select p_dag - d.dag alder, d.inn, d.gjoremal, d.unna, d.unna - 0.25 * d.bunke y,
      dagsmal_faktor('dagtype', coalesce(d.dagtype_fast, d.dagtype)) a, dagsmal_faktor('inn', coalesce(d.dagtype_fast, d.dagtype)) b
    from dagsmal_dager d where d.ferdig and d.dag < p_dag and d.dag >= p_dag - 365),
  l as (select (start_tempo * 2 + coalesce(sum(power(0.5, alder / (4 * halv)) * y), 0)) / (2 + coalesce(sum(power(0.5, alder / (4 * halv)) * a), 0)) v from h)
  select l.v, (l.v * 3 + coalesce(sum(power(0.5, alder / halv) * y), 0)) / (3 + coalesce(sum(power(0.5, alder / halv) * a), 0)),
         (start_inn * 2 + coalesce(sum(h.inn) filter (where alder <= 14), 0)) / (2 + coalesce(sum(b) filter (where alder <= 14), 0)),
         (10 + coalesce(sum(gjoremal) filter (where alder <= 28), 0)) / (14.0 + coalesce(sum(unna) filter (where alder <= 28), 0))
    into lang, v_tempo, v_inn, del_ekte from l left join h on true group by l.v;

  -- 3) Bunken nå (for en eldre dag: slik den var den morgenen, så godt det lar seg gjøre), og fristene
  if p_etterfyll then
    select count(*) into v_apne from tasks t where t.id !~ '^(tody|kjede)-' and t.e is null
      and (t.created_at at time zone 'Europe/Oslo')::date < p_dag
      and not ((coalesce(t.done,false) or coalesce(t.dropped,false)) and (t.done_at at time zone 'Europe/Oslo')::date < p_dag)
      and not (t.lang_bort is not null and t.lang_bort < p_dag and t.lang_til > p_dag);
  else
    v_apne := (gjoreliste_status(p_dag)->>'apne')::int;
    -- Samme frister som dagsmal_beregn(): frist, prosjektets dato, eller en dato satt fram i tid. Forfalte spres på tre dager.
    select jsonb_agg(jsonb_build_object('dager', x.dg, 'antall', x.ant) order by x.dg) into frister from (
      select q.dg, sum(count(*)) over (order by q.dg) ant from (
        select greatest(case when z.f < p_dag then coalesce((k->>'spre_forfalte_dager')::int, 3) - 1 else z.f - p_dag end, 0) dg from (
          select coalesce(t.frist, (k->'prosjekt_frister'->>t.p)::date,
            case when t.d > (t.created_at at time zone 'Europe/Oslo')::date and t.d >= p_dag then t.d end) f
          from tasks t where not coalesce(t.done,false) and not coalesce(t.dropped,false) and t.e is null and t.id !~ '^(tody|kjede)-'
            and not (t.lang_bort is not null and t.snooze = t.lang_til and t.lang_til > p_dag)) z
        where z.f is not null and z.f <= p_dag + 45) q group by q.dg) x;
  end if;
  if p_gammel is null then select tekst::jsonb into p_gammel from config where id = 'dagsmal-plan' and tekst::jsonb->>'dag' = p_dag::text and not tekst::jsonb ? 'modell'; end if;

  -- 4) Regnestykket
  dtype := coalesce((select d.dagtype_fast from dagsmal_dager d where d.dag = p_dag), dagsmal_dagtype(p_dag));
  -- Kontordager legges inn i kalenderen sent. En tom hverdag mer enn en uke fram regnes derfor som kontor så ofte som den pleier å bli det
  select (1.5 + count(*) filter (where coalesce(d.dagtype_fast, d.dagtype) = 'kontor')) / (3.0 + count(*)) into pk from dagsmal_dager d
    where d.ferdig and d.dag between p_dag - 60 and p_dag - 1 and coalesce(d.dagtype_fast, d.dagtype) in ('kontor', 'hverdag');
  select array_agg(case when g > 7 and t = 'hverdag' then pk * dagsmal_faktor('dagtype', 'kontor') + (1 - pk) * dagsmal_faktor('dagtype', t) else dagsmal_faktor('dagtype', t) end order by g),
         array_agg(dagsmal_faktor('inn', t) order by g) into ff, fi
    from (select g, coalesce((select d.dagtype_fast from dagsmal_dager d where d.dag = p_dag + g), dagsmal_dagtype(p_dag + g)) t from generate_series(0, 119) g) x;
  f := ff[1];
  select d.kontormal, d.plan_ajour - d.dag + 1 dager into forrige from dagsmal_dager d where d.dag = p_dag - 1;
  sv := dagsmal_regn(v_apne, v_inn, v_tempo, del_ekte, ff, fi, forrige.kontormal, forrige.dager, frister, n);
  -- Ukedagen slår først inn når den er sett minst seks ganger
  fu := case when (select fa.n from dagsmal_faktorer fa where fa.art = 'ukedag' and fa.navn = extract(isodow from p_dag)::text) >= 6
             then least(1.3, greatest(0.7, dagsmal_faktor('ukedag', extract(isodow from p_dag)::text))) else 1 end;
  mal := round(least(coalesce((n->>'maks')::numeric, 40), greatest(coalesce((n->>'min')::numeric, 3), (sv->>'kontormal')::numeric * f * fu)));

  -- 5) Til sammenligning: når er han ajour hvis han fortsetter som han pleier (ikke bare når målet)
  bunke := v_apne;
  for i in 1..120 loop
    bunke := bunke + v_inn * fi[i] - del_ekte * v_tempo * ff[i];
    if bunke <= 0 then aj := p_dag + i - 1; exit; end if;
  end loop;

  v_lose := least(greatest(0, coalesce((p_gammel->>'lose')::int, 0)), mal - 1);
  rad := sv || jsonb_build_object('tempo_lang', round(lang, 1), 'del_ekte', round(del_ekte, 2), 'ukedag', round(fu, 2), 'kontorandel', round(pk, 2), 'ajour_i_tempo', aj,
    'faktorsum_14', (select round(sum(x), 2) from unnest(ff[1:14]) x), 'frister', frister,
    -- Det nye målet i formen appene leser: min = maks gir samme mål hele dagen
    'plan', jsonb_build_object('modell', 'ny', 'min', mal - v_lose, 'maks', mal - v_lose, 'lose', v_lose, 'ned', greatest(1, mal - v_lose - round(v_inn)::int)));
  insert into dagsmal_dager as d (dag, dagtype, etterfylt, apne, innstrom, tempo, faktor, forventet, kontormal, plan_ajour, mal_ny, plan_gammel, grunnlag, vist)
  values (p_dag, dtype, p_etterfyll, v_apne, round(v_inn, 1), round(v_tempo, 1), f, round(v_tempo * f * fu, 1), (sv->>'kontormal')::numeric,
          p_dag + (sv->>'dager')::int - 1, mal, p_gammel, rad, case when coalesce(k->>'modell', 'gammel') = 'ny' then 'ny' else 'gammel' end)
  on conflict (dag) do update set dagtype = excluded.dagtype, etterfylt = excluded.etterfylt, apne = excluded.apne, innstrom = excluded.innstrom,
    tempo = excluded.tempo, faktor = excluded.faktor, forventet = excluded.forventet, kontormal = excluded.kontormal, plan_ajour = excluded.plan_ajour,
    mal_ny = excluded.mal_ny, plan_gammel = coalesce(excluded.plan_gammel, d.plan_gammel), grunnlag = excluded.grunnlag, vist = excluded.vist, updated_at = now();
  return rad->'plan';
end $f$;

revoke execute on function public.dagsmal_dagtype(date), public.dagsmal_faktor(text, text), public.dagsmal_laer(date),
  public.dagsmal_resultat(date), public.dagsmal_skygge(date, jsonb, boolean),
  public.dagsmal_regn(numeric, numeric, numeric, numeric, numeric[], numeric[], numeric, int, jsonb, jsonb) from public, anon, authenticated;

-- Knottene: bryteren står på «gammel»
update public.config set tekst = jsonb_pretty(jsonb_build_object('modell', 'gammel',
    'ny', '{"andel": 0.75, "tak": 0.9, "horisont_min": 10, "min": 3, "maks": 40, "tempo_halvering": 14, "start_tempo": 20, "start_inn": 15}'::jsonb) || tekst::jsonb),
    oppdatert = now()::text, version = version + 1
where id = 'dagsmal-knotter' and not tekst::jsonb ? 'modell';

-- dagsmal_beregn(): skyggen regnes rett før planen lagres. Endres i den gjeldende teksten og stopper hvis den ikke er som ventet.
do $m$
declare d text;
  fra constant text := E'  insert into config(id, tekst, oppdatert, version) values (''dagsmal-plan'', res::text, now()::text, 1)';
  blokk constant text := E'  -- Ny modell (Tor 22.12.2026): regnes og lagres hver natt i dagsmal_dager; vises bare når dagsmal-knotter.modell = «ny»\n'
    || E'  begin\n    if coalesce(k->>''modell'', ''gammel'') = ''ny'' then res := res || public.dagsmal_skygge(p_dag, res);\n'
    || E'    else perform public.dagsmal_skygge(p_dag, res); end if;\n'
    || E'  exception when others then raise warning ''dagsmal_skygge: %'', sqlerrm; end;\n';
begin
  select pg_get_functiondef('public.dagsmal_beregn(date,boolean)'::regprocedure) into d;
  if position('dagsmal_skygge' in d) > 0 then return; end if;
  if (length(d) - length(replace(d, fra, ''))) / length(fra) <> 1 then raise exception 'dagsmal_beregn er ikke som ventet'; end if;
  execute replace(d, fra, blokk || fra);
end $m$;
