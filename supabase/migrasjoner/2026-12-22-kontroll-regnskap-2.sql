-- Kontroll av hele Regnskap, runde to (22.12.2026, feiljakt 2026-12-22-ko-regnskap-25).
-- regnskap_regning_ny laget en ny rad for hvert kall. Appen prøver databasekall på nytt når nettet brytes, så samme regning kunne
-- få to rader og to gjøremål «Godkjenn betalingen til …». Nå gir et nytt kall for samme kjøp tilbake raden som finnes.
-- Gammel tekst: backup.config_arkiv «fn-regnskap_regning_ny-ko-2026-12-22».
insert into backup.config_arkiv (id, tekst, oppdatert, version)
select 'fn-regnskap_regning_ny-ko-2026-12-22', pg_get_functiondef(p.oid), '2026-12-22', 1 from pg_proc p
 where p.oid = 'public.regnskap_regning_ny(bigint,text,text,text,numeric,date,text)'::regprocedure
   and not exists (select 1 from backup.config_arkiv where id = 'fn-regnskap_regning_ny-ko-2026-12-22');

create or replace function public.regnskap_regning_ny(p_kjop_id bigint, p_message_id text, p_emne text, p_leverandor text, p_belop numeric, p_forfall date, p_filnavn text)
returns uuid language plpgsql as $function$
declare v_id uuid;
begin
  if p_kjop_id is not null then
    -- To samtidige kall for samme kjøp venter på hverandre
    perform pg_advisory_xact_lock(hashtext('regnskap_regning_ny:' || p_kjop_id));
    -- Raden kan også være laget fra «Regninger å betale» uten e-post og filnavn: fyll inn det som mangler
    update public.regnskap_regninger r set message_id = coalesce(nullif(r.message_id, ''), p_message_id), filnavn = coalesce(r.filnavn, p_filnavn)
     where r.id = (select x.id from public.regnskap_regninger x where x.kjop_id = p_kjop_id order by x.laget desc limit 1)
    returning r.id into v_id;
    if v_id is not null then return v_id; end if;
  end if;
  insert into public.regnskap_regninger(kjop_id, message_id, emne, leverandor, belop, forfall, filnavn)
  values (p_kjop_id, p_message_id, p_emne, p_leverandor, p_belop, p_forfall, p_filnavn) returning id into v_id;
  return v_id;
end $function$;
