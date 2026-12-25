-- Arkiv: OCR og resten av filene (Tor 23.12.2026: «Disk-arkivet vil jeg at skal også lagre en OCR av bildene og pdfer og resten også»).
-- Bilder og skannede sider leses på MacBooken (workflowen arkiv-ocr.yml, Apples Vision). Gamle kontorfiler leses i Edge-funksjonen.
-- Kvaliteten lagres per side («la den da markere om det gikk eller ikke»), så bare de dårlige sidene kan leses på nytt senere.
-- Se arkiv-ocr/README.md. Tette skott som før: alt under bor i skjemaet arkiv, unntatt vakta public.arkiv_vakt() (leser bare antall og tidspunkter).

alter table arkiv.dokument
  add column if not exists type text,                 -- pdf, bilde, doc, xls … (filtype() i index.ts)
  add column if not exists kilde text,                -- tekstlag | ocr | blandet
  add column if not exists tomme_sider int[],         -- PDF: sider uten tekstlag (null = ikke undersøkt)
  add column if not exists mac text,                  -- køen til MacBooken: ko → henter → ferdig | feil (null = skal ikke dit)
  add column if not exists mac_forsok int not null default 0,
  add column if not exists mac_tid timestamptz,
  add column if not exists mac_billett uuid,
  add column if not exists side_forsok int not null default 0,
  add column if not exists fnr_i_tekst boolean not null default false;
create index if not exists dokument_mac on arkiv.dokument (mac) where mac in ('ko', 'henter');
create index if not exists dokument_billett on arkiv.dokument (mac_billett) where mac_billett is not null;
alter table arkiv.bit add column if not exists ocr boolean not null default false;   -- teksten er lest av et bilde

-- Én rad per side (eller bilde) som er lest på MacBooken. metode: hvem som leste den. maal: målingene kvaliteten regnes ut fra.
-- side 0 = hele fila (når den ikke lot seg åpne). Bitene til side n har nr n*10000 og oppover.
create table if not exists arkiv.side (
  dokument text not null references arkiv.dokument (drive_id) on delete cascade,
  side int not null,
  metode text not null,
  tegn int not null default 0,
  maal jsonb,
  ordandel real,            -- andel av ordene som finnes i arkiv.ordliste
  ordtall int,
  kvalitet text,            -- god | usikker | dårlig | ingen tekst | feilet
  grunn text,
  lest timestamptz not null default now(),
  primary key (dokument, side)
);
create index if not exists side_kvalitet on arkiv.side (kvalitet) where kvalitet in ('usikker', 'dårlig', 'feilet');

-- Ordene arkivet alt kjenner fra filer med ekte tekst: målestokken for om OCR-en ga ord eller søppel.
create table if not exists arkiv.ordliste (ord text primary key);
insert into arkiv.ordliste select s.word from ts_stat('select tsv from arkiv.bit where not ocr') s
 where s.ndoc >= 2 and s.word ~ '^[[:alpha:]]{3,25}$' on conflict do nothing;

-- Fillista fra Drive, tømmes og fylles ved hver «finn».
create unlogged table if not exists arkiv.funnet (
  drive_id text primary key, disk text, tittel text, mime text, mappesti text, endret timestamptz, storrelse bigint, lenke text,
  type text, hvem text, person text
);
-- Hvor mye som er sendt ut til MacBooken (Supabase Free: 5 GB ut i måneden for alle appene til sammen).
create table if not exists arkiv.trafikk (tid timestamptz not null default now(), bytes bigint not null);
create index if not exists trafikk_tid on arkiv.trafikk (tid);
insert into arkiv.oppsett values ('trafikk_mb_dogn', '400'), ('trafikk_mb_30d', '2500'), ('plass_mb', '440') on conflict do nothing;

do $$
declare t text;
begin
  foreach t in array array['side','ordliste','funnet','trafikk'] loop
    execute format('alter table arkiv.%I enable row level security', t);
    execute format('drop policy if exists owner_all on arkiv.%I', t);
    execute format('create policy owner_all on arkiv.%I for all using (arkiv.er_eier()) with check (arkiv.er_eier())', t);
    execute format('revoke all on arkiv.%I from public, anon, authenticated', t);
  end loop;
end $$;

