-- Møter: notater flettes i stedet for at siste lagring vinner (Tor 26.12.2026: «Møter skal synke. Ny tekst skal
-- begge legges til, sletting eller endring av tekst skal synke», funn 2026-12-26-kontroll-synk-2).
-- Nye funksjoner – ingen gamle er endret, så det finnes ingen kopi å ta. Angre: drop function på de fire under;
-- eldre appversjoner bruker dem ikke (de lagrer med vanlig oppdatering som før).
--
-- Flettingen er treveis og linje for linje: p_basis er teksten enheten bygde på, p_mine det den har nå, p_server det
-- som står i databasen. En linje fra basis blir stående bare når begge har den (sletting og endring gjelder alltid).
-- Nye linjer fra begge blir med; like linjer på samme sted blir med én gang. Svaret er det samme uansett hvem som
-- kommer først, og et nytt forsøk med samme tekst endrer ingenting.

-- For hver linje i o: plassen til samme linje i x (0 = finnes ikke lenger). Lengste felles rekkefølge.
create or replace function public.tekst_flett_par(o text[], x text[]) returns int[]
language plpgsql immutable set search_path = '' as $$
declare
  n int := coalesce(cardinality(o), 0); m int := coalesce(cardinality(x), 0);
  r int[]; p int := 0; s int := 0; n2 int; m2 int; b int; d int[]; i int; j int;
begin
  if n = 0 then return '{}'::int[]; end if;
  r := array_fill(0, array[n]);
  while p < n and p < m and o[p + 1] = x[p + 1] loop p := p + 1; r[p] := p; end loop;
  while s < n - p and s < m - p and o[n - s] = x[m - s] loop r[n - s] := m - s; s := s + 1; end loop;
  n2 := n - p - s; m2 := m - p - s;
  -- Svært lange omskrivinger: midten regnes som byttet ut (begge utgavene blir med, ingenting går tapt)
  if n2 = 0 or m2 = 0 or n2::bigint * m2 > 250000 then return r; end if;
  b := m2 + 1;
  d := array_fill(0, array[(n2 + 1) * b]);
  for i in reverse n2 - 1 .. 0 loop
    for j in reverse m2 - 1 .. 0 loop
      if o[p + i + 1] = x[p + j + 1] then d[i * b + j + 1] := d[(i + 1) * b + j + 2] + 1;
      else d[i * b + j + 1] := greatest(d[(i + 1) * b + j + 1], d[i * b + j + 2]); end if;
    end loop;
  end loop;
  i := 0; j := 0;
  while i < n2 and j < m2 loop
    if o[p + i + 1] = x[p + j + 1] then r[p + i + 1] := p + j + 1; i := i + 1; j := j + 1;
    elsif d[(i + 1) * b + j + 1] >= d[i * b + j + 2] then i := i + 1;
    else j := j + 1; end if;
  end loop;
  return r;
end $$;

-- Nye linjer fra to enheter på samme sted: felles linjer én gang, resten fra begge. Samme svar uansett rekkefølge.
create or replace function public.tekst_flett_begge(a text[], b text[]) returns text[]
language plpgsql immutable set search_path = '' as $$
declare
  x text[] := coalesce(a, '{}'); y text[] := coalesce(b, '{}'); t text[]; par int[];
  ut text[] := '{}'; i int; ix int := 1; iy int := 1; sx text[]; sy text[];
begin
  if cardinality(x) = 0 then return y; end if;
  if cardinality(y) = 0 or x = y then return x; end if;
  if (array_to_string(x, E'\n') collate "C") > (array_to_string(y, E'\n') collate "C") then t := x; x := y; y := t; end if;
  par := public.tekst_flett_par(x, y);
  for i in 1 .. cardinality(x) + 1 loop
    if i <= cardinality(x) and par[i] = 0 then continue; end if;
    sx := x[ix : i - 1];
    sy := case when i <= cardinality(x) then y[iy : par[i] - 1] else y[iy : cardinality(y)] end;
    if (array_to_string(sx, E'\n') collate "C") <= (array_to_string(sy, E'\n') collate "C") then ut := ut || sx || sy;
    else ut := ut || sy || sx; end if;
    if i <= cardinality(x) then ut := ut || x[i : i]; ix := i + 1; iy := par[i] + 1; end if;
  end loop;
  return ut;
