-- Det Tor har gjort uten at det fantes et gjøremål, føres som gjort med poeng (Tor 22.12.2026: «det er veldig deilig for meg å se alle
-- poengene komme og se et tall for hvor mye jeg har gjort»). Én gang per sak, på dagen det skjedde. gjoremal-1.
-- select gjoremal_gjort('{"t":"Ordnet …","gjort":"2026-12-17T10:02:00+01:00","p":"oko","src":[{"k":"e-post","mid":"<…>"}]}'::jsonb);
--   ført        ny rad, done = true. created_at = done_at, så den teller både som inn og unna den dagen
--   krysset_av  saken lå åpen: den er krysset av i stedet
--   finnes      alt ført (gjøremål eller wins)   ·   ligner  noe åpent fra samme e-post: velg selv, eller «likevel»
create or replace function public.gjoremal_gjort(p jsonb) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare r public.tasks; tr record; w record; likevel text := nullif(btrim(p->>'likevel'), ''); naar timestamptz := (p->>'gjort')::timestamptz;
begin
  if coalesce(btrim(p->>'t'), '') = '' or naar is null then raise exception 'trenger t (hva han gjorde) og gjort (når)'; end if;
  if naar > now() + interval '5 minutes' or naar < now() - interval '60 days' then raise exception 'gjort må være de siste 60 dagene: %', naar; end if;
  if jsonb_typeof(p->'src') is distinct from 'array' or jsonb_array_length(p->'src') = 0 then raise exception 'trenger src: hvor du så at det er gjort'; end if;
  for tr in select * from public.gjoremal_sjekk(p->>'t', p->>'w', p->'src') s where s.sikker or s.hvorfor = 'samme e-post eller lenke' order by (s.status = 'åpen') desc, s.sikker desc loop
    if tr.status = 'åpen' and tr.sikker then
      update public.tasks set done = true, done_at = naar, gjort_av = 'claude', note = concat_ws(' · ', nullif(note, ''), 'Funnet gjort: ' || (gjoremal_gjort.p->>'t')) where id = tr.id and e is null;
      if not found then return jsonb_build_object('resultat', 'ligner', 'id', tr.id, 't', tr.t, 'hjelp', 'Gjentakende gjøremål: legg dagen i log i stedet.'); end if;
      return jsonb_build_object('resultat', 'krysset_av', 'id', tr.id, 't', tr.t);
    elsif likevel is null and tr.status = 'åpen' then
      return jsonb_build_object('resultat', 'ligner', 'id', tr.id, 't', tr.t, 'hjelp', 'Er dette saken: kryss den av. Ellers kall igjen med "likevel".');
    elsif likevel is null and tr.status = 'gjort' then
      return jsonb_build_object('resultat', 'finnes', 'id', tr.id, 't', tr.t, 'nar', tr.nar);
    end if;
  end loop;
  select x.id, x.t into w from public.wins x where x.id like 'x%' and x.d between (naar at time zone 'Europe/Oslo')::date - 3 and (naar at time zone 'Europe/Oslo')::date + 3
    and extensions.similarity(lower(x.t), lower(p->>'t')) >= 0.55 limit 1;
  if w.id is not null and likevel is null then return jsonb_build_object('resultat', 'finnes', 'id', w.id, 't', w.t); end if;
  r := jsonb_populate_record(null::public.tasks, jsonb_build_object('id', 'gjort-' || to_char(naar at time zone 'Europe/Oslo', 'YYYYMMDD') || '-' || btrim(left(regexp_replace(translate(lower(p->>'t'), 'æøå', 'aoa'), '[^a-z0-9]+', '-', 'g'), 30), '-'),
      'p', 'inn', 'm', 0, 'i', 1, 'docs', '[]'::jsonb, 'log', '[]'::jsonb, 'weeks', '[]'::jsonb, 'forslag', '[]'::jsonb, 'note', 'Ført av Claude: gjort uten at det lå i lista')
      || jsonb_strip_nulls(p - array['imp', 'frist', 'e', 'kjede_id', 'steg', 'steg_av', 'dropped', 'snooze'])
      || jsonb_build_object('done', true, 'done_at', naar, 'created_at', naar, 'updated_at', now(), 'd', (naar at time zone 'Europe/Oslo')::date, 'dropped', false,
        'needs_triage', false, 'sorteres', false, 'origin', 'claude', 'gjort_av', 'claude'));
  insert into public.tasks select r.* on conflict (id) do nothing;
  if not found then return jsonb_build_object('resultat', 'finnes', 'id', r.id, 't', r.t); end if;
  return jsonb_build_object('resultat', 'ført', 'id', r.id, 't', r.t, 'dag', r.d);
end $f$;
revoke all on function public.gjoremal_gjort(jsonb) from public, anon, authenticated;
grant execute on function public.gjoremal_gjort(jsonb) to kjoring, service_role;

