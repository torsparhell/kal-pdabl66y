-- Tegntak 4000 på config chat-apper-push (Tor 25.12.2026). Kjørt med apply_migration «config_tak_push».
-- Gjeldende funksjon står i databasen (pg_get_functiondef); her er bare endringen.
do $m$
declare f text;
begin
  select pg_get_functiondef('public.config_tak'::regproc) into f;
  if position($a$when 'chat-sekretar' then 10000 else$a$ in f) = 0 then raise exception 'fant ikke stedet'; end if;
  execute replace(f, $a$when 'chat-sekretar' then 10000 else$a$, $b$when 'chat-sekretar' then 10000 when 'chat-apper-push' then 4000 else$b$);
end $m$;
