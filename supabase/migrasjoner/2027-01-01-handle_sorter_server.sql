-- Handle: varer andre enn Tor legger inn, sorteres av serveren med en gang (Tor 1.1.2027).
-- Angre: drop trigger hjem_liste_handle_sorter on public.hjem_liste; drop function public.handle_sorter_varsle();
--        drop function public.handle_sorter_nokkel_ok(text); delete from backup.nettkall_tjeneste where tjeneste = 'handle-sorter';
select vault.create_secret(encode(extensions.gen_random_bytes(24), 'hex'), 'handle_sorter_nokkel')
 where not exists (select 1 from vault.secrets where name = 'handle_sorter_nokkel');

insert into backup.nettkall_tjeneste (tjeneste, adresse, hode, nokkel_navn, sti_monster, direkte, forstavelse, metode)
values ('handle-sorter', 'https://oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/handle-sorter', 'x-handle-sorter',
        'handle_sorter_nokkel', '^$', false, '', 'POST')
on conflict (tjeneste) do nothing;

create or replace function public.handle_sorter_nokkel_ok(p_nokkel text)
returns boolean language sql stable security definer set search_path to '' as $f$
  select coalesce(p_nokkel = (select decrypted_secret from vault.decrypted_secrets where name = 'handle_sorter_nokkel'), false);
$f$;
revoke all on function public.handle_sorter_nokkel_ok(text) from public, anon, authenticated;
grant execute on function public.handle_sorter_nokkel_ok(text) to service_role;

create or replace function public.handle_sorter_varsle()
returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  perform backup.nettkall_send('handle-sorter', '', '{}'::jsonb, 30000);
  return new;
exception when others then
  return new;  -- sorteringen skal aldri stoppe lagringen
end $f$;
revoke all on function public.handle_sorter_varsle() from public, anon, authenticated;

create or replace trigger hjem_liste_handle_sorter after insert on public.hjem_liste
for each row when (new.liste = 'handle' and not new.done and new.butikk is null and new.sortert_tid is null
                   and new.laget_av is distinct from 'Tor')
execute function public.handle_sorter_varsle();
