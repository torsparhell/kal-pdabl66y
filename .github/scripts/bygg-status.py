#!/usr/bin/env python3
"""Status for siste bygg – ÉN gang, uten å vente (oppsettgjennomgangen 12.12.2026).

Brukes i send_later-påminnelsen etter en push (se BYGG.md punkt 4 og «Én sjekk per chat»):

    python3 .github/scripts/bygg-status.py brev-ios brev-mac

For hver app: om bygget er ferdig, hvor det bygges («Byggemaskin: …», hentet fra GitHub – aldri gjettet),
feilene hvis det feilet, og hva du gjør nå. Skriptet venter aldri og går aldri i løkke. Er bygget ikke
ferdig, sier det hvor mange minutter den ene nye påminnelsen skal settes til.
Repoet er offentlig, så det virker uten nøkkel; har maskinen en (GH_TOKEN eller «gh auth token»), brukes den.
"""
import json, os, sys, urllib.error, urllib.request
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)
from datetime import datetime, timezone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import byggevakt
REPO = "torsparhell/kal-pdabl66y"


def api(sti):
    # Innlogget når maskinen har en nøkkel (25.12.2026). Avviser GitHub nøkkelen, hentes det uten (repoet er offentlig).
    url = f"https://api.github.com/repos/{REPO}{sti}"
    if byggevakt.token():
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"Authorization": "Bearer " + byggevakt.token()}), timeout=15) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code not in (401, 403):
                raise
    with urllib.request.urlopen(url, timeout=15) as r:
        return json.load(r)


def tid(s):
    return datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)


# Jobber som ikke bygger noe: maskinvalg, vakt, sjekker og opprydding. De går alltid på GitHub og skal ikke avgjøre linja
# «Byggemaskin» (22.12.2026: Brev Windows viste «GitHub (ubuntu-latest)» fra jobben designsjekk mens selve bygget gikk på Windows-PC-en).
HJELPEJOBBER = ("velg-maskin", "mac-vakt", "designsjekk", "plan", "rydd", "maal")


def jobbnavn(j):
    """Navnet på jobben. I det felles Apple-oppsettet (felles-apple.yml) heter jobbene «bygg / testflight» hos GitHub."""
    return j["name"].rsplit(" / ", 1)[-1]


def en_maskin(j):
    """Hvor én jobb går (eller står i kø), eller None når GitHub ikke har sagt det ennå."""
    navn = j.get("runner_name") or ""
    etiketter = j.get("labels") or []
    selv = "self-hosted" in etiketter
    if navn.lower().startswith("torspc") or (selv and "Windows" in etiketter):
        return f"Windows-PC-en ({navn})" if navn else "Windows-PC-en (står i kø der, ikke startet)"
    if navn.lower().startswith("torsmbp") or selv:
        return f"MacBooken ({navn})" if navn else "MacBooken (står i kø der, ikke startet)"
    if navn:
        return f"GitHub ({', '.join(etiketter) or navn})"
    if etiketter:
        return f"GitHub ({', '.join(etiketter)}, ikke startet)"
    return None


def maskin(jobber):
    """Linja «Byggemaskin»: hentet fra jobbene som faktisk bygger (runner og labels på hver av dem), aldri fra hjelpejobbene.
    Går byggejobbene på flere maskiner, nevnes alle."""
    bygg = [j for j in jobber if jobbnavn(j) not in HJELPEJOBBER and j.get("conclusion") != "skipped"]
    steder = []
    for j in bygg:
        m = en_maskin(j)
        if m and m not in steder:
            steder.append(m)
    if steder:
        venter = [j["name"] for j in bygg if en_maskin(j) is None]
        return " + ".join(steder) + (f" (jobben {', '.join(venter)} er ikke startet ennå)" if venter else "")
    valg = [j for j in jobber if jobbnavn(j) == "velg-maskin"]
    if valg and valg[0]["status"] != "completed":
        return "ikke valgt ennå (maskinvalget venter på MacBooken) – si til Tor at du ikke vet ennå"
    return "ikke valgt ennå – si til Tor at du ikke vet ennå"


def venter_opplasting(r):
    """Grønt bygg som ikke ble lastet opp: stoppet, ko eller samles (kvitteringen fra opplasting.py). Ellers None."""
    try:
        for a in api(f"/actions/runs/{r['id']}/artifacts?per_page=100")["artifacts"]:
            for t in ("stoppet", "ko", "samles"):
                if a["name"].startswith(f"apple-{t}--"):
                    return t
    except Exception:
        pass
    return None


