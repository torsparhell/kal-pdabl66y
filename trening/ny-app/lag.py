#!/usr/bin/env python3
"""Lager skallet til en app til Elisabeth: reserven som ligger klar, eller en hun har bestilt (23.12.2026).   python3 trening/ny-app/lag.py e1

Skal den ta over en tom app som alt ligger i Google Play (for eksempel en ledig venneapp): lag.py e2 no.sparhell.app04

Tøm et skall etter helhetstesten, så det kan brukes igjen: lag.py e5 --paa-nytt (samme pakkenavn som før)

Lager <nøkkel>-android/ og .github/workflows/<nøkkel>-android.yml. Ingen lister skal endres: chatten, byggejobben og databasen henter
appene fra tabellen elisabeth_apper, og sjekkene kjenner igjen e<tall>-android. Gradle-filene og workflowen kommer fra Mat, så rettinger
der følger med til neste app. Oppskriften på resten står i README.md ved siden av."""
import datetime, os, pathlib, re, shutil, sys, tempfile

HER, ROT = pathlib.Path(__file__).resolve().parent, pathlib.Path(__file__).resolve().parents[2]


def bytt(t, a):
    """Mat → nøkkelen, i alle former (mat-android, MAT_KEYSTORE, Mat.aab, no.sparhell.mat)."""
    A = a.upper()
    t = re.sub(r"\bMAT_", f"{A}_", t)
    return re.sub(r"\bMat\b", A, re.sub(r"\bmat\b", a, t))


def en(t, fra, til):
    if t.count(fra) != 1:
        sys.exit(f"Mat er endret: fant ikke «{fra[:60]}» nøyaktig én gang. Rett lag.py.")
    return t.replace(fra, til)


def lag(a, ut, pakke=None):
    """Alt lages i en midlertidig mappe ved siden av, og flyttes på plass når det er helt ferdig. Et avbrudd etterlater aldri en halv app."""
    if not re.fullmatch(r"e[1-9][0-9]{0,2}", a):
        sys.exit("Nøkkelen er e og et tall (select * from elisabeth_skall_nytt();)")
    ferdig = ut / f"{a}-android", ut / f".github/workflows/{a}-android.yml"
    if any(p.exists() for p in ferdig):
        sys.exit(f"{a} finnes alt")
    ferdig[1].parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=f".lager-{a}-", dir=ut) as tmp:
        app, wf = bygg(a, pathlib.Path(tmp))
        if pakke:   # tar over en tom app som alt ligger i Google Play (28.12.2026). Alt annet heter fortsatt etter nøkkelen.
            g, r = app / "app/build.gradle.kts", app / "README.md"
            g.write_text(en(g.read_text(encoding="utf-8"), f'applicationId = "no.sparhell.{a}"', f'applicationId = "{pakke}"'), encoding="utf-8")
            wf.write_text(en(wf.read_text(encoding="utf-8"), f"packageName: no.sparhell.{a}\n", f"packageName: {pakke}\n"), encoding="utf-8")
            r.write_text(en(r.read_text(encoding="utf-8"), f"- Pakkenavn `no.sparhell.{a}` (kan aldri endres).", f"- Pakkenavn i Google Play `{pakke}` (kan aldri endres; appen tok over en tom venneapp). I koden heter pakka `no.sparhell.{a}`."), encoding="utf-8")
        os.rename(app, ferdig[0])
        try:
            os.rename(wf, ferdig[1])
        except BaseException:
            shutil.rmtree(ferdig[0]); raise
    return ferdig


