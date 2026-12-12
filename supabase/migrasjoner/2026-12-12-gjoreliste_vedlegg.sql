-- Gjøreliste: vedlegg på oppgaver (bilde eller PDF), Tor 12.12.2026 (designvalg punkt 7)
-- tasks.vedlegg: liste med {n: navn som vises, sti: sti i bøtta, type: "pdf" | "bilde"}
alter table public.tasks add column if not exists vedlegg jsonb;

-- Privat bøtte, bare eieren kan lese, skrive og slette (som bøtta «mote»)
insert into storage.buckets (id, name, public, file_size_limit)
values ('gjoreliste', 'gjoreliste', false, 26214400)
on conflict (id) do nothing;

create policy gjoreliste_eier_les on storage.objects for select to authenticated
  using (bucket_id = 'gjoreliste' and public.is_owner());
create policy gjoreliste_eier_skriv on storage.objects for insert to authenticated
  with check (bucket_id = 'gjoreliste' and public.is_owner());
create policy gjoreliste_eier_endre on storage.objects for update to authenticated
  using (bucket_id = 'gjoreliste' and public.is_owner());
create policy gjoreliste_eier_slett on storage.objects for delete to authenticated
  using (bucket_id = 'gjoreliste' and public.is_owner());
