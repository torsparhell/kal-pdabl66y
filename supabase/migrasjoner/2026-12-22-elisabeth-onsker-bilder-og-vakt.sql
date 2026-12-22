-- 22.12.2026 (ko-edge-elisabeth):
-- 1) Ønsker fra chatten i en annen app: hvilke meldinger de kom fra (så byggejobben finner bildene) og hva live-Claude lovet.
alter table public.elisabeth_onsker add column if not exists meldinger uuid[];
alter table public.elisabeth_onsker add column if not exists lovet text;

-- 2) Vakta teller alle meldinger som står som «ny». Unntaket for meldinger uten oppgave med et senere svar er borte: skrev hun
--    nr. 2 mens nr. 1 ble besvart, lå svaret på nr. 1 etter den, og nr. 2 ble verken besvart eller sett av vakta.
--    Et svar setter nå alltid «behandlet» eller en oppgave, så «ny» betyr at noe gjenstår.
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
    'vaner', (select count(*) from vaner_meldinger where rolle='bruker' and status='ny' and user_id = any(ok) and opprettet < now() - interval '20 minutes')
           + (select count(*) from elisabeth_onsker where app='vaner' and status='ny' and user_id = any(ok) and opprettet < now() - interval '20 minutes'),
    'trening', (select count(*) from trening_meldinger where rolle='bruker' and status='ny' and user_id = any(ok) and opprettet < now() - interval '20 minutes')
           + (select count(*) from elisabeth_onsker where app in ('loft','hard75','symptomer') and status='ny' and user_id = any(ok) and opprettet < now() - interval '20 minutes'),
    'logg', coalesce((select verdi from vaner_oppsett where nokkel='vakt:logg'), '{}'));
end $function$;
