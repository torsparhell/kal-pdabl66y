-- E-post Tor sender går også gjennom live-løpet (Tor 17.12.2026: «epost ut bør også kjøres live»):
-- epost-live krysser av gjøremålene den sendte e-posten løser. Sendt e-post oppdages av innsamleren (hvert 5. min).
create or replace function innsamling.live_legg_i_ko() returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if new.rolle in ('innboks', 'sendt') and new.behandlet_at is null and new.dato > now() - interval '1 day' then
    insert into innsamling.live_ko (epost_id) values (new.id) on conflict do nothing;
  end if;
  return new;
end $$;
