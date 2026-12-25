-- VIP-avsendere og dempede samtaler i Brev, felles for iPhone, Mac og serveren som sender varslene (gk-brev-3-12).
-- Før lå de bare på enheten, så brev-push varslet dempede samtaler og ikke VIP fra kontoer med varsler av.
create table public.brev_vip_demp (
  slag text not null check (slag in ('vip', 'demp')),
  verdi text not null,
  lagt_inn timestamptz not null default clock_timestamp(),
  primary key (slag, verdi)
);
alter table public.brev_vip_demp enable row level security;
create policy owner_all on public.brev_vip_demp for all using (public.is_owner()) with check (public.is_owner());

-- Appene: send endringene som er gjort siden sist, og få hele lista tilbake.
create function public.brev_vip_demp_synk(p_endringer jsonb)
 returns jsonb language plpgsql security definer set search_path to 'public', 'pg_temp'
as $function$
declare e jsonb;
begin
  if not public.is_owner() then raise exception 'ikke tilgang'; end if;
  for e in select x from jsonb_array_elements(coalesce(p_endringer, '[]'::jsonb)) with ordinality t(x, nr) order by nr loop
    if (e->>'pa')::boolean then
      insert into brev_vip_demp (slag, verdi)
        select distinct on (v) e->>'slag', v from jsonb_array_elements_text(e->'verdier') v where v <> ''
        on conflict do nothing;
    else
      delete from brev_vip_demp where slag = e->>'slag' and verdi in (select jsonb_array_elements_text(e->'verdier'));
    end if;
  end loop;
  -- Som på enheten: de 5000 nyeste Message-ID-ene
  delete from brev_vip_demp where slag = 'demp' and verdi in (
    select verdi from brev_vip_demp where slag = 'demp' order by lagt_inn desc, verdi offset 5000);
  return jsonb_build_object(
    'vip', (select coalesce(jsonb_agg(verdi order by lagt_inn, verdi), '[]'::jsonb) from brev_vip_demp where slag = 'vip'),
    'demp', (select coalesce(jsonb_agg(verdi order by lagt_inn, verdi), '[]'::jsonb) from brev_vip_demp where slag = 'demp'));
end $function$;
grant execute on function public.brev_vip_demp_synk(jsonb) to authenticated;

-- brev-push (bare service_role): hvilke av disse Message-ID-ene hører til en dempet samtale?
create function public.brev_dempet_treff(p_nokkel text, p_ider text[])
 returns text[] language plpgsql security definer set search_path to 'public', 'vault', 'pg_temp'
as $function$
begin
  if p_nokkel is null or p_nokkel <> (select decrypted_secret from vault.decrypted_secrets where name = 'brev_push_cron') then
    raise exception 'feil nøkkel';
  end if;
  return (select coalesce(array_agg(verdi), '{}') from brev_vip_demp where slag = 'demp' and verdi = any(p_ider));
end $function$;

-- brev_push_hent: eneste endring er «vip» i svaret.
create or replace function public.brev_push_hent(p_nokkel text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public', 'vault', 'pg_temp'
as $function$
begin
  if p_nokkel is null or p_nokkel <> (select decrypted_secret from vault.decrypted_secrets where name = 'brev_push_cron') then
    raise exception 'feil nøkkel';
  end if;
  update brev_push_oppsett set egenkopi = (
    select coalesce(jsonb_agg(e), '[]'::jsonb) from jsonb_array_elements(egenkopi) e
    where (e->>'dato')::timestamptz > now() - interval '3 days') where id = 1;
  return jsonb_build_object(
    'kontoer', (select coalesce(jsonb_agg(jsonb_build_object(
        'konto_id', k.konto_id, 'etikett', k.etikett, 'epost', k.epost, 'type', k.type,
        'imap_host', k.imap_host, 'imap_port', k.imap_port, 'brukernavn', k.brukernavn,
        'smtp_host', k.smtp_host, 'smtp_port', k.smtp_port,
        'varsle', k.varsle, 'lyd', k.lyd, 'forhandsvisning', k.forhandsvisning,
        'siste_uid', k.siste_uid, 'uidvalidity', k.uidvalidity, 'feil', k.feil,
        'hemmelighet', s.decrypted_secret)), '[]'::jsonb)
      from brev_push_kontoer k left join vault.decrypted_secrets s on s.id = k.hemmelighet_id),
    'enheter', (select coalesce(jsonb_agg(token), '[]'::jsonb) from brev_push_enheter),
    'regler', (select regler from brev_push_oppsett where id = 1),
    'vip', (select coalesce(jsonb_agg(verdi), '[]'::jsonb) from brev_vip_demp where slag = 'vip'),
    'egenkopi', (select egenkopi from brev_push_oppsett where id = 1));
end $function$;
