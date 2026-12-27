-- Arkivet: MacBooken henter filene rett fra Google (Tor 27.12.2026: «Ja les resten av Disk»). Se arkiv-ocr/README.md «Rett fra Google».
-- Starter ingenting. Rekkefølgen er: arkiv.direkte_sett(linja fra oppsettet) → workflowen med «prov_tilgang» → arkiv.direkte_start().
-- Trafikktakene (trafikk_mb_*) røres ikke: i direkte modus går ikke filene gjennom Supabase, så takene gjelder da ikke.
-- oppsett: direkte (av | paa), direkte_tilbyder, direkte_konto, direkte_provd (når tilgangen sist ble kontrollert), nattlig_venter (slå på arkiv-finn når køen er tom)

-- Sidene som er lest i en stor fil som ikke er ferdig, så neste kjøring fortsetter der. md5 = hvilken utgave av fila de er lest fra.
create table if not exists arkiv.mac_del (
  dokument text not null references arkiv.dokument (drive_id) on delete cascade,
  fra_side int not null,
  antall int not null check (antall > 0),
  md5 text not null,
  sider jsonb not null,
  tid timestamptz not null default now(),
  primary key (dokument, fra_side)
);
alter table arkiv.mac_del enable row level security;
drop policy if exists owner_all on arkiv.mac_del;
create policy owner_all on arkiv.mac_del for all using (arkiv.er_eier()) with check (arkiv.er_eier());
revoke all on arkiv.mac_del from public, anon, authenticated;

create or replace function arkiv.oppsett_sett(n text, v text) returns void language sql set search_path = '' as $$
  insert into arkiv.oppsett (nokkel, verdi) values (n, v) on conflict (nokkel) do update set verdi = excluded.verdi $$;

-- Tar imot linja Tor kopierer fra oppsettet i Google: «ARKIV projects/…/providers/… arkiv-leser@….iam.gserviceaccount.com». Ny linje må prøves på nytt.
create or replace function arkiv.direkte_sett(linje text) returns text language plpgsql set search_path = '' as $$
declare m text[] := regexp_match(btrim(linje), '^ARKIV\s+(projects/[0-9]+/locations/global/workloadIdentityPools/[a-z0-9-]{4,32}/providers/[a-z0-9-]{4,32})\s+([a-z][a-z0-9-]{4,28}[a-z0-9]@[a-z][a-z0-9-]{4,28}[a-z0-9]\.iam\.gserviceaccount\.com)$');
begin
  if m is null then raise exception 'linja ser ikke riktig ut – den skal begynne med ARKIV og ha tre deler'; end if;
  perform arkiv.oppsett_sett('direkte_tilbyder', m[1]);
  perform arkiv.oppsett_sett('direkte_konto', m[2]);
  perform arkiv.oppsett_sett('direkte', 'av');
  delete from arkiv.oppsett where nokkel in ('direkte_provd', 'nattlig_venter');
  return 'lagret – kjør kontrollen av tilgangen nå';
end $$;

-- Slår på lesingen rett fra Google. Nekter hvis tilgangen ikke er kontrollert (av workflowen, etter siste direkte_sett).
create or replace function arkiv.direkte_start() returns text language plpgsql set search_path = '' as $$
declare n int;
begin
  if not exists (select 1 from arkiv.oppsett where nokkel = 'direkte_provd' and verdi::timestamptz > now() - interval '7 days') then
    raise exception 'tilgangen er ikke kontrollert den siste uka – kjør arkiv-ocr.yml med prov_tilgang først';
  end if;
  perform arkiv.oppsett_sett('direkte', 'paa');
  perform arkiv.oppsett_sett('nattlig_venter', 'ja');
  perform cron.alter_job(job_id := jobid, active := true) from cron.job where jobname = 'arkiv-vakt';
  select count(*) into n from arkiv.dokument where mac = 'ko';
  return format('på – %s filer i kø. Den nattlige oppdateringen slås på av seg selv når køen er tom', n);
