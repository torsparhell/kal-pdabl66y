#!/usr/bin/env python3
"""Gjenopprettingsprøve: henter tilbake siste nattkopi i en tom Supabase-database på byggemaskinen og teller (22.12.2026).

REPOET OG LOGGEN ER OFFENTLIGE. Skriptet skriver bare tall: antall tabeller, rader, funksjoner, feilkoder og avvik.
Aldri tabellinnhold, aldri feiltekst (den kan inneholde rader), aldri adresser. Alt av verktøyutskrift går til filer som slettes.
Originalen leses med default_transaction_read_only. Kopien slettes i steget «Slett alt» i workflowen, også når noe feiler.

Kopien hentes tilbake med skriptet som ligger inni den (backup-gjenopprett.sh), i samme rekkefølge som i et nytt prosjekt.

  KOPI_MAPPE=<mappe> python3 backup-prove.py
"""
import collections, json, os, pathlib, re, shutil, subprocess, sys

ARB = pathlib.Path(os.environ.get("RUNNER_TEMP", "/tmp")) / "gjenoppretting"
BIN = "/usr/lib/postgresql/17/bin/"
LOKAL = "postgresql://postgres:postgres@127.0.0.1:54322/postgres"
ALLE = ["public", "budsjett", "fiken", "innsamling", "arkiv", "backup"]

APNE = """select coalesce(json_agg(p.oid::regprocedure::text), '[]') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef
  and p.prorettype <> 'trigger'::regtype and has_function_privilege('anon', p.oid, 'execute')"""


def kjor(args, inn=None, miljo=None, ut=None):
    """Kjører et verktøy uten å vise noe av det det skriver."""
    with open(ut or os.devnull, "wb") as f:
        return subprocess.run(args, input=inn, stdout=f, stderr=subprocess.STDOUT, env={**os.environ, **(miljo or {})}).returncode


def spor(url, sql, les=False):
    r = subprocess.run([BIN + "psql", url, "-X", "-qAt", "-v", "ON_ERROR_STOP=1", "-v", "VERBOSITY=sqlstate", "-c", sql], capture_output=True, text=True,
                       env={**os.environ, "PGOPTIONS": "-c default_transaction_read_only=on -c statement_timeout=120000" if les else ""})
    if r.returncode:
        sys.exit("En telling feilet (feilkode " + (re.search(r"ERROR:\s+(\w{5})\b", r.stderr) or [0, "ukjent"])[1] + ")")
    return r.stdout.strip()


def fakta(url, skjemaer, les=False):
    s = "('" + "','".join(skjemaer) + "')"
    f = json.loads(spor(url, f"""
      with n as (select oid, nspname from pg_namespace where nspname in {s}),
           c as (select c.*, n.nspname from pg_class c join n on n.oid = c.relnamespace),
           p as (select p.* from pg_proc p join n on n.oid = p.pronamespace where not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e'))
      select json_build_object(
        'skjemaer', (select count(*) from n), 'tabeller', (select count(*) from c where relkind in ('r','p')),
        'visninger', (select count(*) from c where relkind in ('v','m')), 'indekser', (select count(*) from c where relkind = 'i'),
        'funksjoner', (select count(*) from p), 'triggere', (select count(*) from pg_trigger t join c on c.oid = t.tgrelid where not t.tgisinternal),
        'koblinger mellom tabeller (fremmednøkler)', (select count(*) from pg_constraint o join c on c.oid = o.conrelid where o.contype = 'f' and o.convalidated),
        'regler for radtilgang', (select count(*) from pg_policy o join c on c.oid = o.polrelid),
        'tabeller i public uten radtilgang', (select count(*) from c where relkind = 'r' and nspname = 'public' and not relrowsecurity),
        'funksjoner i public anon kan kjøre', (select count(*) from p where pronamespace = 'public'::regnamespace and has_function_privilege('anon', oid, 'execute')),
        'av dem med utvidede rettigheter', (select count(*) from p where pronamespace = 'public'::regnamespace and prosecdef and prorettype <> 'trigger'::regtype and has_function_privilege('anon', oid, 'execute')),
        'databasebrukeren kjoring finnes', (select count(*) from pg_roles where rolname = 'kjoring'),
        'hendelsesvakter (event triggers) til backup', (select count(*) from pg_event_trigger where evtname like 'backup%'))""", les))
    tab = spor(url, f"select n.nspname || '.' || c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname in {s} and c.relkind = 'r' order by 1", les).split("\n")
    rader = {}
    if tab != [""]:
        q = " union all ".join(f"""select '{t}' t, (select count(*) from "{t.split('.', 1)[0]}"."{t.split('.', 1)[1]}") n""" for t in tab)
        rader = json.loads(spor(url, f"select json_object_agg(t, n) from ({q}) x", les))
    return f, rader


