-- Hele steglista fra kodejobbene på MacBooken, så Claude kan se hvor de stopper (Tor 30.12.2026). Framdriften har bare de 12 siste; her samles alle i 30 dager.
create table if not exists public.lokal_ki_jobblogg (jobb text not null, linje text not null, sett timestamptz not null default now(), primary key (jobb, linje));
alter table public.lokal_ki_jobblogg enable row level security;
drop policy if exists owner_all on public.lokal_ki_jobblogg;
create policy owner_all on public.lokal_ki_jobblogg for all to authenticated using (public.is_owner()) with check (public.is_owner());
create or replace function public.lokal_ki_jobblogg_samle() returns trigger language plpgsql security definer set search_path to '' as $$
begin
  insert into public.lokal_ki_jobblogg (jobb, linje)
  select new.jobb, left(l, 600) from jsonb_array_elements_text(case when jsonb_typeof(new.data->'siste') = 'array' then new.data->'siste' else '[]'::jsonb end) l
  on conflict do nothing;
  delete from public.lokal_ki_jobblogg where sett < now() - interval '30 days';
  return new;
end $$;
revoke all on function public.lokal_ki_jobblogg_samle() from public, anon;
drop trigger if exists lokal_ki_jobblogg_samle on public.lokal_ki_framdrift;
create trigger lokal_ki_jobblogg_samle after insert or update on public.lokal_ki_framdrift for each row execute function public.lokal_ki_jobblogg_samle();
