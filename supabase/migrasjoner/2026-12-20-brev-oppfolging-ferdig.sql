-- Brev: en påminnelse som er gjort ferdig («Ferdig – trenger ikke svar»), kom tilbake når en annen enhet
-- lastet den opp igjen, fordi lagre-funksjonen alltid satte ferdig = null (feiljakt 20.12.2026).
-- Nå åpnes en ferdig rad bare igjen når fristen faktisk flyttes (utsett). Samme frist = gammel kopi fra en
-- annen enhet, og raden forblir ferdig. Appene husker i tillegg selv hva de har lastet opp.
create or replace function public.brev_oppfolging_lagre(p_token text, p_id uuid, p_message_id text, p_konto uuid,
  p_emne text, p_til text, p_til_adresse text, p_sendt timestamptz, p_frist timestamptz)
returns void language plpgsql security definer set search_path to '' as $$
begin
  perform public._brev_sjekk_token(p_token);
  insert into public.brev_oppfolging as o (id, message_id, konto, emne, til, til_adresse, sendt, frist)
  values (p_id, p_message_id, p_konto, coalesce(p_emne, ''), coalesce(p_til, ''), coalesce(p_til_adresse, ''), p_sendt, p_frist)
  on conflict (id) do update set
    frist = excluded.frist,
    ferdig = case when o.frist is distinct from excluded.frist then null else o.ferdig end,
    endret = now();
end; $$;
