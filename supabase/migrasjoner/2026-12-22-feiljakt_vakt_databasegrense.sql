-- db-storrelse (22.12.2026): vakta meldte det samme hver natt fra 60 dager før gratisgrensen. Nå fra 30 dager før, eller ved 400 av 500 MB.
-- «hoy» er som før: under 21 dager eller over 450 MB.
do $$
declare d text := pg_get_functiondef('public.feiljakt_vakt()'::regprocedure); a text := 'if dager < 60 or db > grense * 0.7 then';
begin
  if position(a in d) = 0 then raise exception 'fant ikke grensa i feiljakt_vakt'; end if;
  execute replace(d, a, 'if dager < 30 or db > grense * 0.8 then');
end $$;
