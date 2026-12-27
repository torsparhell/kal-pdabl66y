-- Bilder fra albumet Elisabeth velger i Hjem på Android, til veggskjermen på iPaden. Privat: bare eier-innloggingen.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('hjem-veggbilder', 'hjem-veggbilder', false, 5242880, array['image/jpeg'])
on conflict (id) do nothing;

create policy hjem_veggbilder_les on storage.objects for select to authenticated
  using (bucket_id = 'hjem-veggbilder' and public.is_owner());
create policy hjem_veggbilder_skriv on storage.objects for insert to authenticated
  with check (bucket_id = 'hjem-veggbilder' and public.is_owner());
create policy hjem_veggbilder_endre on storage.objects for update to authenticated
  using (bucket_id = 'hjem-veggbilder' and public.is_owner())
  with check (bucket_id = 'hjem-veggbilder' and public.is_owner());
create policy hjem_veggbilder_slett on storage.objects for delete to authenticated
  using (bucket_id = 'hjem-veggbilder' and public.is_owner());
