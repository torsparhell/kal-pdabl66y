-- Retting av funnene fra kodegjennomgangen 21.12.2026 (database). Kjørt direkte i databasen 21.12.2026;
-- funksjonene ble endret med replace() på pg_get_functiondef, så denne fila er dokumentasjon. Kilden er databasen
-- (og fra nå backup.funksjoner, tatt hver natt og beholdt i 14 dager).
--
-- gk-supabase-2-01  nettside_utkast: owner_all bruker nå is_owner() (var using true for alle innloggede).
-- gk-supabase-2-05  app_feil: trigger app_feil_fartsgrense – høyst 100 rader per 10 min fra anon; indeks på tid.
-- gk-supabase-2-03  regnskap_banklinjer_lagre: p_komplett er false som standard, en tom liste skjuler aldri linjer,
--                   og en ført linje (behandlet) settes ikke tilbake til uført når Fiken viser den uendret.
-- gk-supabase-2-04  regnskap_sendt_rydd: «sendt til innboksen» bare når nøyaktig ett kjøp fra de siste 120 dagene har filnavnet.
-- gk-supabase-2-02  innsamling.epost_arkivert: krysser bare av når ingen av e-postene gjøremålet er knyttet til ligger i
--                   innboksen lenger; gjort_av = 'arkivert' (teller ikke som Tors egen).
-- gk-supabase-2-11  epost_arkivert og gjoreliste_gi_til_sendt kutter ikke lenger hele notatet til 500 tegn.
-- gk-supabase-2-12  brev_oppgaver_for_epost/_for_traad: src som ikke er en liste velter ikke kallet.
-- gk-supabase-2-13  husarbeid_gjort: ikke for anon; innloggede andre enn Tor får 0. regnskap_bilag_finn: bare Tor eller interne kall.
-- gk-supabase-2-14  planlagt_tikk: starter ikke en betalt kjøring på nytt når kreditt_kjoring viser at den alt har startet.
-- gk-supabase-2-10  død trigger kryss_gjoremal på fiken.fakturaer fjernet.
-- gk-supabase-2-09  endringsloggen: brev_push_laas, regnskap_kobling og regnskap_uten_betaling logges ikke lenger
--                   (backup.koble_vern hopper over dem). Cron «rydd-cron-historikk» sletter cron-historikk eldre enn 3 dager.
-- gk-supabase-1-13 / 2-15  innsamling.brev_si_forhand: ingen forhånds-Haiku for kategoriene epost-live har sortert som støy.
-- gk-supabase-2-16  regnskap_kurs: høyst de 200 nyeste kurs-e-postene.
-- gk-supabase-2-07  backup.funksjoner + backup.ta_funksjoner() (cron «backup-funksjoner» kl. 02:41): alle funksjonene tas vare på
--                   hver natt i 14 dager. Kildene legges ikke i det offentlige repoet, fordi flere av dem har kontoer og navn.
-- gk-supabase-1-04  hjem_innstillinger: appene kan ikke skrive claude-sjekk-koden eller oppskrifter (steg, script, automasjoner …).
-- gk-supabase-1-05  ki_grense «claude-proxy» (1500/time, 8000/døgn) og ki_kvote teller ikke proxyen i ALLE.
-- gk-supabase-1-23  cron «gjoreliste-si-hengende»: rader som har stått på «jobber» i over 5 min får status feil.
-- gk-supabase-1-01 / 1-02  config ledetekst-privat har nye nøkler: coach_om_tor, epost_om_tor, epost_mote_hvem, brevsi_om_tor, viktige_domener.

drop policy if exists owner_all on public.nettside_utkast;
create policy owner_all on public.nettside_utkast for all to authenticated using (public.is_owner()) with check (public.is_owner());

create or replace function public.app_feil_fartsgrense() returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if coalesce(auth.role(), 'anon') = 'anon'
     and (select count(*) from public.app_feil f where f.tid > now() - interval '10 minutes') >= 100 then
    raise exception 'For mange feilmeldinger akkurat nå' using errcode = '54000';
  end if;
  return new;
end $$;
drop trigger if exists app_feil_fartsgrense on public.app_feil;
create trigger app_feil_fartsgrense before insert on public.app_feil for each row execute function public.app_feil_fartsgrense();
create index if not exists app_feil_tid_idx on public.app_feil (tid);

drop policy if exists owner_all on public.hjem_innstillinger;
create policy owner_all on public.hjem_innstillinger for all to authenticated using (public.is_owner())
  with check (public.is_owner() and id <> 'claude-sjekk'
    and not (data ?| array['steg','script','automasjoner','hjelpere','input_number','timer','slaa_av','slaa_paa','test','kode']));

revoke execute on function public.husarbeid_gjort(date) from public, anon;
drop trigger if exists kryss_gjoremal on fiken.fakturaer;
drop trigger if exists brev_push_laas_logg on public.brev_push_laas;
drop trigger if exists regnskap_kobling_logg on public.regnskap_kobling;
drop trigger if exists regnskap_uten_betaling_logg on public.regnskap_uten_betaling;

create table if not exists backup.funksjoner (tatt date not null default current_date, navn text not null, def text not null, primary key (tatt, navn));