end $$;
create or replace function arkiv.direkte_stopp() returns void language sql set search_path = '' as $$
  select arkiv.oppsett_sett('direkte', 'av') $$;

-- Fila legges tilbake uten at det teller som et forsøk på den. Er noen av sidene lest, tas den først neste gang.
create or replace function arkiv.mac_tilbake(b uuid) returns void language sql set search_path = '' as $$
  update arkiv.dokument d set mac = 'ko', mac_forsok = greatest(d.mac_forsok - 1, 0), mac_billett = null,
    rekkefolge = case when exists (select 1 from arkiv.mac_del x where x.dokument = d.drive_id) then 0 else d.rekkefolge end
   where d.mac_billett = b and d.mac = 'henter' $$;

create or replace function arkiv.mac_gi_opp(id text, hva text) returns void language plpgsql set search_path = '' as $$
begin
  delete from arkiv.mac_del where dokument = id;
  update arkiv.dokument x set mac = 'feil', mac_billett = null, feil = concat_ws('; ', x.feil, 'MacBooken: ' || hva), status = case when x.status = 'venter' then 'feil' else x.status end where x.drive_id = id;
  insert into arkiv.side (dokument, side, metode, kvalitet, grunn) values (id, 0, 'vision', 'feilet', hva)
    on conflict (dokument, side) do update set kvalitet = 'feilet', grunn = excluded.grunn, lest = now();
end $$;

create or replace function arkiv.mac_neste(out drive_id text, out billett uuid, out mime text, out tittel text, out igjen int, out stopp text)
language plpgsql set search_path = '' as $$
declare o jsonb; dogn numeric; mnd numeric; a record;
begin
  -- Ble stående: nettet falt ut eller Macen sovnet. Det er ikke fila sin feil, så det teller ikke som et forsøk på den, men etter fem ganger gis den opp
  for a in update arkiv.dokument d set mac = 'ko', mac_forsok = greatest(d.mac_forsok - 1, 0), mac_avbrutt = d.mac_avbrutt + 1, mac_billett = null
      where d.mac = 'henter' and d.mac_tid < now() - interval '90 minutes' returning d.drive_id as id, d.mac_avbrutt as ganger loop
    if a.ganger >= 5 then perform arkiv.mac_gi_opp(a.id, 'avbrutt fem ganger'); end if;
  end loop;
  perform arkiv.til_mac();
  select count(*) into igjen from arkiv.dokument d where d.mac = 'ko';
  select jsonb_object_agg(p.nokkel, p.verdi) into o from arkiv.oppsett p where p.nokkel in ('trafikk_mb_dogn', 'trafikk_mb_30d', 'plass_mb', 'direkte', 'nattlig_venter');
  if igjen = 0 then
    stopp := 'tom';
    -- Alt er lest: nå slås den nattlige oppdateringen på (én gang – slår noen den av senere, blir den av)
    if o->>'direkte' = 'paa' and o->>'nattlig_venter' = 'ja' and not exists (select 1 from arkiv.dokument d where d.mac = 'henter') then
      perform cron.alter_job(job_id := jobid, active := true) from cron.job where jobname = 'arkiv-finn';
      delete from arkiv.oppsett p where p.nokkel = 'nattlig_venter';
    end if;
    return;
  end if;
  if pg_database_size(current_database()) / 1048576.0 >= (o->>'plass_mb')::numeric then stopp := 'plass'; return; end if;
  if o->>'direkte' is distinct from 'paa' then   -- i direkte modus går ikke filene gjennom Supabase, og takene gjelder ikke
    select coalesce(sum(bytes) filter (where tid > now() - interval '24 hours'), 0) / 1048576.0, coalesce(sum(bytes), 0) / 1048576.0
      into dogn, mnd from arkiv.trafikk where tid > now() - interval '30 days';
    if dogn >= (o->>'trafikk_mb_dogn')::numeric or mnd >= (o->>'trafikk_mb_30d')::numeric then stopp := 'trafikk'; return; end if;
  end if;
  -- Små filer før store, bilder teller som nedskalert, og dokumenter som alt er søkbare kommer etter. En halvlest fil (rekkefolge 0) tas først
  update arkiv.dokument d set mac = 'henter', mac_forsok = d.mac_forsok + 1, mac_tid = now(), mac_billett = gen_random_uuid()
   where d.drive_id = (select k.drive_id from arkiv.dokument k where k.mac = 'ko'
     order by k.mac_forsok + k.mac_avbrutt, k.rekkefolge nulls last, case when k.type = 'bilde' then least(k.storrelse, 500000) else k.storrelse end + case when k.status = 'ok' then 5000000 else 0 end nulls first, k.drive_id limit 1)
   returning d.drive_id, d.mac_billett, d.mime, d.tittel into drive_id, billett, mime, tittel;
  igjen := igjen - 1;
