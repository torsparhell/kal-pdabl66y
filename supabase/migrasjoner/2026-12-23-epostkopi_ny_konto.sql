-- Tor 23.12.2026: foreningens e-post (kontoen kasserer) er med i e-postkopien fra 1.3.0. En konto som kommer til senere, meldte
-- «logg-inn» fra første kjøring, og dagene ble regnet fra installasjonen 22.12. – altså alarm med en gang. Nå husker vakta når
-- hver konto ble sett første gang («forst»), og regner tre dager derfra. Kontoene fra før har «sist_hel» og påvirkes ikke.
create or replace function public.epostkopi_meld(p_nokkel text, p_status jsonb)
returns boolean language plpgsql security definer set search_path to 'public', 'pg_temp' as $function$
declare v jsonb; r jsonb; k jsonb; navn text; kode text;
begin
  select verdi into v from feiljakt_status where id = 'epostkopi' for update;
  if p_nokkel is null or v->>'nokkel_sha' is distinct from encode(sha256(convert_to(p_nokkel, 'UTF8')), 'hex') then return false; end if;
  if jsonb_typeof(p_status) is distinct from 'array' or length(p_status::text) > 4000 or jsonb_array_length(p_status) > 10 then return false; end if;
  for r in select * from jsonb_array_elements(p_status) loop
    navn := r->>'konto'; kode := r->>'kode';
    -- Bare kjente koder og heltall slipper inn, så ingen tekst fra e-post kan havne her
    if navn is null or navn !~ '^[a-z0-9-]{1,30}$' or kode is null
       or kode not in ('ok', 'logg-inn', 'nett', 'server', 'plass', 'disk', 'delvis', 'feil') then return false; end if;
    k := coalesce(v->'kontoer'->navn, jsonb_build_object('forst', now())) || jsonb_build_object('kode', kode, 'sist', now());
    select k || coalesce(jsonb_object_agg(f, (r->>f)::bigint), '{}'::jsonb) into k
      from unnest(array['server', 'kopi', 'mangler', 'nye', 'skadet']) f where r->>f ~ '^\d{1,12}$';
    if kode = 'ok' then k := k || jsonb_build_object('sist_hel', now()); end if;
    if r->>'nye' ~ '^[1-9]\d{0,11}$' then k := k || jsonb_build_object('sist_nye', now()); end if;
    v := jsonb_set(v, array['kontoer', navn], k);
  end loop;
  update feiljakt_status set verdi = v, oppdatert = now() where id = 'epostkopi';
  perform epostkopi_vakt();
  return true;
end $function$;

create or replace function public.epostkopi_vakt()
returns void language plpgsql set search_path to 'public' as $function$
declare v jsonb; r record; hel timestamptz; naa_ok timestamptz;
begin
  select verdi into v from feiljakt_status where id = 'epostkopi';
  if v->>'startet' is null then return; end if;   -- ikke installert ennå
  -- Har ingen konto meldt seg, telles dagene fra installasjonen
  for r in select key navn, value k from jsonb_each(case when v->'kontoer' = '{}'::jsonb then '{"alle":{}}'::jsonb else v->'kontoer' end) loop
    hel := (r.k->>'sist_hel')::timestamptz;
    -- Den første gangen kan ta dager: så lenge det kommer nye e-poster inn, er den i rute. En ny konto får tre dager på seg
    naa_ok := coalesce(hel, greatest((v->>'startet')::timestamptz, (r.k->>'forst')::timestamptz, (r.k->>'sist_nye')::timestamptz));
    if naa_ok < now() - interval '3 days' then
      perform feiljakt_meld('epostkopi-' || r.navn, 'hoy',
        format('E-postkopien: ingen hel kopi av kontoen %s på over 3 dager (siste: %s). %s Se epostkopi/README.md.', r.navn,
          coalesce(to_char(hel at time zone 'Europe/Oslo', 'DD.MM.YYYY HH24:MI'), 'aldri'),
          case when coalesce((r.k->>'sist')::timestamptz, '-infinity') < now() - interval '3 days' then 'Den har ikke meldt seg: maskinen er trolig av.'
               else case r.k->>'kode'
                 when 'logg-inn' then case when hel is null then 'Kontoen er lagt til, men Tor har ikke logget den inn: kjør installasjonslinja igjen og velg 1.'
                                           else 'Tor må logge inn på nytt.' end
                 when 'plass' then 'Disken er nesten full.'
                 when 'disk' then 'Den får ikke skrevet til disken.'
                 when 'nett' then 'Den når ikke e-postserveren.'
                 when 'delvis' then format('Det mangler %s e-poster.', r.k->>'mangler')
                 else 'Den stopper med en feil, se logg.txt på maskinen.' end end));
      update feiljakt_funn set app = 'oppsett', kategori = 'backup' where nokkel = 'epostkopi-' || r.navn;
    elsif hel is not null then
      update feiljakt_funn set status = 'rettet', retting = 'Ny hel kopi ' || to_char(hel at time zone 'Europe/Oslo', 'DD.MM.YYYY HH24:MI')
       where nokkel in ('epostkopi-' || r.navn, 'epostkopi-alle') and status in ('ny', 'sett');
    end if;
  end loop;
end $function$;
