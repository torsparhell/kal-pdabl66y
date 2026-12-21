-- Tetting etter gjennomgangen 21.12.2026 (funnene 2026-12-21-ny-supabase-1, -2 og -3). Tor sa ja 21.12.2026.
-- Kjørt i databasen som migrasjonen db_tetting_funksjoner. Gammel tekst for de fire funksjonene som fikk vakt ligger i
-- backup.config_arkiv med id fn-<navn>-for-db-tetting-20261221. Ingen funksjon gjør noe annet enn før for eieren,
-- cron, service role eller kjøringene.
--
-- Vakta er den samme som i husarbeid_gjort og regnskap_bilag_finn (gjennomgangen 21.12.2026):
--   coalesce(auth.role(), '') in ('authenticated', 'anon') and not public.is_owner()  → ingen tilgang.
-- Cron, postgres og rollen kjoring har ingen innlogging (auth.role() er tom), og service role heter «service_role»,
-- så de slipper gjennom. Funksjonene under er SQL-funksjoner, som ikke kan kaste feil: andre enn eieren får tomt svar
-- (som husarbeid_gjort gir 0).

-- ── A. Kalles av appene som innlogget eier, eller har tilgang for innloggede med vilje: vakt i funksjonen ─────────────────────────────────────────────────────

-- Regnskap (iPhone og Mac): nedtellingen for e-postlesingen.
create or replace function public.regnskap_epost_status() returns json
 language sql stable security definer set search_path to 'public' as $function$
  -- Nedtellingen i Regnskap (Tor 10.12.2026). bilder: venter på telefonen. les_selv: filer telefonen ga opp etter 5 forsøk
  -- og som ser ut som bilag for en åpen banklinje (Tor 11.12.2026: 87 var alt for mange)
  -- Tetting 21.12.2026: bare eieren (eller interne kall uten innlogging) får svar
  select json_build_object(
    'lest', (select count(*) from public.regnskap_epost_lest),
    'igjen', (select (content::jsonb->>'igjen')::int from net._http_response
              where content like '{"lest":%"igjen":%' order by created desc limit 1),
    'bilder', (select count(*) from public.regnskap_epost_vedlegg v join public.regnskap_epost_lest e using (uid)
               where not e.til_fiken and not v.lest_tlf and v.forsok < 5 and ((v.mime ilike 'image/%' or v.filnavn ~* '\.(jpe?g|png|heic)$')
                 or ((v.mime ilike '%pdf%' or v.filnavn ~* '\.pdf$') and v.total is null and v.belop is null))),
    'bilder_lest', (select count(*) from public.regnskap_epost_vedlegg v join public.regnskap_epost_lest e using (uid)
               where not e.til_fiken and v.lest_tlf),
    'les_selv', (select count(*) from public.regnskap_epost_vedlegg v join public.regnskap_epost_lest e using (uid)
               where not e.til_fiken and not v.lest_tlf and v.forsok >= 5 and ((v.mime ilike 'image/%' or v.filnavn ~* '\.(jpe?g|png|heic)$')
                 or ((v.mime ilike '%pdf%' or v.filnavn ~* '\.pdf$') and v.total is null and v.belop is null))
                 and public.regnskap_les_selv_aktuell(e.emne, v.filnavn, e.dato)))
  where not (coalesce(auth.role(), '') in ('authenticated', 'anon') and not public.is_owner()) $function$;

-- Regnskap: brukes av regnskap_epost_les_selv() (appen, med innringerens rettigheter) og regnskap_epost_status().
create or replace function public.regnskap_les_selv_aktuell(p_emne text, p_filnavn text, p_dato timestamp with time zone) returns boolean
 language sql stable security definer set search_path to 'public' as $function$
  -- Tetting 21.12.2026: bare eieren (eller interne kall uten innlogging) får annet enn «nei»
  select not (coalesce(auth.role(), '') in ('authenticated', 'anon') and not public.is_owner())
    and coalesce(p_emne, '') !~* '\*\*\*spam'
    and (coalesce(p_emne, '') || ' ' || coalesce(p_filnavn, '')) ~* '\m(kvittering|faktura|receipt|invoice|ordre|order|bestilling|betaling|utlegg|refusjon|reiseregning|bilag|kjøp|purchase|billett)'
    and exists (select 1 from public.regnskap_banklinjer_status b
                where not coalesce(b.behandlet, false) and not coalesce(b.ignorert, false) and b.fort_id is null
                  and b.dato between (p_dato::date - 20) and (p_dato::date + 60))
$function$;

-- Morgenbriefen (rollen kjoring) bruker tallet. Innloggede fikk tilgang 21.12; nå bare eieren.
create or replace function public.gjoreliste_push_enheter_antall() returns integer
 language sql stable security definer set search_path to 'public' as $function$
  select count(*)::int from gjoreliste_push_enheter
  where not (coalesce(auth.role(), '') in ('authenticated', 'anon') and not public.is_owner()) $function$;

