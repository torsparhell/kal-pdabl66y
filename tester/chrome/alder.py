"""Aldersspørsmålet (chrome/moduler/alder.js) i ekte Chromium med oppdiktede sider.
python3 tester/chrome/alder.py – trenger playwright med chromium."""
import pathlib, sys
from playwright.sync_api import sync_playwright

KODE = (pathlib.Path(__file__).parents[2] / 'chrome/moduler/alder.js').read_text()
STUBB = """window.TV = { hent: async () => ({ 'tv.mas.alder': true }), nettsted: (h) => h, lytt: () => {} };"""

# (tekst i boksen, knapp, skal trykkes)
SIDER = [
    ('Er du over 18?', 'Ja', True),
    ('Are you over 18?', 'Yes', True),
    ('Du må være 18 år for å gå inn', 'Bekreft', True),
    ('This site is 18+', 'Enter', True),
    ('You must be at least 18 years old to view this', 'Continue', True),
    ('Denne siden er for deg som har fylt 18 år', 'Fortsett', True),
    ('Aldersgrense 18 år', 'Bekreft', True),
    ('Mature content', 'View', True),
    ('Velg svar', 'Ja, jeg er over 18', True),
    ('Oslo S – Bergen, avgang 18:25', 'Bekreft', False),
    ('Møte 18. januar. Vil du slette avtalen?', 'Fortsett', False),
    ('Totalt 18 500 kr', 'Bekreft', False),
    ('Du har valgt 18 varer', 'Fortsett', False),
    ('Leveres om over 18 dager', 'Bekreft', False),
    ('Vi har levert i over 18 år', 'Vis', False),
    ('Er du klar? Møtet starter 18.00', 'Ja', False),
    ('Temperaturen er +18 °C', 'Vis', False),
    ('18 + 25 = 43', 'Bekreft', False),
    ('Kampanjen gjelder under 18.12', 'Ja', False),
    ('Er du sikker på at du vil slette 18 filer?', 'Ja', False),
    ('Are you sure you want to delete 18 items?', 'Yes', False),
    ('You are about to send 21 emails', 'Continue', False),
    ('Er du klar for 21 dager?', 'Ja', False),
    ('Du må være rask: 18 plasser igjen', 'Bekreft', False),
    ('Kontoen er under 18 år gammel', 'Ja', False),
    ('Aldersgrense 18 år. Totalt 250 kr', 'Bekreft', False),
    ('You are 18-20 people', 'Confirm', False),
    ('You must be 18 to enter', 'Enter', True),
    ('Are you over the age of 18?', 'Yes', True),
    ('Are you 21 or older?', 'Yes', True),
    ('Er du 18 år eller eldre?', 'Ja', True),
    ('Har du fylt 18?', 'Ja', True),
    ('I am at least 18.', 'Confirm', True),
    ('Du må ha fylt 18 år for å se dette', 'Fortsett', True),
]

feil = 0
with sync_playwright() as p:
    b = p.chromium.launch()
    for tekst, knapp, skal in SIDER:
        s = b.new_page()
        s.set_content(f'<div><p>{tekst}</p><button onclick="window.trykt=1">{knapp}</button></div>')
        s.evaluate(STUBB)
        s.add_script_tag(content=KODE)
        s.wait_for_timeout(800)
        trykt = bool(s.evaluate('window.trykt || 0'))
        if trykt != skal:
            feil += 1
            print(f'FEIL: «{tekst}» + «{knapp}»: trykket={trykt}, skulle vært {skal}')
        s.close()
    b.close()
print(f'{len(SIDER)} sider, {feil} feil')
sys.exit(1 if feil else 0)
