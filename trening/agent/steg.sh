#!/usr/bin/env bash
# Viser Elisabeth hvor langt første utgave av en app hun har bestilt, er kommet (23.12.2026).   steg.sh <app> <lages|kontroll|sendes>
# Bare e1, e2 …; de faste appene røres ikke. Bare til skjermen i den tomme appen: svikter det, går byggejobben videre.
[[ "${1:-}" =~ ^e[0-9]+$ ]] || exit 0
"$(dirname "$0")/trening.sh" steg "{\"app\":\"$1\",\"steg\":\"$2\"}" >/dev/null 2>&1 || true
