#!/usr/bin/env python3
"""Kryptert sikkerhetskopi av databasen (22.12.2026).

natt: innholdet i public og budsjett (som før) og brukerne, pluss STRUKTUREN rundt: tabeller, funksjoner, triggere og rettigheter i alle
      skjemaene, databasebrukeren kjoring, cron-lista, regler for filer og sanntid, og en fasit med antall rader. Ingen rader fra
      fiken, innsamling, arkiv eller backup. Kjøres hver natt av db-backup.yml og lagres som artefakt.
lag:  i tillegg innholdet i fiken, innsamling og arkiv-oppsettet, og filene i bøtta mote. Har e-post i seg og skal ALDRI bli artefakt
      (repoet er offentlig). IKKE i bruk: Tor bestemte 22.12.2026 at den ikke trengs (se supabase/README.md).
Resultatet er ÉN kryptert fil i ut/.
LOGGEN ER OFFENTLIG: bare tall. Verktøyutskrift går til filer som slettes.

  python3 backup-utvidet.py natt           # trenger DB_URL og PASSFRASE
  python3 backup-utvidet.py lag            # trenger DB_URL, PASSFRASE og SUPABASE_ACCESS_TOKEN (filene)
  bash backup-gjenopprett.sh <mappe> <url> # henter tilbake (ligger også inni kopien)
"""
import datetime, json, os, pathlib, shutil, subprocess, sys, tarfile, urllib.parse, urllib.request

ROT = pathlib.Path(__file__).resolve().parent
ARB = pathlib.Path(os.environ.get("RUNNER_TEMP", "/tmp")) / "utvidet"
BIN = "/usr/lib/postgresql/17/bin/"
REF = "oqdjxiokzjepznvhbvkn"
SKJEMAER = ["public", "budsjett", "fiken", "innsamling", "arkiv", "backup"]
# Uten data: store ting som lages på nytt av seg selv (angre-bildene, arkivteksten fra Drive) og kortlivede køer
UTEN_DATA = ["backup.oyeblikk", "arkiv.bit", "arkiv.dokument", "backup.nettkall_*", "backup.kjoring_okt"]
NATT_UTEN_DATA = ["fiken.*", "innsamling.*", "arkiv.*", "backup.*"]
LES = {"PGOPTIONS": "-c default_transaction_read_only=on"}

# Det pg_dump ikke tar med når den bare får enkelte skjemaer
FOER = """select 'do $$ begin create role kjoring nologin noinherit bypassrls; exception when duplicate_object or insufficient_privilege then null; end $$;'
union all select format('alter role kjoring set %s to %s;', split_part(c, '=', 1), case when split_part(c, '=', 1) = 'search_path' then substr(c, strpos(c, '=') + 1) else quote_literal(substr(c, strpos(c, '=') + 1)) end)
  from pg_roles, unnest(rolconfig) c where rolname = 'kjoring'
union all select format('create extension if not exists %I%s;', extname, case when extnamespace::regnamespace::text = 'extensions' then ' schema extensions' else '' end)
  from pg_extension where extname not in ('plpgsql', 'supabase_vault')
union all select format('alter default privileges for role postgres in schema public revoke all on %s from anon, authenticated, service_role;', t) from unnest(array['functions', 'tables', 'sequences']) t"""
ETTER = """select format('do $$ begin create event trigger %I on %s when tag in (%s) execute function %s(); exception when others then raise warning ''hendelsesvakt''; end $$;', evtname, evtevent,
    (select string_agg(quote_literal(x), ', ') from unnest(evttags) x), evtfoid::regproc) from pg_event_trigger where evtname like 'backup%'
union all select format('insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values (%L, %L, %L, %L, %L) on conflict do nothing;', id, name, public, file_size_limit, allowed_mime_types) from storage.buckets
union all select format('create policy %I on storage.objects as %s for %s to %s%s%s;', policyname, permissive, cmd, array_to_string(roles, ', '), ' using (' || qual || ')', ' with check (' || with_check || ')')
  from pg_policies where schemaname = 'storage' and tablename = 'objects'
union all select format('do $$ begin alter publication supabase_realtime add table %I.%I; exception when others then null; end $$;', schemaname, tablename) from pg_publication_tables where pubname = 'supabase_realtime'"""
# Cron legges inn AV: jobbene skal ikke begynne å sende noe fra en gjenopprettet base før nøklene og adressene er sett over
CRON = """select format('select cron.alter_job(cron.schedule(%L, %L, %L), active := false);  -- var %s', jobname, schedule, command, case when active then 'på' else 'av' end) from cron.job where jobname is not null order by jobname"""
HUSK = """select 'Hvelvet: ' || name from vault.secrets union all select 'Databasebruker som trenger nytt passord: kjoring'"""


def kjor(args, inn=None, miljo=None, ut="verktoy.logg"):
    with open(ARB / ut, "ab") as f:
        return subprocess.run(args, input=inn, stdout=f, stderr=subprocess.STDOUT, env={**os.environ, **(miljo or {})}).returncode


def spor(sql):
    r = subprocess.run([BIN + "psql", os.environ["DB_URL"], "-X", "-qAt", "-v", "ON_ERROR_STOP=1", "-v", "VERBOSITY=sqlstate", "-c", sql],
                       capture_output=True, text=True, env={**os.environ, **LES})
    if r.returncode:
        sys.exit("Et oppslag feilet")
    return r.stdout.rstrip("\n")