create or replace function arkiv.navn_tsv(tittel text, sti text) returns tsvector language sql stable set search_path = '' as $$
  select setweight(to_tsvector('norwegian', arkiv.norm(tittel)), 'A') || setweight(to_tsvector('norwegian', arkiv.norm(sti)), 'C')
$$;

-- Finnes det et gyldig fødselsnummer i teksten? (dato + begge kontrollsifrene, så telefonnumre og kontonumre ikke slår ut)
create or replace function arkiv.har_fnr(t text) returns boolean language plpgsql immutable set search_path = '' as $$
declare m text[]; s int[]; k1 int; k2 int; dag int; mnd int;
begin
  for m in select regexp_matches(t, '(?<!\d)(\d{6})[ .-]?(\d{5})(?!\d)', 'g') loop
    s := string_to_array(m[1] || m[2], null)::int[];
    dag := (s[1] * 10 + s[2]) % 40; mnd := (s[3] * 10 + s[4]) % 40;
    continue when dag not between 1 and 31 or mnd not between 1 and 12;
    k1 := (3*s[1] + 7*s[2] + 6*s[3] + s[4] + 8*s[5] + 9*s[6] + 4*s[7] + 5*s[8] + 2*s[9] + s[10]) % 11;
    k2 := (5*s[1] + 4*s[2] + 3*s[3] + 2*s[4] + 7*s[5] + 6*s[6] + 5*s[7] + 4*s[8] + 3*s[9] + 2*s[10] + s[11]) % 11;
    if k1 = 0 and k2 = 0 then return true; end if;
  end loop;
  return false;
end $$;

-- ---------- Kvalitet ----------
-- maal fra leseren (arkiv-ocr/les.swift): konf = Visions sikkerhet i snitt (0–1, vektet på tegn), lav = andel tegn i linjer under 0,5,
-- linjer = antall linjer, felt = antall tekstfelt Vision ser (også dem den ikke klarte å lese), blekk = andel mørke piksler.
create or replace function arkiv.kvalitet(metode text, type text, tegn int, maal jsonb, ordandel real, ordtall int, out kvalitet text, out grunn text)
language plpgsql immutable set search_path = '' as $$
declare konf real := (maal->>'konf')::real; lav real := (maal->>'lav')::real; felt int := coalesce((maal->>'felt')::int, 0);
begin
  if (maal->>'feil')::int = 1 then kvalitet := 'feilet'; grunn := 'siden kunne ikke tegnes'; return; end if;
  if tegn < 25 then
    if felt >= 12 and type <> 'bilde' then kvalitet := 'dårlig'; grunn := 'ser tekst, men får nesten ingenting ut'; else kvalitet := 'ingen tekst'; end if;
    return;
  end if;
  if metode = 'tekstlag' then
    if ordtall >= 20 and ordandel < 0.4 then kvalitet := 'usikker'; grunn := 'tekstlaget har mange ukjente ord'; else kvalitet := 'god'; end if;
    return;
  end if;
  if type = 'bilde' and tegn < 120 and felt < 20 then   -- skilt, plakat eller klær på et foto: ikke noe å lese på nytt
    if konf >= 0.7 and coalesce(ordandel, 1) >= 0.5 then kvalitet := 'god'; else kvalitet := 'usikker'; grunn := 'foto med litt tekst'; end if;
    return;
  end if;
  if konf < 0.4 or (ordtall >= 8 and ordandel < 0.35) then kvalitet := 'dårlig'; grunn := case when konf < 0.4 then 'lav sikkerhet' else 'få kjente ord' end;
  elsif konf < 0.7 or lav > 0.3 or (ordtall >= 8 and ordandel < 0.6) then kvalitet := 'usikker'; grunn := case when konf < 0.7 or lav > 0.3 then 'middels sikkerhet' else 'en del ukjente ord' end;
  elsif tegn > 400 and (maal->>'aeoe')::real < 0.004 and ordandel < 0.85 then kvalitet := 'usikker'; grunn := 'mangler æ, ø og å';   -- aeoe = andel æøå
  else kvalitet := 'god'; end if;
end $$;

