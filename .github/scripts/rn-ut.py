#!/usr/bin/env python3
"""React Native-koden til Hjemme ut på nett (Tor 28.12.2026: endringer uten nytt bygg). Kjøres av hjem-rn-kode.yml, som har nøkkelen.

    rn-ut.py legg <fil.js> <sha> <motor> <bro>   legger koden i hjem_rn_filer og peker raden «hjem.prove.rn» på den
    rn-ut.py tilbake [<bro>]                      peker raden på den som gjaldt før
    rn-ut.py bekreft <sha> [<minutter>]           venter på at skjermene melder at de har byttet (app_feil, «vegg.rn.byttet»)

Hver bro har sin egen utgave i «utgaver», så eldre apper beholder sin. Appen sjekker sha, og går selv tilbake til koden den kom med
når en ny ikke starter (ReactVegg.swift)."""
import base64, hashlib, json, os, re, sys, time, urllib.error, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tegnsett  # noqa: E402,F401

REF, RAD, BIT = "oqdjxiokzjepznvhbvkn", "hjem.prove.rn", 450_000


def sql(q):
    for forsok in range(3):
        r = urllib.request.Request(f"https://api.supabase.com/v1/projects/{REF}/database/query", data=json.dumps({"query": q}).encode(), method="POST",
                                   headers={"Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"], "Content-Type": "application/json", "User-Agent": "hjem-rn-kode"})
        try:
            with urllib.request.urlopen(r, timeout=90) as s:
                return json.loads(s.read() or b"[]")
        except urllib.error.HTTPError as e:
            if e.code < 500 or forsok == 2:
                sys.exit(f"::error::Supabase svarte {e.code}: {e.read()[:300].decode(errors='replace')}")
        except urllib.error.URLError as e:
            if forsok == 2:
                sys.exit(f"::error::Supabase svarte ikke: {e}")
        time.sleep(5)


def sha_ok(s):
    if not re.fullmatch(r"[0-9a-f]{64}", s):
        sys.exit("::error::Ugyldig sha")
    return s


def last_opp(fil, sha):
    d = open(fil, "rb").read()
    if hashlib.sha256(d).hexdigest() != sha_ok(sha):
        sys.exit("::error::Fila stemmer ikke med sha")
    if sql(f"select 1 from public.hjem_rn_filer where sha = '{sha}'"):
        print("Koden ligger der alt"); return
    # I biter, for hele fila er for stor for ett kall. Tas i bruk først når alt er framme og stemmer.
    biter = [d[i:i + BIT] for i in range(0, len(d), BIT)]
    sql(f"delete from public.hjem_rn_filer where sha like 'ny-{sha}-%'")
    for n, b in enumerate(biter):
        sql(f"insert into public.hjem_rn_filer (sha, kode) values ('ny-{sha}-{n:03}', decode('{base64.b64encode(b).decode()}', 'base64')) on conflict (sha) do update set kode = excluded.kode")
    svar = sql(f"with alt as (select string_agg(kode, ''::bytea order by sha) k, count(*) n from public.hjem_rn_filer where sha like 'ny-{sha}-%') "
               f"insert into public.hjem_rn_filer (sha, kode) select '{sha}', k from alt where n = {len(biter)} and encode(sha256(k), 'hex') = '{sha}' returning sha")
    sql(f"delete from public.hjem_rn_filer where sha like 'ny-{sha}-%'")
    if not svar:
        sys.exit("::error::Koden kom ikke helt fram, raden er ikke endret")
    print(f"Lagt i hjem_rn_filer ({len(d) // 1000} kB)")


def les():
    r = sql(f"select data from public.hjem_innstillinger where id = '{RAD}'")
    if not r:
        sys.exit(f"::error::Raden {RAD} finnes ikke")
    return r[0]["data"]


def skriv(gammel, ny):
    j = lambda o: json.dumps(o, ensure_ascii=True).replace("'", "''")  # noqa: E731
    if not sql(f"update public.hjem_innstillinger set data = '{j(ny)}'::jsonb, updated_at = now() where id = '{RAD}' and data = '{j(gammel)}'::jsonb returning id"):
        sys.exit("::error::Raden ble endret av noen andre imens. Kjør på nytt")


