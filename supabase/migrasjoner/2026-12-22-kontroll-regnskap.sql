-- Uavhengig kontroll 22.12.2026 (feiljakt 2026-12-22-ko-regnskap-1, -2 og -3).
--
-- 1) regnskap_regninger_sjekk feilet HVER morgen fra 22.12: «record "g" is not assigned yet» – variabelen g kolliderte med
--    aliaset g i de to første setningene (update … g). Hele kjøringen ble rullet tilbake: regninger ble ikke satt til betalt,
--    og ingen gjøremål om betaling ble laget. Variabelen heter nå gj. Ellers uendret.
--    Gammel tekst: backup.config_arkiv «fn-regnskap_regninger_sjekk-ko-2026-12-22».
insert into backup.config_arkiv (id, tekst)
select 'fn-regnskap_regninger_sjekk-ko-2026-12-22', pg_get_functiondef('public.regnskap_regninger_sjekk()'::regprocedure)
 where not exists (select 1 from backup.config_arkiv where id = 'fn-regnskap_regninger_sjekk-ko-2026-12-22');

create or replace function public.regnskap_regninger_sjekk()
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r public.regnskap_regninger; tid text; gj record;
begin
  update public.regnskap_regninger rg set status = 'betalt', oppdatert = now()
    from fiken.kjop k where k.purchase_id = rg.kjop_id and k.betalt and rg.status <> 'betalt';
  -- Betalt eller sendt til banken: gjøremålet er gjort
  update public.tasks t set done = true, done_at = now(), gjort_av = 'regnskap'
    from public.regnskap_regninger rg where rg.oppgave_id = t.id and rg.status in ('til_bank','betalt') and not t.done;
  for r in select * from public.regnskap_regninger
           where status = 'registrert' and oppgave_id is null and forfall is not null and forfall - 2 <= current_date loop
    tid := 'betal-' || left(r.id::text, 8);
    select * into gj from public.regnskap_regning_gjoremal(r);
    insert into public.tasks(id, t, note, src, p, c, m, d, origin)
      values (tid, gj.t, gj.note, gj.src, 'oko', 'Telefon', 5, current_date, 'claude')
      on conflict (id) do nothing;
    update public.regnskap_regninger set oppgave_id = tid, oppdatert = now() where id = r.id;
  end loop;
end $function$;
revoke all on function public.regnskap_regninger_sjekk() from public, anon, authenticated;

-- 2) Koblingen kjøres siden 2026-12-22-regnskap-koble-bare-ved-endring bare når noe er merket. Fem ting koblingen bygger på,
--    merket ikke, og ventet da på timesrunden (:48) – før tok regnskap-live dem innen 10 minutter:
--      et e-postvedlegg som blir vurdert som bilag, teksten Haiku leser i det, Claudes koblinger (epost-live og KI-sjekken),
--      avviste koblinger, og beløpet Tor retter i et innboksbilag.
--    regnskap-live spurte dessuten KI om bilag reglene ikke hadde sett. Nå merker de selv.
--    Ingen løkke: det regnskap_koble() selv skriver (fort_postering, fest_kjop_id, fest_bilag, auto), teller ikke.
create or replace function public.regnskap_koble_merk_vurdering() returns trigger
 language plpgsql security definer set search_path to ''
as $f$
begin
  if tg_op = 'INSERT' then
    if exists (select 1 from endret n where n.hjemme and n.fort_postering is null) then perform public.regnskap_koble_merk(); end if;
  elsif exists (select 1 from endret n join gammel o on o.vedlegg_id = n.vedlegg_id
                 where n.hjemme is distinct from o.hjemme or (o.fort_postering is not null and n.fort_postering is null)) then
    perform public.regnskap_koble_merk();
  end if;
  return null;
end $f$;

create or replace function public.regnskap_koble_merk_vedleggtekst() returns trigger
 language plpgsql security definer set search_path to ''
