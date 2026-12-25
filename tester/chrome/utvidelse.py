"""Hele Tors verktøy i ekte Chromium med oppdiktede sider på localhost (rettingene 25.12.2026):
faner (ramme, PDF/blob, tom fane), «Vis igjen», tekst i felt og gamle faner etter at utvidelsen er oppdatert.
python3 tester/chrome/utvidelse.py – trenger playwright med chromium. Sider utenfor localhost stenges."""
import http.server, pathlib, sys, tempfile, threading
from playwright.sync_api import sync_playwright

UTV = str(pathlib.Path(__file__).parents[2] / 'chrome')
SIDER = {
    '/faner': '''<a id="ramme" href="/tom" target="innhold">Meny</a><iframe name="innhold" src="about:blank"></iframe>
      <a id="ny" href="/tom" target="_blank">Ny fane</a>
      <button id="blob" onclick="window.r = window.open(window.URL.createObjectURL(new Blob(['x'], {type: 'text/plain'})))">Kvittering</button>
      <button id="tom" onclick="window.r = window.open('')">Skriv ut</button>
      <p id="hvorsomhelst" onclick="window.r = window.open('')">Reklamefelle</p>''',
    '/felt': '<textarea name="melding" style="width:300px;height:80px"></textarea><p id="utenfor">utenfor</p>',
    '/fjern': '<div id="mas" style="width:200px;height:60px">Oppdiktet mas</div><p>Tekst</p>',
    '/tom': 'ok',
}

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header('content-type', 'text/html; charset=utf-8')
        self.end_headers()
        self.wfile.write(SIDER.get(self.path, 'ok').encode())
    def log_message(self, *a): pass

tjener = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H)
threading.Thread(target=tjener.serve_forever, daemon=True).start()
BASE = f'http://127.0.0.1:{tjener.server_port}'
feil = []
def sjekk(navn, ok):
    print(('ok    ' if ok else 'FEIL  ') + navn)
    if not ok: feil.append(navn)

with sync_playwright() as p:
    c = p.chromium.launch_persistent_context(tempfile.mkdtemp(), channel='chromium', headless=True,
        args=[f'--disable-extensions-except={UTV}', f'--load-extension={UTV}',
              '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1'])
    sw = c.service_workers[0] if c.service_workers else c.wait_for_event('serviceworker')
    s = c.new_page()

    s.goto(BASE + '/faner'); s.wait_for_timeout(800)
    s.click('#ramme'); s.wait_for_timeout(500)
    sjekk('lenke til ramme bytter rammen', any(f.url.endswith('/tom') for f in s.frames))
    for knapp, skal in (('#blob', True), ('#tom', True), ('#hvorsomhelst', False)):
        s.wait_for_timeout(6000 if not skal else 100)
        s.evaluate('window.r = undefined'); for0 = len(c.pages)
        s.click(knapp); s.wait_for_timeout(700)
        sjekk(f'window.open {knapp}: {"åpner" if skal else "stoppes"}', (len(c.pages) > for0) == skal)
        for x in c.pages[for0:]: x.close()
        s.bring_to_front()

    f = c.new_page()
    f.goto(BASE + '/felt'); f.wait_for_timeout(800)
    f.fill('textarea', 'En lang oppdiktet tekst som skal tas vare på'); f.wait_for_timeout(1200)
    antall = lambda: sw.evaluate("async () => Object.keys(await chrome.storage.local.get(null)).filter(k => k.startsWith('tv-felt:')).length")
    sjekk('teksten er lagret', antall() == 1)
    f.reload(); f.wait_for_timeout(800)
    f.click('textarea'); f.wait_for_timeout(300); f.click('#utenfor'); f.wait_for_timeout(900)
    sjekk('to klikk sletter ikke den reddede teksten', antall() == 1)
    f.fill('textarea', 'En annen lang oppdiktet tekst i feltet'); f.wait_for_timeout(1000)
    f.fill('textarea', ''); f.click('#utenfor'); f.wait_for_timeout(1000)
    sjekk('tekst han selv tømmer, slettes', antall() == 0)

    v = c.new_page()
    v.goto(BASE + '/fjern'); v.wait_for_timeout(800)
    sw.evaluate("async () => { const [t] = await chrome.tabs.query({ active: true }); await chrome.tabs.sendMessage(t.id, { tv: 'fjern' }); }")
    v.wait_for_timeout(500)
    v.click('#mas', force=True); v.wait_for_timeout(300); v.keyboard.press('Enter'); v.wait_for_timeout(700)
    sjekk('fjernet er skjult', not v.is_visible('#mas'))
    sw.evaluate("() => chrome.storage.sync.set({ 'tv.fjern.sider': {} })"); v.wait_for_timeout(700)
    sjekk('«Vis igjen» viser det med en gang', v.is_visible('#mas'))

    s.bring_to_front(); s.wait_for_timeout(300)
    try: sw.evaluate('() => chrome.runtime.reload()')
    except Exception: pass
    s.wait_for_timeout(1500)
    for0 = len(c.pages)
    s.click('#ny'); s.wait_for_timeout(1200)
    sjekk('gammel fane etter oppdatering: lenken åpner', len(c.pages) > for0)
    c.close()

tjener.shutdown()
print(f'{len(feil)} feil')
sys.exit(1 if feil else 0)
