"""Måler fart og ledig minne på MacBooken. Skriver bare tall. Sletter det den selv laster ned."""
import json, os, plistlib, re, shutil, subprocess, sys, tempfile, time, urllib.request
GB = 1024**3
def sh(*a, t=30):
    try: return subprocess.run(a, capture_output=True, text=True, timeout=t).stdout.strip()
    except Exception: return ""
def ledig():
    n = sh("sysctl", "-n", "hw.memsize", "kern.memorystatus_level").split()
    return round(int(n[0]) / GB * int(n[1]) / 100, 2)
def swap():
    m = re.search(r"used = ([\d.]+)M", sh("sysctl", "-n", "vm.swapusage")); return round(float(m[1]) / 1024, 2) if m else None
def ut(**d): print("MAAL " + json.dumps(d, ensure_ascii=False), flush=True)
p = os.path.expanduser("~/Library/LaunchAgents/no.sparhell.lokalki-hjelper.plist")
rot = os.path.dirname(plistlib.load(open(p, "rb"))["ProgramArguments"][1])
ll, wh, mod = (os.path.join(rot, x) for x in ("motor/llama/llama-server", "motor/whisper-server", "modeller"))
bygger = lambda: bool(sh("pgrep", "-x", "xcodebuild|swift-frontend"))
ut(hva="start", brikke=sh("sysctl", "-n", "machdep.cpu.brand_string"), minne_gb=round(int(sh("sysctl", "-n", "hw.memsize")) / GB), ledig=ledig(), swap=swap(), bygger=bygger(),
   strom="AC" if "AC Power" in sh("pmset", "-g", "batt") else "batteri", disk_ledig=round(shutil.disk_usage("/").free / GB), hjelper_inne=bool(sh("pgrep", "-f", "motor/llama/llama-server")))
tmp = tempfile.mkdtemp(prefix="lk-maal-", dir=os.environ.get("RUNNER_TEMP"))
def hent(repo, monster):
    try:
        l = json.load(urllib.request.urlopen(f"https://huggingface.co/api/models/{repo}/tree/main", timeout=30))
        f = [x for x in l if re.search(monster, x["path"], re.I)][0]
        if shutil.disk_usage("/").free < f["size"] + 25 * GB: return ut(hva="hopper over", repo=repo, hvorfor="lite diskplass")
        d = os.path.join(tmp, "m.gguf")
        r = subprocess.run(["curl", "-fsSL", "--retry", "3", "-o", d, f"https://huggingface.co/{repo}/resolve/main/{f['path']}"], timeout=1500)
        return d if r.returncode == 0 and os.path.getsize(d) == f["size"] else ut(hva="nedlasting feilet", repo=repo)
    except Exception as e: return ut(hva="nedlasting feilet", repo=repo, feil=type(e).__name__)
P = [("norsk", "Skriv en grundig tekst på norsk om hvordan et damplokomotiv virker."), ("kode", "Skriv en Python-funksjon med tester som leser en CSV-fil og summerer beløp per måned."), ("forklaring", "Forklar på norsk forskjellen på varmepumpe og panelovn.")]
def vent(port, vei, pr, sek=180):
    s = time.time()
    while time.time() - s < sek and pr.poll() is None:
        try:
            if urllib.request.urlopen(f"http://127.0.0.1:{port}{vei}", timeout=2).status == 200: return round(time.time() - s, 1)
        except Exception: time.sleep(.3)
def sprak(navn, fil, ctx):
    foer, sf = ledig(), swap()
    pr = subprocess.Popen([ll, "-m", fil, "--host", "127.0.0.1", "--port", "9971", "-c", str(ctx), "-np", "1", "-ngl", "99"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        k = vent(9971, "/health", pr)
        if k is None: return ut(hva="sprak", modell=navn, feil="startet ikke", ledig_foer=foer)
        r, mn = [], ledig()
        lang = "Oppsummer teksten kort.\n" + ("Styret behandlet saken og ba om en ny vurdering av kostnadene før neste møte. " * 180)
        for n, t in P + [("lese lang tekst", lang)]:
            q = urllib.request.Request("http://127.0.0.1:9971/v1/chat/completions", json.dumps({"messages": [{"role": "user", "content": t}], "max_tokens": 400 if n != "lese lang tekst" else 60, "stream": False}).encode(), {"Content-Type": "application/json"})
            try:
                g = json.load(urllib.request.urlopen(q, timeout=240))["timings"]
                r.append([n, round(g["predicted_per_second"], 1), g["predicted_n"], round(g["prompt_ms"]), round(g["prompt_per_second"], 1), g["prompt_n"]])
            except Exception as e: r.append([n, type(e).__name__])
            mn = min(mn, ledig())
        ut(hva="sprak", modell=navn, fil_gb=round(os.path.getsize(fil) / 1e9, 2), kontekst=ctx, lastetid=k, ledig_foer=foer, ledig_lavest=mn, swap_foer=sf, swap_etter=swap(), bygger=bygger(), svar=r)
    finally:
        pr.terminate()
        try: pr.wait(10)
        except Exception: pr.kill()
        time.sleep(5)
def tale():
    a, w = os.path.join(tmp, "p.aiff"), os.path.join(tmp, "p.wav")
    sh("say", "-o", a, " ".join(["Hei, dette er en prøve på norsk tale. Toget går fra Oslo klokka ni, og møtet begynner når alle er kommet."] * 5), t=120); sh("afconvert", "-f", "WAVE", "-d", "LEI16@16000", "-c", "1", a, w, t=60)
    lyd = round((os.path.getsize(w) - 4096) / 32000, 1); foer = ledig()
    pr = subprocess.Popen([wh, "-m", os.path.join(mod, "nb-whisper-large-q5_0.bin"), "--host", "127.0.0.1", "--port", "9972", "-l", "no", "-nt"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        k, tid = vent(9972, "/", pr), []
        for _ in range(3):
            s = time.time(); o = sh("curl", "-s", "-F", f"file=@{w}", "-F", "response_format=json", "-F", "language=no", "http://127.0.0.1:9972/inference", t=240); tid.append(round(time.time() - s, 2))
        ut(hva="tale", modell="NB-Whisper stor q5", lyd_sek=lyd, tid_sek=tid, tegn=len(o), lastetid=k, ledig_foer=foer, ledig_med=ledig())
    finally: pr.terminate(); pr.wait(10); time.sleep(3)
try:
    tale()
    sprak("Gemma 4 E4B Q4_K_M", os.path.join(mod, "gemma-4-E4B-it-Q4_K_M.gguf"), 8192)
    for navn, repoer, m in [("Qwen 3.5 4B Q4_K_M", ["unsloth/Qwen3.5-4B-GGUF"], r"4B-Q4_K_M\.gguf$"), ("Gemma 4 12B Q4_K_M", ["unsloth/gemma-4-12b-it-GGUF", "unsloth/gemma-4-12B-it-GGUF"], r"^gemma.*12b.*Q4_K_M\.gguf$")]:
        for repo in repoer:
            f = hent(repo, m)
            if f: sprak(navn, f, 8192); os.remove(f); break
finally:
    shutil.rmtree(tmp, ignore_errors=True)
    ut(hva="slutt", ledig=ledig(), swap=swap(), bygger=bygger())
