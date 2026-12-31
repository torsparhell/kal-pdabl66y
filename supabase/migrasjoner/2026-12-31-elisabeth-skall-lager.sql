-- Lageret av tomme apper («skall») til Elisabeth eies av databasen (Tor 31.12.2026). Oppskriften: trening/ny-app/README.md.
--  * elisabeth_reserver er lageret. Et skall er «ledig» (klar er satt) bare når koden er på main, den tomme appen ligger i intern testing,
--    testerlista er huket av og lenken er lagt inn. Regelen står på tabellen, så ingen kan merke noe halvferdig som klart.
--  * Bestillingen tar et ledig skall. Er det tomt, venter den, og får det første som blir ferdig (elisabeth_skall_fordel).
--  * Vakta (cron «elisabeth-vakt») ser alle bestillinger, også uten lenke. Det den ikke ordner, står i elisabeth_vakt_saker og app_feil.
--  * Ingen varsler til Tor. elisabeth_nye_apper_varsle er borte.
-- Kjøres i én transaksjon. Angre: funksjonene slik de var, ligger i backup.config_arkiv («fn-<navn>-20261231»).
set local lock_timeout = '3s';

alter table public.elisabeth_reserver
  add column if not exists pakke text unique check (pakke ~ '^no\.sparhell\.[a-z][a-z0-9]*$'),  -- pakkenavnet i Google Play
  add column if not exists holdt_av text not null default 'elisabeth',                             -- hvem skallet er holdt av til
  add column if not exists opprettet timestamptz not null default now(),
  add column if not exists kode_paa_main timestamptz,   -- vakta har sett koden (den tomme appen) på main
  add column if not exists i_testing timestamptz,       -- vakta har sett at Google bekreftet den tomme appen i intern testing
  add column if not exists testere timestamptz,         -- den som huket av testerlista i Google Play Console, har sagt fra
  add column if not exists brukt_av text;
alter table public.elisabeth_reserver alter column lenke drop not null, alter column klar drop not null, alter column klar drop default;
alter table public.elisabeth_reserver drop constraint if exists elisabeth_reserver_ledig;
alter table public.elisabeth_reserver add constraint elisabeth_reserver_ledig check (klar is null or brukt is not null
  or (pakke is not null and lenke is not null and kode_paa_main is not null and i_testing is not null and testere is not null));

-- Hun skal ha lenken til skallet. Bare nye bestillinger: de som finnes fra før, røres ikke.
alter table public.elisabeth_apper
  add column if not exists lenke_venter boolean not null default false,
  add column if not exists lenke_sendt timestamptz,      -- da meldingen med lenken faktisk lå i chatten hennes
  add column if not exists innhold_sendt timestamptz;    -- en chat har sendt innholdet til Google Play utenom byggejobben (elisabeth_innhold_klart)

create table if not exists public.elisabeth_vakt_saker (
  sak text primary key, melding text not null, forst timestamptz not null default now(), sist timestamptz not null default now(),
  lost timestamptz, feil_id bigint);                     -- raden i app_feil
alter table public.elisabeth_vakt_saker enable row level security;
drop policy if exists owner_all on public.elisabeth_vakt_saker;
create policy owner_all on public.elisabeth_vakt_saker for all to authenticated using (is_owner()) with check (is_owner());
revoke all on public.elisabeth_vakt_saker from anon, kjoring;

/* ---- Lageret ---- */
-- Nytt skall: gir nøkkelen (e5) med en gang, så to aldri lager det samme. p_pakke = den tomme appen i Google Play det tar over (tom: no.sparhell.<nøkkel>).
create or replace function public.elisabeth_skall_nytt(p_pakke text default null) returns table(nokkel text, pakke text) language plpgsql security definer set search_path to '' as $$
declare n int; r public.elisabeth_reserver;
begin
  perform pg_advisory_xact_lock(hashtext('elisabeth_ny_app'));
  select * into r from public.elisabeth_reserver x where x.pakke = p_pakke;
  if found then raise exception 'pakken % er alt skallet %', p_pakke, r.nokkel; end if;
  n := public.elisabeth_neste_nr();
  return query insert into public.elisabeth_reserver as x (nokkel, nr, navn_i_play, pakke) values ('e' || n, n, 'Ny app', coalesce(p_pakke, 'no.sparhell.e' || n)) returning x.nokkel, x.pakke;
