-- IKKE KJØRT (laget 23.12.2026). Nødbrems på byggingen av Elisabeths apper. Rekkefølgen ved utlegging og angring: trening/BYGGSPERRE.md.
--  * Hun har ingen vanlig byggegrense (Tor 23.12.2026). Dette stopper bare en feil som går i ring: etter 30 kjøringer på et døgn, alle appene
--    til sammen og feilede medregnet, venter resten til neste morgen. Ønskene står som «ny», og elisabeth-vakt starter dem da.
--  * Tallene står i vaner_oppsett «bygg:grense». «morgen» er timen (norsk tid) et nytt døgn begynner.
--      update vaner_oppsett set verdi = '{"maks":40,"morgen":5}' where nokkel = 'bygg:grense';
--  * En kjøring telles én gang, også når leveringen kjøres på nytt. Kjøringer der ingenting venter, telles ikke.
set local lock_timeout = '3s';

create table if not exists public.elisabeth_bygg (
  kjoring text primary key,
  kjede text not null check (kjede in ('vaner', 'trening')),
  startet timestamptz not null default now()
);
alter table public.elisabeth_bygg enable row level security;
drop policy if exists owner_all on public.elisabeth_bygg;
create policy owner_all on public.elisabeth_bygg for all to authenticated using (is_owner()) with check (is_owner());
revoke all on public.elisabeth_bygg from anon;

insert into public.vaner_oppsett (nokkel, verdi) values ('bygg:grense', '{"maks":30,"morgen":5}') on conflict (nokkel) do nothing;

-- Regnestykket for døgnet p_tid ligger i. Er tallene skrevet feil, gjelder 30 og kl. 5.
create or replace function public.elisabeth_bygg_dogn(p_tid timestamptz default now())
 returns table (fra timestamptz, til timestamptz, fullt boolean) language plpgsql stable security definer set search_path to '' as $$
declare j jsonb; maks int := 30; morgen int := 5; dag date;
begin
  begin
    select o.verdi::jsonb into j from public.vaner_oppsett o where o.nokkel = 'bygg:grense';
    maks := coalesce((j->>'maks')::int, maks); morgen := least(greatest(coalesce((j->>'morgen')::int, morgen), 0), 23);
  exception when others then maks := 30; morgen := 5;
  end;
  dag := ((p_tid at time zone 'Europe/Oslo') - make_interval(hours => morgen))::date;
  fra := (dag + make_interval(hours => morgen)) at time zone 'Europe/Oslo';
  til := (dag + 1 + make_interval(hours => morgen)) at time zone 'Europe/Oslo';
  fullt := (select count(*) from public.elisabeth_bygg b where b.startet >= fra and b.startet < til) >= maks;
  return next;
end $$;

-- Til live-svarene og vakta: er bremsen på, og hva heter neste morgen akkurat nå (etter midnatt er den samme dag).
create or replace function public.elisabeth_bygg_status() returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('fullt', d.fullt, 'naar', case when (d.til at time zone 'Europe/Oslo')::date = (now() at time zone 'Europe/Oslo')::date then 'senere på morgenen' else 'i morgen tidlig' end)
  from public.elisabeth_bygg_dogn() d $$;

-- Byggejobben ber om plass. true = bygg (og kjøringen er telt), false = vent til neste morgen.
create or replace function public.elisabeth_bygg_start(p_kjoring text, p_kjede text) returns boolean language plpgsql security definer set search_path to '' as $$
begin
  if coalesce(p_kjoring, '') = '' then return true; end if;
  perform pg_advisory_xact_lock(hashtext('elisabeth_bygg'));
  if exists (select 1 from public.elisabeth_bygg b where b.kjoring = p_kjoring) then return true; end if;  -- leveringen til en kjøring som er telt
  if (select d.fullt from public.elisabeth_bygg_dogn() d) then return false; end if;
  insert into public.elisabeth_bygg (kjoring, kjede) values (p_kjoring, p_kjede);
  delete from public.elisabeth_bygg b where b.startet < now() - interval '30 days';
  return true;
end $$;

-- Live-svaret har sagt at det nye må vente (se elisabeth_bygg_si_fra).
create or replace function public.elisabeth_bygg_sagt() returns void language sql security definer set search_path to '' as $$
  insert into public.vaner_oppsett (nokkel, verdi, oppdatert) values ('bygg:sagt', now()::text, now()) on conflict (nokkel) do update set verdi = excluded.verdi, oppdatert = excluded.oppdatert $$;