def dump(fil, *valg):
    if kjor([BIN + "pg_dump", os.environ["DB_URL"], "--format=custom", "--no-owner", *valg, f"--file={fil}"], miljo=LES):
        sys.exit(f"pg_dump feilet ({fil.name})")


def hent(url, hoder, data=None):
    req = urllib.request.Request(url, headers={"User-Agent": "kal-pdabl66y-backup", **hoder}, data=data)
    for forsok in range(3):
        try:
            with urllib.request.urlopen(req, timeout=120) as r:
                return r.read()
        except Exception:  # noqa: BLE001 – adressen skal ikke i loggen
            if forsok == 2:
                raise SystemExit("En fil eller nøkkel kunne ikke hentes") from None


def filer(mappe):
    nokler = json.loads(hent(f"https://api.supabase.com/v1/projects/{REF}/api-keys?reveal=true", {"Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"]}))
    nokkel = next(k["api_key"] for k in nokler if k.get("name") == "service_role" and k.get("api_key"))
    print("::add-mask::" + nokkel)
    alle = json.loads(spor("select coalesce(json_agg(json_build_object('n', name, 's', (metadata->>'size')::bigint)), '[]') from storage.objects where bucket_id = 'mote'"))
    galt = 0
    for nr, f in enumerate(alle):
        b = hent(f"https://{REF}.supabase.co/storage/v1/object/mote/" + urllib.parse.quote(f["n"]), {"apikey": nokkel, "Authorization": "Bearer " + nokkel})
        (mappe / f"{nr:05}").write_bytes(b)          # navnene kan være personopplysninger og ligger i oversikten inni kopien
        galt += len(b) != (f["s"] or len(b))
    (mappe / "oversikt.json").write_text(json.dumps([{"fil": f"{i:05}", "sti": f["n"]} for i, f in enumerate(alle)], ensure_ascii=False))
    print(f"Filer i mote: {len(alle)}, feil størrelse: {galt}")
    if galt:
        sys.exit("Noen filer ble ikke hentet riktig")


def main():
    natt = sys.argv[1:] == ["natt"]
    if not natt and sys.argv[1:] != ["lag"]:
        sys.exit("Bruk: natt eller lag")
    uten_data = NATT_UTEN_DATA if natt else UTEN_DATA
    for n in ("DB_URL", "PASSFRASE") + (() if natt else ("SUPABASE_ACCESS_TOKEN",)):
        if not os.environ.get(n):
            sys.exit(f"Hemmeligheten til {n} mangler: ingen kopi er laget")
    shutil.rmtree(ARB, ignore_errors=True)
    inn = ARB / "innhold"
    (inn / "mote").mkdir(parents=True)
    os.chmod(ARB, 0o700)
    # Fasiten tas først: kopien kan ha litt flere rader, aldri mange færre
    tab = spor("select format('%I.%I', n.nspname, c.relname) from pg_class c join pg_namespace n on n.oid = c.relnamespace where c.relkind = 'r' and n.nspname in ('" + "','".join(SKJEMAER) + "') order by 1").split("\n")
    fasit = json.loads(spor("select json_object_agg(t, n) from (" + " union all ".join(f"select '{t}' t, (select count(*) from {t}) n" for t in tab) + ") x"))
    (inn / "fasit.json").write_text(json.dumps({"tatt": datetime.datetime.now(datetime.timezone.utc).isoformat(), "rader": fasit, "uten_data": uten_data}))
    for fil, sql in (("1-foer.sql", FOER), ("3-etter.sql", ETTER), ("4-cron-av.sql", CRON), ("LAG-PAA-NYTT.txt", HUSK)):
        (inn / fil).write_text(spor(sql) + "\n")
    valg = [f"--schema={s}" for s in SKJEMAER]
    valg += [f"--exclude-table-data={t}" for t in uten_data]
    dump(inn / "2-base.dump", *valg)
    dump(inn / "2b-auth.dump", "--data-only", "--table=auth.users", "--table=auth.identities")
    if not natt:
        filer(inn / "mote")
    shutil.copy(ROT / "backup-gjenopprett.sh", inn)
    dato = datetime.date.today().isoformat()
    ut = pathlib.Path("ut")
    ut.mkdir(exist_ok=True)
    tar = ARB / "kopi.tar"
    with tarfile.open(tar, "w") as t:
        t.add(inn, "kopi")
    mal = ut / f"gjoreliste-{dato}.tar.gpg"
    if kjor(["gpg", "--batch", "--yes", "--pinentry-mode", "loopback", "--passphrase-fd", "0", "--symmetric", "--cipher-algo", "AES256", "--s2k-mode", "3",
             "--s2k-digest-algo", "SHA512", "--s2k-count", "65011712", "--output", str(mal), str(tar)], inn=os.environ["PASSFRASE"].encode()):
        sys.exit("Krypteringen feilet")
    for f in ARB.rglob("*"):
        if f.is_file():
            subprocess.run(["shred", "-u", str(f)], check=False)
    shutil.rmtree(ARB, ignore_errors=True)
    mb = mal.stat().st_size / 1e6
    print(f"Kopien er laget: {len(fasit)} tabeller, {sum(fasit.values())} rader i originalen, {mb:.1f} MB kryptert")
    if mb < 5:
        sys.exit("Kopien er mistenkelig liten")


main()
