#!/usr/bin/env python3
"""Skjermbilde av en iPhone-app fra simulatoren, før push (Tor 25.12.2026). Bare når endringen synes på skjermen.

  Commit først, så:  python3 .github/scripts/skjermbilde.py <app>-ios      (venter på svaret, ca. 3–8 min)
  Bildet lagres i /tmp/skjerm-<app>.png – åpne det og se på det før du pusher til main.

Simulatoren er ikke innlogget. Viser bildet bare innlogging: lag en DEBUG-visning med oppdiktede data for startargumentet
«-skjermbilde» (mønster: brev-ios/Brev/Views/Lesertest.swift). Aldri ekte data – repoet er offentlig.
"""
import os, re, subprocess, sys, tempfile, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from prove import uten_skip_ci   # [skip ci] øverst ville stoppet workflowen

ROT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def git(*a):
    return subprocess.run(["git", "-C", ROT, *a], capture_output=True)


def main():
    app = sys.argv[1] if len(sys.argv) > 1 else ""
    if not re.fullmatch(r"[a-z0-9]+-ios", app):
        print(__doc__)
        sys.exit(2)
    os.chdir(ROT)
    sha = uten_skip_ci(git("rev-parse", "HEAD").stdout.decode().strip())
    ut = f"skjerm-ut/{sha}"
    p = git("push", "-q", "-f", "origin", f"{sha}:refs/heads/skjerm/{app}/{sha[:10]}")
    if p.returncode != 0:
        print("Fikk ikke pushet:", p.stderr.decode()[-300:])
        sys.exit(2)
    print(f"Skjermbilde bestilt for {app} ({sha[:7]}). Venter (høyst 25 min).", flush=True)
    for _ in range(75):
        time.sleep(20)
        if git("fetch", "-q", "origin", ut).returncode == 0:
            bilde = git("show", "FETCH_HEAD:skjerm.png").stdout
            fil = os.path.join(tempfile.gettempdir(), f"skjerm-{app}.png")
            with open(fil, "wb") as f:
                f.write(bilde)
            git("push", "-q", "origin", "--delete", ut, f"skjerm/{app}/{sha[:10]}")
            print("Bildet:", fil)
            return
    print("Ikke noe bilde etter 25 min. Se workflowen «Skjermbilde (simulator)», eller push som før.")
    sys.exit(2)


if __name__ == "__main__":
    main()
