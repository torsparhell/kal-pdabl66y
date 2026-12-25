#!/usr/bin/env python3
"""Legger ut Edge-funksjoner som er endret i en push, og kontrollerer at repoet er likt det som kjører (12.12.2026).

Bakgrunn (ctx notater-review 12.12): Edge-funksjonene ble lagt ut for hånd fra chattene. Da kunne en retting ligge i
repoet uten å være lagt ut (eller omvendt), og automatikken stoppet noen ganger utleggingen. Kartet over hvilken mappe
som er hvilken funksjon står i supabase/edge-kart.json.

  python3 .github/scripts/edge-utlegg.py utlegg <før-sha> <etter-sha>   # legg ut funksjonene som er endret mellom de to
  python3 .github/scripts/edge-utlegg.py kontroll                        # last ned alle og vis forskjeller mot repoet

Trenger SUPABASE_ACCESS_TOKEN og Supabase-CLI-en (finnes i workflowen edge-utlegg.yml). Uten nøkkelen legger den ikke
ut noe, men sier hvilke funksjoner som må legges ut for hånd.
"""
import json, os, pathlib, shutil, subprocess, sys, tempfile

ROT = pathlib.Path(__file__).resolve().parents[2]
KART = json.loads((ROT / "supabase" / "edge-kart.json").read_text())
REF = KART["prosjekt"]
# Settes av omkobling/koble.sh i elisabeth-apper (22.12.2026): da er det repoet kilden til funksjonene hennes, og de legges aldri ut herfra.
FLYTTET = ("vaner-android/", "trening/", "supabase/functions/elisabeth-vakt")
if KART.get("elisabeth_flyttet"):
    KART["funksjoner"] = [f for f in KART["funksjoner"] if not f["mappe"].startswith(FLYTTET)]
TOKEN = os.environ.get("SUPABASE_ACCESS_TOKEN", "")


def sammendrag(tekst):
    print(tekst)
    with open(os.environ.get("GITHUB_STEP_SUMMARY", os.devnull), "a") as f:
        f.write(tekst + "\n")


def filer_i(f):
    """Kildefilene til én funksjon, som stier fra roten av repoet."""
    mappe = ROT / f["mappe"]
    if f.get("flat"):
        return sorted(p for p in mappe.iterdir() if p.is_file() and p.suffix in (".ts", ".json", ".js"))
    return sorted(p for p in mappe.rglob("*") if p.is_file())


def delte_filer(f):
    """Delte mapper (feltet «delt», 21.12.2026): kode flere funksjoner bruker, lagt ved siden av funksjonen ved utlegging,
    så den kan importeres som "../<mappenavn>/fil.ts" – samme sti som i repoet."""
    ut = []
    for d in f.get("delt", []):
        mappe = ROT / d
        ut += [(p, pathlib.PurePath(mappe.name) / p.relative_to(mappe)) for p in sorted(mappe.rglob("*")) if p.is_file()]
    return ut


def endrede(for_sha, etter_sha):
    ut = subprocess.run(["git", "-C", str(ROT), "diff", "--name-only", for_sha, etter_sha], capture_output=True, text=True)
    if ut.returncode != 0:
        return None
    return berorte({l.strip() for l in ut.stdout.splitlines() if l.strip()})


def berorte(endret):
    """Funksjonene i kartet som de endrede filene (stier fra roten) hører til."""
    return [f for f in KART["funksjoner"]
            if any(str(p.relative_to(ROT)) in endret for p in filer_i(f) + [q for q, _ in delte_filer(f)])]


def kopier(f, mal):
    d = mal / "supabase" / "functions" / f["slug"]
    d.mkdir(parents=True, exist_ok=True)
    kilde = ROT / f["mappe"]
    for p in filer_i(f):
        ny = d / p.relative_to(kilde)
        ny.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(p, ny)
    for p, rel in delte_filer(f):
        ny = mal / "supabase" / "functions" / rel
        ny.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(p, ny)
    return d


def utlegg_navn(navn):
    """Legger ut navngitte funksjoner fra repoet (manuell kjøring med feltet «funksjoner»). Viser først hva som er ulikt."""
    onsket = navn.replace(",", " ").split()   # komma eller mellomrom (22.12.2026: mellomrom stoppet en utlegging)
    liste = [f for f in KART["funksjoner"] if f["slug"] in onsket]
    ukjent = sorted(set(onsket) - {f["slug"] for f in liste})
    if ukjent:
        sammendrag(f"::error title=Edge-utlegg::Står ikke i supabase/edge-kart.json: {', '.join(ukjent)}")
        return 1
    if not TOKEN:
        sammendrag("::error title=Edge-utlegg::SUPABASE_ACCESS_TOKEN mangler.")
        return 1
    mal = pathlib.Path(tempfile.mkdtemp())
    for f in liste:
        if last_ned(f["slug"], mal).returncode == 0:
            for p in filer_i(f):
                u = mal / "supabase" / "functions" / f["slug"] / p.relative_to(ROT / f["mappe"])
                if u.exists() and not lik_kode(u.read_text(errors="ignore"), p.read_text(errors="ignore")):
                    print(f"[{f['slug']}/{p.name}] før utlegg – {forste_forskjell(u.read_text(errors='ignore'), p.read_text(errors='ignore'))}")
    return legg_ut(liste)


