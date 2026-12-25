-- Kopiene på Visning: det vaktene ikke så (kodegjennomgang 25.12.2026).
--  * e-post- og bildekopien: filer som er tapt for godt, ble meldt av programmet, men vakta så aldri på tallet
--  * e-postkopien: søkeindeksen kunne stå stille uten at noen fikk vite det (sokfeil, fra 1.4.1), og en konto Tor tar bort, ga alarm for alltid
--  * meldingskopien: samtaler som ikke lar seg lese (utsatt, fra 1.4.1), og iMessage som slutter å komme fra MacBooken (macfeil, fra 1.5.0)
-- Eldre utgaver av programmene virker som før: felt de ikke sender, regnes som null.

-- Meldes når tallet øker, så det samme tapet ikke kommer tilbake hver natt etter at det er sett på. Tallet det sist ble meldt for, ligger i statusen
create or replace function public.kopi_tapt(p_id text, p_hvem text, p_antall bigint, p_hva text, p_kilde text, p_hvor text)
returns void language plpgsql set search_path to 'public', 'pg_temp' as $function$
declare meldt bigint;
begin
  select coalesce((verdi->>'tapt_meldt')::bigint, 0) into meldt from feiljakt_status where id = p_id;
  if p_antall > meldt then
    perform feiljakt_meld(p_id || '-tapt', 'hoy', format('%s: %s %s i kopien er ødelagt eller borte og kan ikke hentes på nytt, fordi de er slettet i %s. Se %s.', p_hvem, p_antall, p_hva, p_kilde, p_hvor));
    update feiljakt_funn set app = 'oppsett', kategori = 'backup' where nokkel = p_id || '-tapt';
  elsif p_antall = 0 then
    update feiljakt_funn set status = 'rettet', retting = 'Filene er på plass igjen' where nokkel = p_id || '-tapt' and status in ('ny', 'sett');
  end if;
  if p_antall <> meldt then update feiljakt_status set verdi = verdi || jsonb_build_object('tapt_meldt', p_antall) where id = p_id; end if;
end $function$;
revoke all on function public.kopi_tapt(text, text, bigint, text, text, text) from public, anon, authenticated;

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
      from unnest(array['server', 'kopi', 'mangler', 'nye', 'skadet', 'sokfeil']) f where r->>f ~ '^\d{1,12}$';
    if kode = 'ok' then k := k || jsonb_build_object('sist_hel', now()); end if;
    if r->>'nye' ~ '^[1-9]\d{0,11}$' then k := k || jsonb_build_object('sist_nye', now()); end if;
    v := jsonb_set(v, array['kontoer', navn], k);
  end loop;
  -- Programmet melder alltid alle kontoene i oppsettet. En konto som ikke er med lenger, er tatt bort av Tor: da skal vakta slutte å vente på den
  if jsonb_array_length(p_status) > 0 then
    for navn in select k.key from jsonb_each(v->'kontoer') k where not exists (select 1 from jsonb_array_elements(p_status) x where x->>'konto' = k.key) loop
      v := v #- array['kontoer', navn];
      update feiljakt_funn set status = 'rettet', retting = 'Kontoen er tatt ut av e-postkopien' where nokkel = 'epostkopi-' || navn and status in ('ny', 'sett');
    end loop;
  end if;
  update feiljakt_status set verdi = v, oppdatert = now() where id = 'epostkopi';
  perform epostkopi_vakt();
  return true;
end $function$;

create or replace function public.epostkopi_vakt()
returns void language plpgsql set search_path to 'public' as $function$
declare v jsonb; r record; hel timestamptz; naa_ok timestamptz; tapt bigint; sokfeil boolean;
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

  -- Filer i kopien som er ødelagt, og som ikke lenger kan hentes. Samme tall står på alle kontoene. Meldes når tallet øker, ikke hver natt
  select max((k->>'skadet')::bigint), bool_or(k->>'sokfeil' = '1') into tapt, sokfeil from jsonb_each(v->'kontoer') x(n, k);
  if not exists (select 1 from jsonb_each(v->'kontoer') x(n, k) where k->>'kode' is distinct from 'ok') then      -- ellers kan de bare vente på å bli hentet
    perform kopi_tapt('epostkopi', 'E-postkopien', coalesce(tapt, 0), 'e-poster', 'postkassen', 'logg.txt på maskinen');
  end if;
  if sokfeil then
    perform feiljakt_meld('epostkopi-sok', 'middels', 'E-postkopien: søkeindeksen lot seg ikke oppdatere ved siste kjøring. Nyere e-post finnes i kopien, men ikke i søket. Se «Søk:» i logg.txt på maskinen.');
    update feiljakt_funn set app = 'oppsett', kategori = 'stille feil' where nokkel = 'epostkopi-sok';
  else
    update feiljakt_funn set status = 'rettet', retting = 'Søkeindeksen er oppdatert igjen' where nokkel = 'epostkopi-sok' and status in ('ny', 'sett');
  end if;
