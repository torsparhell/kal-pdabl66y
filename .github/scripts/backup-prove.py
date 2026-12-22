#!/usr/bin/env python3
"""Gjenopprettingsprøve: henter tilbake siste nattkopi i en tom Supabase-database på byggemaskinen og teller (22.12.2026).

REPOET OG LOGGEN ER OFFENTLIGE. Skriptet skriver bare tall: antall tabeller, rader, funksjoner, feilkoder og avvik.
Aldri tabellinnhold, aldri feiltekst (den kan inneholde rader), aldri adresser. Alt av verktøyutskrift går til filer som slettes.
Originalen leses med default_transaction_read_only. Kopien slettes i steget «Slett alt» i workflowen, også når noe feiler.

  python3 backup-prove.py kopi       # siste nattkopi slik den er i dag
  python3 backup-prove.py struktur   # hva en utvidet kopi ville gitt: alle skjemaene med rettigheter, uten data
"""
import collections, json, os, pathlib, re, subprocess, sys

ARB = pathlib.Path(os.environ.get("RUNNER_TEMP", "/tmp")) / "gjenoppretting"
BIN = "/usr/lib/postgresql/17/bin/"
LOKAL = "postgresql://postgres:postgres@127.0.0.1:54322/postgres"
NATT = ["public", "budsjett"]                      # auth finnes fra før i et nytt prosjekt og telles for seg
ALLE = ["public", "budsjett", "fiken", "innsamling", "arkiv", "backup"]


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


def feil_per_type(sqlfil, logg):
    """Teller feilkoder per type objekt. psql gir linjenummer og feilkode (VERBOSITY=sqlstate), aldri teksten."""
    linjer = {int(m[1]): m[2] for m in re.finditer(r"^psql:[^\n:]*:(\d+): ERROR:\s+(\w{5})\s*$", logg.read_text(errors="replace"), re.M)}
    teller, naa, siste = collections.Counter(), ("?", "?"), max(linjer, default=0)
    with open(sqlfil, errors="replace") as f:
        for nr, l in enumerate(f, 1):
            m = re.match(r"-- (?:Data for )?Name: .*; Type: ([A-Z ]+); Schema: ([\w-]+)", l)
            if m:
                naa = (m[1], m[2])
            if nr in linjer:
                teller[(naa[0], naa[1] if naa[1] in ALLE + ["auth", "-"] else "annet", linjer[nr])] += 1
            if nr >= siste:
                break
    return teller


def les_inn(dump, navn, ekstra=()):
    sqlfil, logg = ARB / f"{navn}.sql", ARB / f"{navn}.logg"
    if kjor([BIN + "pg_restore", "--no-owner", *ekstra, "-f", str(sqlfil), str(dump)], ut=ARB / "restore.logg"):
        sys.exit("Kopien kunne ikke leses av pg_restore")
    kjor([BIN + "psql", LOKAL, "-X", "-q", "-v", "ON_ERROR_STOP=0", "-v", "VERBOSITY=sqlstate", "-f", str(sqlfil)], ut=logg)
    return feil_per_type(sqlfil, logg)


def vis(f0, f1):
    print(f"{'':52}{'original':>10}{'hentet':>10}")
    for k in f0:
        print(f"{k:52}{f0[k]:>10}{f1[k]:>10}{'' if f0[k] == f1[k] else '   avvik'}")


