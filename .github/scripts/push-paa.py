#!/usr/bin/env python3
"""Slår på «Push Notifications» hos Apple for en bundle-ID (Lokal KI, 1.1.2027), ellers avviser signeringen rettigheten.
Bruk: push-paa.py <bundle-ID>   (KEY_PATH, ASC_KEY_ID og ASC_ISSUER_ID i miljøet, som reserve.py)"""
import os, sys, urllib.error, urllib.parse
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from reserve import apple

b = sys.argv[1]
rad = next((d for d in apple("bundleIds?" + urllib.parse.urlencode({"filter[identifier]": b, "limit": 200}))["data"] if d["attributes"]["identifier"] == b), None)
if not rad:
    print(f"::warning::Fant ikke {b} hos Apple")
    sys.exit(0)
try:
    apple("bundleIdCapabilities", {"data": {"type": "bundleIdCapabilities", "attributes": {"capabilityType": "PUSH_NOTIFICATIONS"},
          "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": rad["id"]}}}}})
    print("Push Notifications slått på:", b)
except urllib.error.HTTPError as e:
    print(f"Push Notifications var på fra før: {b}" if e.code == 409 else f"::warning::Push Notifications {b}: {e.code} {e.read().decode()[:300]}")
