-- Bildene i appen e3 (e3-android/), 31.12.2026. Privat bøtte: hver konto ser og endrer bare sin egen mappe (<user_id>/<bilde-id>).
-- Hvorfor ikke i trening_data: hver lagring der sender og logger hele raden på nytt, og bilder ville gjort den mange ganger større.
-- Innholdet er JPEG som base64-tekst (appens felles nettkall sender og leser tekst), høyst 700 kB.
-- Angre: tøm bøtta gjennom Storage, så: drop policy e3_bilder_egne on storage.objects; delete from storage.buckets where id = 'e3-bilder';
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('e3-bilder', 'e3-bilder', false, 716800, array['text/plain'])
on conflict (id) do nothing;

create policy e3_bilder_egne on storage.objects for all to authenticated
  using (bucket_id = 'e3-bilder' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'e3-bilder' and (storage.foldername(name))[1] = (select auth.uid())::text);
