#!/usr/bin/env python3
"""Hjemme i Release på iPad- og iPhone Duo-simulator etter hver sending (0.8.0 krasjet på iPaden 28.12.2026, bare iPhone var prøvd).

    python3 .github/scripts/hjem-ipad.py            prøver HEAD og venter på svaret (rundt 30 min)
    python3 .github/scripts/hjem-ipad.py --start    starter den og venter ikke. send.py gjør det etter pushen av hjem-ios.
    python3 .github/scripts/hjem-ipad.py --svar     bare svaret for HEAD, uten ny kjøring

0 = grønt, 1 = rødt, 2 = ikke noe svar. Er den samme commiten alt grønn, startes den ikke på nytt.
Prøven: hjem-vegg-prove.yml og .github/veggprove/."""
import json, os, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tegnsett  # noqa: E402,F401
from prove import uten_skip_ci  # noqa: E402

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
GREN = "veggprove/hjem"


def ut(*a):
    p = subprocess.run(a, capture_output=True, text=True)
    return p.stdout.strip() if p.returncode == 0 else ""


def siste(sha):
    r = json.loads(ut("gh", "run", "list", "--workflow", "hjem-vegg-prove.yml", "--commit", sha, "-L", "1", "--json", "databaseId,status,conclusion,url") or "[]")
    return r[0] if r else None


def main():
    sha = uten_skip_ci(ut("git", "rev-parse", "HEAD"))
    r = siste(sha)
    if "--svar" not in sys.argv and not (r and (r["status"] != "completed" or r["conclusion"] == "success")):
        gammel = r and r["databaseId"]
        if r:
            ut("gh", "run", "rerun", str(gammel))
        elif subprocess.run(["git", "push", "-q", "-f", "origin", f"{sha}:refs/heads/{GREN}"], capture_output=True).returncode:
            print("Fikk ikke pushet prøvegrenen")
            return 2
        if "--start" in sys.argv:
            return 0
        time.sleep(15)
    if "--start" in sys.argv:
        return 0   # går alt, eller er grønn fra før
    frist, sett = time.time() + (0 if "--svar" in sys.argv else 100 * 60), False
    while True:
        r = siste(sha)
        if r and not sett:
            sett = True
            print("iPad-prøven:", r["url"], flush=True)
        if r and r["status"] == "completed":
            break
        if time.time() > frist:
            return 2
        time.sleep(20)
    for l in ut("gh", "run", "view", str(r["databaseId"]), "--log").splitlines():
        t = l.split("Z ", 1)[-1]
        if t.startswith(("IPAD:", "KRASJ:", "Byggemaskin")) or "atal error:" in t or ": error:" in t:
            print(t[:900])
    return 0 if r["conclusion"] == "success" else 2 if r["conclusion"] == "cancelled" else 1


if __name__ == "__main__":
    sys.exit(main())
