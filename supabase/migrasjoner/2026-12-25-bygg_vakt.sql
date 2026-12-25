-- Byggevakt for Claude Code (Tor 25.12.2026). Se BYGGEVAKT.md. Chat er ikke berørt: skyen tar bare bygg med en Code-commit i seg
-- (linja «Bygg-vakt: code» i commit-meldingen). GitHub skriver hit gjennom Edge-funksjonen bygg-logg.
create table public.bygg_vakt (
  run_id bigint primary key,
  app text not null,                       -- workflow-fila uten .yml, f.eks. handle-ios
  sha text not null default '',
  melding text,
  forsok int not null default 0,
  status text not null check (status in ('gront', 'rodt', 'avbrutt', 'uten_maskin', 'apple')),
  fra_code boolean not null default false, -- en Code-commit er med i det som er nytt siden sist grønt
  utdrag text,
  ferdig timestamptz not null default now(),
  lagt_inn timestamptz not null default now(),
  tatt_av text, tatt_tid timestamptz, tatt_til timestamptz,
  losning text, lost timestamptz,
  sky_tid timestamptz, sky_forsok int not null default 0,
  varslet timestamptz
);
create index bygg_vakt_aapne on public.bygg_vakt (ferdig) where status = 'rodt' and losning is null;
create index bygg_vakt_app on public.bygg_vakt (app, run_id);
alter table public.bygg_vakt enable row level security;
create policy owner_all on public.bygg_vakt for all to authenticated using (public.is_owner()) with check (public.is_owner());
revoke all on public.bygg_vakt from anon;

-- Én lås for alt som reserverer, så to maskiner aldri får samme feil
create or replace function public.bygg_vakt_lagre(p jsonb) returns int language plpgsql security definer set search_path to '' as $$
declare r record; n int := 0; f public.bygg_vakt;
begin
  perform pg_advisory_xact_lock(hashtext('bygg_vakt'));
  for r in select * from jsonb_to_recordset(p) as x(run_id bigint, app text, sha text, melding text, forsok int, status text, fra_code boolean, utdrag text, ferdig timestamptz) order by run_id loop
    select * into f from public.bygg_vakt where run_id = r.run_id;
    continue when found and (f.forsok > r.forsok or (f.forsok = r.forsok and f.status = r.status));
    insert into public.bygg_vakt as b (run_id, app, sha, melding, forsok, status, fra_code, utdrag, ferdig)
      values (r.run_id, r.app, r.sha, r.melding, r.forsok, r.status, coalesce(r.fra_code, false), r.utdrag, coalesce(r.ferdig, now()))
    on conflict (run_id) do update set app = excluded.app, sha = excluded.sha, melding = excluded.melding, forsok = excluded.forsok, status = excluded.status,
      fra_code = excluded.fra_code, utdrag = excluded.utdrag, ferdig = excluded.ferdig,
      -- et nytt forsøk som er rødt igjen, åpnes på nytt. En reservasjon tatt før GitHub rakk å melde (forsok 0), beholdes.
      losning = case when b.forsok = 0 then b.losning end, lost = case when b.forsok = 0 then b.lost end,
      tatt_av = case when b.forsok = 0 or b.tatt_til > now() then b.tatt_av end,
      tatt_til = case when b.forsok = 0 or b.tatt_til > now() then b.tatt_til end;
    n := n + 1;
    if r.status = 'gront' then
      update public.bygg_vakt set losning = 'grønt i ' || r.run_id, lost = now() where app = r.app and run_id < r.run_id and status in ('rodt', 'uten_maskin') and losning is null;
    elsif r.status = 'rodt' then
      if exists (select 1 from public.bygg_vakt where app = r.app and run_id > r.run_id and status = 'gront') then
        update public.bygg_vakt set losning = 'grønt i et nyere bygg', lost = now() where run_id = r.run_id;
      else
        -- den som holder på med forrige feil i appen, beholder den nye også
        update public.bygg_vakt ny set tatt_av = g.tatt_av, tatt_tid = g.tatt_tid, tatt_til = g.tatt_til
          from (select * from public.bygg_vakt where app = r.app and run_id < r.run_id and status = 'rodt' and losning is null and tatt_til > now() order by run_id desc limit 1) g
          where ny.run_id = r.run_id and ny.tatt_av is null;
        update public.bygg_vakt set losning = 'fortsetter i ' || r.run_id, lost = now() where app = r.app and run_id < r.run_id and status = 'rodt' and losning is null;
      end if;
    end if;
  end loop;
  return n;
end $$;

