-- Kjørt 23.12.2026. Retter noe som alt er i drift, og kan kjøres alene, før ikonvalget. Skal være kjørt før bestilling av nye apper skrus på.
-- elisabeth_apper fikk logging av seg selv (backup.koble_vern). Navnet hun velger på en ny app, ville da stått i public.endringslogg i sju dager,
-- lesbart for kjøringene (rollen kjoring) og Tors innlogging. Hva appen er til, står bare i elisabeth_onsker, som alt er skilt ut.
-- Nå skilles innholdet ut på samme måte som ønskene hennes: angring virker, men bare databasens eier når det. Ingen app er bestilt, så ingenting er lekket.
set local lock_timeout = '3s';
do $d$
declare fra text := $q$'elisabeth_onsker'::text, $q$; til text := $q$'elisabeth_onsker'::text, 'elisabeth_apper'::text, $q$; t text; q text; w text; v text;
begin
  t := pg_get_triggerdef((select oid from pg_trigger where tgrelid = 'public.endringslogg'::regclass and tgname = 'skill_ut_elisabeth'));
  select qual, with_check into q, w from pg_policies where schemaname = 'public' and tablename = 'endringslogg' and policyname = 'owner_all';
  v := pg_get_viewdef('public.tors_endringer'::regclass);
  if t ~ 'elisabeth_apper' and q ~ 'elisabeth_apper' and w ~ 'elisabeth_apper' and v ~ 'elisabeth_apper' then return; end if;
  if (select count(*) from unnest(array[t, q, w, v]) x where position(fra in x) > 0 and x !~ 'elisabeth_apper') <> 4 then raise exception 'endringsloggen er endret – legg inn elisabeth_apper for hånd'; end if;
  execute replace(replace(t, fra, til), 'CREATE TRIGGER', 'create or replace trigger');
  execute format('alter policy owner_all on public.endringslogg using (%s) with check (%s)', replace(q, fra, til), replace(w, fra, til));
  execute 'create or replace view public.tors_endringer with (security_invoker=on) as ' || replace(v, fra, til);
end $d$;
-- Skulle noe være bestilt før denne ble kjørt
insert into backup.endringslogg_elisabeth (id, at, tabell, handling, endret)
  select id, at, tabell, handling, endret from public.endringslogg where tabell = 'elisabeth_apper' and endret is not null on conflict (id) do nothing;
update public.endringslogg set endret = null where tabell = 'elisabeth_apper' and endret is not null;