end $function$;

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
  -- Først når runden er hel: skadde kopier som finnes i iCloud, er da hentet på nytt, og resten er tapt
  if v->>'kode' = 'ok' then perform kopi_tapt('bildekopi', 'Bildekopien', coalesce((v->>'tapt')::bigint, 0), 'bilder', 'iCloud', 'STATUS.txt'); end if;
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
    from unnest(array['samtaler', 'meldinger', 'venter', 'bunn', 'stoppet', 'forsvinner', 'nye', 'fjernet', 'utsatt', 'macfeil']) f where p_status->>f ~ '^\d{1,12}$';
  if kode = 'ok' then v := v || jsonb_build_object('sist_hel', now()); end if;
  update feiljakt_status set verdi = v, oppdatert = now() where id = 'meldingskopi';
  perform meldingskopi_vakt();
  return true;
end $$;

create or replace function public.meldingskopi_vakt()
returns void language plpgsql set search_path to 'public', 'pg_temp' as $$
declare v jsonb; hel timestamptz;
begin
  select verdi into v from feiljakt_status where id = 'meldingskopi';
  if v->>'startet' is null then return; end if;   -- ikke tatt i bruk ennå
  hel := (v->>'sist_hel')::timestamptz;
  if v->>'kode' = 'lest' or coalesce(hel, (v->>'startet')::timestamptz) < now() - interval '3 days' then
    perform feiljakt_meld('meldingskopi', 'hoy',
      format('Meldingskopien: ikke helt oppdatert siden %s. %s Se epostkopi/README.md, «Meldingene fra Beeper».',
        coalesce(to_char(hel at time zone 'Europe/Oslo', 'DD.MM.YYYY HH24:MI'), 'den ble installert'),
        case when v->>'kode' = 'lest' then 'Den har stoppet seg selv: samtaler så ut til å bli merket som lest av at den leste dem.'
             when coalesce((v->>'sist')::timestamptz, '-infinity') < now() - interval '3 days' then 'Den har ikke meldt seg: PC-en er trolig av.'
             else case v->>'kode'
               when 'logg-inn' then 'Nøkkelen til Beeper mangler eller virker ikke lenger.'
               when 'beeper-av' then 'Beeper er ikke åpen på PC-en, eller Desktop API er slått av.'
               when 'gammel-beeper' then 'Beeper på PC-en må oppdateres.'
               when 'delvis' then format('%s samtaler lar seg ikke lese. Alle de andre er med.', coalesce(v->>'utsatt', 'Noen'))
               when 'plass' then 'Disken er nesten full.'
               when 'disk' then 'Den får ikke skrevet til disken.'
               else 'Den stopper med en feil, se logg.txt på PC-en.' end end));
    update feiljakt_funn set app = 'oppsett', kategori = 'backup' where nokkel = 'meldingskopi' and kategori is distinct from 'backup';
  elsif hel is not null then
    update feiljakt_funn set status = 'rettet', retting = 'Oppdatert igjen ' || to_char(hel at time zone 'Europe/Oslo', 'DD.MM.YYYY HH24:MI')
     where nokkel = 'meldingskopi' and status in ('ny', 'sett');
  end if;
  -- iMessage fra MacBooken. At den er av, er ikke en feil; at den ikke er lest på to uker, eller sier nei, er det
  if coalesce(v->>'macfeil', '0') <> '0' then
    perform feiljakt_meld('meldingskopi-mac', 'middels', 'Meldingskopien: iMessage kommer ikke inn fra MacBooken. ' || case v->>'macfeil'
        when '1' then 'Beeper på MacBooken godtar ikke nøkkelen lenger.'
        when '2' then 'Beeper på MacBooken må oppdateres.'
        else 'Den er ikke lest på over 14 dager: enten er den av, Beeper er lukket, eller adressen i Tailscale er endret.' end || ' Se epostkopi/README.md, «iMessage fra MacBooken».');
    update feiljakt_funn set app = 'oppsett', kategori = 'stille feil' where nokkel = 'meldingskopi-mac';
  else
    update feiljakt_funn set status = 'rettet', retting = 'MacBooken leses igjen' where nokkel = 'meldingskopi-mac' and status in ('ny', 'sett');
  end if;
end $$;
