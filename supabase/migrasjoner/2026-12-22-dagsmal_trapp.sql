-- Dagsmålet som en trapp (Tor 22.12.2026 kl. 10:24: «Ja» til målene kontor 40, hverdag 20, togdag 14, møtedag 13, helg 8, helligdag 3,
-- og «hvis det realistisk kommer mer enn 10 om dagen så må du faktisk føre det!! Da må jeg trenes opp til å gjøre mer»). gjoremal-1.
--
-- 1. Hver dagtype har sitt eget nivå. Det starter på tallene Tor sa ja til (dagsmal-knotter.ny.trapp.start).
-- 2. Når han når målet, går nivået for DEN dagtypen ett lite trinn opp (steg, andel av startnivået). Ellers står det stille. Aldri ned.
-- 3. Nivået stiger bare så langt det trengs for å bli ajour innen `horisont` dager med det som FAKTISK kommer inn (snitt 14 dager, uten tak)
--    og det som ligger der nå eller kan gjøres i løpet av tiden. Kommer det mer, må han høyere; blir han nesten ajour, stopper trappa.
-- 4. Ferie og helligdager har fast mål og flytter ikke trappa.
-- 5. Er det så lite igjen at nivået ville tømt lista på under ti dager, blir dagens mål lavere. Nivået står.
-- Nivået regnes på nytt fra historikken i dagsmal_dager hver natt, så noe som føres i etterkant kommer med. Alt lagres i grunnlag.trapp.
--
-- Tilbake til formelen: update config set tekst = jsonb_set(tekst::jsonb, '{ny,trapp,paa}', 'false')::text where id = 'dagsmal-knotter';
-- Feiler trappa, brukes startnivået, og det meldes i feilregisteret (dagsmal-trapp-feilet).

create or replace function public.dagsmal_trapp(p_dag date, p_type text, p_tr jsonb, p_inn numeric, p_del numeric, p_pk numeric)
returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare
  start jsonb := p_tr->'start'; steg numeric := coalesce((p_tr->>'steg')::numeric, 0.05); hor int := coalesce((p_tr->>'horisont')::int, 45);
  tak numeric := coalesce((p_tr->>'tak')::numeric, 2.5); niva jsonb := p_tr->'start'; topp jsonb := p_tr->'start'; fram jsonb;
  tt text[]; fi numeric[]; na int; kom int[]; r record; v numeric; g int; behov numeric; fast numeric := 0; kan numeric := 0; kan10 numeric := 0; faktor numeric; f10 numeric; mal int; b numeric; aj date; x text;
begin
  for r in select coalesce(d.dagtype_fast, d.dagtype) t, d.grunnlag->'trapp'->'topp' topp from public.dagsmal_dager d
    where d.dag >= (p_tr->>'fra')::date and d.dag < p_dag and d.ferdig and d.nadd_ny and d.vist = 'ny' and d.grunnlag ? 'trapp' order by d.dag loop
    continue when r.t in ('ferie', 'helligdag') or start->>r.t is null or r.topp->>r.t is null;
    v := (niva->>r.t)::numeric;
    niva := jsonb_set(niva, array[r.t], to_jsonb(greatest(v, least(v + steg * (start->>r.t)::numeric, (r.topp->>r.t)::numeric))));
  end loop;

  select array_agg(q.t order by q.g), array_agg(public.dagsmal_faktor('inn', q.t) order by q.g) into tt, fi
    from (select s.g, coalesce((select d.dagtype_fast from public.dagsmal_dager d where d.dag = p_dag + s.g), public.dagsmal_dagtype(p_dag + s.g)) t from generate_series(0, 119) s(g)) q;
  -- Åpne som kan gjøres nå, og hvor mange som kan gjøres først senere (startdato eller lagt bort)
  with a as (select greatest(coalesce(t.s, p_dag), coalesce(t.snooze, p_dag)) - p_dag dg from public.tasks t
    where t.id !~ '^(tody|kjede)-' and t.e is null and not coalesce(t.done, false) and not coalesce(t.dropped, false))
  select count(*) filter (where dg <= 0), (select array_agg((select count(*) from a where a.dg = s.g and s.g > 0)::int order by s.g) from generate_series(0, 119) s(g)) into na, kom from a;

  behov := na;
  for g in 1 .. hor loop
    behov := behov + p_inn * fi[g] + kom[g];
    if tt[g] in ('ferie', 'helligdag') then fast := fast + coalesce((start->>tt[g])::numeric, 0);
    elsif tt[g] = 'hverdag' and g > 8 then kan := kan + p_pk * (start->>'kontor')::numeric + (1 - p_pk) * (start->>'hverdag')::numeric;
    else kan := kan + (start->>tt[g])::numeric; end if;
  end loop;
  faktor := least(tak, greatest(1, (behov / p_del - fast) / greatest(kan, 1)));
  foreach x in array array['kontor', 'hverdag', 'tog', 'mote', 'helg'] loop
    topp := jsonb_set(topp, array[x], to_jsonb(round((start->>x)::numeric * faktor, 1)));
  end loop;

  -- Nesten ajour: høyst det som trengs for å tømme lista på ti dager
  behov := na;
  for g in 1 .. 10 loop
    behov := behov + p_inn * fi[g] + kom[g];
    kan10 := kan10 + case when tt[g] = 'hverdag' and g > 8 then p_pk * (niva->>'kontor')::numeric + (1 - p_pk) * (niva->>'hverdag')::numeric else (niva->>tt[g])::numeric end;
  end loop;
  f10 := least(1, behov / p_del / greatest(kan10, 1));
  mal := greatest(least(3, round((niva->>p_type)::numeric)), round((niva->>p_type)::numeric * case when p_type in ('ferie', 'helligdag') then 1 else f10 end));

  -- Når er han ajour hvis han akkurat når målet hver dag, og trappa stiger som over
  b := na; fram := niva;
  for g in 1 .. 120 loop
    v := case when tt[g] = 'hverdag' and g > 8 then p_pk * (fram->>'kontor')::numeric + (1 - p_pk) * (fram->>'hverdag')::numeric else (fram->>tt[g])::numeric end;
    b := b + p_inn * fi[g] + kom[g] - p_del * v;
    if b <= 0 then aj := p_dag + g - 1; exit; end if;
    x := case when tt[g] = 'hverdag' and g > 8 and p_pk >= 0.5 then 'kontor' else tt[g] end;
    if x not in ('ferie', 'helligdag') then
      fram := jsonb_set(fram, array[x], to_jsonb(greatest((fram->>x)::numeric, least((fram->>x)::numeric + steg * (start->>x)::numeric, (topp->>x)::numeric))));
    end if;
  end loop;
  return jsonb_build_object('mal', mal, 'niva', niva, 'topp', topp, 'faktor', round(faktor, 2), 'kan_na', na, 'inn', round(p_inn, 1), 'ajour', aj);
