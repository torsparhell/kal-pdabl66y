-- 22.12.2026 (ko-edge-elisabeth): kjøringene (rollen «kjoring», går forbi RLS og leser e-post fra fremmede) kunne lese innholdet i
-- Elisabeths rader i public.endringslogg, selv om de er stengt ute fra tabellene hennes. Innholdet lagres nå i backup-skjemaet,
-- som verken kjøringene eller appene når. Raden i endringsloggen står igjen uten innhold, så sikkerhetskopiene
-- (backup.ta_oyeblikk) fortsatt ser at tabellen er endret. Angring og oppbevaring (7 dager) virker som før.
create table if not exists backup.endringslogg_elisabeth (id bigint primary key, at timestamptz not null, tabell text not null, handling text not null, endret jsonb);
create index if not exists endringslogg_elisabeth_at on backup.endringslogg_elisabeth (at);
alter table backup.endringslogg_elisabeth enable row level security;
revoke all on backup.endringslogg_elisabeth from public, anon, authenticated, kjoring, service_role;

create or replace function backup.skill_ut_elisabeth() returns trigger language plpgsql security definer set search_path to '' as $$
begin
  insert into backup.endringslogg_elisabeth (id, at, tabell, handling, endret) values (new.id, new.at, new.tabell, new.handling, new.endret);
  new.endret := null;
  return new;
end $$;
create or replace function backup.rydd_elisabeth() returns trigger language plpgsql security definer set search_path to '' as $$
begin
  delete from backup.endringslogg_elisabeth where at < now() - interval '7 days';
  return null;
end $$;
revoke all on function backup.skill_ut_elisabeth(), backup.rydd_elisabeth() from public;

create or replace trigger skill_ut_elisabeth before insert on public.endringslogg for each row
  when (new.tabell in ('vaner_data','trening_data','vaner_meldinger','trening_meldinger','elisabeth_onsker','vaner_oppsett') and new.endret is not null)
  execute function backup.skill_ut_elisabeth();
create or replace trigger rydd_elisabeth after delete on public.endringslogg for each statement execute function backup.rydd_elisabeth();

-- Radene som alt ligger der (kopieres før innholdet tas ut)
insert into backup.endringslogg_elisabeth (id, at, tabell, handling, endret)
  select id, at, tabell, handling, endret from public.endringslogg
   where tabell in ('vaner_data','trening_data','vaner_meldinger','trening_meldinger','elisabeth_onsker','vaner_oppsett') and endret is not null
  on conflict (id) do nothing;
update public.endringslogg e set endret = null from backup.endringslogg_elisabeth b where b.id = e.id and e.endret is not null;

create or replace function backup.angre_sletting(p_tabell text, p_etter timestamptz) returns integer
 language plpgsql security definer set search_path to '' as $function$
declare r record; n int := 0; d record; k text;
begin
  select * into d from backup.del_nokkel(p_tabell);
  -- 12.12.2026: bare kolonner som ikke er generated (mote_saker.sok, vaner_meldinger.har_bilde)
  k := backup.vanlige_kolonner(d.s, d.t);
  -- 22.12.2026: innholdet i Elisabeths rader ligger i backup.endringslogg_elisabeth
  for r in select coalesce(e.endret, x.endret) as endret from public.endringslogg e left join backup.endringslogg_elisabeth x on x.id = e.id
            where e.tabell = p_tabell and e.handling = 'DELETE' and e.at >= p_etter order by e.id
  loop
    execute format('insert into %I.%I (%s) select %s from jsonb_populate_record(null::%I.%I, $1) on conflict do nothing', d.s, d.t, k, k, d.s, d.t) using r.endret;
    n := n + 1;
  end loop;
  return n;
end $function$;
