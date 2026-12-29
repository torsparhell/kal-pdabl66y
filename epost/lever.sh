#!/bin/bash
# Legger svarene på grenen lokal-koder-svar, så de aldri går tapt om jobben stoppes.
set -e; S="$RUNNER_TEMP/svar-$GITHUB_RUN_ID-$1"; H="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')"
git -c credential.helper= clone -q --depth 1 -b lokal-koder-svar "https://github.com/$GITHUB_REPOSITORY" "$S"
mkdir -p "$S/epost" && cp ut/*.json "$S/epost/" && cd "$S" && git add . && git -c user.name=lokal-koder -c user.email=lokal-koder@users.noreply.github.com commit -qm "Svar: e-post $1 [skip ci]"
git -c credential.helper= -c http.extraheader="$H" push -q origin HEAD:lokal-koder-svar