end $$;

-- Setter skallet ledig når alt er på plass, og gir det med en gang til en bestilling som venter.
create or replace function public.elisabeth_skall_vurder(p_nokkel text) returns text language plpgsql security definer set search_path to '' as $$
declare r public.elisabeth_reserver; m text;
begin
  perform pg_advisory_xact_lock(hashtext('elisabeth_ny_app'));
  select * into r from public.elisabeth_reserver x where x.nokkel = p_nokkel for update;
  if not found then raise exception 'ukjent skall'; end if;
  if r.brukt is not null then return 'brukt'; end if;
  m := concat_ws(', ', case when r.kode_paa_main is null then 'koden på main' end, case when r.i_testing is null then 'den tomme appen i intern testing' end,
    case when r.testere is null then 'testerlista' end, case when r.lenke is null then 'lenken' end);
  if m <> '' then return 'mangler: ' || m; end if;
  update public.elisabeth_reserver x set klar = now() where x.nokkel = p_nokkel and x.klar is null;
  -- Ventet noen, får hun lenken nå, ikke ved neste runde: Google bruker opptil en time første gang.
  if public.elisabeth_skall_fordel() > 0 then
    begin perform backup.nettkall_send('elisabeth-vakt', '', '{}'::jsonb, 60000); exception when others then null; end;
  end if;
  return 'ledig';
end $$;

-- Kalles av den som har huket av testerlista «Elisabeth» i Google Play Console og kopiert lenken. Resten ser vakta selv.
create or replace function public.elisabeth_skall_testere(p_nokkel text, p_lenke text, p_navn text) returns text language plpgsql security definer set search_path to '' as $$
begin
  if p_lenke is null or p_lenke !~ '^https://play\.google\.com/apps/internaltest/[0-9]+$' then raise exception 'lenken skal være den testerne bruker (play.google.com/apps/internaltest/…)'; end if;
  if exists (select 1 from public.elisabeth_reserver x where x.lenke = p_lenke and x.nokkel <> p_nokkel) then raise exception 'lenken tilhører et annet skall'; end if;
  update public.elisabeth_reserver x set testere = now(), lenke = p_lenke, navn_i_play = p_navn where x.nokkel = p_nokkel and x.brukt is null;
  if not found then raise exception 'ukjent eller brukt skall'; end if;
  return public.elisabeth_skall_vurder(p_nokkel);
end $$;

-- Det vakta har sett på GitHub.
create or replace function public.elisabeth_skall_sett(p_nokkel text, p_kode boolean, p_testing boolean) returns text language plpgsql security definer set search_path to '' as $$
begin
  update public.elisabeth_reserver x set kode_paa_main = case when p_kode then coalesce(x.kode_paa_main, now()) else x.kode_paa_main end,
    i_testing = case when p_testing then coalesce(x.i_testing, now()) else x.i_testing end where x.nokkel = p_nokkel and x.brukt is null;
  return public.elisabeth_skall_vurder(p_nokkel);
end $$;

