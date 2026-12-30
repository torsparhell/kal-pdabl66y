#!/usr/bin/env python3
"""Slår på «Associated Domains» hos Apple for appen som bygges (29.12.2026).

Trengs for passkey og for at Passord-appen skal kjenne igjen innloggingen i alle Tors apper. Appene som skal ha det, står i
supabase/apple-app-site-association.json. Andre apper hoppes over. Stopper aldri bygget av seg selv.
Bruk: domenekobling.py <app-mappe>   (KEY_PATH, ASC_KEY_ID og ASC_ISSUER_ID i miljøet)
"""
import json, os, pathlib, sys, time, urllib.error, urllib.request

ROT = pathlib.Path(__file__).resolve().parents[2]


def bundle_id(app):
    navn = app.rsplit("-", 1)[0]
    ider = json.loads((ROT / "supabase/apple-app-site-association.json").read_text())["webcredentials"]["apps"]
    b = "no.sparhell." + navn
    return b if any(i.split(".", 1)[1] == b for i in ider) else None


def main():
    b = bundle_id(sys.argv[1])
    if not b:
        print("Appen har ingen innlogging med passkey – ingenting å gjøre")
        return
    import jwt
    na = int(time.time())
    tok = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": na, "exp": na + 600, "aud": "appstoreconnect-v1"},
                     open(os.environ["KEY_PATH"]).read(), algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]})
    h = {"Authorization": f"Bearer {tok}", "Content-Type": "application/json"}
    rot = "https://api.appstoreconnect.apple.com/v1/"

    def kall(metode, sti, kropp=None):
        r = urllib.request.Request(rot + sti, data=json.dumps(kropp).encode() if kropp else None, headers=h, method=metode)
        return json.load(urllib.request.urlopen(r, timeout=30))

    # filter[identifier] treffer også lengre ID-er (.widgets): velg den som er helt lik
    rad = next((d for d in kall("GET", "bundleIds?limit=200&filter[identifier]=" + b)["data"] if d["attributes"]["identifier"] == b), None)
    if not rad:
        print(f"::warning::Fant ikke {b} hos Apple")
        return
    try:
        kall("POST", "bundleIdCapabilities", {"data": {"type": "bundleIdCapabilities", "attributes": {"capabilityType": "ASSOCIATED_DOMAINS"},
             "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": rad["id"]}}}}})
        print("Associated Domains slått på:", b)
    except urllib.error.HTTPError as e:
        print(f"Associated Domains var på fra før: {b}" if e.code == 409 else f"::warning::Associated Domains {b}: {e.code} {e.read().decode()[:300]}")


if __name__ == "__main__":
    main()
