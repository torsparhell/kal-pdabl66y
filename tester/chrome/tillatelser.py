"""Bruker Tors verktøy et chrome-API som manifestet ikke har bedt om? (26.12.2026, funn gj-oppsett-chrome-alarms)
Uten tillatelsen er API-et udefinert, og koden stopper der uten et ord: utviklerkopien oppdaterte seg ikke selv fordi «alarms» manglet.
python3 tester/chrome/tillatelser.py – leser bare filene, trenger verken Chrome eller nett."""
import json, pathlib, re, sys

UTV = pathlib.Path(__file__).parents[2] / 'chrome'
# API-er som bare finnes når tillatelsen med samme navn står i manifestet. (tabs, runtime, action, management.getSelf og i18n trenger ingen.)
KREVER = {'alarms', 'storage', 'scripting', 'offscreen', 'notifications', 'contextMenus', 'cookies', 'downloads', 'history', 'bookmarks',
          'webRequest', 'webNavigation', 'declarativeNetRequest', 'idle', 'identity', 'sidePanel', 'tts', 'topSites', 'sessions', 'tabGroups',
          'nativeMessaging', 'clipboardRead', 'debugger', 'pageCapture', 'tabCapture', 'power', 'proxy', 'privacy', 'search', 'readingList'}


def mangler(manifest, kilder):
    har = set(manifest.get('permissions') or []) | set(manifest.get('optional_permissions') or [])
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
    sjekk('Tors verktøy: alle API-ene koden bruker, står i manifestet', mangler(json.loads((UTV / 'manifest.json').read_text(encoding='utf-8')), kilder), {})
    print(f'{feil} feil')
    sys.exit(1 if feil else 0)
