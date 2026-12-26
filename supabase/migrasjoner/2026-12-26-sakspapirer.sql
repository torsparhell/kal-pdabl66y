-- Tor 26.12.2026: PC-en «visning» henter sakspapirene fra Møter til en egen mappe. Én vei, bare lesing.
-- Hører sammen med Edge-funksjonen sakspapirer. Bare den (service_role) kan kalle papirer_registrer, papirer_liste og papirer_fil.
-- PC-en lager nøkkelen selv; her ligger bare avtrykket.
--   Koble til en PC:   select public.papirer_apne();      gir en engangskode som virker i én time
--   Trekk tilbake:     select public.papirer_steng();     nøkkelen virker ikke lenger
create table public.papirer_tilgang (
  id integer primary key default 1 check (id = 1),
  kode_sha text, kode_til timestamptz, nokkel_sha text, registrert timestamptz, sist timestamptz
);
alter table public.papirer_tilgang enable row level security;
create policy owner_all on public.papirer_tilgang for all to authenticated using (public.is_owner()) with check (public.is_owner());
revoke all on public.papirer_tilgang from public, anon, authenticated;
insert into public.papirer_tilgang (id) values (1);

create function public.papirer_apne() returns text language plpgsql set search_path to '' as $$
declare k text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  update public.papirer_tilgang set kode_sha = encode(sha256(convert_to(k, 'UTF8')), 'hex'), kode_til = now() + interval '1 hour' where id = 1;
  return k;
end $$;

create function public.papirer_steng() returns void language sql set search_path to '' as $$
  update public.papirer_tilgang set kode_sha = null, kode_til = null, nokkel_sha = null, registrert = null where id = 1;
$$;

create function public.papirer_registrer(p_kode text, p_nokkel text) returns boolean language plpgsql security definer set search_path to '' as $$
declare r public.papirer_tilgang;
begin
  select * into r from public.papirer_tilgang where id = 1 for update;
  if p_kode is null or p_nokkel is null or length(p_nokkel) not between 40 and 100 or r.kode_sha is null or r.kode_til < now()
     or r.kode_sha <> encode(sha256(convert_to(p_kode, 'UTF8')), 'hex') then return false; end if;
  update public.papirer_tilgang set nokkel_sha = encode(sha256(convert_to(p_nokkel, 'UTF8')), 'hex'), kode_sha = null, kode_til = null, registrert = now() where id = 1;
  return true;
end $$;

-- null = feil nøkkel. Bare det PC-en trenger for å lagre fila: aldri notater, standpunkt eller avsender.
create function public.papirer_liste(p_nokkel text) returns jsonb language plpgsql security definer set search_path to '' as $$
begin
  if p_nokkel is null or not exists (select 1 from public.papirer_tilgang where id = 1 and nokkel_sha = encode(sha256(convert_to(p_nokkel, 'UTF8')), 'hex')) then return null; end if;
  update public.papirer_tilgang set sist = now() where id = 1 and sist is distinct from now();
  return coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'organ', nullif(btrim(m.organ), ''), 'dato', to_char(m.start at time zone 'Europe/Oslo', 'YYYY-MM-DD'), 'filnavn', d.filnavn,
      'merke', case when d.sti is null then 't-' || md5(d.tekst_md) else 'f-' || btrim(o.metadata->>'eTag', '"') end,
      'bytes', case when d.sti is null then octet_length(d.tekst_md) else (o.metadata->>'size')::bigint end, 'tekst', d.sti is null) order by m.start, d.id)
    from public.mote_dokumenter d left join public.mote_moter m on m.id = d.mote_id
    left join storage.objects o on o.bucket_id = 'mote' and o.name = d.sti
    where o.id is not null or d.sti is null and length(btrim(d.tekst_md)) > 0), '[]'::jsonb);
end $$;

create function public.papirer_fil(p_nokkel text, p_id uuid) returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  if p_nokkel is null or not exists (select 1 from public.papirer_tilgang where id = 1 and nokkel_sha = encode(sha256(convert_to(p_nokkel, 'UTF8')), 'hex')) then return null; end if;
  return coalesce((select jsonb_build_object('sti', d.sti, 'tekst', case when d.sti is null then d.tekst_md end) from public.mote_dokumenter d
    where d.id = p_id and (d.sti is not null or length(btrim(d.tekst_md)) > 0)), '{}'::jsonb);
end $$;

revoke all on function public.papirer_apne(), public.papirer_steng(), public.papirer_registrer(text, text), public.papirer_liste(text), public.papirer_fil(text, uuid) from public, anon, authenticated;
grant execute on function public.papirer_registrer(text, text), public.papirer_liste(text), public.papirer_fil(text, uuid) to service_role;