end $$;

create or replace function public.arkiv_vakt() returns void language plpgsql set search_path = '' as $$
declare sist_finn timestamptz; sist_mac timestamptz; ko int; mb int; tak int; stans text; venter boolean; tekst text := '';
begin
  select max(tid) filter (where handling = 'finn' and status = 'ok'), max(tid) filter (where handling = 'mac_start') into sist_finn, sist_mac from arkiv.kjoringslogg;
  -- Det siste som skjedde på MacBooken det siste døgnet var at Google ikke slapp den inn (eller noe annet som ikke går over av seg selv)
  select case when k.handling = 'mac_stopp' then k.feil end into stans from arkiv.kjoringslogg k
    where k.handling in ('mac_stopp', 'mac') and k.tid > now() - interval '24 hours' order by k.tid desc, k.id desc limit 1;
  select count(*) into ko from arkiv.dokument where mac = 'ko';
  venter := exists (select 1 from arkiv.oppsett where nokkel = 'nattlig_venter' and verdi = 'ja');   -- køen leses ferdig før nye filer hentes inn
  mb := pg_database_size(current_database()) / 1048576; select verdi::int into tak from arkiv.oppsett where nokkel = 'plass_mb';
  if not venter and coalesce(sist_finn, '-infinity') < now() - interval '3 days' then tekst := tekst || format(' Nye filer er ikke hentet inn siden %s.', coalesce(to_char(sist_finn at time zone 'Europe/Oslo', 'DD.MM.'), 'aldri')); end if;
  if ko > 0 and coalesce(sist_mac, '-infinity') < now() - interval '4 days' then tekst := tekst || format(' MacBooken har ikke lest bilder og skannede filer siden %s (%s filer venter) – se kjøringene av arkiv-ocr.yml.', coalesce(to_char(sist_mac at time zone 'Europe/Oslo', 'DD.MM.'), 'aldri'), ko); end if;
  if stans is not null then tekst := tekst || ' MacBooken stoppet: ' || stans || '.'; end if;
  if mb >= tak then tekst := tekst || format(' Databasen er %s MB, og arkivet stopper ved %s.', mb, tak); end if;
  if tekst <> '' then
    perform public.feiljakt_meld('arkiv-stoppet', 'middels', 'Arkivet (foreningens minne) står stille.' || tekst || ' Se arkiv-ocr/README.md.');
    update public.feiljakt_funn set app = 'oppsett', kategori = 'drift' where nokkel = 'arkiv-stoppet';
  else
    update public.feiljakt_funn set status = 'rettet', retting = 'Arkivet går igjen' where nokkel = 'arkiv-stoppet' and status in ('ny', 'sett');
  end if;
end $$;

revoke all on function arkiv.oppsett_sett(text, text), arkiv.direkte_sett(text), arkiv.direkte_start(), arkiv.direkte_stopp(), arkiv.mac_tilbake(uuid), arkiv.mac_gi_opp(text, text), arkiv.mac_neste() from public, anon, authenticated;
revoke all on function public.arkiv_vakt() from public, anon, authenticated;
