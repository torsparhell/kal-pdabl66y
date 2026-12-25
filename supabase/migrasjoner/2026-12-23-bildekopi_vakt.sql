-- Tor 23.12.2026: egen kopi av iCloud-bildene på Visning (bildekopi/). Programmet melder etter hver kjøring: antall og en kode,
-- aldri filnavn. Vakta melder i feiljakt_funn (aldri til en telefon) når det har gått fire dager uten en hel kopi, og med en gang
-- når massesperren har slått til. Samme mønster som epostkopi_vakt. Nøkkelen lages på PC-en; her ligger bare avtrykket.
-- Ny PC eller mistet nøkkel: select public.bildekopi_apne(); (åpent i en time)

insert into public.feiljakt_status (id, verdi, oppdatert)
values ('bildekopi', jsonb_build_object('apen_til', now() + interval '14 days'), now())
on conflict (id) do nothing;

create or replace function public.bildekopi_apne()
returns void language sql set search_path to 'public', 'pg_temp' as $$
  update feiljakt_status set oppdatert = now(),
    verdi = (verdi - 'nokkel_sha') || jsonb_build_object('apen_til', now() + interval '1 hour') where id = 'bildekopi';
$$;

create or replace function public.bildekopi_registrer(p_nokkel text)
returns boolean language plpgsql security definer set search_path to 'public', 'pg_temp' as $$
declare v jsonb; h text := encode(sha256(convert_to(p_nokkel, 'UTF8')), 'hex');
begin
  if p_nokkel is null or length(p_nokkel) not between 40 and 100 then return false; end if;
  select verdi into v from feiljakt_status where id = 'bildekopi' for update;
  if v->>'nokkel_sha' = h then return true; end if;
  if v ? 'nokkel_sha' or coalesce((v->>'apen_til')::timestamptz, '-infinity') < now() then return false; end if;
  update feiljakt_status set oppdatert = now(),
    verdi = v || jsonb_build_object('nokkel_sha', h, 'startet', now()) where id = 'bildekopi';
  return true;
end $$;

create or replace function public.bildekopi_vakt()
returns void language plpgsql set search_path to 'public', 'pg_temp' as $$
declare v jsonb; hel timestamptz; naa_ok timestamptz;
begin
  select verdi into v from feiljakt_status where id = 'bildekopi';
  if v->>'startet' is null then return; end if;   -- ikke installert ennå
  hel := (v->>'sist_hel')::timestamptz;
  if v->>'kode' = 'sperre' then
    perform feiljakt_meld('bildekopi-sperre', 'hoy', 'Bildekopien er stoppet: uvanlig mange bilder i iCloud-mappa eller kopien er endret, '
      || 'borte eller uleselige på én gang. Kopien er ikke rørt. Kan være skadevare på PC-en. Se bildekopi/README.md, «Hvis det står STOPPET».');
    update feiljakt_funn set app = 'oppsett', kategori = 'backup' where nokkel = 'bildekopi-sperre' and kategori is distinct from 'backup';
  else
    update feiljakt_funn set status = 'rettet', retting = 'Kopieringen går igjen' where nokkel = 'bildekopi-sperre' and status in ('ny', 'sett');
  end if;
  -- Den første gangen kan ta dager: så lenge det kommer nye bilder inn, er den i rute
  naa_ok := coalesce(hel, greatest((v->>'startet')::timestamptz, (v->>'sist_nye')::timestamptz));
  if naa_ok < now() - interval '4 days' then
    perform feiljakt_meld('bildekopi', 'hoy',
      format('Bildekopien: ingen hel kopi på over 4 dager (siste: %s). %s Se bildekopi/README.md.',
        coalesce(to_char(hel at time zone 'Europe/Oslo', 'DD.MM.YYYY HH24:MI'), 'aldri'),
        case when coalesce((v->>'sist')::timestamptz, '-infinity') < now() - interval '4 days' then 'Den har ikke meldt seg: PC-en er trolig av, eller første runde henger.'
             else case v->>'kode'
               when 'ikke-funnet' then 'Finner ikke iCloud-mappa: Tor må logge inn i iCloud for Windows og slå på iCloud Photos.'
               when 'tom' then 'iCloud-mappa er tom: Tor må se om han er logget inn i iCloud for Windows.'
               when 'icloud' then 'iCloud gir ikke fra seg filene: Tor må se om han er logget inn i iCloud for Windows.'
               when 'c-full' then 'C: er nesten full, og iCloud frigjør ikke plass.'
               when 'plass' then 'Disken med kopien er nesten full.'
               when 'disk' then 'Den får ikke skrevet til disken.'
               when 'delvis' then format('Det mangler %s filer.', v->>'mangler')
               when 'sperre' then 'Massesperren har stoppet den.'
               else 'Den stopper med en feil, se logg.txt på PC-en.' end end));
    update feiljakt_funn set app = 'oppsett', kategori = 'backup' where nokkel = 'bildekopi' and kategori is distinct from 'backup';
  elsif hel is not null then
    update feiljakt_funn set status = 'rettet', retting = 'Ny hel kopi ' || to_char(hel at time zone 'Europe/Oslo', 'DD.MM.YYYY HH24:MI')
     where nokkel = 'bildekopi' and status in ('ny', 'sett');
  end if;
end $$;

create or replace function public.bildekopi_meld(p_nokkel text, p_status jsonb)
returns boolean language plpgsql security definer set search_path to 'public', 'pg_temp' as $$
declare v jsonb; kode text;
begin
  select verdi into v from feiljakt_status where id = 'bildekopi' for update;
  if p_nokkel is null or v->>'nokkel_sha' is distinct from encode(sha256(convert_to(p_nokkel, 'UTF8')), 'hex') then return false; end if;
  if jsonb_typeof(p_status) is distinct from 'object' or length(p_status::text) > 1000 then return false; end if;
  -- Bare kjente koder og heltall slipper inn, så ingen filnavn kan havne her
  kode := p_status->>'kode';
  if kode is null or kode not in ('ok', 'delvis', 'ikke-funnet', 'tom', 'icloud', 'c-full', 'plass', 'disk', 'sperre', 'feil') then return false; end if;
  v := v || jsonb_build_object('kode', kode, 'sist', now());
  select v || coalesce(jsonb_object_agg(f, (p_status->>f)::bigint), '{}'::jsonb) into v
    from unnest(array['icloud', 'kopi', 'mangler', 'nye', 'borte', 'uleselig', 'tapt']) f where p_status->>f ~ '^\d{1,12}$';
  if kode = 'ok' then v := v || jsonb_build_object('sist_hel', now()); end if;
  if p_status->>'nye' ~ '^[1-9]\d{0,11}$' then v := v || jsonb_build_object('sist_nye', now()); end if;
  update feiljakt_status set verdi = v, oppdatert = now() where id = 'bildekopi';
  perform bildekopi_vakt();
  return true;
end $$;

revoke all on function public.bildekopi_apne() from public, anon, authenticated;
revoke all on function public.bildekopi_vakt() from public, anon, authenticated;
revoke all on function public.bildekopi_registrer(text) from public, authenticated;
revoke all on function public.bildekopi_meld(text, jsonb) from public, authenticated;
grant execute on function public.bildekopi_registrer(text) to anon;
grant execute on function public.bildekopi_meld(text, jsonb) to anon;

select cron.schedule('bildekopi-vakt', '7 4 * * *', 'select public.bildekopi_vakt()');
