"""Lar biblioteket kjøre kode som er hentet over nett. Kjøres av bygg.sh etter «expo prebuild».
Malen fra expo-brownfield bruker alltid koden som fulgte med appen. Stopper hvis malen har endret seg."""
import pathlib, sys

mappe = pathlib.Path("ios/HjemRNBibliotek")


def bytt(fil, gammel, ny):
    p = mappe / fil
    t = p.read_text()
    if t.count(gammel) != 1:
        sys.exit(f"::error::{fil}: fant ikke stedet som skal tilpasses. Malen i expo-brownfield er endret.")
    p.write_text(t.replace(gammel, ny))


bytt("ReactNativeHostManager.swift", "  private var reactNativeDelegate:", f'''  /// Det som ikke kan endres over nett. Hentet kode må være laget for den samme.
  @objc public static let motor = "{sys.argv[1]}"
  /// Kode hentet over nett. nil = den som fulgte med appen.
  @objc public static var kode: URL?

  private var reactNativeDelegate:''')
bytt("ReactNativeDelegate.swift", "      let frameworkBundle = Bundle(for", "      if let kode = ReactNativeHostManager.kode { return kode }\n      let frameworkBundle = Bundle(for")
