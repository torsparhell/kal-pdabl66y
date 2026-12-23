-- IKKE KJØRT (laget 23.12.2026). Romslig sperre på byggingen av Elisabeths apper: etter 12 byggekjøringer på et døgn, alle appene til
-- sammen, venter resten til neste morgen. Ingenting går tapt: ønskene står som «ny», og elisabeth-vakt starter dem når døgnet er nytt.
-- Tallet står i vaner_oppsett «bygg:grense»: {"maks":12,"morgen":5}. «morgen» er timen (norsk tid) et nytt døgn begynner.
-- Endre: update vaner_oppsett set verdi = '{"maks":20,"morgen":5}' where nokkel = 'bygg:grense';
-- En kjøring telles én gang, også når leveringen kjøres på nytt. Kjøringer der ingenting venter, telles ikke.
create table if not exists public.elisabeth_bygg (
  kjoring text primary key,
  kjede text not null check (kjede in ('vaner', 'trening')),
  startet timestamptz not null default now()
);
alter table public.elisabeth_bygg enable row level security;
drop policy if exists owner_all on public.elisabeth_bygg;
create policy owner_all on public.elisabeth_bygg for all to authenticated using (is_owner()) with check (is_owner());
revoke all on public.elisabeth_bygg from anon;

insert into public.vaner_oppsett (nokkel, verdi) values ('bygg:grense', '{"maks":12,"morgen":5}') on conflict (nokkel) do nothing;

-- Er dagens bygg brukt opp? Er tallet skrevet feil, gjelder 12 og kl. 5.
create or replace function public.elisabeth_bygg_fullt() returns boolean language plpgsql stable security definer set search_path to '' as $$
declare maks int := 12; morgen int := 5; j jsonb; fra timestamptz;
begin
  begin
    select o.verdi::jsonb into j from public.vaner_oppsett o where o.nokkel = 'bygg:grense';
    maks := coalesce((j->>'maks')::int, maks); morgen := least(greatest(coalesce((j->>'morgen')::int, morgen), 0), 23);
  exception when others then maks := 12; morgen := 5;
  end;
  fra := (date_trunc('day', (now() at time zone 'Europe/Oslo') - make_interval(hours => morgen)) + make_interval(hours => morgen)) at time zone 'Europe/Oslo';
  return (select count(*) from public.elisabeth_bygg b where b.startet >= fra) >= maks;
end $$;

-- Byggejobben ber om plass. true = bygg (og kjøringen er telt), false = vent til i morgen.
create or replace function public.elisabeth_bygg_start(p_kjoring text, p_kjede text) returns boolean language plpgsql security definer set search_path to '' as $$
begin
  if coalesce(p_kjoring, '') = '' then return true; end if;
  perform pg_advisory_xact_lock(hashtext('elisabeth_bygg'));
  if exists (select 1 from public.elisabeth_bygg b where b.kjoring = p_kjoring) then return true; end if;  -- leveringen til en kjøring som er telt
  if public.elisabeth_bygg_fullt() then return false; end if;
  insert into public.elisabeth_bygg (kjoring, kjede) values (p_kjoring, p_kjede);
  delete from public.elisabeth_bygg b where b.startet < now() - interval '30 days';
  return true;
end $$;

revoke all on function public.elisabeth_bygg_fullt(), public.elisabeth_bygg_start(text, text) from public, anon, authenticated;
grant execute on function public.elisabeth_bygg_fullt(), public.elisabeth_bygg_start(text, text) to service_role;
