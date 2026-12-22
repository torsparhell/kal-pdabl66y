-- fe-regnskap-12: «Betal i Fiken» og «Kjøp» sammenligner kontonummeret på fakturaen med det leverandøren har i Fiken. Appen får
-- nummeret i kontaktlista (bare sifre). Endrer bare den ene linja i den gjeldende funksjonen; rettighetene beholdes.
do $$
declare d text := pg_get_functiondef('public.regnskap_data()'::regprocedure);
        gammel text := '''kunde'', kunde, ''leverandor'', leverandor) order by navn) from fiken.kontakter where not inaktiv)';
        ny text := '''kunde'', kunde, ''leverandor'', leverandor, ''kontonr'', case when leverandor then nullif(regexp_replace(coalesce(data->>''bankAccountNumber'', ''''), ''\D'', '''', ''g''), '''') end) order by navn) from fiken.kontakter where not inaktiv)';
begin
  if position('''kontonr'', case when leverandor' in d) > 0 then return; end if;
  if (length(d) - length(replace(d, gammel, ''))) / length(gammel) <> 1 then raise exception 'fant ikke kontaktlinja i regnskap_data'; end if;
  execute replace(d, gammel, ny);
end $$;
