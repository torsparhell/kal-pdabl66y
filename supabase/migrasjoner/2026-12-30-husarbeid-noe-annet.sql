-- Hjemme «Noe annet» (Tor 30.12.2026). En kjip husarbeidsoppgave viker i tre dager (rad hjem.prove.rn.husarbeid.utsatt i
-- hjem_innstillinger). husarbeid_utsatt_fyll legger på når den sist ble gjort (ellers når den forfalt). husarbeid_utsatt_bonus
-- gir 1–10 bonuspoeng (én per uke siden da) i chore_log når den krysses av, og tar dem bort igjen ved angre.
-- Angre hele endringen: drop trigger husarbeid_utsatt_fyll on hjem_innstillinger; drop trigger husarbeid_utsatt_bonus on tasks;
-- drop function husarbeid_utsatt_fyll(); drop function husarbeid_utsatt_bonus();

create or replace function public.husarbeid_utsatt_fyll() returns trigger language plpgsql security definer set search_path to 'public','pg_temp' as $$
declare k text; v jsonb; s date; slag text; ut jsonb := '{}'::jsonb;
begin
  if pg_trigger_depth() > 1 or jsonb_typeof(new.data->'v') is distinct from 'object' then return new; end if;
  for k, v in select * from jsonb_each(new.data->'v') loop
    select sist_gjort::date into s from tody where oppgave_id = k;
    slag := 'gjort';
    if s is null then
      slag := 'forfalt';
      select coalesce((select forfall::date from tody where oppgave_id = k), (select d from tasks where id = k)) into s;
    end if;
    if s is not null then v := v || jsonb_build_object('sist', s, 'slag', slag); end if;
    ut := ut || jsonb_build_object(k, v);
  end loop;
  new.data := jsonb_set(new.data, '{v}', ut);
  return new;
end $$;
drop trigger if exists husarbeid_utsatt_fyll on public.hjem_innstillinger;
create trigger husarbeid_utsatt_fyll before insert or update on public.hjem_innstillinger for each row when (new.id = 'hjem.prove.rn.husarbeid.utsatt') execute function public.husarbeid_utsatt_fyll();

create or replace function public.husarbeid_utsatt_bonus() returns trigger language plpgsql security definer set search_path to 'public','pg_temp' as $$
declare rad constant text := 'hjem.prove.rn.husarbeid.utsatt'; x jsonb; idag date := (now() at time zone 'Europe/Oslo')::date; gjort boolean; angret boolean; poeng int; bid uuid; dag date;
begin
  begin
    select data->'v'->new.id into x from hjem_innstillinger where id = rad;
    if x is null then return null; end if;
    gjort := (coalesce(new.done,false) and not coalesce(old.done,false)) or (coalesce(new.log,'[]'::jsonb) ? idag::text and not coalesce(old.log,'[]'::jsonb) ? idag::text);
    angret := (coalesce(old.done,false) and not coalesce(new.done,false)) or (x->>'brukt' is not null and coalesce(old.log,'[]'::jsonb) ? (x->>'brukt') and not coalesce(new.log,'[]'::jsonb) ? (x->>'brukt'));
    if gjort and x->>'brukt' is null then
      poeng := least(10, greatest(1, coalesce((idag - (x->>'sist')::date) / 7, 1)));
      bid := md5('kjip-' || new.id || '-' || idag)::uuid;
      insert into chore_log (id, chore, task_id, log_day, kind, pts, label) values (bid, 'kjip-bonus', null, idag, 'bonus', poeng, 'Kjip oppgave: ' || regexp_replace(new.t, '\s*\(Tody\)\s*$', '')) on conflict (id) do nothing;
      update hjem_innstillinger set data = jsonb_set(data, array['v', new.id, 'brukt'], to_jsonb(idag::text)), updated_at = now() where id = rad;
    elsif angret and x->>'brukt' is not null then
      dag := (x->>'brukt')::date;
      delete from chore_log where id = md5('kjip-' || new.id || '-' || dag)::uuid;
      update hjem_innstillinger set data = data #- array['v', new.id, 'brukt'], updated_at = now() where id = rad;
    end if;
  exception when others then
    raise warning 'husarbeid_utsatt_bonus: %', sqlerrm;
  end;
  return null;
end $$;
drop trigger if exists husarbeid_utsatt_bonus on public.tasks;
create trigger husarbeid_utsatt_bonus after update of done, log on public.tasks for each row when (new.id like 'tody-%' or new.id in ('fontvann','fontrens','fontfilter')) execute function public.husarbeid_utsatt_bonus();
revoke all on function public.husarbeid_utsatt_fyll(), public.husarbeid_utsatt_bonus() from public, anon, authenticated;