-- Bestillinger som venter på et skall, får de ledige i rekkefølge. En bestilling med eget skall under arbeid røres ikke.
-- Bestillingen bytter nøkkel til skallets, for koden, pakka og lenken følger skallet. Ingenting er laget på den gamle.
create or replace function public.elisabeth_skall_fordel() returns int language plpgsql security definer set search_path to '' as $$
declare a public.elisabeth_apper; r public.elisabeth_reserver; n int := 0;
begin
  perform pg_advisory_xact_lock(hashtext('elisabeth_ny_app'));
  loop
    select * into a from public.elisabeth_apper x where x.klar is null and x.levert is null
      and not exists (select 1 from public.elisabeth_reserver y where y.nokkel = x.nokkel) order by x.bestilt, x.nr limit 1 for update;
    exit when not found;
    select * into r from public.elisabeth_reserver y where y.brukt is null and y.klar is not null and y.holdt_av = 'elisabeth' order by y.nr limit 1 for update;
    exit when not found;
    update public.elisabeth_reserver y set brukt = now(), brukt_av = 'bestilling' where y.nokkel = r.nokkel;
    update public.elisabeth_apper x set nokkel = r.nokkel, nr = r.nr, klar = now(), lenke = r.lenke, navn_i_play = r.navn_i_play where x.nokkel = a.nokkel;
    update public.elisabeth_onsker o set app = r.nokkel where o.app = a.nokkel;
    update public.elisabeth_onsker o set fra_app = r.nokkel where o.fra_app = a.nokkel;
    update public.elisabeth_ikoner i set app = r.nokkel where i.app = a.nokkel;
    update public.elisabeth_husk h set app = r.nokkel where h.app = a.nokkel;
    n := n + 1;
  end loop;
  return n;
end $$;

-- Oversikten: påfyll når det er færre enn tre ledige, opp til seks.
create or replace function public.elisabeth_skall_status() returns jsonb language sql stable security definer set search_path to '' as $$
  with l as (select count(*) filter (where r.klar is not null)::int ledige, count(*) filter (where r.klar is null)::int underveis from public.elisabeth_reserver r where r.brukt is null and r.holdt_av = 'elisabeth'),
    v as (select count(*)::int n from public.elisabeth_apper a where a.klar is null and a.levert is null and not exists (select 1 from public.elisabeth_reserver y where y.nokkel = a.nokkel))
  select jsonb_build_object('ledige', l.ledige, 'underveis', l.underveis, 'bestillinger_uten_skall', v.n, 'lag_nye', case when l.ledige < 3 then greatest(0, 6 + v.n - l.ledige - l.underveis) else 0 end,
    'gjor_ferdig', coalesce((select jsonb_agg(jsonb_build_object('nokkel', r.nokkel, 'pakke', r.pakke, 'opprettet', r.opprettet, 'kode', r.kode_paa_main is not null, 'i_testing', r.i_testing is not null,
      'testere', r.testere is not null, 'lenke', r.lenke is not null) order by r.nr) from public.elisabeth_reserver r where r.brukt is null and r.klar is null), '[]'::jsonb)) from l, v $$;

/* ---- Bestillingen: som før, men bare et skall som er helt klart ---- */
create or replace function public.elisabeth_ny_app(p_user uuid, p_fra text, p_navn text, p_tekst text, p_oppgave text, p_meldinger uuid[], p_lovet text)
 returns text language plpgsql security definer set search_path to '' as $$