def mac_tjeneste(jobber):
    """Meldingen om en byggetjeneste på MacBooken som har stoppet, fra maskinvalget eller prøvebygget. Ellers None."""
    for j in jobber:
        if jobbnavn(j) in ("velg-maskin", "plan") or (j.get("runner_name") or "").startswith("torsmbp"):
            try:
                for a in api(f"/check-runs/{j['id']}/annotations"):
                    if a.get("title") == "Mac-tjeneste" and a.get("annotation_level") == "warning":
                        return a.get("message")
            except Exception:
                pass
    return None


def uten_maskin(jobber):
    try:
        import importlib
        return importlib.import_module("bygg-igjen").uten_maskin(jobber, lambda i: api(f"/check-runs/{i}/annotations"))
    except Exception:
        return False


_hang = {}


def hang(jobber):
    """Jobbene som ble stoppet av tidsgrensen (GitHub kaller også det «cancelled»). Hentes én gang."""
    n = tuple(j["id"] for j in jobber)
    if n not in _hang:
        _hang[n] = byggevakt.over_tid(jobber, lambda i: api(f"/check-runs/{i}/annotations"))
    return _hang[n]


def avbrutt_linjer(konklusjon, uten, hengt):
    """Det som sies om et bygg som ikke ble grønt og kanskje ikke er en kodefeil. Rekkefølgen: uten maskin, tidsgrensen, avbrutt.
    en() ser alltid på det NYESTE bygget av appen, så «et nyere push tok over» sies aldri her (26.12.2026: det ble sagt uten å
    være sjekket, også når bygget hadde hengt til tidsgrensen, og da kom versjonen aldri ut)."""
    if uten:
        return ["GitHub fant ingen maskin, ikke feil i koden. bygg-igjen.yml starter det selv (hver halve time, høyst to ganger).",
                "→ Ikke rett, ikke push. Sett ÉN ny send_later om 45 min med samme kommando. Si ingenting nå."]
    if hengt:
        return [f"STOPPET AV TIDSGRENSEN (jobben {', '.join(hengt)} hang) – regnes som FEILET: versjonen er IKKE ute, og ingen nyere push har tatt over.",
                "→ Sjelden en feil i koden. Si kort til Tor at bygget hang og ikke er ute. Les loggen før du starter det på nytt."]
    if konklusjon == "cancelled":
        return ["AVBRUTT – og dette er det nyeste bygget av appen, så ingen nyere push har tatt over (stoppet for hånd, eller flyttet mellom maskinene).",
                "→ Sett ÉN ny send_later om 8 min med samme kommando. Står det likt da: si kort til Tor at bygget ble avbrutt og ikke er ute."]
    return []


def chrome_linje(jobber):
    """Grønt Chrome-bygg er ikke det samme som lastet opp: merknaden fra chrome.yml sier hva som skjedde."""
    tekst = ""
    for j in jobber:
        try:
            tekst += " ".join(a.get("message", "") for a in api(f"/check-runs/{j['id']}/annotations")
                              if a.get("title") == "Chrome Web Store")
        except Exception:
            return "GRØNT, men fikk ikke lest om versjonen ble lastet opp – si «ikke sjekket»."
    if "IKKE lastet opp" in tekst:
        return ("IKKE LASTET OPP ENNÅ – Google har forrige versjon til gjennomgang. chrome.yml prøver igjen selv hver 4. time.\n"
                "→ Ikke en feil: ikke rett, ikke push. Si kort til Tor at den venter på Google.")
    if "sendt til Googles" in tekst:
        return "SENDT TIL GOOGLES GJENNOMGANG (ikke i butikken før Google har godkjent den)."
    return "GRØNT – " + (tekst or "ingen melding fra butikken (nøklene mangler?): bare zip-fila er laget.")