as $f$
begin
  if exists (select 1 from endret n join gammel o on o.id = n.id
               join public.regnskap_vedlegg_vurdering g on g.vedlegg_id = n.id and g.hjemme
              where n.tekst is distinct from o.tekst or n.sha256 is distinct from o.sha256) then
    perform public.regnskap_koble_merk();
  end if;
  return null;
end $f$;

create or replace function public.regnskap_koble_merk_forklaring() returns trigger
 language plpgsql security definer set search_path to ''
as $f$
begin
  if tg_op = 'INSERT' then
    if exists (select 1 from endret n where n.belop is not null or n.tekst is not null) then perform public.regnskap_koble_merk(); end if;
  elsif exists (select 1 from endret n join gammel o on o.document_id = n.document_id
                 where n.belop is distinct from o.belop or n.tekst is distinct from o.tekst) then
    perform public.regnskap_koble_merk();
  end if;
  return null;
end $f$;
revoke all on function public.regnskap_koble_merk_vurdering() from public, anon, authenticated;
revoke all on function public.regnskap_koble_merk_vedleggtekst() from public, anon, authenticated;
revoke all on function public.regnskap_koble_merk_forklaring() from public, anon, authenticated;

drop trigger if exists regnskap_koble_ny on public.regnskap_vedlegg_vurdering;
drop trigger if exists regnskap_koble_endret on public.regnskap_vedlegg_vurdering;
create trigger regnskap_koble_ny after insert on public.regnskap_vedlegg_vurdering
  referencing new table as endret for each statement execute function public.regnskap_koble_merk_vurdering();
create trigger regnskap_koble_endret after update on public.regnskap_vedlegg_vurdering
  referencing old table as gammel new table as endret for each statement execute function public.regnskap_koble_merk_vurdering();

drop trigger if exists regnskap_koble_endret on innsamling.vedlegg;
create trigger regnskap_koble_endret after update on innsamling.vedlegg
  referencing old table as gammel new table as endret for each statement execute function public.regnskap_koble_merk_vedleggtekst();

drop trigger if exists regnskap_koble_ny on public.regnskap_innboks_forklaring;
drop trigger if exists regnskap_koble_endret on public.regnskap_innboks_forklaring;
create trigger regnskap_koble_ny after insert on public.regnskap_innboks_forklaring
  referencing new table as endret for each statement execute function public.regnskap_koble_merk_forklaring();
create trigger regnskap_koble_endret after update on public.regnskap_innboks_forklaring
  referencing old table as gammel new table as endret for each statement execute function public.regnskap_koble_merk_forklaring();

do $$
declare t text;
begin
  foreach t in array array['regnskap_kobling_claude', 'regnskap_kobling_avvist'] loop
    execute format('drop trigger if exists regnskap_koble_ny on public.%I', t);
    execute format('drop trigger if exists regnskap_koble_endret on public.%I', t);
    execute format('drop trigger if exists regnskap_koble_slettet on public.%I', t);
    execute format('create trigger regnskap_koble_ny after insert on public.%I referencing new table as endret for each statement execute function public.regnskap_koble_merk_ved_endring()', t);
    execute format('create trigger regnskap_koble_endret after update on public.%I referencing new table as endret for each statement execute function public.regnskap_koble_merk_ved_endring()', t);
    execute format('create trigger regnskap_koble_slettet after delete on public.%I referencing old table as endret for each statement execute function public.regnskap_koble_merk_ved_endring()', t);
  end loop;
end $$;

-- 3) Morgenbriefen (rollen kjoring) fikk «permission denied for function husarbeid_gjort» 22.12 kl. 06:43: gjoreliste_status()
--    kjører med innringerens rettigheter og bruker husarbeid_gjort, som ble trukket fra rollen i kjøringstettingen. Funksjonen gir bare et antall.
grant execute on function public.husarbeid_gjort(date) to kjoring;