def pek(sha, motor, bro):
    g = les(); v = json.loads(json.dumps(g["v"]))
    adresser = [v.get("kode")] + [u.get("kode") for u in v.get("utgaver", [])]
    mal = next((a for a in adresser if a and "hjem_rn_kode?sha=" in a), None) or sys.exit("::error::Fant ingen adresse å bygge på i raden")
    ut = v.get("utgaver", []); naa = next((u for u in ut if u.get("bro") == bro), None)
    if naa and naa["sha"] == sha and naa["motor"] == motor:
        print("Raden peker alt på denne"); return
    ny = {"bro": bro, "sha": sha, "motor": motor, "kode": re.sub(r"sha=[0-9a-f]+", "sha=" + sha, mal)}
    if naa:
        ny["forrige"] = {k: naa[k] for k in ("sha", "motor", "kode")}
    v["utgaver"] = sorted([ny] + [u for u in ut if u.get("bro") != bro], key=lambda u: -u["bro"])[:5]
    skriv(g, {**g, "v": v})
    print(f"Raden peker på {sha[:12]} for bro {bro}. Før: {naa['sha'][:12] if naa else 'koden som fulgte med appen'}")


RYDD = """delete from public.hjem_rn_filer f
 where f.sha ~ '^[0-9a-f]{64}$'
   and f.sha not in (select n.sha from public.hjem_rn_filer n where n.sha ~ '^[0-9a-f]{64}$' order by n.laget desc limit 3)
   and not exists (select 1 from public.hjem_innstillinger i where position(f.sha in i.data::text) > 0)
returning left(f.sha, 12) sha"""


def rydd():
    """Tor 29.12.2026: behold de tre nyeste, og alle som en rad nevner (gjeldende, forrige og det skjermene sist meldte at de kjører)."""
    try:
        r = sql(RYDD)
        print("Ryddet bort gamle utgaver: " + (", ".join(x["sha"] for x in r) or "ingen"))
    except (SystemExit, Exception) as e:  # koden er alt lagt ut, så en feil her skal ikke stoppe noe
        print(f"::warning::Fikk ikke ryddet gamle utgaver: {str(e).replace('::error::', '')}")


def tilbake(bro):
    g = les(); v = json.loads(json.dumps(g["v"])); ut = v.get("utgaver", [])
    u = next((u for u in ut if bro is None or u.get("bro") == bro), None)
    if not u or not u.get("forrige"):
        sys.exit("::error::Det finnes ingen forrige utgave å gå tilbake til")
    f = u["forrige"]; u["forrige"] = {k: u[k] for k in ("sha", "motor", "kode")}; u.update(f)
    skriv(g, {**g, "v": v})
    print(f"sha={u['sha']}"); print(f"Tilbake til {u['sha'][:12]} for bro {u['bro']}")


def bekreft(sha, minutter):
    frist, sett = time.time() + minutter * 60, 0
    while True:
        r = sql(f"select tid, versjon, plattform, melding from public.app_feil where app = 'hjem' and sted like 'vegg.rn.%' and tid > now() - interval '8 minutes' and (melding like '%{sha_ok(sha)[:12]}%') order by tid")
        for x in r[sett:]:
            print(f"SKJERM: {x['tid'][:19]} {x['plattform'] or ''} {x['versjon'] or ''}: {x['melding']}", flush=True)
        sett = len(r)
        if sett >= 2 or time.time() > frist:
            break
        time.sleep(15)
    print(f"BEKREFTET: {sett} melding(er)" if sett else "Ingen skjerm har meldt seg ennå. Koden hentes neste gang Hjemme er framme.")


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["legg"] and len(a) == 5:
        last_opp(a[1], a[2]); pek(sha_ok(a[2]), re.fullmatch(r"[0-9a-f]{12}", a[3]).group(), int(a[4])); rydd()
    elif a[:1] == ["tilbake"]:
        tilbake(int(a[1]) if len(a) > 1 and a[1] else None)
    elif a[:1] == ["bekreft"] and len(a) >= 2:
        bekreft(a[1], float(a[2]) if len(a) > 2 else 4)
    else:
        sys.exit(__doc__)