def main():
    modus = sys.argv[1]
    kilde = os.environ["DB_URL"]
    ARB.mkdir(parents=True, exist_ok=True)
    os.chmod(ARB, 0o700)
    f0 = None
    if modus == "kopi":
        filer = list(ARB.glob("last/**/*.dump.gpg"))
        if len(filer) != 1:
            sys.exit("Fant ikke nøyaktig én kopi")
        dump = ARB / "kopi.dump"
        if kjor(["gpg", "--batch", "--yes", "--pinentry-mode", "loopback", "--passphrase-fd", "0", "--output", str(dump), "--decrypt", str(filer[0])], inn=os.environ["PASSFRASE"].encode()):
            sys.exit("Kopien lot seg ikke låse opp med passfrasen")
        print(f"Kopien er låst opp: {dump.stat().st_size / 1e6:.1f} MB")
        skjemaer = NATT
        feil = les_inn(dump, "kopi")
    elif modus == "utvidet":
        # Den utvidede kopien: låses opp og hentes tilbake med skriptet som ligger inni den
        filer = list(pathlib.Path(os.environ.get("KOPI_MAPPE", "ut")).glob("*.tar.gpg"))
        if not filer:
            sys.exit("Fant ingen utvidet kopi")
        tar = ARB / "kopi.tar"
        if kjor(["gpg", "--batch", "--yes", "--pinentry-mode", "loopback", "--passphrase-fd", "0", "--output", str(tar), "--decrypt", str(max(filer))], inn=os.environ["PASSFRASE"].encode()):
            sys.exit("Kopien lot seg ikke låse opp med passfrasen")
        kjor(["tar", "xf", str(tar), "-C", str(ARB)])
        kjor(["bash", str(ARB / "kopi" / "backup-gjenopprett.sh"), str(ARB / "kopi"), LOKAL], ut=ARB / "utvidet.logg")
        fasit = json.loads((ARB / "kopi" / "fasit.json").read_text())
        f0, _ = fakta(kilde, ALLE, les=True)
        f1, r1 = fakta(LOKAL, ALLE)
        vis(f0, f1)
        r0 = {t.replace('"', ""): n for t, n in fasit["rader"].items()}
        uten = [u.rstrip("*") for u in fasit["uten_data"]]
        galt = [t for t, n in r0.items() if t not in r1 or (r1[t] < n and not any(t.startswith(u) for u in uten))]
        print(f"{'rader i alt':52}{sum(r0.values()):>10}{sum(r1.values()):>10}")
        print(f"Tabeller som mangler eller har færre rader enn fasiten: {len(galt)}")
        koder = collections.Counter(re.findall(r"ERROR:\s+(\w{5})\b", (ARB / "utvidet.logg").read_text(errors="replace")))
        print("Feilkoder: " + (", ".join(f"{k} × {n}" for k, n in koder.most_common()) or "ingen"))
        print("Brukere/innloggingsmåter: " + spor(LOKAL, "select (select count(*) from auth.users) || '/' || (select count(*) from auth.identities)"))
        print("Jobber lagt inn (alle av): " + spor(LOKAL, "select count(*) || ', på: ' || count(*) filter (where active) from cron.job")
              + ". Bøtter: " + spor(LOKAL, "select count(*) from storage.buckets") + ". Filregler: " + spor(LOKAL, "select count(*) from pg_policies where schemaname = 'storage'")
              + ". Sanntid: " + spor(LOKAL, "select count(*) from pg_publication_tables where pubname = 'supabase_realtime'"))
        apne = f1["av dem med utvidede rettigheter"] - f0["av dem med utvidede rettigheter"]
        print(f"Funksjoner som blir stående åpne for alle etter gjenoppretting: {apne}")
        if apne or (galt and "--prove" not in sys.argv):
            sys.exit("Prøven fant avvik")
        print("Prøven er ferdig.")
        return
    else:
        dump = ARB / "struktur.dump"
        f0, r0 = fakta(kilde, ALLE, les=True)   # før dumpen, så andres endringer imens ikke ser ut som avvik
        if kjor([BIN + "pg_dump", kilde, "--format=custom", "--no-owner", "--schema-only", *[f"--schema={s}" for s in ALLE], f"--file={dump}"],
                miljo={"PGOPTIONS": "-c default_transaction_read_only=on"}, ut=ARB / "dump.logg"):
            sys.exit("pg_dump feilet")
        skjemaer = ALLE
        # Rollen må finnes før rettighetene leses inn. Uten passord: den kan ikke logge inn her.
        spor(LOKAL, "create role kjoring nologin")
        spor(LOKAL, "create extension if not exists pg_net; create extension if not exists pg_trgm schema extensions; create extension if not exists vector schema extensions; create extension if not exists http schema extensions")
        # Et nytt Supabase-prosjekt gir anon og authenticated alt på nye tabeller og funksjoner, og pg_dump tar ikke høyde for det:
        # uten disse linjene ble 173 lukkede funksjoner stående åpne (prøvd 22.12.2026), selv med rettighetene i kopien.
        for t in ("functions", "tables", "sequences"):
            spor(LOKAL, f"alter default privileges for role postgres in schema public revoke all on {t} from anon, authenticated, service_role")
        feil = les_inn(dump, "struktur")
    if f0 is None:
        f0, r0 = fakta(kilde, skjemaer, les=True)
    f1, r1 = fakta(LOKAL, skjemaer)
    vis(f0, f1)
    galt = 0
    if modus == "kopi":
        # Originalen har fått nye rader siden kopien ble tatt: avvik er tabeller som mangler, er tomme eller har under 80 %
        # Tabeller laget etter kopien har høyere nummer (oid) i originalen enn alle som er med: de er nye, ikke tapt
        oid = json.loads(spor(kilde, "select json_object_agg(n.nspname || '.' || c.relname, c.oid::bigint) from pg_class c join pg_namespace n on n.oid = c.relnamespace where c.relkind = 'r' and n.nspname in ('public', 'budsjett')", les=True))
        grense = max(oid[t] for t in r1 if t in oid)
        nye = [t for t in r0 if t not in r1 and oid.get(t, 0) > grense]
        borte = [t for t in r0 if t not in r1 and t not in nye]
        tomme = [t for t in r0 if r0[t] > 0 and r1.get(t) == 0]
        faa = [t for t in r0 if r0[t] >= 20 and 0 < r1.get(t, 0) < 0.8 * r0[t]]
        print(f"{'rader i alt':52}{sum(r0.values()):>10}{sum(r1.values()):>10}")
        print(f"Tabeller laget etter kopien: {len(nye)}. Tabeller som mangler: {len(borte)}. Tomme i kopien: {len(tomme)}. Med under 80 % av radene: {len(faa)}")
        alder = spor(LOKAL, "select coalesce(round(extract(epoch from now() - max(created_at)) / 3600)::int, 9999) from public.tasks")
        print(f"Nyeste gjøremål i kopien er {alder} timer gammelt")
        galt = len(borte) + len(tomme) + (int(alder) > 72)
        auth = "select count(*) || '/' || (select count(*) from auth.identities) from auth.users"
        print(f"Brukere/innloggingsmåter: original {spor(kilde, auth, les=True)}, hentet {spor(LOKAL, auth)}")
        # Andre forsøk på auth: bare data, uten kontroll av rekkefølgen (tabellene finnes fra før i et nytt prosjekt)
        spor(LOKAL, "truncate auth.users cascade")
        sqlfil = ARB / "auth.sql"
        kjor([BIN + "pg_restore", "--data-only", "--schema=auth", "--exclude-schema=public", "-f", str(sqlfil), str(dump)])
        sqlfil.write_text("set session_replication_role = replica;\n" + sqlfil.read_text())
        kjor([BIN + "psql", LOKAL, "-X", "-q", "-v", "ON_ERROR_STOP=0", "-v", "VERBOSITY=sqlstate", "-f", str(sqlfil)], ut=ARB / "auth.logg")
        print(f"  … med riktig fremgangsmåte for auth: {spor(LOKAL, auth)}")
    apne = f1["av dem med utvidede rettigheter"] - f0["av dem med utvidede rettigheter"]
    print(f"Funksjoner som blir stående åpne for alle etter gjenoppretting: {apne}")
    print(f"Setninger som feilet: {sum(feil.values())}")
    for (typ, skjema, kode), n in sorted(feil.items(), key=lambda x: -x[1]):
        print(f"  {n:>5}  {typ.lower():22} i {skjema:12} feilkode {kode}")
    if galt:
        sys.exit("Prøven fant avvik i dataene")
    print("Dataene kom tilbake." if modus == "kopi" else "Strukturen er prøvd.")


main()