declare n_ text := public.elisabeth_rent_navn(p_navn); app_ text; n int; ny boolean := false; r public.elisabeth_reserver;
begin
  if p_user is null or not public.vaner_kan_onske(p_user) then raise exception 'ukjent konto'; end if;
  if n_ is null then raise exception 'navnet mangler'; end if;
  if not (public.elisabeth_nye_apper_bryter()->>'paa')::boolean then raise exception 'bestilling av nye apper er av'; end if;
  perform pg_advisory_xact_lock(hashtext('elisabeth_ny_app'));
  select a.nokkel into app_ from public.elisabeth_apper a where a.eier = p_user and lower(a.navn) = lower(n_) and a.levert is null order by a.nr limit 1;
  if found then
    if exists (select 1 from public.elisabeth_onsker o where o.user_id = p_user and o.app = app_ and o.meldinger && p_meldinger) then return app_; end if;
  else
    ny := true;
    perform public.elisabeth_skall_fordel();  -- den som har ventet lengst, går foran
    select * into r from public.elisabeth_reserver x where x.brukt is null and x.klar is not null and x.holdt_av = 'elisabeth' order by x.nr limit 1 for update;
    if found then
      app_ := r.nokkel;
      update public.elisabeth_reserver x set brukt = now(), brukt_av = 'bestilling' where x.nokkel = r.nokkel;
      insert into public.elisabeth_apper (nokkel, nr, eier, navn, navn_i_play, klar, lenke, lenke_venter) values (r.nokkel, r.nr, p_user, n_, r.navn_i_play, now(), r.lenke, true);
    else
      n := public.elisabeth_neste_nr(); app_ := 'e' || n;
      insert into public.elisabeth_apper (nokkel, nr, eier, navn, lenke_venter) values (app_, n, p_user, n_, true);
    end if;
  end if;
  insert into public.elisabeth_onsker (user_id, app, fra_app, tekst, oppgave, meldinger, lovet)
    values (p_user, app_, p_fra, left(coalesce(nullif(p_tekst, ''), n_), 40000),
      case when ny then 'Helt ny app. Den skal hete «' || n_ || '». ' else '' end || coalesce(p_oppgave, ''), p_meldinger, p_lovet);
  return app_;
end $$;

create or replace function public.elisabeth_appliste(p_user uuid, p_alle boolean default false) returns jsonb language sql stable security definer set search_path to '' as $$
  select public.elisabeth_nye_apper_bryter() || jsonb_build_object('reserve', exists (select 1 from public.elisabeth_reserver r where r.brukt is null and r.klar is not null and r.holdt_av = 'elisabeth'),
    'apper', coalesce((select jsonb_agg(jsonb_build_object('nokkel', a.nokkel, 'navn', a.navn, 'eier', a.eier,
      'fra_app', (select x.fra_app from public.elisabeth_onsker x where x.app = a.nokkel order by x.opprettet limit 1),
      'bestilt', a.bestilt, 'klar', a.klar is not null, 'lenke', a.lenke, 'levert', a.levert, 'apnet', a.apnet is not null, 'lenke_mangler', a.lenke_venter and a.lenke_sendt is null,
      'navn_mangler', a.lenke_venter and a.klar is not null and a.levert is null and a.navn is distinct from a.navn_i_play, 'innhold_sendt', a.innhold_sendt, 'ny_flyt', a.lenke_venter) order by a.nr)
    from public.elisabeth_apper a where a.eier = p_user or (p_user is null and p_alle)), '[]'::jsonb))
$$;

/* ---- Vakta ---- */
-- En sak vakta ikke får løst selv. Meldingen er teknisk, aldri navn eller hennes ord. null = løst. Står den et døgn etter at noen så på den, meldes den igjen.
create or replace function public.elisabeth_vakt_sak(p_sak text, p_melding text) returns void language plpgsql security definer set search_path to '' as $$
declare s public.elisabeth_vakt_saker; ny bigint;
begin
  select * into s from public.elisabeth_vakt_saker x where x.sak = p_sak for update;
  if p_melding is null then
    if s.sak is not null and s.lost is null then
      update public.elisabeth_vakt_saker x set lost = now() where x.sak = p_sak;
      update public.app_feil f set behandlet = now(), behandling = 'løste seg (vakta ser det ikke lenger)' where f.id = s.feil_id and f.behandlet is null;
    end if;
    return;
  end if;
  if s.sak is not null and s.lost is null and not exists (select 1 from public.app_feil f where f.id = s.feil_id and f.behandlet < now() - interval '1 day')
     and exists (select 1 from public.app_feil f where f.id = s.feil_id) then
    if s.melding <> p_melding or s.sist < now() - interval '1 hour' then update public.elisabeth_vakt_saker x set sist = now(), melding = p_melding where x.sak = p_sak; end if;
    return;
  end if;
  insert into public.app_feil (app, plattform, sted, melding) values ('elisabeth-apper', 'server', 'vakt:' || p_sak, left(p_melding, 1000)) returning id into ny;
  insert into public.elisabeth_vakt_saker as x (sak, melding, feil_id) values (p_sak, p_melding, ny)
    on conflict (sak) do update set melding = excluded.melding, feil_id = excluded.feil_id, sist = now(), lost = null, forst = case when x.lost is null then x.forst else now() end;