end $f$;
revoke all on function public.dagsmal_trapp(date, text, jsonb, numeric, numeric, numeric) from public, anon, authenticated;

do $m$
declare d text; r record;
begin
  select pg_get_functiondef('public.dagsmal_skygge(date,jsonb,boolean)'::regprocedure) into d;
  if position('dagsmal_trapp' in d) > 0 then return; end if;
  for r in select * from (values
    ($a$v_lose int; rad jsonb; gm int;$a$, $a$v_lose int; rad jsonb; gm int; trapp jsonb;$a$),
    ($a$  -- 5) Til sammenligning:$a$, $a$  -- Trappa (Tor 22.12.2026) setter målet når den er på; formelen over lagres ved siden av (2026-12-22-dagsmal_trapp.sql)
  if coalesce((n#>>'{trapp,paa}')::boolean, false) and not p_etterfyll and p_dag >= (n#>>'{trapp,fra}')::date then
    begin
      trapp := public.dagsmal_trapp(p_dag, dtype, n->'trapp', v_inn, del_ekte, pk) || jsonb_build_object('formel', mal);
      mal := (trapp->>'mal')::int;
      if mal is null then raise exception 'trappa ga ikke noe mål'; end if;
    exception when others then
      trapp := null; mal := coalesce((n#>>array['trapp', 'start', dtype])::int, 13);
      perform public.feiljakt_meld('dagsmal-trapp-feilet', 'hoy', format('Trappa for dagsmålet feilet for %s, så startnivået brukes: %s', p_dag, sqlerrm));
    end;
  end if;

  -- 5) Til sammenligning:$a$),
    ($a$'frister', frister,$a$, $a$'frister', frister, 'trapp', trapp,$a$)) v(fra, til) loop
    if (length(d) - length(replace(d, r.fra, ''))) / length(r.fra) <> 1 then raise exception 'dagsmal_skygge er ikke som ventet: %', r.fra; end if;
    d := replace(d, r.fra, r.til);
  end loop;
  execute d;
end $m$;

update public.config set tekst = jsonb_set(tekst::jsonb, '{ny,trapp}', '{"paa": true, "fra": "2026-12-23", "start": {"kontor": 40, "hverdag": 20, "tog": 14, "mote": 13, "helg": 8, "ferie": 8, "helligdag": 3}, "steg": 0.05, "horisont": 45, "tak": 2.5}')::text,
  version = version + 1, oppdatert = to_char(now() at time zone 'Europe/Oslo', 'YYYY-MM-DD HH24:MI')
  where id = 'dagsmal-knotter' and tekst::jsonb #> '{ny,trapp}' is null;