-- Reserver en feil: select bygg_ta(<run_id>, 'Handle på Macen');  ok = false: en annen har den. Tar alle røde bygg fra samme commit.
create or replace function public.bygg_ta(p_run bigint, p_hvem text, p_minutter int default 60) returns jsonb language plpgsql security definer set search_path to '' as $$
declare f public.bygg_vakt;
begin
  if coalesce(trim(p_hvem), '') = '' then raise exception 'Si hvem som tar den'; end if;
  perform pg_advisory_xact_lock(hashtext('bygg_vakt'));
  select * into f from public.bygg_vakt where run_id = p_run;
  if not found then   -- GitHub har ikke rukket å melde den ennå
    insert into public.bygg_vakt (run_id, app, status) values (p_run, 'ukjent', 'rodt') returning * into f;
  end if;
  if f.losning is not null then return jsonb_build_object('ok', false, 'grunn', f.losning); end if;
  if f.tatt_til > now() and f.tatt_av <> p_hvem then
    return jsonb_build_object('ok', false, 'grunn', 'tatt av ' || f.tatt_av, 'til', f.tatt_til);
  end if;
  update public.bygg_vakt set tatt_av = p_hvem, tatt_tid = now(), tatt_til = now() + make_interval(mins => least(greatest(p_minutter, 5), 180))
    where status = 'rodt' and losning is null and (run_id = p_run or (sha = f.sha and f.sha <> '')) and (tatt_til is null or tatt_til < now() or tatt_av = p_hvem);
  return jsonb_build_object('ok', true, 'bygg', (select jsonb_agg(jsonb_build_object('run_id', run_id, 'app', app, 'sha', left(sha, 8), 'utdrag', utdrag))
    from public.bygg_vakt where tatt_av = p_hvem and tatt_til > now() and losning is null));
end $$;

-- Gi den fra deg (uten løsning: en annen maskin kan ta den med en gang) eller lukk den (med løsning). Grønt bygg lukker den av seg selv.
create or replace function public.bygg_slipp(p_run bigint, p_hvem text, p_losning text default null) returns boolean language plpgsql security definer set search_path to '' as $$
begin
  perform pg_advisory_xact_lock(hashtext('bygg_vakt'));
  if p_hvem = 'sky' and p_losning is null then   -- et nyere bygg av appen er i gang: vent på det, og la det ikke telle som skyens forsøk
    update public.bygg_vakt set tatt_av = 'nyere bygg', tatt_tid = now(), tatt_til = now() + interval '45 minutes', sky_tid = null
      where run_id = p_run and tatt_av = 'sky' and losning is null;
    return found;
  end if;
  update public.bygg_vakt set tatt_av = null, tatt_tid = null, tatt_til = null, losning = p_losning, lost = case when p_losning is not null then now() end
    where run_id = p_run and tatt_av = p_hvem and losning is null;
  return found;
end $$;

-- Navnet Tor kjenner, til varselet (prøven 25.12.2026: «edge-utlegg» sa ham ingenting, og teksten ble kuttet på telefonen)
create or replace function public.bygg_navn(p_app text) returns text language sql immutable set search_path to '' as $$
  select case p_app when 'edge-utlegg' then 'Databasen' when 'chrome' then 'Chrome-utvidelsen' when 'brev-windows' then 'Brev for Windows' else
    coalesce((jsonb_build_object('gjoreliste', 'Gjøreliste', 'mote', 'Møter', 'loft', 'Løft', 'voidlink', 'Moonbum') ->> regexp_replace(p_app, '-(ios|mac|android)$', '')),
             initcap(regexp_replace(p_app, '-(ios|mac|android)$', '')))
    || case when p_app ~ '-ios$' then ' for iPhone' when p_app ~ '-mac$' then ' for Mac' when p_app ~ '-android$' then ' for Android' else '' end end $$;
revoke execute on function public.bygg_navn(text) from public, anon, authenticated;

-- Reserven: ingen har tatt feilen på 20 minutter → skyen får ett forsøk per app i døgnet, høyst tre i døgnet til sammen.
-- Er det brukt opp, eller bryteren (planlagt_jobb «byggfeil».aktiv) av, får Tor ett varsel.
create or replace function public.bygg_vakt_tikk() returns text language plpgsql security definer set search_path to '' as $$
declare r record; start boolean := false; paa boolean; brukt int; ut text := '';
begin
  if not exists (select 1 from public.bygg_vakt where status = 'rodt' and losning is null and fra_code and varslet is null) then return null; end if;
  perform pg_advisory_xact_lock(hashtext('bygg_vakt'));
  select aktiv into paa from public.planlagt_jobb where jobb = 'byggfeil';
  select count(*) into brukt from public.kreditt_kjoring where jobb = 'byggfeil' and status <> 'tom' and startet > now() - interval '24 hours';
  for r in select * from public.bygg_vakt where status = 'rodt' and losning is null and fra_code and varslet is null
             and ferdig between now() - interval '24 hours' and now() - interval '20 minutes' and (tatt_til is null or tatt_til < now()) order by run_id loop
    if not coalesce(paa, false) or brukt >= 3 or r.sky_forsok >= 3 or r.tatt_av = 'sky'
       or exists (select 1 from public.bygg_vakt b where b.app = r.app and b.run_id <> r.run_id and b.sky_tid > now() - interval '24 hours') then
      update public.bygg_vakt set varslet = now() where run_id = r.run_id;
      perform public.planlagt_push('Skriv «rett byggefeilene» i Claude Code.', public.bygg_navn(r.app) || ' ble ikke bygget', 'bygg_vakt',
        jsonb_build_object('run_id', r.run_id, 'app', r.app));
      ut := ut || r.app || '(varslet) ';
    elsif r.sky_tid is null or r.sky_tid < now() - interval '30 minutes' then
      update public.bygg_vakt set sky_tid = now(), sky_forsok = sky_forsok + 1 where run_id = r.run_id;
      start := true; ut := ut || r.app || ' ';
    end if;
  end loop;
  if start then perform public.planlagt_start('byggfeil'); end if;
  delete from public.bygg_vakt where ferdig < now() - interval '60 days';
  return nullif(trim(ut), '');