end $$;

-- Ser etter alt som kan ha stoppet, uten nett. Bare nøkler og tider.
create or replace function public.elisabeth_vakt_stopp() returns int language plpgsql security definer set search_path to '' as $$
declare v record; naa text[] := '{}'; st jsonb := public.elisabeth_skall_status(); paa boolean := (public.elisabeth_nye_apper_bryter()->>'paa')::boolean; siden timestamptz;
begin
  if (st->>'lag_nye')::int > 0 and paa then
    insert into public.vaner_oppsett (nokkel, verdi, oppdatert) values ('skall:lavt_siden', '1', now()) on conflict (nokkel) do nothing;
    select o.oppdatert into siden from public.vaner_oppsett o where o.nokkel = 'skall:lavt_siden';
  else delete from public.vaner_oppsett o where o.nokkel = 'skall:lavt_siden'; end if;
  for v in
    select 'uten-skall:' || a.nokkel sak, format('Bestillingen %s venter på et tomt skall, og ingen er ledige. Ta over et ledig venneapp-skall eller gjør ferdig et påbegynt (trening/ny-app/README.md). Den går videre av seg selv når et skall blir ledig.', a.nokkel) m
      from public.elisabeth_apper a where a.klar is null and a.levert is null and not exists (select 1 from public.elisabeth_reserver r where r.nokkel = a.nokkel)
    union all select 'eget-skall:' || a.nokkel, format('Bestillingen %s har eget skall, men er ikke meldt klar etter et døgn (elisabeth_ny_app_klar).', a.nokkel)
      from public.elisabeth_apper a where a.klar is null and a.levert is null and a.bestilt < now() - interval '24 hours' and exists (select 1 from public.elisabeth_reserver r where r.nokkel = a.nokkel)
    union all select 'ikke-levert:' || a.nokkel, format('Første utgave av %s er ikke levert %s timer etter at skallet var klart. Se kjøringene av trening-claude.yml og %s-android.yml.', a.nokkel, 6, a.nokkel)
      from public.elisabeth_apper a where a.klar < now() - interval '6 hours' and a.levert is null
    union all select 'uten-onske:' || a.nokkel, format('%s er bestilt og ikke levert, men ingen ønsker står i kø for den. Da bygges ingenting.', a.nokkel)
      from public.elisabeth_apper a where a.levert is null and a.bestilt < now() - interval '30 minutes' and not exists (select 1 from public.elisabeth_onsker o where o.app = a.nokkel and o.status = 'ny')
    union all select 'lenke:' || a.nokkel, format('Lenken til %s er ikke kommet fram i chatten etter en time.', a.nokkel)
      from public.elisabeth_apper a where a.lenke_venter and a.lenke_sendt is null and a.apnet is null and a.levert is null and a.klar < now() - interval '1 hour'
    union all select 'innhold:' || a.nokkel, format('Innholdet i %s er meldt sendt, men Google har ikke bekreftet en utgave med innhold etter to timer. Se kjøringene av %s-android.yml.', a.nokkel, a.nokkel)
      from public.elisabeth_apper a where a.innhold_sendt < now() - interval '2 hours' and a.levert is null
    union all select 'navn:' || a.nokkel, format('Navnet på %s er ikke byttet i Google Play. Se «Bytt navn» i trening/ny-app/README.md.', a.nokkel)
      from public.elisabeth_apper a where public.elisabeth_navn_star_igjen(a)
    union all select 'ukjent-app:' || o.app, format('Et ønske peker på %s, som ikke finnes.', o.app)
      from public.elisabeth_onsker o where o.status = 'ny' and o.app ~ '^e[0-9]' and not exists (select 1 from public.elisabeth_apper a where a.nokkel = o.app) group by o.app
    union all select 'skall:' || r.nokkel, format('Skallet %s er ikke ferdig etter et døgn. %s.', r.nokkel, 'Mangler: ' || concat_ws(', ', case when r.kode_paa_main is null then 'koden på main' end, case when r.i_testing is null then 'intern testing' end, case when r.testere is null then 'testerlista og lenken' end))
      from public.elisabeth_reserver r where r.brukt is null and r.klar is null and r.opprettet < now() - interval '24 hours'
    union all select 'lager', format('Færre enn tre tomme skall har vært ledige i to døgn (nå %s). Påfyllet virker ikke. Se select elisabeth_skall_status();', st->>'ledige') where siden < now() - interval '2 days'
    union all select 'vakta', 'Edge-funksjonen elisabeth-vakt har ikke fullført en runde på 45 minutter.'
      from public.vaner_oppsett o where o.nokkel = 'vakt:logg' and o.oppdatert < now() - interval '45 minutes'
  loop perform public.elisabeth_vakt_sak('stopp:' || v.sak, v.m); naa := naa || ('stopp:' || v.sak); end loop;
  for v in select s.sak from public.elisabeth_vakt_saker s where s.lost is null and s.sak like 'stopp:%' and s.sak <> all(naa) loop perform public.elisabeth_vakt_sak(v.sak, null); end loop;
  return cardinality(naa);
