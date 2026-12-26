-- Budsjett «Framover»: hvorfor et beløp er som det er, og forslaget som gjelder når Tor tar bort sitt eget (Tor 26.12.2026).
-- Alt kjørt i databasen 26.12.2026.
alter table budsjett.prognose add column if not exists grunn text;
alter table budsjett.prognose add column if not exists forslag_belop numeric;
alter table budsjett.prognose add column if not exists forslag_grunn text;

create or replace function budsjett.prognose_grunn_vakt() returns trigger language plpgsql
set search_path to 'budsjett', 'pg_temp' as $function$
begin
  -- Endres beløpet uten ny begrunnelse, gjelder ikke den gamle lenger (Tor 26.12.2026)
  if new.belop is distinct from old.belop and new.grunn is not distinct from old.grunn then new.grunn := null; end if;
  return new;
end $function$;
drop trigger if exists prognose_grunn_vakt on budsjett.prognose;
create trigger prognose_grunn_vakt before update on budsjett.prognose for each row execute function budsjett.prognose_grunn_vakt();
