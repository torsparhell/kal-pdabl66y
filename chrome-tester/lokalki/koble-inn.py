# Kobler utvidelse.mjs inn i tjeneste.mjs. Bruk: python3 koble-inn.py mappe-med-tjeneste.mjs   (prøv på en kopi først)
# Stopper uten å skrive hvis et ankerpunkt ikke finnes nøyaktig en gang. Kan kjøres etter steg 5 sin koble-inn.py.
import sys, shutil, pathlib
mappe = pathlib.Path(sys.argv[1]); f = mappe / 'tjeneste.mjs'; t = f.read_text(encoding='utf-8')
if 'lagUtvidelse' in t: sys.exit('Alt koblet inn')
def bytt(gammel, ny):
    global t
    if t.count(gammel) != 1: sys.exit(f'Fant ikke ankeret en gang: {gammel[:60]}')
    t = t.replace(gammel, ny)
bytt("import { lagInkognito, TIMER } from './inkognito.mjs';", "import { lagInkognito, TIMER } from './inkognito.mjs';\nimport { lagUtvidelse } from './utvidelse.mjs';")
# Døra står FØR tilgang.kontroller, som ellers avviser utvidelsens Origin.
bytt("async function behandle(req, res) {\n", """const utvidelse = lagUtvidelse({ port: PORT, rot: R, Feil, somFeil, oppstart, lesKropp, json, modeller: () => KATALOG,
  erNedlastet, bareInkognito, lastet, medModell, strom, samle, lastUt, loggFeil });
async function behandle(req, res) {
  if (await utvidelse(req, res)) return;
""")
f.write_text(t, encoding='utf-8', newline='')
shutil.copy(pathlib.Path(__file__).parent / 'utvidelse.mjs', mappe)
print('Koblet inn')