-- Regner ut kvaliteten på nytt av de lagrede målingene (ett dokument, eller alle når id er null). Trenger ikke lese filene på nytt.
create or replace function arkiv.kvalitet_beregn(id text default null) returns int language plpgsql set search_path = '' as $$
declare n int;
begin
  with o as (
    select s.dokument, s.side, count(l.ord) as ordtall, count(w.ord)::real / nullif(count(l.ord), 0) as andel
    from arkiv.side s
    left join arkiv.bit b on b.dokument = s.dokument and b.nr between s.side * 10000 and s.side * 10000 + 9999
    left join lateral (select x as ord from unnest(tsvector_to_array(b.tsv)) x where x ~ '^[[:alpha:]]{3,}$') l on true
    left join arkiv.ordliste w on w.ord = l.ord
    where s.side > 0 and (id is null or s.dokument = id) group by 1, 2
  )
  update arkiv.side s set ordandel = o.andel, ordtall = o.ordtall, kvalitet = k.kvalitet, grunn = k.grunn
    from o join arkiv.dokument d on d.drive_id = o.dokument join arkiv.side x on x.dokument = o.dokument and x.side = o.side,
      lateral arkiv.kvalitet(x.metode, d.type, x.tegn, x.maal, o.andel::real, o.ordtall::int) k
   where s.dokument = o.dokument and s.side = o.side and s.metode in ('vision', 'tekstlag');
  get diagnostics n = row_count; return n;
end $$;

create or replace function arkiv.rang(kvalitet text) returns int language sql immutable set search_path = '' as $$
  select case kvalitet when 'god' then 4 when 'usikker' then 3 when 'dårlig' then 2 when 'ingen tekst' then 1 else 0 end $$;

-- Bytter ut teksten på ÉN side med en ny lesing, bare når den er bedre enn den gamle. biter = teksten delt i biter på ca. 1 500 tegn.
-- Svarer true når siden ble byttet. Brukes av en senere omlesing av sidene i arkiv.les_paa_nytt.
create or replace function arkiv.side_bytt(dok text, nr_side int, ny_metode text, ny_kvalitet text, biter text[], ny_grunn text default null) returns boolean
language plpgsql set search_path = '' as $$
declare gml text; med_side int;
begin
  if nr_side < 1 or ny_kvalitet not in ('god', 'usikker', 'dårlig', 'ingen tekst') then raise exception 'ugyldig side eller kvalitet'; end if;
  select s.kvalitet into gml from arkiv.side s where s.dokument = dok and s.side = nr_side for update;
  if gml is null or arkiv.rang(ny_kvalitet) <= arkiv.rang(gml) then return false; end if;
  delete from arkiv.bit b where b.dokument = dok and b.nr between nr_side * 10000 and nr_side * 10000 + 9999;
  insert into arkiv.bit (dokument, nr, tekst, side, ocr, tsv)
    select dok, nr_side * 10000 + o::int - 1, t, nr_side, true, to_tsvector('norwegian', arkiv.norm(t)) from unnest(biter) with ordinality u(t, o) where btrim(t) <> '';
  update arkiv.side s set metode = ny_metode, kvalitet = ny_kvalitet, grunn = ny_grunn, maal = null, ordandel = null, ordtall = null, lest = now(),
    tegn = (select coalesce(sum(length(regexp_replace(t, '\s', '', 'g'))), 0) from unnest(biter) t) where s.dokument = dok and s.side = nr_side;
  update arkiv.dokument d set status = case when x.n > 0 then 'ok' else 'tom' end, biter = nullif(x.n, 0), tekst_tegn = x.tegn,
    kilde = case when x.n = 0 then null when x.n = x.o then 'ocr' when x.o > 0 then 'blandet' else 'tekstlag' end
    from (select count(*) n, count(*) filter (where b.ocr) o, coalesce(sum(length(b.tekst)), 0) tegn from arkiv.bit b where b.dokument = dok) x where d.drive_id = dok;
  return true;
end $$;

-- Oppsummering per dokument, antall per kvalitet, og sidene som bør leses på nytt.
create or replace view arkiv.kvalitet_dokument with (security_invoker = true) as
  select d.drive_id, d.tittel, d.mappesti, d.type, d.mulig_personsak, count(*) as sider,
    count(*) filter (where s.kvalitet = 'god') as god, count(*) filter (where s.kvalitet = 'usikker') as usikker, count(*) filter (where s.kvalitet = 'dårlig') as darlig,
    count(*) filter (where s.kvalitet = 'ingen tekst') as ingen_tekst, count(*) filter (where s.kvalitet = 'feilet') as feilet,
    case when bool_or(s.kvalitet = 'feilet') then 'feilet' when bool_or(s.kvalitet = 'dårlig') then 'dårlig' when bool_or(s.kvalitet = 'usikker') then 'usikker'
         when bool_or(s.kvalitet = 'god') then 'god' else 'ingen tekst' end as samlet, d.lenke
  from arkiv.side s join arkiv.dokument d on d.drive_id = s.dokument group by d.drive_id;
