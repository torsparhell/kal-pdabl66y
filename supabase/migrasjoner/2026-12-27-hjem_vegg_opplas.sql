-- Klokka åpner veggskjermen (27.12.2026): iPhone legger inn en forespørsel, iPaden henter og kvitterer.
create table public.hjem_vegg_opplas (
  eier uuid primary key default auth.uid(),
  handling text not null default 'apne' check (handling in ('apne','las')),
  bedt timestamptz,
  tatt timestamptz,
  minutter int not null default 2
);
alter table public.hjem_vegg_opplas enable row level security;
create policy owner_all on public.hjem_vegg_opplas for all using (public.is_owner()) with check (public.is_owner());
grant select, insert, update on public.hjem_vegg_opplas to authenticated;
create function public.hjem_vegg_opplas_be(p_handling text) returns jsonb language sql security invoker set search_path to '' as $$
  insert into public.hjem_vegg_opplas as r (handling, bedt) values (p_handling, now())
  on conflict (eier) do update set handling = excluded.handling, bedt = excluded.bedt
  returning jsonb_build_object('bedt', r.bedt, 'minutter', r.minutter) $$;
create function public.hjem_vegg_opplas_les(p_minutter int) returns jsonb language plpgsql security invoker set search_path to '' as $$
declare r public.hjem_vegg_opplas;
begin
  insert into public.hjem_vegg_opplas (minutter) values (p_minutter) on conflict (eier) do nothing;
  update public.hjem_vegg_opplas set minutter = p_minutter where minutter is distinct from p_minutter;
  select * into r from public.hjem_vegg_opplas where bedt is not null and tatt is distinct from bedt and bedt > now() - interval '60 seconds';
  if not found then return '{}'::jsonb; end if;
  return jsonb_build_object('handling', r.handling, 'bedt', r.bedt);
end $$;
create function public.hjem_vegg_opplas_tatt(p_bedt timestamptz) returns void language sql security invoker set search_path to '' as $$
  update public.hjem_vegg_opplas set tatt = p_bedt where bedt = p_bedt $$;
create function public.hjem_vegg_opplas_status(p_bedt timestamptz) returns jsonb language sql security invoker set search_path to '' as $$
  select jsonb_build_object('tatt', coalesce((select tatt = p_bedt from public.hjem_vegg_opplas), false)) $$;
grant execute on function public.hjem_vegg_opplas_be(text), public.hjem_vegg_opplas_les(int), public.hjem_vegg_opplas_tatt(timestamptz), public.hjem_vegg_opplas_status(timestamptz) to authenticated;
revoke execute on function public.hjem_vegg_opplas_be(text), public.hjem_vegg_opplas_les(int), public.hjem_vegg_opplas_tatt(timestamptz), public.hjem_vegg_opplas_status(timestamptz) from public, anon;
