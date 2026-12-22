-- Poeng for handlelista gis av databasen (funn 2026-12-22-fl-felles-01). Migreringen heter handle_poeng.
-- Før ga bare Gjøreliste-appen poeng, og teksten ble alltid «Handlet 1 ting». Nå: 15 poeng én gang per dag når Tor
-- krysser av siste vare – uansett om det skjer i Handle, Hjem, Gjøreliste eller på en av nettsidene.
-- Bare Tors egne avkryssinger teller (is_owner()); andre kontoer og Claude via SQL gir ingen poeng.
-- Angre på en vare handlet i dag tar poengene tilbake til lista er tom igjen.
-- Angre migreringen: drop trigger hjem_liste_handle_poeng on public.hjem_liste; drop function public.handle_poeng();
create or replace function public.handle_poeng() returns trigger
language plpgsql security definer set search_path to 'public'
as $f$
declare dag date := (now() at time zone 'Europe/Oslo')::date; antall int;
begin
  -- Bare Tors egne avkryssinger gir Tor poeng (is_owner()); Claude via SQL og andre kontoer gir ingen.
  if new.liste <> 'handle' or not is_owner() then return new; end if;
  if new.done and not old.done then
    if not exists (select 1 from hjem_liste where liste = 'handle' and not done) then
      select count(*) into antall from hjem_liste
       where liste = 'handle' and done and (done_at at time zone 'Europe/Oslo')::date = dag;
      insert into wins (id, t, d, pts, src)
      values ('handle-' || dag, case when antall = 1 then 'Handlet 1 ting' else 'Handlet ' || antall || ' ting' end, dag, 15, 'handle')
      on conflict (id) do update set t = excluded.t;
    end if;
  elsif old.done and not new.done and (old.done_at at time zone 'Europe/Oslo')::date = dag then
    -- Angre på en vare handlet i dag: lista er ikke tom lenger, så dagens poeng tas tilbake til den er det igjen.
    delete from wins where id = 'handle-' || dag;
  end if;
  return new;
end $f$;
revoke all on function public.handle_poeng() from public, anon, authenticated;
drop trigger if exists hjem_liste_handle_poeng on public.hjem_liste;
create trigger hjem_liste_handle_poeng after update of done on public.hjem_liste
  for each row when (new.liste = 'handle' and new.done is distinct from old.done) execute function public.handle_poeng();
