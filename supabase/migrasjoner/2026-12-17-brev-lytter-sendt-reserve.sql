-- Brev-lytteren 0.3.0 (Tor 17.12.2026): følger også Sendt-mappene, og en reserve på PC-en Visning tar over
-- når Home Assistant-lytteren er stille i over 12 minutter.
alter table public.brev_push_laas add column if not exists lytter_ha_puls timestamptz;
alter table public.brev_push_laas add column if not exists lytter_reserve_puls timestamptz;

drop function if exists public.brev_lytter_puls(text, integer, integer, text);
create or replace function public.brev_lytter_puls(p_nokkel text, p_tilkoblet integer, p_totalt integer, p_feil text default null, p_kilde text default 'ha')
returns void language plpgsql security definer set search_path to 'public', 'vault' as $$
begin
  perform brev_lytter_sjekk(p_nokkel);
  if p_kilde = 'reserve' then
    -- Reserven holder Brev-push i gang, men brev-vakt skal fortsatt si fra at Home Assistant-lytteren er stille
    update brev_push_laas set lytter_reserve_puls = now(), lytter_sist = now(), lytter_tilkoblet = p_tilkoblet, lytter_totalt = p_totalt,
      lytter_feil = left(concat_ws('; ', 'reserven på Visning er i bruk – Home Assistant-lytteren er stille', p_feil), 300) where id = 1;
  else
    update brev_push_laas set lytter_ha_puls = now(), lytter_sist = now(), lytter_tilkoblet = p_tilkoblet, lytter_totalt = p_totalt,
      lytter_feil = left(p_feil, 300) where id = 1;
  end if;
end $$;

create or replace function public.brev_lytter_status(p_nokkel text) returns jsonb
language plpgsql security definer set search_path to 'public', 'vault' as $$
begin
  perform brev_lytter_sjekk(p_nokkel);
  return (select jsonb_build_object('ha_sek', extract(epoch from now() - lytter_ha_puls)::int,
                                    'reserve_sek', extract(epoch from now() - lytter_reserve_puls)::int)
          from brev_push_laas where id = 1);
end $$;

-- Sendt e-post: vekk innsamleren (bare e-post) – live-løpet tar den når den er hentet
create or replace function public.brev_lytter_sendt(p_nokkel text) returns void
language plpgsql security definer set search_path to 'public', 'vault', 'extensions' as $$
begin
  perform brev_lytter_sjekk(p_nokkel);
  update innsamling.status set igjen = true where id = 1;
  perform innsamling.kjor(array['epost']);
end $$;

grant execute on function public.brev_lytter_puls(text, integer, integer, text, text) to anon, authenticated;
grant execute on function public.brev_lytter_status(text) to anon, authenticated;
grant execute on function public.brev_lytter_sendt(text) to anon, authenticated;
