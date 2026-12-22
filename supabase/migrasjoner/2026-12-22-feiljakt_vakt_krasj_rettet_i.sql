-- Vakta åpnet et krasjfunn igjen på rapporter fra versjoner fra FØR rettingen (MetricKit kommer opptil et døgn etter).
-- feiljakt_status «krasj-rettet-i» sier hvilken versjon rettingen er i ({"brev-ios": "0.242"}); eldre rapporter hoppes over.
insert into public.feiljakt_status (id, verdi, oppdatert) values ('krasj-rettet-i', '{"brev-ios": "0.242", "brev-mac": "0.200"}', now())
on conflict (id) do update set verdi = excluded.verdi, oppdatert = now();
do $do$
declare d text := pg_get_functiondef('public.feiljakt_vakt()'::regprocedure);
  a text := $a$where k.opprettet > now() - interval '24 hours' and dt in ('crashDiagnostics'$a$;
begin
  if (length(d) - length(replace(d, a, ''))) / length(a) <> 2 then raise exception 'fant ikke de to krasjspørringene i feiljakt_vakt'; end if;
  execute replace(d, a, $a$where k.opprettet > now() - interval '24 hours'
              and not coalesce(case when k.versjon ~ '^[0-9]+([.][0-9]+)*( |$)' then string_to_array(split_part(k.versjon, ' ', 1), '.')::numeric[] end
                    < string_to_array((select s.verdi ->> (k.app || '-' || k.plattform) from feiljakt_status s where s.id = 'krasj-rettet-i'), '.')::numeric[], false)
              and dt in ('crashDiagnostics'$a$);
end $do$;