end $$;

-- Det cron-jobben «elisabeth-vakt» kjører hvert 10. minutt. Svikter en del, går de andre likevel.
create or replace function public.elisabeth_vakt_kjor() returns void language plpgsql security definer set search_path to '' as $$
begin
  begin perform public.elisabeth_skall_fordel(); perform public.elisabeth_vakt_stopp(); perform public.elisabeth_vakt_sak('databasen', null);
  exception when others then perform public.elisabeth_vakt_sak('databasen', 'Vaktas del i databasen stoppet: ' || sqlstate); end;
  perform backup.nettkall_send('elisabeth-vakt', '', '{}'::jsonb, 60000);
end $$;

-- Innholdet ble laget og sendt fra en chat, ikke av byggejobben: si fra med dette ene kallet når sendingen er startet eller ferdig. Vakta ser selv at Google har fått
-- en utgave med innhold, og da først får hun meldingen med varsel på telefonen, ønskene lukkes og appen regnes som levert (_felles/skall.ts, seEtterInnhold).
create or replace function public.elisabeth_innhold_klart(p_app text) returns text language plpgsql security definer set search_path to '' as $$
declare a public.elisabeth_apper;
begin
  select * into a from public.elisabeth_apper x where x.nokkel = p_app for update;
  if not found then raise exception 'ukjent app'; end if;
  if a.levert is not null then return 'levert fra før: en vanlig oppdatering, og hun har fått beskjed om den første'; end if;
  if a.lenke is null then raise exception 'appen har ingen lenke ennå'; end if;
  update public.elisabeth_apper x set innhold_sendt = now() where x.nokkel = p_app;
  perform backup.nettkall_send('elisabeth-vakt', '', '{}'::jsonb, 60000);
  return 'notert: hun får beskjed når Google har utgaven (sjekkes nå og hvert 10. minutt). Se levert i elisabeth_apper.';
end $$;
revoke all on function public.elisabeth_innhold_klart(text) from public, anon, authenticated, kjoring;

-- Morgensjekken leser sakene herfra (bare databasen skriver dem, mens hvem som helst kan skrive i app_feil).
create or replace function public.elisabeth_vakt_apne() returns jsonb language sql stable security definer set search_path to '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('sak', s.sak, 'melding', s.melding, 'forst', s.forst, 'feil_id', s.feil_id) order by s.forst), '[]'::jsonb) from public.elisabeth_vakt_saker s
  join public.app_feil f on f.id = s.feil_id and f.behandlet is null where s.lost is null $$;

