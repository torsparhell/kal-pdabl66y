-- Sikkerhetsfunn 21.12.2026 (gjennomgang-kreditt, oppsett-1-1 / oppsett-2-1): policyen feil_inn lar anon skrive i app_feil,
-- og jobben «feilmeldinger» (Bash + push til main) leste alle radene. Nå merker databasen hver rad: fra_eier = true bare når
-- innsenderen er Tor (is_owner()). Jobben leser bare de radene. Feil logget før innlogging blir liggende, men går ikke til Claude.
alter table public.app_feil add column if not exists fra_eier boolean not null default false;
create or replace function public.app_feil_eier() returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.fra_eier := coalesce(public.is_owner(), false);
  return new;
end $$;
drop trigger if exists app_feil_eier on public.app_feil;
create trigger app_feil_eier before insert or update of fra_eier on public.app_feil for each row execute function public.app_feil_eier();

-- Løft (iPhone) logger som «loft-tor», men sto ikke i lista – radene ble avvist og slettet i appen (21.12.2026)
alter policy feil_inn on public.app_feil with check ((app = any (array['gjoreliste','referat','jobb','almanakk','brev','budsjett','hjem','vaner','mote','regnskap','moonbum','tors-verktoy','loft-tor'])) and (plattform = any (array['ios','mac','android','windows','chrome'])) and (octet_length(melding) < 4000) and (octet_length(coalesce((detaljer)::text, '')) < 20000));
