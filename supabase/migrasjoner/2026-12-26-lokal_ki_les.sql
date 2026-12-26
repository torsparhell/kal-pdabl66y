-- Lokal KI på PC-en «visning»: BARE LESING av utvalgte rader i config og ctx (Tor 26.12.2026). Kjørt 26.12.2026.
-- Kobling: lokal_ki_apne() gir en engangskode i 1 time. PC-en lager sin egen nøkkel og bytter koden mot den.
-- Her ligger bare hash av kode og nøkkel. Radene som kan leses, står i lokal_ki_rader. Alt annet finnes ikke for den.
create table public.lokal_ki_tilgang (
  id int primary key default 1 check (id = 1),
  kode_sha text, kode_til timestamptz, nokkel_sha text, registrert timestamptz
);
create table public.lokal_ki_rader (
  kilde text not null check (kilde in ('config', 'ctx')), id text not null, primary key (kilde, id)
);
alter table public.lokal_ki_tilgang enable row level security;
alter table public.lokal_ki_rader enable row level security;
create policy owner_all on public.lokal_ki_tilgang for all to authenticated using (is_owner()) with check (is_owner());
create policy owner_all on public.lokal_ki_rader for all to authenticated using (is_owner()) with check (is_owner());
revoke all on public.lokal_ki_tilgang, public.lokal_ki_rader from anon;
insert into public.lokal_ki_tilgang (id) values (1);
insert into public.lokal_ki_rader (kilde, id)
select 'config', x from unnest(array['chat','chat-apper','chat-apper-android','chat-apper-brevwindows','chat-apper-claudeknapp','chat-apper-feilregister','chat-apper-gjennomgang','chat-apper-gjoreliste','chat-apper-moter-artefakt','chat-apper-push','chat-reservasjon','lokal-ki-regler']) x
union all
select 'ctx', x from unnest(array['p-almanakk','p-brev','p-brev-windows','brev-windows-paritet','p-byggevakt','p-design','p-felles','p-gjoreliste-app','p-gjoreliste-har','p-handleliste','p-lokal-ki','p-loft-tor','p-mote-app','dok-mote-app','p-regnskap-teknikk','p-ro','p-skall','p-spill','p-tors-verktoy','p-voidlink','p-windows-apper','dok-apper-bygg','designgj-almanakk','designgj-brev','designgj-budsjett','designgj-gjoreliste','designgj-hjem','designgj-jobb','designgj-loft','designgj-moter','designgj-regnskap','designgj-ro']) x;

-- Ekstra nett: noen kan skrive noe følsomt i en tillatt rad senere.
create function public.lokal_ki_vask(t text) returns text language sql immutable set search_path to '' as $f$
  select regexp_replace(regexp_replace(regexp_replace(regexp_replace(regexp_replace(t,
    '(eyJ[A-Za-z0-9_.-]{20,}|sb_(secret|publishable)_[A-Za-z0-9_-]+|\msk-[A-Za-z0-9_-]{16,}|\mgh[pousr]_[A-Za-z0-9]{16,}|github_pat_[A-Za-z0-9_]+|AIza[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{12,}|xox[a-z]-[A-Za-z0-9-]+|\m[0-9a-f]{32,}\M)', '[nøkkel skjult]', 'g'),
    '-----BEGIN [A-Z ]+-----.*?-----END [A-Z ]+-----', '[nøkkel skjult]', 'g'),
    '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}', '[e-post skjult]', 'g'),
    '\m[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\M', '[id skjult]', 'gi'),
    '\m(\d{4}[ .]?\d{2}[ .]?\d{5}|\d{6} ?\d{5})\M', '[nummer skjult]', 'g')
$f$;
revoke all on function public.lokal_ki_vask(text) from public, anon, authenticated;

create function public.lokal_ki_apne() returns text language plpgsql set search_path to '' as $f$
declare k text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  update public.lokal_ki_tilgang set kode_sha = encode(sha256(convert_to(k, 'UTF8')), 'hex'), kode_til = now() + interval '1 hour' where id = 1;
  return k;
end $f$;
revoke all on function public.lokal_ki_apne() from public, anon, authenticated;

create function public.lokal_ki_registrer(p_kode text, p_nokkel text) returns boolean language plpgsql security definer set search_path to '' as $f$
declare r public.lokal_ki_tilgang;
begin
  select * into r from public.lokal_ki_tilgang where id = 1 for update;
  if p_kode is null or p_nokkel is null or length(p_nokkel) not between 40 and 100 or r.kode_sha is null or r.kode_til < now()
     or r.kode_sha <> encode(sha256(convert_to(p_kode, 'UTF8')), 'hex') then
    raise exception 'ikke tilgang' using errcode = '28000';
  end if;
  update public.lokal_ki_tilgang set nokkel_sha = encode(sha256(convert_to(p_nokkel, 'UTF8')), 'hex'), kode_sha = null, kode_til = null, registrert = now() where id = 1;
  return true;
end $f$;

-- STABLE: Postgres nekter funksjonen å skrive noe som helst.
create function public.lokal_ki_les(p_nokkel text, p_hva text, p_verdi text default null) returns jsonb language plpgsql stable security definer set search_path to '' as $f$
declare ut jsonb;
begin
  if p_nokkel is null or not exists (select 1 from public.lokal_ki_tilgang where id = 1 and nokkel_sha = encode(sha256(convert_to(p_nokkel, 'UTF8')), 'hex')) then
    raise exception 'ikke tilgang' using errcode = '28000';
  end if;
  -- 'alt': hele utvalget på én gang. PC-en søker selv, så ingenting modellen skriver blir sendt ut av PC-en.
  -- 'en': én rad, 'config/chat' eller 'ctx/p-brev'.
  select jsonb_agg(jsonb_build_object('kilde', x.kilde, 'id', x.id, 'om', public.lokal_ki_vask(x.om), 'tekst', public.lokal_ki_vask(x.tekst), 'oppdatert', x.oppdatert) order by x.kilde, x.id) into ut
    from (select r.kilde, r.id, c.tekst, null::text om, c.oppdatert from public.lokal_ki_rader r join public.config c on c.id = r.id where r.kilde = 'config'
          union all select r.kilde, r.id, c.tekst, c.beskrivelse, c.oppdatert from public.lokal_ki_rader r join public.ctx c on c.id = r.id where r.kilde = 'ctx') x
   where p_hva = 'alt' or (p_hva = 'en' and x.kilde || '/' || x.id = p_verdi);
  return coalesce(ut, '[]'::jsonb);
end $f$;
revoke all on function public.lokal_ki_registrer(text, text), public.lokal_ki_les(text, text, text) from public, authenticated;
grant execute on function public.lokal_ki_registrer(text, text), public.lokal_ki_les(text, text, text) to anon;
-- Ta bort tilgangen: update public.lokal_ki_tilgang set nokkel_sha = null, kode_sha = null where id = 1;