drop function if exists public.elisabeth_reserve_neste();
drop function if exists public.elisabeth_reserve_klar(text, text, text);

/* ---- Prøvekonto til helhetstesten (trening/ny-app/README.md «Helhetstest»). Elisabeth ser ingenting: alt er låst til kontoen. ---- */
create or replace function public.elisabeth_prove_id() returns uuid language sql stable security definer set search_path to '' as $$
  select x.id from auth.users x where x.email = 'elisabeth-prove' || chr(64) || 'oppdiktet.invalid' $$;

create or replace function public.elisabeth_prove_start() returns text language plpgsql security definer set search_path to '' as $$
declare u uuid := gen_random_uuid(); e text := 'elisabeth-prove' || chr(64) || 'oppdiktet.invalid';
begin
  if public.elisabeth_prove_id() is not null then raise exception 'prøvekontoen finnes alt: kjør select elisabeth_prove_rydd() først'; end if;
  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token, recovery_token, email_change, email_change_token_new)
    values ('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated', e, '', now(), '{"provider":"email","providers":["email"],"vaner":true}', '{}', now(), now(), '', '', '', '');
  insert into auth.identities (id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), u, u::text, 'email', jsonb_build_object('sub', u::text, 'email', e, 'email_verified', true), now(), now(), now());
  update public.vaner_oppsett o set verdi = (o.verdi::jsonb || to_jsonb(u::text))::text where o.nokkel = 'onske_brukere';
  return 'klar: select elisabeth_prove_innlogg(); så select elisabeth_prove_si(<melding>);';
end $$;

-- Logger inn med et nytt, tilfeldig passord som ingen får se. Billetten varer en time og ligger i svaret fra innloggingen.
create or replace function public.elisabeth_prove_innlogg() returns text language plpgsql security definer set search_path to '' as $$
declare u uuid := public.elisabeth_prove_id(); pw text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''); r bigint;
begin
  if u is null then raise exception 'ingen prøvekonto: select elisabeth_prove_start()'; end if;
  update auth.users x set encrypted_password = extensions.crypt(pw, extensions.gen_salt('bf', 10)) where x.id = u;
  select net.http_post(url := 'https:/' || '/oqdjxiokzjepznvhbvkn.supabase.co/auth/v1/token?grant_type=password', headers := '{"content-type":"application/json","apikey":"sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"}'::jsonb,
    body := jsonb_build_object('email', 'elisabeth-prove' || chr(64) || 'oppdiktet.invalid', 'password', pw), timeout_milliseconds := 15000) into r;
  insert into public.vaner_oppsett (nokkel, verdi, oppdatert) values ('prove:innlogging', r::text, now()) on conflict (nokkel) do update set verdi = excluded.verdi, oppdatert = now();
  return 'innlogget om noen sekunder';
end $$;

-- Skriver i chatten som prøvekontoen, og kaller live-svaret akkurat som appen gjør. Les svaret med elisabeth_prove_les().
create or replace function public.elisabeth_prove_si(p_tekst text, p_app text default 'hard75') returns text language plpgsql security definer set search_path to '' as $$
declare u uuid := public.elisabeth_prove_id(); billett text;
begin
  select (h.content::jsonb)->>'access_token' into billett from net._http_response h join public.vaner_oppsett o on o.nokkel = 'prove:innlogging' and h.id = o.verdi::bigint;
  if u is null or billett is null then raise exception 'ikke innlogget: select elisabeth_prove_innlogg()'; end if;
  insert into public.trening_meldinger (user_id, app, rolle, tekst, status, versjon) values (u, p_app, 'bruker', p_tekst, 'ny', '99.0');
  perform net.http_post(url := 'https:/' || '/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/trening-claude', headers := jsonb_build_object('content-type', 'application/json', 'authorization', 'Bearer ' || billett, 'apikey', 'sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH'),
    body := jsonb_build_object('app', p_app), timeout_milliseconds := 90000);
  return 'sendt';
end $$;