def en(app):
    wf = app if app.endswith(".yml") else app + ".yml"
    try:
        r = api(f"/actions/workflows/{wf}/runs?per_page=1")["workflow_runs"][0]
    except Exception as e:
        print(f"{app}: fant ikke bygget ({type(e).__name__}: {e})")
        return
    try:
        jobber = api(f"/actions/runs/{r['id']}/jobs?per_page=100")["jobs"]
    except Exception:
        jobber = []
    gatt = round((datetime.now(timezone.utc) - tid(r["run_started_at"])).total_seconds() / 60)
    melding = (r.get("head_commit") or {}).get("message", "").splitlines()[0][:90]
    print(f"── {app}  (run {r['id']}, {r['head_sha'][:7]}: {melding})")
    print(f"Byggemaskin: {maskin(jobber)}")
    stoppet = mac_tjeneste(jobber)
    if stoppet:
        print(f"MACBOOKEN: {stoppet}")
    if r["status"] != "completed":
        try:
            s = api(f"/actions/workflows/{wf}/runs?status=success&per_page=1")["workflow_runs"][0]
            malt = round((tid(s["updated_at"]) - tid(s["run_started_at"])).total_seconds() / 60)
        except Exception:
            malt = 8
        igjen = max(8, malt - gatt + 1)  # minst 8 min (Tor 15.12.2026: for mange sjekker)
        print(f"IKKE FERDIG (gått {gatt} min, pleier å ta {malt} min).")
        print(f"→ Sett ÉN ny send_later om {igjen} min med samme kommando (andre gang: om 15 min; tredje gang: si én kort linje til Tor og stopp). Ikke vent, ikke kjør dette igjen nå.")
        return
    if wf == "chrome.yml" and r["conclusion"] == "success":
        print(chrome_linje(jobber))
        return
    vent = venter_opplasting(r) if r["conclusion"] == "success" else None
    if vent:
        print("FERDIG OG KOMPILERT, MEN IKKE I TESTFLIGHT ENNÅ – " + ("venter på Apple (dagstaket for opplastinger er nådd)."
              if vent in ("stoppet", "ko") else "venter på samlingen (vi holder oss under Apples dagstak)."))
        import opplasting
        print(opplasting.status_linje())
        print("→ Ikke en feil i koden: ikke rett, ikke push på nytt, ikke start bygget igjen. Køen (opplasting-ko.yml) sender nyeste kode selv.")
        print("  Var siste push din: si kort til Tor at den venter på " + ("Apple" if vent in ("stoppet", "ko") else "samlingen")
              + ". Ny send_later (om 60 min) bare hvis Tor venter på akkurat denne.")
        return
    if r["conclusion"] == "success":
        print(f"FERDIG OG GRØNT etter {round((tid(r['updated_at']) - tid(r['run_started_at'])).total_seconds() / 60)} min.")
        print("→ Var siste push din: si kort til Tor: versjon i TestFlight + linja «Byggemaskin: …» over. Var den en annen chats: si ingenting. Ingen flere påminnelser.")
        return
    for linje in avbrutt_linjer(r["conclusion"], uten_maskin(jobber), hang(jobber)):
        print(linje)
    if r["conclusion"] == "cancelled" and (uten_maskin(jobber) or not hang(jobber)) or uten_maskin(jobber):
        return
    print(f"FEILET ({r['conclusion']}).")
    for j in jobber:
        if j.get("conclusion") != "failure":
            continue
        steg = [s["name"] for s in j.get("steps", []) if s.get("conclusion") == "failure"]
        print(f"  Jobb {j['name']} – steg: {', '.join(steg) or 'ukjent'}")
        try:
            for a in api(f"/check-runs/{j['id']}/annotations")[:12]:
                print(f"    {a.get('path')}:{a.get('start_line')}  {a.get('message', '')[:220]}")
        except Exception as e:
            print(f"    (fikk ikke hentet feilutdraget: {e})")
    print(f"RESERVER FØR DU RETTER (Tor 25.12.2026): select bygg_ta({r['id']}, '<appen>-chatten');  ok = false: en annen har den, ikke rett.\n"
          f"  Gir du opp eller er det andres feil: select bygg_slipp({r['id']}, '<samme navn>');  Grønt bygg lukker den selv.")
    print("→ Feil i filer DU har endret: rett, push, ÉN ny send_later. Feil bare i andres filer: si ingenting – den chatten har sin egen sjekk.")
    print("  Tredje mislykkede forsøk på samme feil: stopp og si fra til Tor.")


def selvtest():
    feil = []

    def sjekk(navn, fikk, ventet):
        print(f"{'✓' if fikk == ventet else '✗'} {navn}" + ("" if fikk == ventet else f": fikk {fikk}, ventet {ventet}"))
        feil.extend([navn] if fikk != ventet else [])
    forste = lambda *a: (avbrutt_linjer(*a) or [""])[0].split(" –")[0].split(",")[0].split(" (")[0]
    sjekk("hang til tidsgrensen: feilet, ikke «nyere push»", forste("cancelled", False, ["bygg"]), "STOPPET AV TIDSGRENSEN")
    sjekk("uten maskin går foran", forste("cancelled", True, ["bygg"]), "GitHub fant ingen maskin")
    sjekk("avbrutt: sier ikke at et nyere push tok over", (forste("cancelled", False, []), "tok over (ikke en feil)" in " ".join(avbrutt_linjer("cancelled", False, []))), ("AVBRUTT", False))
    sjekk("vanlig rødt bygg: ingen ekstra linjer", avbrutt_linjer("failure", False, []), [])
    print("\nSelvtest: " + ("ALT OK" if not feil else f"{len(feil)} FEIL"))
    return 1 if feil else 0


if __name__ == "__main__":
    if "--selvtest" in sys.argv:
        sys.exit(selvtest())
    apper = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not apper:
        print(__doc__)
        sys.exit(2)
    for a in apper:
        en(a)
        print()
