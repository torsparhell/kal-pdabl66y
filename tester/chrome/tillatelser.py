"""Bruker Tors verktøy et chrome-API som manifestet ikke har bedt om? Uten tillatelsen er API-et udefinert, og koden stopper uten et ord.
OG: «alarms» skal ALDRI stå i butikkens manifest (chrome/BUTIKK.md, 15.12.2026: den stoppet publiseringen av 0.6.4–0.6.8). Den trengs bare
i utviklerkopien, og utviklerkopi.py legger den til der. Funnet gj-oppsett-chrome-alarms (25.12.2026) var derfor feil; 26.12.2026 ble
tillatelsen lagt inn ved en feil og tatt ut igjen før noe ble lastet opp. Denne prøven stopper begge feilene.
python3 tester/chrome/tillatelser.py – leser bare filene, trenger verken Chrome eller nett."""
import json, pathlib, re, sys

UTV = pathlib.Path(__file__).parents[2] / 'chrome'
# API-er som bare finnes når tillatelsen med samme navn står i manifestet. (tabs, runtime, action, management.getSelf og i18n trenger ingen.)
KREVER = {'alarms', 'storage', 'scripting', 'offscreen', 'notifications', 'contextMenus', 'cookies', 'downloads', 'history', 'bookmarks',
          'webRequest', 'webNavigation', 'declarativeNetRequest', 'idle', 'identity', 'sidePanel', 'tts', 'topSites', 'sessions', 'tabGroups',
          'nativeMessaging', 'clipboardRead', 'debugger', 'pageCapture', 'tabCapture', 'power', 'proxy', 'privacy', 'search', 'readingList'}


BARE_UTVIKLERKOPI = {'alarms'}   # legges til av chrome/utviklerkopi.py, aldri i butikkens manifest


def mangler(manifest, kilder, ekstra=()):
    har = set(manifest.get('permissions') or []) | set(manifest.get('optional_permissions') or []) | set(ekstra)
    ut = {}
    for navn, tekst in kilder.items():
        tekst = re.sub(r'^\s*//[^\n]*', '', tekst, flags=re.M)
        for api in set(re.findall(r'\bchrome\.(\w+)\b', tekst)) & KREVER - har:
            ut.setdefault(api, []).append(navn)
    return ut


if __name__ == '__main__':
    feil = 0

    def sjekk(navn, fikk, ventet):
        global feil
        feil += fikk != ventet
        print(f"{'✓' if fikk == ventet else '✗'} {navn}" + ('' if fikk == ventet else f': fikk {fikk}, ventet {ventet}'))
    sjekk('kjenner igjen et API uten tillatelse', mangler({'permissions': ['storage']}, {'a.js': 'chrome.alarms.create("x"); chrome.storage.local.get()'}), {'alarms': ['a.js']})
    sjekk('kommentarer teller ikke', mangler({'permissions': []}, {'a.js': '  // chrome.alarms brukes ikke\nchrome.tabs.query({})'}), {})
    kilder = {str(f.relative_to(UTV).as_posix()): f.read_text(encoding='utf-8', errors='replace') for f in UTV.rglob('*.js') if 'vendor' not in f.parts}
    manifest = json.loads((UTV / 'manifest.json').read_text(encoding='utf-8'))
    kopi = (UTV / 'utviklerkopi.py').read_text(encoding='utf-8')
    lagt_til = {a for a in BARE_UTVIKLERKOPI if f'm["permissions"].append("{a}")' in kopi}
    sjekk('Tors verktøy: alle API-ene koden bruker, står i manifestet eller legges til i utviklerkopien', mangler(manifest, kilder, lagt_til), {})
    sjekk('butikkens manifest har ikke alarms (stopper publiseringen)', sorted(BARE_UTVIKLERKOPI & set(manifest.get('permissions') or [])), [])
    bak = re.sub(r'^\s*//[^\n]*', '', kilder['bakgrunn.js'], flags=re.M)
    sjekk('chrome.alarms brukes bare i utviklerkopien (etter sjekken av installType)',
          'chrome.alarms' not in bak.split("installType !== 'development'")[0] and {n for n, t in kilder.items() if 'chrome.alarms' in t} == {'bakgrunn.js'}, True)
    print(f'{feil} feil')
    sys.exit(1 if feil else 0)
