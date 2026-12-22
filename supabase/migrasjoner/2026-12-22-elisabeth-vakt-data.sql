-- Kjørt 22.12.2026. Vakta teller to ting til/fra:
--  * med: meldinger der live-svaret feilet (oppgave er null) og hun aldri fikk svar – i dag ser vakta dem ikke, og de blir liggende
--  * uten: kontoer som ikke står i onske_brukere (det finnes 2 Vaner-kontoer, 1 er tillatt) – byggejobben ser dem ikke, så vakta
--    ville startet den om igjen til den ga opp, satt Claude på saken og varslet Tor for ingenting
create or replace function public.elisabeth_vakt_data(p_nokkel text)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
-- For edge-funksjonen elisabeth-vakt (pg_cron hvert 10. min, Tor 15.12.2026). Bare tall, aldri tekst (hennes data er hellige).
declare ok uuid[];
begin
  if p_nokkel is null or p_nokkel <> (select decrypted_secret from vault.decrypted_secrets where name='brev_push_cron') then
    raise exception 'nei';
  end if;
  select coalesce(array_agg(x::uuid), '{}') into ok from vaner_oppsett o, jsonb_array_elements_text(o.verdi::jsonb) x where o.nokkel = 'onske_brukere';
  return jsonb_build_object(
    'vaner', (select count(*) from vaner_meldinger m where rolle='bruker' and status='ny' and user_id = any(ok) and opprettet < now() - interval '20 minutes'
                and (oppgave is not null or not exists (select 1 from vaner_meldinger c where c.user_id=m.user_id and c.rolle='claude' and c.opprettet > m.opprettet)))
           + (select count(*) from elisabeth_onsker where app='vaner' and status='ny' and user_id = any(ok) and opprettet < now() - interval '20 minutes'),
    'trening', (select count(*) from trening_meldinger m where rolle='bruker' and status='ny' and user_id = any(ok) and opprettet < now() - interval '20 minutes'
                and (oppgave is not null or not exists (select 1 from trening_meldinger c where c.user_id=m.user_id and c.app=m.app and c.rolle='claude' and c.opprettet > m.opprettet)))
           + (select count(*) from elisabeth_onsker where app in ('loft','hard75','symptomer') and status='ny' and user_id = any(ok) and opprettet < now() - interval '20 minutes'),
    'logg', coalesce((select verdi from vaner_oppsett where nokkel='vakt:logg'), '{}'));
end $function$;
