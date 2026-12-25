-- Arkivet: forbigående feil prøves igjen, og filer MacBooken gir opp, merkes alltid «feilet» (kodegjennomgang 25.12.2026).
-- Endrer bare funksjonene. Starter ingenting: cron arkiv-finn og trafikktakene styres som før (ctx p-arkiv).

alter table arkiv.dokument add column if not exists mac_avbrutt int not null default 0;   -- nettet falt ut eller Macen sovnet mens fila ble lest

-- Feil som skyldes nettet, Google eller innloggingen, ikke selve fila. Teksten lages av driveFeil(), googleTilgang() og lesFil() i index.ts
create or replace function arkiv.forbigaaende(feil text) returns boolean language sql immutable set search_path = '' as $$
  select coalesce(feil ~* '^((metadata|henting|mappe): Drive (408|429|5[0-9][0-9]|401|403 (rateLimitExceeded|userRateLimitExceeded|sharingRateLimitExceeded|dailyLimitExceeded))\M|Google-innloggingen må fornyes|tidsgrense |error sending request|client error|connection|dns error|signal timed out|the signal has been aborted|the operation was aborted|unexpected end of file|error reading a body)', false)
$$;

-- MacBooken gir opp en fil: ENESTE sted som gjør det, så den alltid får raden som arkiv.les_paa_nytt viser
create or replace function arkiv.mac_gi_opp(id text, hva text) returns void language plpgsql set search_path = '' as $$
begin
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
  if igjen = 0 then stopp := 'tom'; return; end if;
  select jsonb_object_agg(p.nokkel, p.verdi) into o from arkiv.oppsett p where p.nokkel in ('trafikk_mb_dogn', 'trafikk_mb_30d', 'plass_mb');
  if pg_database_size(current_database()) / 1048576.0 >= (o->>'plass_mb')::numeric then stopp := 'plass'; return; end if;
  select coalesce(sum(bytes) filter (where tid > now() - interval '24 hours'), 0) / 1048576.0, coalesce(sum(bytes), 0) / 1048576.0
    into dogn, mnd from arkiv.trafikk where tid > now() - interval '30 days';
  if dogn >= (o->>'trafikk_mb_dogn')::numeric or mnd >= (o->>'trafikk_mb_30d')::numeric then stopp := 'trafikk'; return; end if;
  -- De som gir mest for trafikken først: små filer før store, bilder teller som nedskalert, og dokumenter som alt er søkbare kommer etter
  update arkiv.dokument d set mac = 'henter', mac_forsok = d.mac_forsok + 1, mac_tid = now(), mac_billett = gen_random_uuid()
   where d.drive_id = (select k.drive_id from arkiv.dokument k where k.mac = 'ko'
     order by k.mac_forsok + k.mac_avbrutt, k.rekkefolge nulls last, case when k.type = 'bilde' then least(k.storrelse, 500000) else k.storrelse end + case when k.status = 'ok' then 5000000 else 0 end nulls first, k.drive_id limit 1)
   returning d.drive_id, d.mac_billett, d.mime, d.tittel into drive_id, billett, mime, tittel;
  igjen := igjen - 1;
end $$;

create or replace function arkiv.mac_feil(b uuid, hva text) returns void language plpgsql set search_path = '' as $$
declare d arkiv.dokument;
begin
  update arkiv.dokument x set mac = case when x.mac_forsok >= 2 or hva like 'låst%' then 'feil' else 'ko' end, mac_billett = null where x.mac_billett = b returning * into d;
  if d.mac = 'feil' then
    perform arkiv.mac_gi_opp(d.drive_id, hva);
  end if;
  insert into arkiv.kjoringslogg (handling, drive_id, status, feil) values ('mac', d.drive_id, 'feil', hva);
end $$;

create or replace function arkiv.finn_avslutt(sett int, out nye int, out melding text) language plpgsql set search_path = '' as $$
declare f int; kjente int; n_ny int; n_endret int; n_flyttet int; n_borte int; n_igjen int;
begin
  select count(*) into f from arkiv.funnet;
  select count(*) into kjente from arkiv.dokument;
  if f <> sett or f < 0.8 * kjente then raise exception 'fillista ser ufullstendig ut (% av %, % kjente) – ingenting er endret', f, sett, kjente; end if;

  delete from arkiv.dokument d where not exists (select 1 from arkiv.funnet x where x.drive_id = d.drive_id);
  get diagnostics n_borte = row_count;
  delete from arkiv.hoppet_over h where h.grunn not like 'nektet%' and not exists (select 1 from arkiv.funnet x where x.drive_id = h.drive_id);

  update arkiv.dokument d set status = case x.hvem when 'edge' then 'ko' when 'navn' then 'bare_navn' else d.status end,
      mac = case x.hvem when 'mac' then 'ko' end, mac_forsok = 0, mac_avbrutt = 0, mac_billett = null, forsok = 0, rekkefolge = null, lagt_i_ko = now(), endret = x.endret, storrelse = x.storrelse
    from arkiv.funnet x where x.drive_id = d.drive_id and d.endret is not null and (abs(extract(epoch from d.endret - x.endret)) > 1 or (d.status = 'bare_navn' and x.hvem <> 'navn'));   -- eller en filtype vi nå kan lese
  get diagnostics n_endret = row_count;

  -- Google eller nettet hadde en forbigående feil da fila ble lest (fra 25.12.2026): prøv igjen neste natt, høyst åtte ganger til sammen
  update arkiv.dokument d set status = 'ko', rekkefolge = null, lagt_i_ko = now() where d.status = 'feil' and d.mac is null and d.forsok < 8 and arkiv.forbigaaende(d.feil);
  get diagnostics n_igjen = row_count;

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
  nye := n_ny + n_endret + n_igjen;
  melding := format('nye %s, endret %s, flyttet eller omdøpt %s, slettet %s, prøves igjen %s', n_ny, n_endret, n_flyttet, n_borte, n_igjen);
  delete from arkiv.kjoringslogg where tid < now() - interval '60 days';
  delete from arkiv.trafikk where tid < now() - interval '60 days';
  if exists (select 1 from arkiv.dokument where status = 'ko') then perform arkiv.pumpe_start(6, (select verdi::int from arkiv.oppsett where nokkel = 'plass_mb')); end if;
end $$;

revoke all on function arkiv.forbigaaende(text), arkiv.mac_gi_opp(text, text) from public, anon, authenticated;