def finnes(sha):
    """Har vi commiten (henter den ved behov)? Grunn historikk og force-push kan mangle den."""
    git = ["git", "-C", str(ROT)]
    if subprocess.run(git + ["cat-file", "-e", sha + "^{commit}"], capture_output=True).returncode == 0:
        return True
    return subprocess.run(git + ["fetch", "--depth=1", "origin", sha], capture_output=True).returncode == 0


def sist_utlagt():
    """Commiten til forrige vellykkede utlegging ved push. GitHub beholder bare én ventende kjøring, så den midterste av
    tre tette pusher blir avbrutt: sammenlignes det bare med «før», legges den aldri ut (funn 25.12.2026)."""
    if not os.environ.get("GH_TOKEN"):
        return None
    r = subprocess.run(["gh", "api", f"repos/{os.environ.get('GITHUB_REPOSITORY', 'torsparhell/kal-pdabl66y')}/actions/workflows/"
                        "edge-utlegg.yml/runs?branch=main&event=push&status=success&per_page=1",
                        "--jq", ".workflow_runs[0].head_sha // empty"], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 and r.stdout.strip() else None


def utlegg(for_sha, etter_sha):
    forrige = sist_utlagt()
    if forrige and finnes(forrige):
        for_sha = forrige
    elif forrige is None and os.environ.get("GH_TOKEN"):
        print("::warning title=Edge-utlegg::Fant ikke forrige utlegging – sammenligner bare med denne pushen.")
    liste = endrede(for_sha, etter_sha)
    if liste is None and for_sha.strip("0"):
        # Hent «før»-commiten og prøv igjen (grunn historikk, force-push)
        subprocess.run(["git", "-C", str(ROT), "fetch", "--depth=1", "origin", for_sha], capture_output=True)
        liste = endrede(for_sha, etter_sha)
    if liste is None:
        # Rødt, ikke stille grønt: repoet og det som kjører kan ellers stå ulikt uten at noen ser det (gjennomgang 21.12.2026)
        sammendrag(f"::error title=Edge-utlegg::Fant ikke {for_sha[:7]} i historikken – ingenting lagt ut. Kjør workflowen for hånd "
                   "med feltet «funksjoner», eller «kontroll» for å se hva som er ulikt.")
        return 1
    if not liste:
        sammendrag("Ingen Edge-funksjoner i kartet er endret i denne pushen.")
        return 0
    navn = ", ".join(f["slug"] for f in liste)
    if not TOKEN:
        sammendrag(f"::warning title=Edge-utlegg::SUPABASE_ACCESS_TOKEN mangler. IKKE lagt ut: {navn}. Legg dem ut for hånd (deploy_edge_function).")
        return 0
    return legg_ut(liste)


def legg_ut(liste):
    feil = []
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as t:
        mal = pathlib.Path(t)
        for f in liste:
            kopier(f, mal)
            # --yes: CLI-en spør ellers om bekreftelse og gjør ingenting uten terminal (første forsøk 12.12.2026).
            kommando = ["supabase", "functions", "deploy", f["slug"], "--project-ref", REF, "--yes"]
            if not f["verify_jwt"]:
                kommando.append("--no-verify-jwt")
            r = subprocess.run(kommando, cwd=mal, capture_output=True, text=True)
            if r.returncode == 0:
                sammendrag(f"Lagt ut: {f['slug']} (fra {f['mappe']})")
            else:
                feil.append(f["slug"])
                sammendrag(f"::error title=Edge-utlegg {f['slug']}::{((r.stdout or '') + ' ' + (r.stderr or '')).strip()[-900:]}")
    if feil:
        sammendrag(f"FEILET: {', '.join(feil)} – det som kjører er IKKE likt repoet for disse.")
        return 1
    return 0


def lik_kode(a, b):
    """Samme kode selv om linjeskift, innrykk, hermetegn og komma foran sluttparentes er ulike.
    Nedlastingen fra Supabase formaterer koden på nytt, så ren tekstsammenligning sa at alle 23 var ulike (12.12.2026)."""
    import re
    def norm(t):
        t = re.sub(r"\s+", "", t).replace("'", '"').replace("`", '"')
        return re.sub(r"[,;](?=[)\]}])", "", t).replace(";", "")
    return norm(a) == norm(b)


def forste_forskjell(a, b):
    import re
    na, nb = re.sub(r"\s+", "", a), re.sub(r"\s+", "", b)
    i = next((k for k in range(min(len(na), len(nb))) if na[k] != nb[k]), min(len(na), len(nb)))
    return f"ute: …{na[max(0, i - 40):i + 60]}… | repo: …{nb[max(0, i - 40):i + 60]}…"


def last_ned(slug, mal):
    """Prøver først uten Docker (--use-api gir kilden slik den ble lagt ut), ellers standardmåten."""
    for ekstra in (["--use-api"], []):
        r = subprocess.run(["supabase", "functions", "download", slug, "--project-ref", REF, *ekstra], cwd=mal, capture_output=True, text=True)
        if r.returncode == 0:
            return r
    return r


def kontroll():
    if not TOKEN:
        sammendrag("::error title=Edge-kontroll::SUPABASE_ACCESS_TOKEN mangler.")
        return 1
    ulike, like, borte = [], [], []
    # Ingen opprydding: CLI-en laster ned via Docker, så filene eies av root og kan ikke slettes (kjøringen 12.12 feilet slik).
    for f in KART["funksjoner"]:
        mal = pathlib.Path(tempfile.mkdtemp())   # egen mappe per funksjon, så delte filer ikke blandes
        r = last_ned(f["slug"], mal)
        ute = mal / "supabase" / "functions" / f["slug"]
        if r.returncode != 0 or not ute.exists():
            borte.append(f"{f['slug']}: {(r.stderr or r.stdout).strip()[-200:]}")
            continue
        kilde = ROT / f["mappe"]
        forskjell = []
        for p in filer_i(f):
            u = ute / p.relative_to(kilde)
            if not u.exists():
                forskjell.append(f"{p.name} finnes bare i repoet")
            elif not lik_kode(u.read_text(errors="ignore"), p.read_text(errors="ignore")):
                if len(ulike) < 3:
                    print(f"[{f['slug']}/{p.name}] første forskjell – {forste_forskjell(u.read_text(errors='ignore'), p.read_text(errors='ignore'))}")
                d = subprocess.run(["diff", "-u", str(u), str(p)], capture_output=True, text=True).stdout.splitlines()
                pluss = sum(1 for l in d if l.startswith("+") and not l.startswith("+++"))
                minus = sum(1 for l in d if l.startswith("-") and not l.startswith("---"))
                forskjell.append(f"{p.name}: repoet har {pluss} linjer som ikke er ute, ute har {minus} linjer som ikke er i repoet")
        # Delte mapper (25.12.2026). Bare filer nedlastingen faktisk har med: den tar ikke nødvendigvis med alle.
        for p, rel in delte_filer(f):
            u = mal / "supabase" / "functions" / rel
            if u.exists() and not lik_kode(u.read_text(errors="ignore"), p.read_text(errors="ignore")):
                forskjell.append(f"{rel} (delt) er ulik")
        (ulike if forskjell else like).append((f["slug"], forskjell))
    r = subprocess.run(["supabase", "functions", "list", "--project-ref", REF, "-o", "json"], capture_output=True, text=True)
    sammendrag(f"## Edge-kontroll\nLike: {len(like)} · ulike: {len(ulike)} · fikk ikke hentet: {len(borte)}\n")
    for slug, forskjell in ulike:
        sammendrag(f"- **{slug}** er ulik: " + "; ".join(forskjell))
    for b in borte:
        sammendrag(f"- fikk ikke hentet {b}")
    try:
        ute = {x.get("slug") or x.get("name") for x in json.loads(r.stdout)}
        kjent = {f["slug"] for f in KART["funksjoner"]}
        ukjent = sorted(s for s in ute - kjent if s and not s.startswith("vaner-"))
        if ukjent:
            sammendrag("- Ligger ute uten kilde i kartet: " + ", ".join(ukjent))
    except Exception:
        pass
    if ulike or borte:     # rødt, ellers ser ingen at det som kjører er ulikt repoet
        sammendrag("::error title=Edge-kontroll::Repoet og det som kjører er ikke likt – se sammendraget.")
        return 1
    return 0


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["utlegg"] and len(a) == 3:
        sys.exit(utlegg(a[1], a[2]))
    if a[:1] == ["navn"] and len(a) == 2:
        sys.exit(utlegg_navn(a[1]))
    if a[:1] == ["kontroll"]:
        sys.exit(kontroll())
    print(__doc__)
    sys.exit(2)
