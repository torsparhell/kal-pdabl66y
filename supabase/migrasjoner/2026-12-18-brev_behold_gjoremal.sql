-- Brev: «Arkiver, behold gjøremålet» (ønskeliste 18.12.2026). Brev melder e-postene her rett før arkiveringen,
-- og triggeren innsamling.epost_arkivert hopper da over avkryssingen (og Claudes arkiv-sjekk) for dem.
create table if not exists public.brev_behold_gjoremal (
  message_id text primary key,
  tid timestamptz not null default now()
);
alter table public.brev_behold_gjoremal enable row level security;
drop policy if exists owner_all on public.brev_behold_gjoremal;
create policy owner_all on public.brev_behold_gjoremal for all using (public.is_owner()) with check (public.is_owner());

create or replace function public.brev_behold_gjoremal(p_token text, p_mids text[])
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  perform public._brev_sjekk_token(p_token);
  delete from public.brev_behold_gjoremal where tid < now() - interval '7 days';
  insert into public.brev_behold_gjoremal (message_id)
    select distinct '<' || btrim(m, '<> ') || '>' from unnest(p_mids) m where btrim(coalesce(m, ''), '<> ') <> ''
  on conflict (message_id) do update set tid = now();
end; $function$;

CREATE OR REPLACE FUNCTION innsamling.epost_arkivert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n int;
begin
  if new.rolle <> 'innboks' or not coalesce(old.i_innboks, false) or coalesce(new.i_innboks, true) then return new; end if;
  -- «Arkiver, behold gjøremålet» i Brev: ikke kryss av noe for denne e-posten
  if new.message_id is not null and exists (select 1 from public.brev_behold_gjoremal b
      where b.message_id = new.message_id and b.tid > now() - interval '2 days') then return new; end if;
  with k as (
    update public.tasks t set done = true, done_at = now(),
      note = left(concat_ws(' – ', t.note, 'krysset av: du arkiverte e-posten «' || left(coalesce(new.emne,''), 80) || '»'), 500)
    where not coalesce(t.done,false) and not coalesce(t.dropped,false)
      and t.id in (select te.task_id from public.tasks_epost te
                   where te.epost_id = new.id or (new.message_id is not null and te.message_id = new.message_id)
                      or (new.trad is not null and te.trad = new.trad))
    returning 1)
  select count(*) into n from k;
  if n > 0 then return new; end if;
  if new.dato < now() - interval '60 days' then return new; end if;
  if new.trad is not null and exists (select 1 from innsamling.epost s where s.trad = new.trad and s.rolle = 'sendt' and s.dato > new.dato) then return new; end if;
  if exists (select 1 from innsamling.live_ko k where k.epost_id = new.id and k.steg in ('regel','haiku')) then return new; end if;
  insert into innsamling.live_arkiv (epost_id) values (new.id) on conflict do nothing;
  return new;
end $function$;