def bygg(a, ut):
    app, wf, mat = ut / f"{a}-android", ut / f"{a}-android.yml", ROT / "mat-android"
    shutil.copytree(HER / "mal", app)
    for d in ("main", "test"):
        kilde = app / f"app/src/{d}/java"
        filer = list(kilde.iterdir()); pakke = kilde / "no/sparhell" / a; pakke.mkdir(parents=True)
        for f in filer:
            f.rename(pakke / f.name)
    dato = datetime.date.today().strftime("%d.%m.%Y")
    for f in app.rglob("*"):
        if f.suffix in (".kt", ".json"):
            f.write_text(f.read_text(encoding="utf-8").replace("APPID", a).replace("DATO", dato), encoding="utf-8")

    for f in ("build.gradle.kts", "settings.gradle.kts", "gradle.properties", ".gitignore"):
        (app / f).write_text(bytt((mat / f).read_text(encoding="utf-8"), a), encoding="utf-8")
    g = bytt((mat / "app/build.gradle.kts").read_text(encoding="utf-8"), a)
    g = "".join(l for l in g.splitlines(True) if "camera" not in l and "zxing" not in l and "ZXing" not in l)
    g, n = re.subn(r'versionName = "[^"]+"', 'versionName = "0.1.0"', g)
    if n != 1:
        sys.exit("Fant ikke versionName i Mat")
    (app / "app/build.gradle.kts").write_text(g, encoding="utf-8")
    (app / "app/proguard-rules.pro").write_text("# Arbeiderne er registrert i WorkManager og beholdes.\n-keep class * extends androidx.work.ListenableWorker { <init>(...); }\n", encoding="utf-8")

    w = (ROT / ".github/workflows/mat-android.yml").read_text(encoding="utf-8")
    w = f"# Bygger Android-appen no.sparhell.{a} som AAB-fil til Google Play. Laget av trening/ny-app/lag.py etter mat-android.yml.\n" + w.split("\n", 1)[1]
    # Sendes til Google Play bare når kjøringen er startet med valget «send» (Tor 23.12.2026). Byggejobben velger det selv (trening/agent/bygg.sh).
    w = re.sub(r"# Google Play: første versjon lastes opp.*?\n(?=\nname:)", "# Google Play: sendes til intern testing bare når kjøringen startes med valget «Send til intern testing i Google Play».\n", w, count=1, flags=re.S)
    w = re.sub(r"(\nname: [^\n]+)\n", lambda m: m[1] + "\nrun-name: \"" + m[1][7:] + "${{ inputs.send && ' → Google Play' || '' }}\"\n", w, count=1)
    w = en(w, "  workflow_dispatch:\n", "  workflow_dispatch:\n    inputs:\n      send: { description: \"Send til intern testing i Google Play\", type: boolean, default: false }\n")
    w = en(w, "  group: mat-android-${{ github.ref }}\n", "  group: mat-android-${{ github.ref }}${{ inputs.send && '-send' || '' }}\n")  # en vanlig push avbryter aldri en sending
    w = en(w, "når repo-variabelen PLAY_MAT er «ja» og nøkkelen finnes.\n      # Krever at appen er laget i Play Console og at første versjon er lastet opp for hånd.", "når det er valgt ved start. Krever at appen er laget i Play Console.")
    w = en(w, "${{ vars.PLAY_MAT || 'ja' }}", "${{ inputs.send && 'ja' || 'nei' }}")
    w = en(w, """          else echo "::notice::PLAY_MAT er ikke «ja» (eller nøkkelen mangler) – lastes ikke opp til Google Play, bare lagt ut som release."; fi
""", """          elif [ "$SKRUDD_PAA" = "ja" ]; then echo "::error::Nøkkelen til Google Play mangler. Ingenting er sendt."; exit 1
          else echo "::notice::Ikke valgt å sende til Google Play – bare lagt ut som release."; fi
""")
    w = en(w, "          gradle --no-daemon bundleRelease", '          echo "FRA_MINUTT=$(( $(date +%s) / 60 ))" >> "$GITHUB_ENV"  # versjonskoden er minutter siden 1970, så denne utgaven har minst dette\n          gradle --no-daemon bundleRelease')
    w = en(w, "      - name: Slett nøkkelen\n", """      # Google svarer selv på hva som ligger der, så «grønt» betyr at utgaven er ute (trening/ny-app/play_spor.py).
      - name: Se at utgaven ligger i intern testing
        if: env.TIL_PLAY == 'ja'
        env:
          PLAY_SERVICE_ACCOUNT_JSON: ${{ secrets.PLAY_SERVICE_ACCOUNT_JSON }}
        run: python3 trening/ny-app/play_spor.py mat "$FRA_MINUTT"

      - name: Slett nøkkelen
""")
    wf.write_text(bytt(w, a), encoding="utf-8")

    A = a.upper()
    (app / "KVALITET.md").write_text(f"""# Kvalitetssjekk før en ny versjon

Følg `vaner-android/KVALITET.md` punkt for punkt. Funksjonstestene ligger i `app/src/test/java/no/sparhell/{a}/Funksjonstester.kt` og trykker
seg gjennom `NyApp()`. De er sperre i `.github/workflows/{a}-android.yml`: fjern eller svekk aldri en test for å få et bygg gjennom.
""", encoding="utf-8")
    (app / "README.md").write_text(f"""# {a} (Android) – en av Elisabeths apper

- Pakkenavn `no.sparhell.{a}` (kan aldri endres). Navnet hun ser, står bare i `app_navn` i `app/src/main/res/values/verdier.xml`.
- Workflow `.github/workflows/{a}-android.yml`: funksjonstester som sperre, signert AAB (`{A}.aab`), intern testing når kjøringen startes med valget «Send til intern testing i Google Play» (byggejobben gjør det selv).
- Fellesmodul `../elisabeth-felles/`: chat, innlogging, tema, oppdatering, varsler, krasj og feilbanner. Bruk den, lag ikke egne kopier.
- Skallet er en tom app som viser hvor langt den er kommet (`Startskjerm` i fellesmodulen), med innstillinger og Claude-chatten. Første utgave med innhold bytter det ut. Ikonet lages av `trening/ny-app/ikon.py`. Innholdet bygges ut fra det hun ber om.
- Lagring: `trening_data` med `app = '{a}'`, låst til henne. Gjør det som `Sky.kt` og `Modell.kt` i `symptomer-android/`: kopi på telefonen, fletting
  mellom telefoner, `AppInfo.harUlagret`, `sendNaa`, `vedNyBruker` og `vedUtlogging`, og «Slett alle dataene mine» i Innstillinger.
- Personvern: `Skjul.iDenneAppen` og `SkjulForSkjermbilde` fjernes aldri. Ingenting hun har skrevet eller lagt inn, skal i repoet.
""", encoding="utf-8")
    return app, wf


