-- Kontroll 22.12.2026 av 2026-12-22-handle_poeng.sql (migreringen heter handle_poeng_kontroll). To rettinger:
-- 1) Angre på én vare tok dagens 15 poeng også når lista ikke var tom: tømte Tor lista om morgenen, la til tre varer på
--    ettermiddagen og angret en av dem, forsvant morgenens poeng. Nå tas de bare tilbake når angringen gjør en tom liste ikke-tom.
-- 2) En avkryssing gjort uten nett før midnatt og sendt etterpå ga poeng på feil dag og teksten «Handlet 0 ting».
--    Dagen er nå den varen ble krysset av (done_at), som ellers i Gjøreliste – aldri fram i tid.
-- Angre: kjør create or replace-delen i 2026-12-22-handle_poeng.sql.
create or replace function public.handle_poeng() returns trigger
language plpgsql security definer set search_path to 'public'
as $f$
declare dag date; antall int;
begin
  -- Bare Tors egne avkryssinger gir Tor poeng (is_owner()); Claude via SQL og andre kontoer gir ingen.
  if new.liste <> 'handle' or not is_owner() then return new; end if;
  if new.done and not old.done then
    dag := (least(coalesce(new.done_at, now()), now()) at time zone 'Europe/Oslo')::date;
    if not exists (select 1 from hjem_liste where liste = 'handle' and not done) then
      select count(*) into antall from hjem_liste
       where liste = 'handle' and done and (done_at at time zone 'Europe/Oslo')::date = dag;
      antall := greatest(antall, 1);
      insert into wins (id, t, d, pts, src)
      values ('handle-' || dag, case when antall = 1 then 'Handlet 1 ting' else 'Handlet ' || antall || ' ting' end, dag, 15, 'handle')
      on conflict (id) do update set t = excluded.t;
    end if;
  elsif old.done and not new.done
        and not exists (select 1 from hjem_liste where liste = 'handle' and not done and id <> new.id) then
    -- Angre på varen som gjorde lista tom: poengene for den dagen tas tilbake til lista er tom igjen.
    delete from wins where id = 'handle-' || (old.done_at at time zone 'Europe/Oslo')::date;
  end if;
  return new;
end $f$;
revoke all on function public.handle_poeng() from public, anon, authenticated;
