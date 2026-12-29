"""Hva andre apper på telefonen kan åpne i Hjem (også det React Native-pakkene legger til): apent.py <sammenslått AndroidManifest.xml>.
Stopper når noe nytt er åpnet uten at andre apper må ha en tillatelse for det."""
import sys, xml.etree.ElementTree as ET
A = "{http://schemas.android.com/apk/res/android}"
KJENT = {"no.sparhell.hjem.MainActivity"}
nye = []
for x in ET.parse(sys.argv[1]).getroot().find("application"):
    if x.tag not in ("activity", "activity-alias", "service", "receiver", "provider") or x.get(A + "exported") != "true": continue
    navn, krav = x.get(A + "name"), x.get(A + "permission")
    print("Åpen:", x.tag, navn, "krever " + krav if krav else "for alle")
    if not krav and navn not in KJENT: nye.append(navn)
if nye: sys.exit("::error::Åpent for andre apper: " + ", ".join(nye))
