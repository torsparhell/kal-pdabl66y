#!/usr/bin/env python3
"""Fjerner kopier av samme fil i Supabase Storage (Tor 14.12.2026: «la oss fjerne duplikater … linkes til en og samme fil»).

1. public.fil_dedup_flytt() finner like filer (samme innhold, samme bøtte, eldre enn 3 dager), flytter alle radene
   som brukte en kopi over til fila som beholdes, og logger i public.fil_dedup_logg (status «flyttet»).
2. Dette skriptet sjekker hver kopi på nytt – ingen rad bruker den, og fila som beholdes finnes med samme innhold –
   og sletter den via Storage-API-et. Status blir «slettet» (eller «feil» med grunn).
Alle stedene filer brukes fra står i public.fil_referanser(). Kopier mellom ulike bøtter røres ikke.
"""
import json, os, sys, urllib.request

REF = "oqdjxiokzjepznvhbvkn"
API = "https://api.supabase.com/v1/projects/" + REF
URL = "https://" + REF + ".supabase.co"


def kall(url, metode="GET", data=None, hoder=None):
    req = urllib.request.Request(url, data=data, method=metode, headers=hoder or {})
    with urllib.request.urlopen(req, timeout=300) as r:
        return r.read()


def th():
    return {"Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"], "Content-Type": "application/json",
            "User-Agent": "kal-pdabl66y-fil-dedup"}


def sql(q):
    return json.loads(kall(API + "/database/query", "POST", json.dumps({"query": q}).encode(), th()))


def service_nokkel():
    for k in json.loads(kall(API + "/api-keys?reveal=true", hoder=th())):
        if k.get("name") == "service_role" and k.get("api_key"):
            print("::add-mask::" + k["api_key"])
            return k["api_key"]
    sys.exit("Fant ikke service-nøkkelen")


def q(s):
    return "'" + s.replace("'", "''") + "'"


def main():
    nokkel = service_nokkel()
    nye = sql("select public.fil_dedup_flytt() n")[0]["n"]
    print(f"Nye kopier funnet og flyttet: {nye}")
    # Klare til sletting: ingen rad bruker kopien, og fila som beholdes finnes med samme innhold
    klare = sql("""
      select l.id, l.bucket, l.slett_sti from public.fil_dedup_logg l
      join storage.objects k on k.bucket_id = l.bucket and k.name = l.slett_sti
      join storage.objects b on b.bucket_id = l.bucket and b.name = l.behold_sti
       and b.metadata->>'eTag' = k.metadata->>'eTag' and b.metadata->>'size' = k.metadata->>'size'
      where l.status = 'flyttet'
        and not exists (select 1 from public.fil_referanser() f where f.bucket = l.bucket and f.sti = l.slett_sti)""")
    # Logglinjer der kopien allerede er borte: ferdig
    sql("""update public.fil_dedup_logg l set status = 'slettet', slettet = coalesce(slettet, now()) where status = 'flyttet'
           and not exists (select 1 from storage.objects k where k.bucket_id = l.bucket and k.name = l.slett_sti)""")
    hoder = {"apikey": nokkel, "Authorization": "Bearer " + nokkel, "Content-Type": "application/json"}
    slettet = 0
    for bucket in sorted({r["bucket"] for r in klare}):
        rader = [r for r in klare if r["bucket"] == bucket]
        for i in range(0, len(rader), 100):
            del_ = rader[i:i + 100]
            try:
                kall(f"{URL}/storage/v1/object/{bucket}", "DELETE", json.dumps({"prefixes": [r["slett_sti"] for r in del_]}).encode(), hoder)
                sql("update public.fil_dedup_logg set status = 'slettet', slettet = now() where id in (" + ",".join(str(r["id"]) for r in del_) + ")")
                slettet += len(del_)
            except Exception as e:
                sql("update public.fil_dedup_logg set status = 'feil', feil = " + q(str(e)[:300]) + " where id in (" + ",".join(str(r["id"]) for r in del_) + ")")
    sum_ = sql("select coalesce(round(sum(bytes)/1048576.0,1),0) mb, count(*) n from public.fil_dedup_logg where status = 'slettet'")[0]
    tekst = f"## Kopier av samme fil\n\n- Slettet nå: {slettet}\n- Slettet til sammen: {sum_['n']} kopier, {sum_['mb']} MB spart\n"
    print(tekst)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        open(os.environ["GITHUB_STEP_SUMMARY"], "a").write(tekst)


if __name__ == "__main__":
    main()
