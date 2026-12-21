-- Hytteregning videre til hyttekomiteen (fe-brev-02, 22.12.2026): merket «sendt» settes idet e-posten legges i
-- utboksen og lagres i brev_fiken_sendt med nøkkelen 'hytte|<Message-ID>', så iPhone og Mac ser det samme.
-- Slettes e-posten fra utboksen uten å være sendt, tas merket bort igjen. Bare hytte-nøkler kan fjernes.
create or replace function public.brev_hytte_sendt_fjern(p_nokkel text)
returns void
language sql
security definer
set search_path to ''
as $$
  delete from public.brev_fiken_sendt
  where nokkel = p_nokkel and p_nokkel like 'hytte|%' and public.is_owner()
$$;
revoke all on function public.brev_hytte_sendt_fjern(text) from public, anon;
-- Appen kaller den med Tors innlogging (som brev_fiken_sendt_merk); eier-sjekken står i funksjonen
grant execute on function public.brev_hytte_sendt_fjern(text) to authenticated;
