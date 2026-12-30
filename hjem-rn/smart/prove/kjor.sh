#!/bin/bash
# Prøver reglene, regissørens format og Edge-funksjonen hjem-regi med etterlignede svar. Uten nett og nøkler.
#   hjem-rn/smart/prove/kjor.sh   (trenger node_modules i hjem-rn). Databasen: bash supabase/tester/hjem-ki/kjor.sh
set -euo pipefail
cd "$(dirname "$0")"; RN="$PWD/../.."; ROT="$RN/.."; UT=$(mktemp -d); trap 'rm -rf "$UT"' EXIT
F="$ROT/supabase/functions"
mkdir -p "$UT/k/smart/regi" "$UT/k/smart/prove" "$UT/k/fliser" "$UT/k/hjem-regi" "$UT/k/_hjemki" "$UT/k/regi"
cp ../{kort,motor,blanding,regler,kjente,nye,loft}.ts "$UT/k/smart/"; mkdir -p "$UT/k/smart/motiver"; cp ../motiver/velg.ts "$UT/k/smart/motiver/"; cp ../regi/regi.ts "$UT/k/smart/regi/"; cp ../regi/regi.ts "$UT/k/regi/"; cp prove.ts "$UT/k/smart/prove/"
cp "$RN"/fliser/{data,vask,typer,loft-regn,nyregn,mine,utsatt-regn}.ts "$UT/k/fliser/"; mkdir -p "$UT/k/fliser/kjente2" "$UT/k/telefon"; cp "$RN"/fliser/kjente2/{utsnitt,bildevalg}.ts "$UT/k/fliser/kjente2/"; cp "$RN"/telefon/prov.ts "$UT/k/telefon/"
{ echo '// @ts-nocheck'; sed 's/^const fetch = /const fetch_ = /; s/^const _fetch.*$/const _fetch: any = (...a: any[]) => (globalThis as any).fetch(...a);/' "$F/_hjemki/ki.ts"; } > "$UT/k/_hjemki/ki.ts"
{ echo '// @ts-nocheck'; echo 'const createClient: any = (_u: any, n: any) => ({ rpc: (navn: string, p: any) => (globalThis as any).rpc(navn, p, n) });'; sed -e '/npm:@supabase/d' -e 's#/ki.ts"#/ki"#; s#/regi.ts"#/regi"#' "$F/hjem-regi/index.ts"; } > "$UT/k/hjem-regi/index.ts"
ln -s "$RN/node_modules" "$UT/node_modules"
node "$RN/node_modules/typescript/bin/tsc" --outDir "$UT/js" --rootDir "$UT/k" --module commonjs --target es2022 --strict --jsx react-jsx --skipLibCheck --esModuleInterop --ignoreConfig --ignoreDeprecations 6.0 --types node,react "$UT/k/smart/prove/prove.ts" "$UT/k/hjem-regi/index.ts"
TZ=Europe/Oslo NODE_PATH="$RN/node_modules" node "$UT/js/smart/prove/prove.js"