def paa_nytt(a, ut):
    """Bytter appen tilbake til det tomme skallet. Pakkenavnet i Google Play beholdes. Den gamle fjernes først når den nye er laget."""
    app, wf = ut / f"{a}-android", ut / f".github/workflows/{a}-android.yml"
    m = re.findall(r'^\s*applicationId = "(no\.sparhell\.[a-z][a-z0-9]*)"', (app / "app/build.gradle.kts").read_text(encoding="utf-8"), re.M)
    if len(m) != 1:
        sys.exit("Fant ikke pakkenavnet")
    with tempfile.TemporaryDirectory(prefix=f".gammel-{a}-", dir=ut) as tmp:
        g = pathlib.Path(tmp); os.rename(app, g / "app"); os.rename(wf, g / "wf")
        try:
            return lag(a, ut, None if m[0] == f"no.sparhell.{a}" else m[0])
        except BaseException:
            shutil.rmtree(app, ignore_errors=True); wf.unlink(missing_ok=True); os.rename(g / "app", app); os.rename(g / "wf", wf); raise


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[2] == "--paa-nytt" and re.fullmatch(r"e[1-9][0-9]{0,2}", sys.argv[1]):
        for p in paa_nytt(sys.argv[1], ROT):
            print(p.relative_to(ROT))
        sys.exit()
    if len(sys.argv) not in (2, 3) or (len(sys.argv) == 3 and not re.fullmatch(r"no\.sparhell\.[a-z][a-z0-9]*", sys.argv[2])):
        sys.exit(__doc__)
    for p in lag(sys.argv[1], ROT, *sys.argv[2:]):
        print(p.relative_to(ROT))
    print("Neste steg står i trening/ny-app/README.md")
