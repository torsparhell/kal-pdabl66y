-- 13.12.2026: gjoreliste_fakturert_kryss() gjettet hvilke gjøremål som var fakturert (kursnavn, og en stund beløp ≥500 kr).
-- Tor: «ikke gjett». Feiljakt-migrasjonen samme dag la gjettingen tilbake i funksjonen (ikke kalt av noe).
-- Nå en tom funksjon; avkryssing bare via tasks_kobling → gjoreliste_koblet_kryss().
create or replace function public.gjoreliste_fakturert_kryss() returns integer language plpgsql security definer set search_path = public as $$
begin
  return 0;
end $$;
revoke execute on function public.gjoreliste_fakturert_kryss() from public, anon, authenticated;
