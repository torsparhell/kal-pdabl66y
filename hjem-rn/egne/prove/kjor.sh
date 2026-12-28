#!/bin/bash
# Prøver skjemaet, regningen, malene og Edge-funksjonen hjem-flis med etterlignede svar. Uten nett og nøkler.
#   hjem-rn/egne/prove/kjor.sh            (trenger node_modules i hjem-rn)
#   SKRIV=1 hjem-rn/egne/prove/kjor.sh    lager eksempler.json på nytt
set -euo pipefail
cd "$(dirname "$0")"; HER="$PWD"; ROT="$HER/../../.."; UT=$(mktemp -d); trap 'rm -rf "$UT"' EXIT
TSC="$HER/../../node_modules/typescript/bin/tsc"
mkdir -p "$UT/k/_hjemki" "$UT/k/hjem-flis" "$UT/k/skjema" "$UT/k/egne/skjema" "$UT/k/egne/prove" "$UT/k/fliser"
cp ../skjema/skjema.ts "$UT/k/skjema/"; cp ../skjema/skjema.ts "$UT/k/egne/skjema/"; cp ../regn.ts ../maler.ts "$UT/k/egne/"; cp ../../fliser/data.ts ../../fliser/vask.ts "$UT/k/fliser/"; mkdir -p "$UT/k/telefon"; cp ../../telefon/prov.ts "$UT/k/telefon/"; cp prove.ts "$UT/k/egne/prove/"
{ echo '// @ts-nocheck'; echo 'const createClient: any = () => ({ rpc: async (n: string, p: any) => ({ data: n === '\''is_owner'\'' ? (globalThis as any).eier : (globalThis as any).ki(n, p) }) });'; sed -e '/npm:@supabase/d' -e 's#"../skjema/skjema.ts"#"../skjema/skjema"#; s#/ki.ts"#/ki"#' "$ROT/supabase/functions/hjem-flis/index.ts"; } > "$UT/k/hjem-flis/index.ts"
{ echo '// @ts-nocheck'; cat "$ROT/supabase/functions/_hjemki/ki.ts"; } > "$UT/k/_hjemki/ki.ts"
ln -s "$HER/../../node_modules" "$UT/node_modules"
node "$TSC" --outDir "$UT/js" --rootDir "$UT/k" --module commonjs --target es2022 --strict --skipLibCheck --esModuleInterop --ignoreConfig --ignoreDeprecations 6.0 --types node,react "$UT/k/egne/prove/prove.ts" "$UT/k/hjem-flis/index.ts"
EKSEMPLER="$HER/eksempler.json" TZ=Europe/Oslo NODE_PATH="$HER/../../node_modules" node "$UT/js/egne/prove/prove.js"