create or replace view arkiv.les_paa_nytt with (security_invoker = true) as
  select s.dokument, s.side, d.tittel, d.type, s.metode, s.kvalitet, s.grunn, s.tegn, d.mulig_personsak, d.lenke
  from arkiv.side s join arkiv.dokument d on d.drive_id = s.dokument where s.kvalitet in ('usikker', 'dårlig', 'feilet') and s.grunn is distinct from 'foto med litt tekst'
  order by arkiv.rang(s.kvalitet), d.tittel, s.side;
create or replace function arkiv.kvalitet_tall() returns table (type text, metode text, kvalitet text, sider bigint, dokumenter bigint, mulig_personsak bigint)
language sql stable set search_path = '' as $$
  select d.type, s.metode, s.kvalitet, count(*), count(distinct s.dokument), count(*) filter (where d.mulig_personsak)
  from arkiv.side s join arkiv.dokument d on d.drive_id = s.dokument group by 1, 2, 3 order by 1, 2, arkiv.rang(s.kvalitet) desc $$;

-- ---------- Køen til MacBooken ----------
-- Det Edge-funksjonen ikke klarte (skannet, for stort, avbrutt, delvis lest, sider uten tekst) legges i køen til MacBooken.
create or replace function arkiv.til_mac() returns int language sql set search_path = '' as $$
  with x as (
    update arkiv.dokument set mac = 'ko', mac_forsok = 0
     where mac is null and type in ('pdf', 'docx', 'xlsx', 'pptx', 'doc', 'rtf')
       and (status in ('trenger_ocr', 'for_stor', 'feil') or (status = 'ok' and (feil like 'delvis lest%' or cardinality(tomme_sider) > 0)))
    returning 1) select count(*)::int from x $$;

create or replace function arkiv.mac_neste(out drive_id text, out billett uuid, out mime text, out tittel text, out igjen int, out stopp text)
language plpgsql set search_path = '' as $$
declare o jsonb; dogn numeric; mnd numeric;
begin
  update arkiv.dokument d set mac = case when d.mac_forsok >= 2 then 'feil' else 'ko' end, mac_billett = null where d.mac = 'henter' and d.mac_tid < now() - interval '90 minutes';
  perform arkiv.til_mac();
  select count(*) into igjen from arkiv.dokument d where d.mac = 'ko';
  if igjen = 0 then stopp := 'tom'; return; end if;
  select jsonb_object_agg(p.nokkel, p.verdi) into o from arkiv.oppsett p where p.nokkel in ('trafikk_mb_dogn', 'trafikk_mb_30d', 'plass_mb');
  if pg_database_size(current_database()) / 1048576.0 >= (o->>'plass_mb')::numeric then stopp := 'plass'; return; end if;
  select coalesce(sum(bytes) filter (where tid > now() - interval '24 hours'), 0) / 1048576.0, coalesce(sum(bytes), 0) / 1048576.0
    into dogn, mnd from arkiv.trafikk where tid > now() - interval '30 days';
  if dogn >= (o->>'trafikk_mb_dogn')::numeric or mnd >= (o->>'trafikk_mb_30d')::numeric then stopp := 'trafikk'; return; end if;
  -- De som gir mest for trafikken først: små filer før store, bilder teller som nedskalert, og dokumenter som alt er søkbare kommer etter
  update arkiv.dokument d set mac = 'henter', mac_forsok = d.mac_forsok + 1, mac_tid = now(), mac_billett = gen_random_uuid()
   where d.drive_id = (select k.drive_id from arkiv.dokument k where k.mac = 'ko'
     order by k.mac_forsok, k.rekkefolge nulls last, case when k.type = 'bilde' then least(k.storrelse, 500000) else k.storrelse end + case when k.status = 'ok' then 5000000 else 0 end nulls first, k.drive_id limit 1)
   returning d.drive_id, d.mac_billett, d.mime, d.tittel into drive_id, billett, mime, tittel;
  igjen := igjen - 1;
end $$;

