-- Tor 23.12.2026: lokal kopi av meldingene i Beeper (epostkopi/, kommandoen «meldinger»). Programmet melder en kode og antall,
-- aldri navn, tekst, numre eller nettverk. Den bruker nøkkelen e-postkopien alt er koblet til med (samme program på samme PC),
-- så det er ingen egen registrering. Vakta melder i feiljakt_funn, aldri til en telefon.

insert into public.feiljakt_status (id, verdi, oppdatert) values ('meldingskopi', '{}'::jsonb, now()) on conflict (id) do nothing;

create or replace function public.meldingskopi_vakt()
returns void language plpgsql set search_path to 'public', 'pg_temp' as $$
declare v jsonb; hel timestamptz;
begin
  select verdi into v from feiljakt_status where id = 'meldingskopi';
  if v->>'startet' is null then return; end if;   -- ikke tatt i bruk ennå
  hel := (v->>'sist_hel')::timestamptz;
  if v->>'kode' = 'lest' or coalesce(hel, (v->>'startet')::timestamptz) < now() - interval '3 days' then
    perform feiljakt_meld('meldingskopi', 'hoy',
      format('Meldingskopien: ikke oppdatert siden %s. %s Se epostkopi/README.md, «Meldingene fra Beeper».',
        coalesce(to_char(hel at time zone 'Europe/Oslo', 'DD.MM.YYYY HH24:MI'), 'den ble installert'),
        case when v->>'kode' = 'lest' then 'Den har stoppet seg selv: samtaler så ut til å bli merket som lest av at den leste dem.'
             when coalesce((v->>'sist')::timestamptz, '-infinity') < now() - interval '3 days' then 'Den har ikke meldt seg: PC-en er trolig av.'
             else case v->>'kode'
               when 'logg-inn' then 'Nøkkelen til Beeper mangler eller virker ikke lenger.'
               when 'beeper-av' then 'Beeper er ikke åpen på PC-en, eller Desktop API er slått av.'
               when 'gammel-beeper' then 'Beeper på PC-en må oppdateres.'
               when 'plass' then 'Disken er nesten full.'
               when 'disk' then 'Den får ikke skrevet til disken.'
               else 'Den stopper med en feil, se logg.txt på PC-en.' end end));
    update feiljakt_funn set app = 'oppsett', kategori = 'backup' where nokkel = 'meldingskopi' and kategori is distinct from 'backup';
  elsif hel is not null then
    update feiljakt_funn set status = 'rettet', retting = 'Oppdatert igjen ' || to_char(hel at time zone 'Europe/Oslo', 'DD.MM.YYYY HH24:MI')
     where nokkel = 'meldingskopi' and status in ('ny', 'sett');
  end if;
end $$;

create or replace function public.meldingskopi_meld(p_nokkel text, p_status jsonb)
returns boolean language plpgsql security definer set search_path to 'public', 'pg_temp' as $$
declare v jsonb; kode text;
begin
  if p_nokkel is null or not exists (select 1 from feiljakt_status where id = 'epostkopi'
     and verdi->>'nokkel_sha' = encode(sha256(convert_to(p_nokkel, 'UTF8')), 'hex')) then return false; end if;
  if jsonb_typeof(p_status) is distinct from 'object' or length(p_status::text) > 1000 then return false; end if;
  -- Bare kjente koder og heltall slipper inn, så ingenting fra en melding kan havne her
  kode := p_status->>'kode';
  if kode is null or kode not in ('ok', 'logg-inn', 'nett', 'server', 'plass', 'disk', 'delvis', 'feil', 'beeper-av', 'gammel-beeper', 'lest') then return false; end if;
  select verdi into v from feiljakt_status where id = 'meldingskopi' for update;
  v := jsonb_build_object('startet', now()) || v || jsonb_build_object('kode', kode, 'sist', now());
  select v || coalesce(jsonb_object_agg(f, (p_status->>f)::bigint), '{}'::jsonb) into v
    from unnest(array['samtaler', 'meldinger', 'venter', 'bunn', 'stoppet', 'forsvinner', 'nye', 'fjernet']) f where p_status->>f ~ '^\d{1,12}$';
  if kode = 'ok' then v := v || jsonb_build_object('sist_hel', now()); end if;
  update feiljakt_status set verdi = v, oppdatert = now() where id = 'meldingskopi';
  perform meldingskopi_vakt();
  return true;
end $$;

revoke all on function public.meldingskopi_vakt() from public, anon, authenticated;
revoke all on function public.meldingskopi_meld(text, jsonb) from public, authenticated;
grant execute on function public.meldingskopi_meld(text, jsonb) to anon;

select cron.schedule('meldingskopi-vakt', '9 4 * * *', 'select public.meldingskopi_vakt()');
