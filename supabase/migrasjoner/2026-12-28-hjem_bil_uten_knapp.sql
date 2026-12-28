-- Bilen uten godkjenning med lysknapp (Tor 28.12.2026 kl. 13.43: «nei det er bare plagsomt»). Skjermene melder seg inn selv.
-- IKKE KJØRT. Kjøres etter kodegjennomgangen, sammen med at Edge «hjem» legges ut.
drop table if exists public.hjem_bil_venter;
update public.hjem_server set data = data - 'knapper', endret = now() where id = 'hus';
comment on table public.hjem_bil_skjermer is 'Skjermer som kan styre bilen, med den offentlige nøkkelen fra Secure Enclave. De melder seg inn selv mens bil.innmelding i hjem_server er åpen.';

-- Telling og innsetting i ett steg, så to skjermer samtidig aldri blir flere enn avtalt. true: skjermen er inne.
create or replace function public.hjem_bil_meld_inn(p_id text, p_navn text, p_nokkel text, p_maks integer) returns boolean
language plpgsql security invoker set search_path to '' as $$
begin
  perform pg_advisory_xact_lock(hashtext('hjem_bil_meld_inn'));
  if exists (select 1 from public.hjem_bil_skjermer where id = p_id) then return true; end if;
  if p_maks is null or (select count(*) from public.hjem_bil_skjermer) >= p_maks then return false; end if;
  insert into public.hjem_bil_skjermer (id, navn, nokkel) values (p_id, p_navn, p_nokkel);
  return true;
end $$;
revoke all on function public.hjem_bil_meld_inn(text, text, text, integer) from public, anon, authenticated;
grant execute on function public.hjem_bil_meld_inn(text, text, text, integer) to service_role;

-- Når 0.8.0 er ute, og mens Tor er ved skjermen:
-- 1. Åpne i 15 minutter («maks» er alle som skal være inne til sammen: iPaden i gangen og Tors iPhone).
--   update public.hjem_server set data = jsonb_set(data, '{bil,innmelding}', jsonb_build_object('til', now() + interval '15 minutes', 'maks', 2)) where id = 'hus';
-- 2. Tor trykker på en knapp på Bilen-flisa på hver skjerm. Skjermen melder seg inn med en gang.
-- 3. Les lista, og se at det bare er de skjermene som skal være der:
--   select id, navn, laget, sist from public.hjem_bil_skjermer order by laget;
-- 4. Lukk:
--   update public.hjem_server set data = data #- '{bil,innmelding}' where id = 'hus';
-- Ta bort en skjerm:        delete from public.hjem_bil_skjermer where id = '…';
-- En ny skjerm senere: samme fire steg, med «maks» én høyere.