-- Slo bremsen inn etter at hun fikk svar i chatten, får hun vite det herfra: én setning, høyst én gang i døgnet, i chatten hun skrev i.
-- Kalles bare når kjeden ikke har noe i gang. Teksten er fast, og ingenting av det hun har skrevet, leses ut.
create or replace function public.elisabeth_bygg_si_fra(p_kjede text) returns boolean language plpgsql security definer set search_path to '' as $$
declare d record; uid uuid; hvor text; t text;
begin
  perform pg_advisory_xact_lock(hashtext('elisabeth_bygg'));
  select * into d from public.elisabeth_bygg_dogn();
  if not d.fullt or exists (select 1 from public.vaner_oppsett o where o.nokkel = 'bygg:sagt' and o.oppdatert >= d.fra) then return false; end if;
  select x.user_id, x.sted into uid, hvor from (
    select m.user_id, 'vaner' as sted, m.opprettet from public.vaner_meldinger m where p_kjede = 'vaner' and m.rolle = 'bruker' and m.status = 'ny'
    union all select m.user_id, m.app, m.opprettet from public.trening_meldinger m where p_kjede = 'trening' and m.rolle = 'bruker' and m.status = 'ny'
    union all select o.user_id, o.fra_app, o.opprettet from public.elisabeth_onsker o where o.status = 'ny' and (o.app = 'vaner') = (p_kjede = 'vaner')
  ) x where public.vaner_kan_onske(x.user_id) order by x.opprettet desc limit 1;
  if uid is null then return false; end if;
  t := 'Jeg tar en pause med byggingen nå, så det som står i kø, begynner jeg på ' || (public.elisabeth_bygg_status()->>'naar') || '.';
  if hvor = 'vaner' then insert into public.vaner_meldinger (user_id, rolle, tekst, status) values (uid, 'claude', t, 'behandlet');
  else insert into public.trening_meldinger (user_id, app, rolle, tekst, status) values (uid, hvor, 'claude', t, 'behandlet'); end if;
  perform public.elisabeth_bygg_sagt();
  return true;
end $$;

-- Når ventetiden på grunn av bremsen tok slutt. På nå: «infinity». Var den på i forrige døgn: i dag tidlig. Ellers har ingenting ventet på den.
create or replace function public.elisabeth_bygg_sluppet() returns timestamptz language sql stable security definer set search_path to '' as $$
  select case when d.fullt then 'infinity'::timestamptz when f.fullt then d.fra else '-infinity'::timestamptz end
  from public.elisabeth_bygg_dogn() d, lateral public.elisabeth_bygg_dogn(d.fra - interval '1 second') f $$;

revoke all on function public.elisabeth_bygg_dogn(timestamptz), public.elisabeth_bygg_status(), public.elisabeth_bygg_start(text, text),
  public.elisabeth_bygg_sagt(), public.elisabeth_bygg_si_fra(text), public.elisabeth_bygg_sluppet() from public, anon, authenticated;
grant execute on function public.elisabeth_bygg_status(), public.elisabeth_bygg_start(text, text), public.elisabeth_bygg_sagt(), public.elisabeth_bygg_si_fra(text) to service_role;

-- Morgensjekken (elisabeth_fast_status): et ønske som venter på grunn av bremsen, står ikke fast. Tiden telles fra bremsen slapp det.
-- Er funksjonen endret siden 23.12.2026, stopper migrasjonen.
do $d$
declare d text := pg_get_functiondef('public.elisabeth_fast_status'::regproc); e text;
begin
  e := replace(d, $q$opprettet < now() - interval '90 minutes'$q$, $q$greatest(opprettet, public.elisabeth_bygg_sluppet()) < now() - interval '90 minutes'$q$);
  e := replace(e, 'min(opprettet)', 'min(greatest(opprettet, public.elisabeth_bygg_sluppet()))');
  e := replace(e, '(select min(t) from', $q$(select nullif(min(t), 'infinity') from$q$);
  if (length(e) - length(replace(e, 'elisabeth_bygg_sluppet', ''))) / length('elisabeth_bygg_sluppet') <> 6 or e !~ 'nullif' then
    raise exception 'fast_status er endret: fant ikke de seks stedene';
  end if;
  execute e;
end $d$;
