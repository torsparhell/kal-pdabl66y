-- Forhåndskøen for Haiku-forslag (brev-si) tok alt som ikke var sortert på faste regler – også e-post Tor selv har
-- sendt (35 av 117 i køen 20.12.2026 var rolle «sendt»). Nå bare innkommet e-post (innsamling.epost.rolle = 'innboks').
-- Ellers lik definisjonen i databasen 20.12.2026 (hentet med pg_get_functiondef). Kjøres med apply_migration
-- «brev_si_forhand_innboks».
create or replace function innsamling.brev_si_forhand() returns int
language plpgsql security definer set search_path to '' as $$
declare n int := 0; r record;
begin
  for r in
    select k.epost_id from innsamling.live_ko k
    join innsamling.epost e on e.id = k.epost_id
    where k.ferdig is not null and k.ferdig > now() - interval '1 day' and coalesce(k.steg, '') <> 'regel'
      and e.rolle = 'innboks'
      and e.message_id is not null
      and not exists (select 1 from innsamling.brev_si_forhand_ko f where f.epost_id = k.epost_id)
    order by k.ferdig desc limit 6
  loop
    insert into innsamling.brev_si_forhand_ko (epost_id) values (r.epost_id) on conflict do nothing;
    perform net.http_post(
      url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/brev-si',
      headers := jsonb_build_object('content-type','application/json',
        'x-innsamler', (select decrypted_secret from vault.decrypted_secrets where name = 'innsamler_nokkel')),
      body := jsonb_build_object('forhand', true, 'epost_id', r.epost_id), timeout_milliseconds := 100000);
    n := n + 1;
  end loop;
  return n;
end $$;