def vis(f0, f1):
    print(f"{'':52}{'original':>10}{'hentet':>10}")
    for k in f0:
        print(f"{k:52}{f0[k]:>10}{f1[k]:>10}{'' if f0[k] == f1[k] else '   avvik'}")


def main():
    kilde = os.environ["DB_URL"]
    shutil.rmtree(ARB, ignore_errors=True)
    ARB.mkdir(parents=True)
    os.chmod(ARB, 0o700)
    filer = sorted(pathlib.Path(os.environ["KOPI_MAPPE"]).rglob("*.tar.gpg"))
    if not filer:
        sys.exit("Fant ingen kopi")
    tar = ARB / "kopi.tar"
    if kjor(["gpg", "--batch", "--yes", "--pinentry-mode", "loopback", "--passphrase-fd", "0", "--output", str(tar), "--decrypt", str(filer[-1])], inn=os.environ["PASSFRASE"].encode()):
        sys.exit("Kopien lot seg ikke låse opp med passfrasen")
    kjor(["tar", "xf", str(tar), "-C", str(ARB)])
    kopi = ARB / "kopi"
    fasit = json.loads((kopi / "fasit.json").read_text())
    print(f"Kopien er låst opp: {tar.stat().st_size / 1e6:.1f} MB")
    kjor(["bash", str(kopi / "backup-gjenopprett.sh"), str(kopi), LOKAL], ut=ARB / "inn.logg")
    f0, _ = fakta(kilde, ALLE, les=True)
    f1, r1 = fakta(LOKAL, ALLE)
    vis(f0, f1)   # originalen kan ha fått nye tabeller og funksjoner siden kopien ble tatt
    uten = tuple(u.rstrip("*") for u in fasit["uten_data"])
    r0 = {t.replace('"', ""): n for t, n in fasit["rader"].items()}
    med = {t: n for t, n in r0.items() if not t.startswith(uten)}
    mangler = [t for t in r0 if t not in r1]
    faerre = [t for t, n in med.items() if t in r1 and r1[t] < n * 0.98 - 5]   # litt slingring: rader slettes mens kopien tas
    print(f"Rader i kopiens fasit: {sum(med.values())}, hentet tilbake: {sum(r1.get(t, 0) for t in med)}")
    print(f"Tabeller i fasiten: {len(r0)}, mangler: {len(mangler)}, med for få rader: {len(faerre)}. Bare struktur (med vilje uten innhold): {len(r0) - len(med)}")
    koder = collections.Counter(re.findall(r"ERROR:\s+(\w{5})\b", (ARB / "inn.logg").read_text(errors="replace")))
    print("Feilkoder: " + (", ".join(f"{k} × {n}" for k, n in koder.most_common()) or "ingen"))
    auth = "select (select count(*) from auth.users) || '/' || (select count(*) from auth.identities)"
    a0, a1 = spor(kilde, auth, les=True), spor(LOKAL, auth)
    print(f"Brukere/innloggingsmåter: original {a0}, hentet {a1}")
    print("Jobber lagt inn (alle av): " + spor(LOKAL, "select count(*) || ', på: ' || count(*) filter (where active) from cron.job")
          + ". Bøtter: " + spor(LOKAL, "select count(*) from storage.buckets") + ". Filregler: " + spor(LOKAL, "select count(*) from pg_policies where schemaname = 'storage'")
          + ". Sanntid: " + spor(LOKAL, "select count(*) from pg_publication_tables where pubname = 'supabase_realtime'"))
    apne = [f for f in json.loads(spor(LOKAL, APNE)) if f not in set(json.loads(spor(kilde, APNE, les=True)))]
    print(f"Funksjoner som er åpne for alle i kopien, men ikke i originalen: {len(apne)}")
    alder = int(spor(LOKAL, "select coalesce(round(extract(epoch from now() - max(created_at)) / 3600)::int, 9999) from public.tasks"))
    print(f"Nyeste gjøremål i kopien er {alder} timer gammelt")
    if mangler or faerre or apne or a0 != a1 or alder > 72 or f1["triggere"] < 0.9 * f0["triggere"] or not f1["databasebrukeren kjoring finnes"]:
        sys.exit("Prøven fant avvik")
    print("Alt kom tilbake.")


main()
