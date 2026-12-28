"""Gjør en kopi av hjem-rn klar til Android-biblioteket. Kjøres av bygg.sh, alltid i kopien, aldri i repoet.
klargjor.py app            legger Android-delen i app.json
klargjor.py vert <motor>   etter «expo prebuild»: vår vertsklasse i stedet for malen. Stopper hvis malen har endret seg."""
import json, pathlib, re, sys

PAKKE = "no.sparhell.hjem.rn"
her = pathlib.Path(__file__).resolve().parent

if sys.argv[1] == "app":
    p = pathlib.Path("app.json")
    o = json.loads(p.read_text(encoding="utf-8"))
    e = o["expo"]
    e["android"] = {"package": PAKKE + ".vert"}
    e["plugins"] = [x for x in e.get("plugins", []) if (x[0] if isinstance(x, list) else x) != "expo-brownfield"]
    e["plugins"].append(["expo-brownfield", {"android": {
        "group": "no.sparhell.hjem", "libraryName": "hjemrn", "package": PAKKE, "version": "1.0.0",
        "publishing": [{"type": "localDirectory", "name": "lokal", "path": "artifacts/maven"}]}}])
    p.write_text(json.dumps(o, indent=2), encoding="utf-8")
elif sys.argv[1] == "vert":
    m = pathlib.Path("android/hjemrn/src/main/java") / PAKKE.replace(".", "/")
    maler = ["BrownfieldActivity.kt", "ReactNativeFragment.kt", "ReactNativeHostManager.kt", "ReactNativeViewFactory.kt"]
    if sorted(f.name for f in m.glob("*.kt")) != maler:
        sys.exit("::error::Malen i expo-brownfield er endret: " + ", ".join(sorted(f.name for f in m.glob("*"))))
    for f in maler:
        (m / f).unlink()
    (m / "HjemRN.kt").write_text((her / "HjemRN.kt").read_text(encoding="utf-8").replace("@MOTOR@", sys.argv[2]), encoding="utf-8")
    g = pathlib.Path("android/gradle.properties")
    t = g.read_text(encoding="utf-8")
    t = re.sub(r"(?m)^org\.gradle\.jvmargs=.*$", "org.gradle.jvmargs=-Xmx4g -XX:MaxMetaspaceSize=1g -Dfile.encoding=UTF-8", t)
    g.write_text(t + "\nandroid.minSdkVersion=26\n", encoding="utf-8")
else:
    sys.exit("app eller vert")
