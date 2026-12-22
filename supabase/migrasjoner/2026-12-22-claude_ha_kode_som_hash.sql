-- 2026-12-22-ko-supabase-1: engangskoden til Home Assistant lå i klartekst i hjem_innstillinger og i endringsloggen, og begge kan
-- leses av kjøringene (rollen kjoring). Nå lagres bare sha256 av koden, og koden er laget med en sikker tilfeldighetskilde.
-- Kjøringene beholder lesingen: instruks-felles bruker raden «sted». Hører sammen med Edge-funksjonen hjem fra samme commit.
do $m$
declare f regprocedure; d text; n int := 0;
begin
  foreach f in array array['public.claude_ha(text)', 'public.claude_ha_x(text,jsonb)', 'public.claude_ha_kode(jsonb)']::regprocedure[] loop
    d := pg_get_functiondef(f);
    if strpos(d, 'md5(random()::text || clock_timestamp()::text)') = 0 or strpos(d, 'jsonb_build_object(''kode'',k,') = 0 then
      raise exception '% er ikke som ventet', f;
    end if;
    d := replace(d, 'md5(random()::text || clock_timestamp()::text)', 'encode(extensions.gen_random_bytes(24), ''hex'')');
    d := replace(d, 'jsonb_build_object(''kode'',k,', 'jsonb_build_object(''kode_sha256'',encode(sha256(convert_to(k,''UTF8'')),''hex''),');
    execute d; n := n + 1;
  end loop;
end $m$;
delete from public.hjem_innstillinger where id = 'claude-sjekk' and data ? 'kode';