-- MacBooken fikk det ikke til: ett forsøk til, så gis det opp og merkes «feilet».
create or replace function arkiv.mac_feil(b uuid, hva text) returns void language plpgsql set search_path = '' as $$
declare d arkiv.dokument;
begin
  update arkiv.dokument x set mac = case when x.mac_forsok >= 2 or hva like 'låst%' then 'feil' else 'ko' end, mac_billett = null where x.mac_billett = b returning * into d;
  if d.mac = 'feil' then
    update arkiv.dokument x set feil = concat_ws('; ', x.feil, 'MacBooken: ' || hva), status = case when x.status = 'venter' then 'feil' else x.status end where x.drive_id = d.drive_id;
    insert into arkiv.side (dokument, side, metode, kvalitet, grunn) values (d.drive_id, 0, 'vision', 'feilet', hva)
      on conflict (dokument, side) do update set kvalitet = 'feilet', grunn = excluded.grunn, lest = now();
  end if;
  insert into arkiv.kjoringslogg (handling, drive_id, status, feil) values ('mac', d.drive_id, 'feil', hva);
end $$;

-- ---------- Nye, endrede og slettede filer ----------
create or replace function arkiv.finn_avslutt(sett int, out nye int, out melding text) language plpgsql set search_path = '' as $$
declare f int; kjente int; n_ny int; n_endret int; n_flyttet int; n_borte int;
begin
  select count(*) into f from arkiv.funnet;
  select count(*) into kjente from arkiv.dokument;
  if f <> sett or f < 0.8 * kjente then raise exception 'fillista ser ufullstendig ut (% av %, % kjente) – ingenting er endret', f, sett, kjente; end if;

  delete from arkiv.dokument d where not exists (select 1 from arkiv.funnet x where x.drive_id = d.drive_id);
  get diagnostics n_borte = row_count;
  delete from arkiv.hoppet_over h where h.grunn not like 'nektet%' and not exists (select 1 from arkiv.funnet x where x.drive_id = h.drive_id);

  update arkiv.dokument d set status = case x.hvem when 'edge' then 'ko' when 'navn' then 'bare_navn' else d.status end,
      mac = case x.hvem when 'mac' then 'ko' end, mac_forsok = 0, mac_billett = null, forsok = 0, rekkefolge = null, lagt_i_ko = now(), endret = x.endret, storrelse = x.storrelse
    from arkiv.funnet x where x.drive_id = d.drive_id and d.endret is not null and (abs(extract(epoch from d.endret - x.endret)) > 1 or (d.status = 'bare_navn' and x.hvem <> 'navn'));   -- eller en filtype vi nå kan lese
  get diagnostics n_endret = row_count;

  update arkiv.dokument d set tittel = x.tittel, mappesti = x.mappesti, disk = x.disk, mime = x.mime, lenke = x.lenke, type = x.type, tsv = arkiv.navn_tsv(x.tittel, x.mappesti),
      mulig_personsak = x.person is not null or d.fnr_i_tekst,
      personsak_grunn = nullif(concat_ws(', ', x.person, case when d.fnr_i_tekst then 'fødselsnummer i teksten' end), '')
    from arkiv.funnet x where x.drive_id = d.drive_id and d.tittel is not null
     and (d.tittel, d.mappesti, d.disk, d.mime, d.lenke, d.type) is distinct from (x.tittel, x.mappesti, x.disk, x.mime, x.lenke, x.type);
  get diagnostics n_flyttet = row_count;

  -- Nye filer kan finnes på navn og mappe med en gang, også før de er lest
  insert into arkiv.dokument (drive_id, disk, tittel, mime, mappesti, endret, storrelse, lenke, type, status, mac, tsv, mulig_personsak, personsak_grunn)
    select x.drive_id, x.disk, x.tittel, x.mime, x.mappesti, x.endret, x.storrelse, x.lenke, x.type,
      case x.hvem when 'edge' then 'ko' when 'mac' then 'venter' else 'bare_navn' end, case x.hvem when 'mac' then 'ko' end, arkiv.navn_tsv(x.tittel, x.mappesti), x.person is not null, x.person
    from arkiv.funnet x where not exists (select 1 from arkiv.dokument d where d.drive_id = x.drive_id)
      and not exists (select 1 from arkiv.hoppet_over h where h.drive_id = x.drive_id and h.grunn like 'nektet%');
  get diagnostics n_ny = row_count;
  nye := n_ny + n_endret;
  melding := format('nye %s, endret %s, flyttet eller omdøpt %s, slettet %s', n_ny, n_endret, n_flyttet, n_borte);
  delete from arkiv.kjoringslogg where tid < now() - interval '60 days';
  delete from arkiv.trafikk where tid < now() - interval '60 days';
  if exists (select 1 from arkiv.dokument where status = 'ko') then perform arkiv.pumpe_start(6, (select verdi::int from arkiv.oppsett where nokkel = 'plass_mb')); end if;