end $$;

-- Skykjøringen tar det den ble startet for (planlagt-claude.py byggfeil)
create or replace function public.bygg_sky_ta() returns jsonb language plpgsql security definer set search_path to '' as $$
declare v jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('bygg_vakt'));
  with t as (
    update public.bygg_vakt set tatt_av = 'sky', tatt_tid = now(), tatt_til = now() + interval '130 minutes'
      where run_id in (select run_id from public.bygg_vakt where status = 'rodt' and losning is null and fra_code and varslet is null
                         and sky_tid > now() - interval '3 hours' and (tatt_til is null or tatt_til < now()) order by run_id desc limit 6)
      returning run_id, app, sha, melding, utdrag)
    select jsonb_agg(to_jsonb(t)) into v from t;
  return coalesce(v, '[]'::jsonb);
end $$;

create or replace function public.bygg_sky_slutt(p_ider bigint[], p_ok boolean, p_tekst text) returns void language plpgsql security definer set search_path to '' as $$
declare v_antall int; v_navn text; v_apper text;
begin
  perform pg_advisory_xact_lock(hashtext('bygg_vakt'));
  select count(distinct app), min(public.bygg_navn(app)), string_agg(distinct app, ', ') into v_antall, v_navn, v_apper from public.bygg_vakt where run_id = any(p_ider);
  if v_antall = 0 then return; end if;
  if v_antall > 1 then v_navn := v_antall || ' apper'; end if;
  update public.bygg_vakt set varslet = now(), tatt_til = now(), losning = case when p_ok then coalesce(losning, 'skyen: ' || left(coalesce(p_tekst, 'ferdig'), 300)) else losning end,
    lost = case when p_ok then coalesce(lost, now()) else lost end where run_id = any(p_ider);
  perform public.planlagt_push(case when p_ok then left(coalesce(p_tekst, 'Du trenger ikke gjøre noe.'), 280) else 'Skriv «rett byggefeilene» i Claude Code.' end,
    v_navn || case when p_ok then ': byggefeilen er løst' else ' ble ikke bygget' end, 'bygg_vakt', jsonb_build_object('apper', v_apper));
end $$;
revoke execute on function public.bygg_vakt_lagre(jsonb), public.bygg_ta(bigint, text, int), public.bygg_slipp(bigint, text, text),
  public.bygg_vakt_tikk(), public.bygg_sky_ta(), public.bygg_sky_slutt(bigint[], boolean, text) from public, anon, authenticated;

-- Av til hele kjeden er prøvd. tider er tom: jobben startes bare av bygg_vakt_tikk().
insert into public.planlagt_jobb (jobb, aktiv, tider, modell, notat) values ('byggfeil', false, '{}', 'claude-opus-5-5',
  'Reserven for bygg fra Claude Code som feiler (BYGGEVAKT.md). Startes av bygg_vakt_tikk(). aktiv = av/på-bryter') on conflict (jobb) do nothing;

-- Del av minutt-tikk, hvert femte minutt (resten av funksjonen er uendret)
do $do$
declare d text := pg_get_functiondef('public.minutt_tikk(text,integer)'::regprocedure); n text;
begin
  n := replace(d, $a$    if m % 2 = 1 then   -- oddetallsminutter$a$, $b$    if m % 5 = 2 then
    begin  -- bygg-vakt: bygg fra Claude Code som feilet og ingen har tatt
      perform public.bygg_vakt_tikk();
    exception when others then
      insert into public.cron_tikk_feil (del, feil) values ('bygg-vakt', left(sqlerrm, 500)); n_feil := n_feil + 1;
    end;
    end if;

    if m % 2 = 1 then   -- oddetallsminutter$b$);
  if n = d then raise exception 'fant ikke stedet i minutt_tikk'; end if;
  execute n;
end $do$;
-- Angre: fjern delen bygg-vakt fra minutt_tikk, slett raden byggfeil i planlagt_jobb, drop de seks funksjonene og tabellen bygg_vakt.
