-- sik-supabase-1 (sikkerhetsgjennomgangen 22.12.2026): brev-push tok SMTP-tjeneren fra raden i brev_planlagt, så en
-- som kunne skrive i køen, kunne få kontoens passord sendt til en fremmed tjener. Nå får brev-push tjener og port
-- fra den lagrede kontoen (brev_push_kontoer) sammen med resten av kontoen, og bruker aldri radens.
-- Eneste endring: «smtp_host» og «smtp_port» er med i svaret. Gammel tekst: backup.config_arkiv «brev_push_hent-for-20261222».
-- Migreringen heter brev_push_hent_smtp.
CREATE OR REPLACE FUNCTION public.brev_push_hent(p_nokkel text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
begin
  if p_nokkel is null or p_nokkel <> (select decrypted_secret from vault.decrypted_secrets where name = 'brev_push_cron') then
    raise exception 'feil nøkkel';
  end if;
  update brev_push_oppsett set egenkopi = (
    select coalesce(jsonb_agg(e), '[]'::jsonb) from jsonb_array_elements(egenkopi) e
    where (e->>'dato')::timestamptz > now() - interval '3 days') where id = 1;
  return jsonb_build_object(
    'kontoer', (select coalesce(jsonb_agg(jsonb_build_object(
        'konto_id', k.konto_id, 'etikett', k.etikett, 'epost', k.epost, 'type', k.type,
        'imap_host', k.imap_host, 'imap_port', k.imap_port, 'brukernavn', k.brukernavn,
        'smtp_host', k.smtp_host, 'smtp_port', k.smtp_port,
        'varsle', k.varsle, 'lyd', k.lyd, 'forhandsvisning', k.forhandsvisning,
        'siste_uid', k.siste_uid, 'uidvalidity', k.uidvalidity, 'feil', k.feil,
        'hemmelighet', s.decrypted_secret)), '[]'::jsonb)
      from brev_push_kontoer k left join vault.decrypted_secrets s on s.id = k.hemmelighet_id),
    'enheter', (select coalesce(jsonb_agg(token), '[]'::jsonb) from brev_push_enheter),
    'regler', (select regler from brev_push_oppsett where id = 1),
    'egenkopi', (select egenkopi from brev_push_oppsett where id = 1));
end $function$;