end $$;
select cron.schedule('arkiv-finn', '37 0 * * *', $$select arkiv.kjor(1, 'finn')$$);

-- Engangsjobb: finn sidene uten tekst i PDF-ene som ble lest før i dag. Stopper seg selv.
create or replace function arkiv.sidepumpe(samtidig int default 6) returns int language plpgsql set search_path = '' as $$
declare d record; n int := 0;
begin
  for d in update arkiv.dokument set side_forsok = side_forsok + 1 where drive_id in (select drive_id from arkiv.dokument
      where type = 'pdf' and status = 'ok' and tomme_sider is null and feil is null and side_forsok < 3 order by side_forsok, drive_id limit samtidig) returning drive_id loop
    perform backup.nettkall_send('arkiv-indekser', '', jsonb_build_object('handling', 'sider', 'id', d.drive_id), 20000); n := n + 1;
  end loop;
  if n = 0 then perform cron.unschedule(jobid) from cron.job where jobname = 'arkiv-sider'; end if;
  return n;
end $$;

-- ---------- Vakta ----------
-- Melder i feiljakt_funn (aldri varsel på telefonen) når arkivet har stått stille i flere dager. Leser bare antall og tidspunkter i arkiv.
create or replace function public.arkiv_vakt() returns void language plpgsql set search_path = '' as $$
declare sist_finn timestamptz; sist_mac timestamptz; ko int; mb int; tak int; tekst text := '';
begin
  select max(tid) filter (where handling = 'finn' and status = 'ok'), max(tid) filter (where handling = 'mac_start') into sist_finn, sist_mac from arkiv.kjoringslogg;
  select count(*) into ko from arkiv.dokument where mac = 'ko';
  mb := pg_database_size(current_database()) / 1048576; select verdi::int into tak from arkiv.oppsett where nokkel = 'plass_mb';
  if coalesce(sist_finn, '-infinity') < now() - interval '3 days' then tekst := tekst || format(' Nye filer er ikke hentet inn siden %s.', coalesce(to_char(sist_finn at time zone 'Europe/Oslo', 'DD.MM.'), 'aldri')); end if;
  if ko > 0 and coalesce(sist_mac, '-infinity') < now() - interval '4 days' then tekst := tekst || format(' MacBooken har ikke lest bilder og skannede filer siden %s (%s filer venter) – se kjøringene av arkiv-ocr.yml.', coalesce(to_char(sist_mac at time zone 'Europe/Oslo', 'DD.MM.'), 'aldri'), ko); end if;
  if mb >= tak then tekst := tekst || format(' Databasen er %s MB, og arkivet stopper ved %s.', mb, tak); end if;
  if tekst <> '' then
    perform public.feiljakt_meld('arkiv-stoppet', 'middels', 'Arkivet (foreningens minne) står stille.' || tekst || ' Se arkiv-ocr/README.md.');
    update public.feiljakt_funn set app = 'oppsett', kategori = 'drift' where nokkel = 'arkiv-stoppet';
  else
    update public.feiljakt_funn set status = 'rettet', retting = 'Arkivet går igjen' where nokkel = 'arkiv-stoppet' and status in ('ny', 'sett');
  end if;
end $$;
revoke all on function public.arkiv_vakt() from public, anon, authenticated;
select cron.schedule('arkiv-vakt', '55 3 * * *', 'select public.arkiv_vakt()');

-- ---------- Søket ----------
-- Som før (2026-12-21), pluss: kolonnen lesing (tekst | OCR | OCR – usikker | OCR – dårlig), og filer uten lest innhold gir ikke støy.
drop function if exists arkiv.sok(text, int);
create function arkiv.sok(sporsmal text, antall int default 8)
returns table (tittel text, dato date, utdrag text, lenke text, poeng numeric, disk text, mappesti text, side int, treff text, mulig_personsak boolean, lesing text)
language plpgsql set search_path = '' as $$
declare
  q_alle tsquery; q_noen tsquery; termer tsquery[]; n_termer int;
  v extensions.vector(384); adr text; nokkel text; svar text; kode int;