-- Chatten, bestillingen og skallet til prøvekontoen. Viser aldri noe fra andre kontoer.
create or replace function public.elisabeth_prove_les() returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object(
    'chat', (select jsonb_agg(jsonb_build_object('app', m.app, 'rolle', m.rolle, 'tekst', m.tekst, 'knapp', m.knapp, 'varsel', m.varsel, 'status', m.status, 'tid', m.opprettet) order by m.opprettet) from public.trening_meldinger m where m.user_id = public.elisabeth_prove_id()),
    'ikoner', (select jsonb_agg(jsonb_build_object('nr', i.nr, 'navn', i.navn, 'app', i.app) order by i.nr) from public.elisabeth_ikoner i where i.user_id = public.elisabeth_prove_id()),
    'apper', (select jsonb_agg(to_jsonb(a) - 'eier') from public.elisabeth_apper a where a.eier = public.elisabeth_prove_id()),
    'onsker', (select jsonb_agg(jsonb_build_object('app', o.app, 'fra_app', o.fra_app, 'status', o.status, 'oppgave', o.oppgave)) from public.elisabeth_onsker o where o.user_id = public.elisabeth_prove_id()),
    'lager', public.elisabeth_skall_status(), 'saker', public.elisabeth_vakt_apne()) $$;

-- Fjerner kontoen og alt den har bestilt. Skallene den brukte, går tilbake til lageret, men blir først ledige når vakta igjen har sett en TOM app
-- på main og i intern testing (lag.py --paa-nytt).
create or replace function public.elisabeth_prove_rydd() returns jsonb language plpgsql security definer set search_path to '' as $$
declare u uuid; brukt_ text[];
begin
  u := public.elisabeth_prove_id();
  if u is null then return '{"ryddet": false}'; end if;
  perform pg_advisory_xact_lock(hashtext('elisabeth_ny_app'));
  select coalesce(array_agg(a.nokkel), '{}') into brukt_ from public.elisabeth_apper a where a.eier = u;
  update public.vaner_oppsett o set verdi = (o.verdi::jsonb - u::text)::text where o.nokkel = 'onske_brukere';
  delete from public.elisabeth_onsker o where o.user_id = u;
  delete from public.elisabeth_ikoner i where i.user_id = u;
  delete from public.elisabeth_husk h where h.user_id = u;
  delete from public.trening_meldinger m where m.user_id = u;
  delete from public.vaner_meldinger m where m.user_id = u;
  delete from public.trening_data d where d.user_id = u;
  delete from public.elisabeth_apper a where a.eier = u;
  delete from net._http_response h using public.vaner_oppsett o where o.nokkel = 'prove:innlogging' and h.id = o.verdi::bigint;
  delete from public.vaner_oppsett o where o.nokkel = 'prove:innlogging' or split_part(o.nokkel, ':', 1) = any(brukt_) or o.nokkel like 'svarer:' || u || ':%';
  delete from public.elisabeth_reserver r where r.nokkel = any(brukt_) and r.pakke like 'no.sparhell.prove%';
  update public.elisabeth_reserver r set brukt = null, brukt_av = null, klar = null, kode_paa_main = null, i_testing = null, opprettet = now() where r.nokkel = any(brukt_);
  delete from auth.users x where x.id = u;
  return jsonb_build_object('ryddet', true, 'skall_som_ma_tommes', (select coalesce(jsonb_agg(r.nokkel), '[]') from public.elisabeth_reserver r where r.nokkel = any(brukt_)));
end $$;

-- Bare databasen og Edge-funksjonene
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'elisabeth_skall_%' or p.proname like 'elisabeth_prove_%' or p.proname in ('elisabeth_vakt_sak', 'elisabeth_vakt_stopp', 'elisabeth_vakt_kjor', 'elisabeth_vakt_apne')) loop
    execute format('revoke all on function %s from public, anon, authenticated, kjoring', f);
  end loop;
  grant execute on function public.elisabeth_vakt_apne() to kjoring;
end $$;
