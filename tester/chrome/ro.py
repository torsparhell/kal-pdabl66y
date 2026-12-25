"""Ro sin rydding (ro-ios/Utvidelse/moduler/rydd.js) i Chromium med oppdiktede sider (rettingene 25.12.2026):
Googles innloggingsknapp står, og bokser du selv åpner eller skriver i, blir ikke skjult.
python3 tester/chrome/ro.py – trenger playwright med chromium."""
import pathlib, sys
from playwright.sync_api import sync_playwright

KODE = (pathlib.Path(__file__).parents[2] / 'ro-ios/Utvidelse/moduler/rydd.js').read_text()
STUBB = """window.RO = { STANDARD: {}, nettsted: (h) => h, pauset: () => false, juster: () => ({}), lytt: () => {},
  hent: async () => ({ innlogging: true, mas: true }), send: async () => ({ velgere: [] }), boble: () => () => {} };"""
BOKS = 'position:fixed;inset:10% 5%;background:#fff'
SIDE = f"""<button id="apne" onclick="document.getElementById('kurs').style.display='block'">Meld deg på</button>
<div id="kurs" style="display:none;{BOKS}">Meld deg på kurset <input><button onclick="this.parentElement.remove()">Lukk</button></div>
<div class="g_id_signin">Logg inn med Google</div><iframe src="about:blank#accounts.google.com/gsi/button"></iframe>"""
MAS = f'<div id="mas" style="{BOKS}">Meld deg på nyhetsbrevet <input><button>Ja takk</button></div>'
feil = 0
def sjekk(navn, ok):
    global feil
    print(('ok    ' if ok else 'FEIL  ') + navn)
    feil += not ok

with sync_playwright() as p:
    b = p.chromium.launch()
    def side(html):
        s = b.new_page()
        s.set_content(html)
        s.evaluate(STUBB)
        s.add_script_tag(content=KODE)
        s.wait_for_timeout(1500)
        return s
    s = side(SIDE)
    sjekk('Googles innloggingsknapp står', s.is_visible('.g_id_signin') and s.is_visible('iframe'))
    s.click('#apne'); s.wait_for_timeout(2000)
    sjekk('boksen han åpnet selv står', s.is_visible('#kurs'))
    s.fill('#kurs input', 'oppdiktet'); s.wait_for_timeout(5500)
    s.evaluate("document.body.append(document.createElement('div'))"); s.wait_for_timeout(1500)
    sjekk('den står fortsatt etter ny gjennomgang', s.is_visible('#kurs'))
    s = side(MAS)
    sjekk('boks ingen ba om skjules fortsatt', not s.is_visible('#mas'))
    b.close()
sys.exit(1 if feil else 0)