begin
  if sporsmal is null or btrim(sporsmal) = '' then return; end if;
  sporsmal := arkiv.norm(sporsmal);
  antall := least(greatest(coalesce(antall, 8), 1), 50);
  q_alle := websearch_to_tsquery('norwegian', sporsmal);
  select array_agg(((quote_literal(l) || case when length(l) >= 5 then ':*' else '' end)
      || case when l ~ '^[1-9]$' then ' | ' || quote_literal('0' || l) when l ~ '^0[1-9]$' then ' | ' || quote_literal(right(l, 1)) else '' end   -- «3-2021» finner «03-2021» og omvendt (22.12.2026)
      || coalesce((select string_agg(' | ' || quote_literal(x) || ':*', '') from arkiv.forkortelse f,
           unnest(tsvector_to_array(to_tsvector('norwegian', f.lang))) x where f.kort = l), ''))::tsquery)
    into termer from unnest(tsvector_to_array(to_tsvector('norwegian', sporsmal))) l;
  if termer is null then  -- bare stoppord: søk på ordene som de står
    select array_agg(quote_literal(l)::tsquery) into termer from unnest(tsvector_to_array(to_tsvector('simple', sporsmal))) l;
  end if;
  n_termer := coalesce(array_length(termer, 1), 0);
  if n_termer > 0 then
    select string_agg(t::text, ' | ')::tsquery into q_noen from unnest(termer) t;
  end if;

  if exists (select 1 from arkiv.oppsett o where o.nokkel = 'betydning' and o.verdi = 'på') then
    begin
      select o.verdi into adr from arkiv.oppsett o where o.nokkel = 'funksjon_adresse';
      select decrypted_secret into nokkel from vault.decrypted_secrets where name = 'arkiv_nokkel';
      perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '6000');
      select h.status, h.content into kode, svar from extensions.http((
        'POST', adr, array[extensions.http_header('x-arkiv', nokkel)], 'application/json',
        jsonb_build_object('handling', 'sporsmal', 'tekst', left(sporsmal, 1000))::text)::extensions.http_request) h;
      if kode = 200 then v := ((svar::jsonb) -> 'embedding')::text::extensions.vector(384); end if;
    exception when others then v := null;  -- betydningssøket er nede: lever ordsøk
    end;
  end if;

  return query
  with ordbit as (
    select b.dokument, b.nr, b.side, b.tekst,
           (select count(*) from unnest(termer) t where b.tsv @@ t)::numeric / n_termer as dekning,
           ts_rank_cd(b.tsv, q_noen, 1) as rang,
           (q_alle is not null and numnode(q_alle) > 0 and b.tsv @@ q_alle) as alle
    from arkiv.bit b
    where q_noen is not null and b.tsv @@ q_noen
  ), ordbit2 as (
    select o.*, (o.dekning * o.dekning * 2 + least(o.rang, 1) + case when o.alle then 1 else 0 end) as p from ordbit o
  ), orddok as (
    select o.dokument, max(o.p) as p, count(*) as n,
           (array_agg(o.nr order by o.p desc, o.nr))[1] as beste
    from ordbit2 o group by o.dokument
  ), tittel as (
    select d.drive_id as dokument,
           (select count(*) from unnest(termer) t where ts_filter(d.tsv, '{a}') @@ t)::numeric / n_termer as dekning,
           (select count(*) from unnest(termer) t where d.tsv @@ t)::numeric / n_termer as sti_dekning
    from arkiv.dokument d
    where q_noen is not null and d.tsv @@ q_noen and d.status <> 'ko'
  ), ord as (
    select coalesce(o.dokument, t.dokument) as dokument, o.beste,
           (coalesce(o.p, 0) + 0.2 * ln(1 + coalesce(o.n, 0)) + 5 * power(coalesce(t.dekning, 0), 3) + 0.5 * coalesce(t.sti_dekning, 0))::numeric as p,
           coalesce(t.sti_dekning, 0) as sti_dekning, o.dokument is not null as i_tekst, coalesce(t.dekning, 0) > 0 as i_tittel
    from orddok o full join tittel t on t.dokument = o.dokument
  ), vekbit as (
    select b.dokument, b.nr, (b.embedding operator(extensions.<=>) v) as avstand
    from arkiv.bit b where v is not null and b.embedding is not null
    order by b.embedding operator(extensions.<=>) v limit 40
  ), vekdok as (
    select k.dokument, min(k.avstand)::numeric as avstand, (array_agg(k.nr order by k.avstand))[1] as beste from vekbit k group by k.dokument
  ), samlet as (
    -- ord_n: 0–1 for ordtreffet (9 = alle ordene i både tittel og tekst; tittelen veier mest). vek_n: 0–1 for likhet i betydning (0,80 → 0, 0,90 → 1).
    select coalesce(o.dokument, k.dokument) as dokument,
           coalesce(o.beste, k.beste) as beste,
           least(coalesce(o.p, 0) / 9.0, 1) as ord_n,
           case when k.dokument is null then 0 else least(greatest((1 - k.avstand - 0.80) / 0.10, 0), 1) end as vek_n,
           case when o.dokument is not null and k.dokument is not null then 'ord + betydning'
                when o.dokument is null then 'betydning'
                when o.i_tekst and o.i_tittel then 'tittel + tekst'
                when o.i_tittel then 'bare tittel'
                when o.i_tekst then 'tekst' else 'bare mappenavn' end as treff, coalesce(o.sti_dekning, 0) as sti_dekning
    from ord o full join vekdok k on k.dokument = o.dokument
  ), poengsatt as (
    select s.*, round(100 * case when v is null then s.ord_n else 0.75 * s.ord_n + 0.25 * s.vek_n end, 1) as poeng from samlet s
  ), silt as (
    -- Filer uten lest innhold (bilder, video, lyd): bare når alle ordene står i navn eller mappe, høyst én per mappe (tre når navnet også treffer), og bak det som er lest
    select p.dokument, p.beste, p.treff, case when d.status in ('bare_navn', 'tom', 'venter') then round(p.poeng * 0.6, 1) else p.poeng end as poeng
    from poengsatt p join arkiv.dokument d on d.drive_id = p.dokument
    where d.status not in ('bare_navn', 'tom', 'venter') or p.sti_dekning = 1
  ), rekke as (
    select x.*, row_number() over (partition by d.mappesti, x.treff, d.status in ('bare_navn', 'tom', 'venter') order by x.poeng desc, d.tittel) as nr_mappe, d.status in ('bare_navn', 'tom', 'venter') as bare_navn
    from silt x join arkiv.dokument d on d.drive_id = x.dokument
  )
  select d.tittel, d.endret::date,
         case when b.tekst is null then
                case d.status when 'trenger_ocr' then '(skannet – innholdet er ikke lest ennå)' when 'venter' then '(innholdet er ikke lest ennå)' when 'tom' then '(ingen tekst i fila)'
                              when 'bare_navn' then '(kan bare finnes på navn og mappe)'
                              when 'ok' then '' else '(innholdet er ikke lest: ' || d.status || ')' end
              when q_noen is not null and b.tsv @@ q_noen then
                ts_headline('norwegian', b.tekst, q_noen, 'MaxWords=45, MinWords=20, MaxFragments=2, FragmentDelimiter=" [...] ", StartSel=«, StopSel=»')
              else left(regexp_replace(b.tekst, '\s+', ' ', 'g'), 300) end,
         d.lenke,
         s.poeng,
         d.disk, d.mappesti, b.side, s.treff, d.mulig_personsak,
         case when b.tekst is null then null when not b.ocr then 'tekst' else 'OCR' || coalesce((select ' – ' || k.kvalitet from arkiv.side k where k.dokument = b.dokument and k.side = b.nr / 10000 and k.kvalitet <> 'god'), '') end
  from rekke s
  join arkiv.dokument d on d.drive_id = s.dokument
  left join arkiv.bit b on b.dokument = s.dokument and b.nr = s.beste
  where s.poeng > 0 and (not s.bare_navn or s.nr_mappe <= case when s.treff = 'bare mappenavn' then 1 else 3 end)
  order by s.poeng desc, d.endret desc nulls last
  limit antall;
end $$;

revoke all on all functions in schema arkiv from public, anon, authenticated;
revoke all on all tables in schema arkiv from public, anon, authenticated;
