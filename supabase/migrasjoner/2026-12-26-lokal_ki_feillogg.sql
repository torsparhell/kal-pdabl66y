-- Lokal KI (reserven ny1, Tor 26.12.2026) får levere krasjrapporter og feil, som de andre appene. Appnavnet er «ny1», fra bundle-ID-en.
do $d$
declare p record; u text;
begin
  for p in select policyname, tablename, with_check w from pg_policies where schemaname = 'public' and (tablename, policyname) in (('krasjrapporter','krasj_inn'),('app_feil','feil_inn')) loop
    u := replace(p.w, $q$'handle'::text$q$, $q$'handle'::text, 'ny1'::text$q$);
    if u = p.w then raise exception '%: fant ikke applista', p.policyname; end if;
    execute format('alter policy %I on public.%I with check (%s)', p.policyname, p.tablename, u);
  end loop;
end $d$;