end $$;

create or replace function public.tekst_flett3(p_basis text, p_mine text, p_server text) returns text
language plpgsql immutable set search_path = '' as $$
declare
  o text[]; a text[]; b text[]; ma int[]; mb int[]; ga boolean[]; gb boolean[];
  ut text[] := '{}'; i int; j int; ia int := 1; ib int := 1; sa text[]; sb text[]; ea int; eb int;
begin
  p_basis := coalesce(p_basis, ''); p_mine := coalesce(p_mine, ''); p_server := coalesce(p_server, '');
  if p_mine = p_server or p_server = p_basis then return p_mine; end if;
  if p_mine = p_basis then return p_server; end if;
  o := string_to_array(p_basis, E'\n'); a := string_to_array(p_mine, E'\n'); b := string_to_array(p_server, E'\n');
  ma := public.tekst_flett_par(o, a); mb := public.tekst_flett_par(o, b);
  -- linjer i a og b som er gamle (finnes i basis)
  ga := array_fill(false, array[greatest(cardinality(a), 1)]); gb := array_fill(false, array[greatest(cardinality(b), 1)]);
  for i in 1 .. cardinality(o) loop
    if ma[i] > 0 then ga[ma[i]] := true; end if;
    if mb[i] > 0 then gb[mb[i]] := true; end if;
  end loop;
  for i in 1 .. cardinality(o) + 1 loop
    if i <= cardinality(o) then
      if ma[i] = 0 or mb[i] = 0 then continue; end if;   -- slettet eller endret på minst én enhet: borte
      ea := ma[i] - 1; eb := mb[i] - 1;
    else ea := cardinality(a); eb := cardinality(b); end if;
    sa := '{}'; sb := '{}';
    for j in ia .. ea loop if not ga[j] then sa := sa || a[j : j]; end if; end loop;
    for j in ib .. eb loop if not gb[j] then sb := sb || b[j : j]; end if; end loop;
    ut := ut || public.tekst_flett_begge(sa, sb);
    if i <= cardinality(o) then ut := ut || o[i : i]; ia := ma[i] + 1; ib := mb[i] + 1; end if;
  end loop;
  return array_to_string(ut, E'\n');
end $$;

-- Lagrer et fritekstfelt i Møter flettet med det som står der. Raden låses mens det flettes, så to samtidige lagringer
-- ikke mister noe. Gir teksten som nå står i databasen (null når raden ikke finnes). Radvernet (RLS) gjelder som ellers.
create or replace function public.mote_flett_tekst(p_tabell text, p_id text, p_felt text, p_basis text, p_ny text)
returns text language plpgsql security invoker set search_path = '' as $$
declare v_nokkel text; v_na text; v_ny text; v_fant boolean;
begin
  if not ((p_tabell in ('mote_saker', 'mote_moter') and p_felt = 'mine_notater')
       or (p_tabell = 'politikk_kilder' and p_felt in ('mine_ord', 'mine_notater'))
       or (p_tabell = 'politikk_standpunkter' and p_felt = 'min_linje')) then
    raise exception 'mote_flett_tekst: % . % kan ikke flettes', p_tabell, p_felt using errcode = '22023';
  end if;
  v_nokkel := case when p_tabell = 'politikk_standpunkter' then 'tema' else 'id::text' end;
  execute format('select true, %I from public.%I where %s = $1 for update', p_felt, p_tabell, v_nokkel)
    into v_fant, v_na using p_id;
  if v_fant is null then return null; end if;
  v_ny := public.tekst_flett3(p_basis, p_ny, v_na);
  if v_ny is distinct from coalesce(v_na, '') then
    execute format('update public.%I set %I = $2 where %s = $1', p_tabell, p_felt, v_nokkel) using p_id, v_ny;
  end if;
  return v_ny;
end $$;

revoke all on function public.mote_flett_tekst(text, text, text, text, text) from public, anon;
grant execute on function public.mote_flett_tekst(text, text, text, text, text) to authenticated;
grant execute on function public.tekst_flett3(text, text, text) to authenticated;
grant execute on function public.tekst_flett_par(text[], text[]) to authenticated;
grant execute on function public.tekst_flett_begge(text[], text[]) to authenticated;
