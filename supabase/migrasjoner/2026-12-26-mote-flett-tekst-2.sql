-- Møter, fletting av notater, del 2 (samme dag): tomme linjer er ikke lenger egne linjer i flettingen, men luft foran
-- linja under. Prøvene med tilfeldig tekst viste at tomme linjer ellers kunne gjøre at et nytt forsøk ga et annet svar,
-- og at en slettet linje en sjelden gang kom tilbake når en tom linje var flyttet. Erstatter tekst_flett_begge og
-- tekst_flett3 fra 2026-12-26-mote-flett-tekst.sql (laget samme dag, ikke tatt i bruk av noen app ennå).
drop function if exists public.tekst_flett_begge(text[], text[]);

-- Teksten som linjer med innhold, antall tomme linjer foran hver, og antall tomme til slutt
create or replace function public.tekst_flett_linjer(t text, out linjer text[], out luft int[], out hale int)
language plpgsql immutable set search_path = '' as $$
declare x text;
begin
  linjer := '{}'; luft := '{}'; hale := 0;
  foreach x in array string_to_array(coalesce(t, ''), E'\n') loop
    if x = '' then hale := hale + 1; else linjer := linjer || array[x]; luft := luft || hale; hale := 0; end if;
  end loop;
end $$;

-- Tre utgaver av et tall (luft): endret på én enhet gjelder, endret ulikt på begge gir det største
create or replace function public.tekst_flett_tall(o int, a int, b int) returns int
language sql immutable set search_path = '' as $$
  select case when a = o then b when b = o then a else greatest(a, b) end $$;

-- Nye linjer fra to enheter på samme sted: felles linjer én gang, resten fra begge. Samme svar uansett rekkefølge.
create or replace function public.tekst_flett_begge(a text[], la int[], b text[], lb int[], out linjer text[], out luft int[])
language plpgsql immutable set search_path = '' as $$
declare
  x text[] := a; y text[] := b; lx int[] := la; ly int[] := lb; par int[];
  i int; ix int := 1; iy int := 1; ex int; ey int; nx int; ny int; forst boolean;
begin
  linjer := '{}'; luft := '{}';
  if (array_to_string(x, E'\n') collate "C", lx::text collate "C") > (array_to_string(y, E'\n') collate "C", ly::text collate "C") then
    x := b; y := a; lx := lb; ly := la;
  end if;
  nx := cardinality(x); ny := cardinality(y);
  par := public.tekst_flett_par(x, y);
  for i in 1 .. nx + 1 loop
    if i <= nx then
      if par[i] = 0 then continue; end if;
      ex := i - 1; ey := par[i] - 1;
    else ex := nx; ey := ny; end if;
    forst := (array_to_string(x[ix : ex], E'\n') collate "C") <= (array_to_string(y[iy : ey], E'\n') collate "C");
    if forst then linjer := linjer || x[ix : ex] || y[iy : ey]; luft := luft || lx[ix : ex] || ly[iy : ey];
    else linjer := linjer || y[iy : ey] || x[ix : ex]; luft := luft || ly[iy : ey] || lx[ix : ex]; end if;
    if i <= nx then
      linjer := linjer || x[i : i]; luft := luft || greatest(lx[i], ly[par[i]]);
      ix := i + 1; iy := par[i] + 1;
    end if;
  end loop;
end $$;

create or replace function public.tekst_flett3(p_basis text, p_mine text, p_server text) returns text
language plpgsql immutable set search_path = '' as $$
declare
  o text[]; a text[]; b text[]; lo int[]; la int[]; lb int[]; ho int; ha int; hb int;
  ma int[]; mb int[]; ga boolean[]; gb boolean[];
  ut text[] := '{}'; ul int[] := '{}'; i int; j int; ia int := 1; ib int := 1; ea int; eb int;
  sa text[]; sb text[]; sla int[]; slb int[]; fl text[]; fu int[]; svar text[] := '{}';
begin
  p_basis := coalesce(p_basis, ''); p_mine := coalesce(p_mine, ''); p_server := coalesce(p_server, '');
  if p_mine = p_server or p_server = p_basis then return p_mine; end if;
  if p_mine = p_basis then return p_server; end if;
  select linjer, luft, hale into o, lo, ho from public.tekst_flett_linjer(p_basis);
  select linjer, luft, hale into a, la, ha from public.tekst_flett_linjer(p_mine);
  select linjer, luft, hale into b, lb, hb from public.tekst_flett_linjer(p_server);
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
    sa := '{}'; sb := '{}'; sla := '{}'; slb := '{}';
    for j in ia .. ea loop if not ga[j] then sa := sa || a[j : j]; sla := sla || la[j]; end if; end loop;
    for j in ib .. eb loop if not gb[j] then sb := sb || b[j : j]; slb := slb || lb[j]; end if; end loop;
    select linjer, luft into fl, fu from public.tekst_flett_begge(sa, sla, sb, slb);
    ut := ut || fl; ul := ul || fu;
    if i <= cardinality(o) then
      ut := ut || o[i : i]; ul := ul || public.tekst_flett_tall(lo[i], la[ma[i]], lb[mb[i]]);
      ia := ma[i] + 1; ib := mb[i] + 1;
    end if;
  end loop;
  for i in 1 .. cardinality(ut) loop
    if ul[i] > 0 then svar := svar || array_fill(''::text, array[ul[i]]); end if;
    svar := svar || ut[i : i];
  end loop;
  i := public.tekst_flett_tall(ho, ha, hb);
  if i > 0 then svar := svar || array_fill(''::text, array[i]); end if;
  return array_to_string(svar, E'\n');
end $$;

grant execute on function public.tekst_flett_linjer(text) to authenticated;
grant execute on function public.tekst_flett_tall(int, int, int) to authenticated;
grant execute on function public.tekst_flett_begge(text[], int[], text[], int[]) to authenticated;