-- Kalles ikke direkte av appene: bare via gjoreliste_status() (triggere, stille push) og _brev_poeng_status() (Brev, Regnskap).
-- Her stoppes bare innloggede som ikke er eieren: poengfunksjonene i Brev og Regnskap har egen nøkkelsjekk og kan
-- komme uten innlogging, og de skal ikke miste tallet. Uten innlogging kan funksjonen ikke kalles direkte.
create or replace function public.dagsmal_lose(p_dag date default ((now() at time zone 'Europe/Oslo'::text))::date) returns jsonb
 language sql stable security definer set search_path to 'public' as $function$
  with v as (select greatest(1, coalesce((select (tekst::jsonb->>'poeng_per_oppgave')::int from config where id = 'dagsmal-plan'), 35)) verdi),
  p as (select coalesce(sum(greatest(0, coalesce(w.pts, 15))), 0)::int poeng from wins w
        where w.d = p_dag and w.id !~ '^(spill-|brev-svar-|chore-|hjemme-)'),
  h as (select public.husarbeid_gjort(p_dag) n)
  select jsonb_build_object('poeng', p.poeng, 'verdi', v.verdi, 'husarbeid', h.n, 'oppgaver', p.poeng / v.verdi + h.n) from p, v, h
  where not (coalesce(auth.role(), '') = 'authenticated' and not public.is_owner());
$function$;

-- ── B. Kalles bare fra serveren (cron, triggere, andre funksjoner som kjører som eier, kjøringene): ikke for innloggede ──
-- Før: execute til authenticated (og service_role, kjoring). Etter: bare postgres, service_role og kjoring som før.
revoke execute on function public.mote_sakreferat(text) from public, anon, authenticated;              -- artefakten Møter (SQL-koblingen)
revoke execute on function public.mote_tekst_blandet(uuid) from public, anon, authenticated;          -- mote_vakt
revoke execute on function public.mote_vakt() from public, anon, authenticated;                       -- cron mote-vakt
revoke execute on function public.regnskap_epost_dublett(text) from public, anon, authenticated;      -- regnskap_koble, grundig, live
revoke execute on function public.regnskap_grundig_kjorer() from public, anon, authenticated;         -- regnskap_ki_status, regnskap_grundig_start
revoke execute on function public.regnskap_grundig_venter() from public, anon, authenticated;         -- regnskap_ki_status, regnskap_grundig_start
revoke execute on function public.regnskap_innboks_kilde_json(bigint) from public, anon, authenticated; -- regnskap_data
revoke execute on function public.regnskap_ki_konto_kjor(text, boolean) from public, anon, authenticated; -- cron, trigger, kjøringene
revoke execute on function public.regnskap_ki_sjekk_ferdig(bigint, text, integer, jsonb) from public, anon, authenticated; -- kjøringene
revoke execute on function public.regnskap_kontoforslag_sjekk() from public, anon, authenticated;     -- cron regnskap-kontoforslag-live
revoke execute on function public.regnskap_regninger_sjekk() from public, anon, authenticated;        -- cron regnskap-regninger
revoke execute on function public.regnskap_uten_betaling_merk() from public, anon, authenticated;     -- regnskap_koble

-- ── C. Ønskelista (skrotet 18.12.2026, bryteren står AV). Funksjonene beholdes, men ingen utenfra kan kalle dem. ──
-- Før: execute til PUBLIC (altså også uten innlogging) og authenticated. Slås lista på igjen: se ctx p-onskeliste.
revoke execute on function public.onskeliste_liste() from public, anon, authenticated;
revoke execute on function public.onskeliste_valg(uuid, text, text) from public, anon, authenticated;
revoke execute on function public.onskeliste_kommentar(uuid, text) from public, anon, authenticated;
revoke execute on function public.onskeliste_bestill_skisser() from public, anon, authenticated;
revoke execute on function public.onskeliste_stat(integer) from public, anon, authenticated;

-- ── D. Små funksjoner som var åpne uten innlogging og bare kalles av triggere og andre funksjoner ──
-- Før: execute til PUBLIC, anon og authenticated. Kjøringene hadde dem via PUBLIC og beholder dem.
revoke execute on function public.gjoreliste_koblet_kryss() from public, anon, authenticated;
revoke execute on function public.dagsmal_nadd_sjekk() from public, anon, authenticated;
revoke execute on function public.hjemme_bonus_sjekk(date) from public, anon, authenticated;
grant execute on function public.gjoreliste_koblet_kryss() to kjoring, service_role;
grant execute on function public.dagsmal_nadd_sjekk() to kjoring, service_role;
grant execute on function public.hjemme_bonus_sjekk(date) to kjoring, service_role;

-- Står med vilje:
--   sondag_kjoringer()  – bare navn og klokkeslett på fem faste kjøringer; kortet «Søndag kveld» i Kvotebruk bruker den.
--   vaner_kan_onske(uuid) – brukes i radtilgangen til vaner_meldinger og trening_meldinger for brukerne der.