-- Instruksene. Bare disse avsnittene; stopper hvis teksten ikke er som ventet.
do $m$
declare r record; n int;
begin
  for r in select * from (values
    ('instruks-innboks', '- Ellers: rad i wins (id «x<ÅÅÅÅMMDD>-<kort-navn>», t i fortid, d, pts 5/10/15–20/30, src, at). Sjekk wins og tasks først så det ikke blir dobbelt. Prat, hilsener, autosvar og varsler teller ikke.',
     '- Fantes det ikke noe gjøremål (Tor 22.12.2026: «det er veldig deilig for meg å se alle poengene komme»): select public.gjoremal_gjort(''{"t":"<hva han gjorde, i fortid>","gjort":"<når, med tidssone>","p":…,"src":[…]}''::jsonb). Én gang per sak, og bare når kilden viser at det er gjort. Funksjonen sjekker gjøremål og wins, så det ikke blir dobbelt. Prat, hilsener, autosvar og varsler teller ikke, og heller ikke rene e-postsvar, bilag og banklinjer (de gir egne poeng). Før ikke nye rader i wins for dette.'),
    ('instruks-avkryss', '   Ikke juster hast og ikke stryk utgåtte – det gjør BRIEF.',
     '   Ikke juster hast og ikke stryk utgåtte – det gjør BRIEF.' || E'\n' || '   GJORT UTEN GJØREMÅL (Tor 22.12.2026): gå gjennom bevisene i 2a, 2b, 2c og 2f én gang til. Har Tor gjort noe ekte som ikke svarer til noe gjøremål, før det med gjoremal_gjort (regelen står i instruks-innboks, GJORT OG POENG). Skriv antallet i rapporten: «<n> ført som gjort».'),
    ('instruks-felles', '«uviktig» og «feil» er bare signaler – lag færre av samme slag, ingen regel.',
     '«uviktig» og «feil» er bare signaler – lag færre av samme slag når de er unødvendige, aldri færre ekte gjøremål (Tor 22.12.2026), ingen regel.'),
    ('instruks-felles', 'Lag likevel ikke tulleoppgaver: ikke ting som ikke trengs, dubletter eller ting han har sagt nei til før.',
     'Lag likevel ikke tulleoppgaver: ikke ting som ikke trengs, dubletter eller ting han har sagt nei til før. Er du i tvil om et EKTE gjøremål er «for mye», lag det (Tor 22.12.2026: «hvis det realistisk kommer mer enn 10 om dagen så må du faktisk føre det!! … slutt å lage bullshit, slutt å føre dobbelt men ikke slutt å telle ekte gjøremål bare fordi jeg ikke klarer å gjøre de! Det er mitt problem ikke ditt»). Dagsmålet, ajour-datoen og hvor mange som ligger der, er aldri grunn til å la være.'),
    ('instruks-forslag', 'KOSTNAD: Hold det smått (maks 10 nye oppgaver med forslag per kjøring).',
     'KOSTNAD: Hold det smått (maks 10 nye oppgaver med forslag per kjøring – gjelder bare hvor mange som får forslag, aldri hvor mange gjøremål du lager).'),
    ('instruks-felles', 'Tempoet er bare et tak. Målet kan derfor være lavt på julaften og høyt på kontordager – det er meningen.',
     'Tempoet er bare et tak. Målet kan derfor være lavt på julaften og høyt på kontordager – det er meningen. TRAPPA (Tor 22.12.2026: «Da må jeg trenes opp til å gjøre mer»): fra 23.12 har hver dagtype sitt eget mål (kontor 40, hverdag 20, togdag 14, møtedag 13, helg 8, helligdag 3). Når han når det, går den dagtypen 5 % opp, bare så langt det trengs for å bli ajour med det som faktisk kommer inn. Aldri ned fordi han bommet eller akkurat traff. Ferie og helligdager holdes utenfor. Regnes av dagsmal_trapp(); knotter i dagsmal-knotter.ny.trapp.'),
    ('instruks-felles', 'Søndag: se nadd_ny i dagsmal_dager for de siste tre ukene. Under 60 % nådd: senk',
     'Søndag: se nadd_ny i dagsmal_dager for de siste tre ukene, og skriv i rapporten hvor mange han nådde. Senk aldri trappa. Bare når den er slått av (ny.trapp.paa = false) og under 60 % er nådd: senk')) v(id, fra, til) loop
    select (length(tekst) - length(replace(tekst, r.fra, ''))) / length(r.fra) into n from public.config where id = r.id;
    if n is null or n <> 1 then raise exception '% er ikke som ventet (% treff): %', r.id, n, left(r.fra, 60); end if;
    update public.config set tekst = replace(tekst, r.fra, r.til), version = version + 1, oppdatert = to_char(now() at time zone 'Europe/Oslo', 'YYYY-MM-DD HH24:MI') where id = r.id;
  end loop;
end $m$;
