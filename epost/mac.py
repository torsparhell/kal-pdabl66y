"""Kjører e-postprøven på MacBooken for modellene som får plass der. Laster ned midlertidig og sletter etterpå."""
import json, os, sys, time, re, shutil, subprocess, tempfile, urllib.request, plistlib
sys.path.insert(0, os.path.dirname(__file__)); from prove import INN, SAK, rett
rot = os.path.dirname(plistlib.load(open(os.path.expanduser("~/Library/LaunchAgents/no.sparhell.lokalki-hjelper.plist"), "rb"))["ProgramArguments"][1])
ll, tmp = os.path.join(rot, "motor/llama/llama-server"), os.path.join(os.environ["RUNNER_TEMP"], "lk-epost")
os.makedirs(tmp, exist_ok=True); UT = []; NR, RUNDE = int(sys.argv[1]), int(sys.argv[2])
def ut(**d): UT.append(d); print("EPOST " + json.dumps(d, ensure_ascii=False), flush=True)
def hent(repo, m):
    l = json.load(urllib.request.urlopen(f"https://huggingface.co/api/models/{repo}/tree/main", timeout=30)); f = [x for x in l if re.search(m, x["path"], re.I)][0]; d = os.path.join(tmp, os.path.basename(f["path"]))
    if os.path.exists(d) and os.path.getsize(d) == f["size"]: return d
    subprocess.run(["curl", "-fsSL", "--retry", "3", "-o", d, f"https://huggingface.co/{repo}/resolve/main/{f['path']}"], check=True, timeout=1800); assert os.path.getsize(d) == f["size"]; return d
def kjor(navn, fil):
    p = subprocess.Popen([ll, "-m", fil, "--host", "127.0.0.1", "--port", "9973", "-c", "16384", "-np", "1", "-ngl", "99"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(400):
            try:
                if urllib.request.urlopen("http://127.0.0.1:9973/health", timeout=2).status == 200: break
            except Exception: time.sleep(.3)
        res = {}
        for runde in (RUNDE,):
            for s in SAK:
                t = time.time(); k = {"messages": [{"role": "system", "content": INN}, {"role": "user", "content": s[2]}], "max_tokens": 3000, "cache_prompt": True}
                try: r = json.load(urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:9973/v1/chat/completions", json.dumps(k).encode(), {"Content-Type": "application/json"}), timeout=420)); svar = r["choices"][0]["message"].get("content") or ""; tok, grunn = r.get("usage", {}).get("completion_tokens"), r["choices"][0].get("finish_reason")
                except Exception as e: svar = ""; tok = grunn = None; ut(modell=navn, feil=type(e).__name__, sak=s[0])
                ok = rett(s, svar); res.setdefault(s[0], []).append(ok); ut(modell=navn, runde=runde, sak=s[0], ok=ok, sek=round(time.time() - t, 1), tok=tok, grunn=grunn, svar=svar[-600:])
        ut(modell=navn, sum=sum(sum(v) for v in res.values()), runde=RUNDE, av=len(SAK), bom=[k for k, v in res.items() if not all(v)])
    finally: p.terminate(); p.wait(15); time.sleep(4)
MOD = [("Gemma 4 E4B Q4", None, None), ("Qwen 3.5 4B Q6", ["unsloth/Qwen3.5-4B-GGUF"], r"4B-Q6_K\.gguf$"), ("Gemma 4 12B Q4", ["unsloth/gemma-4-12b-it-GGUF", "unsloth/gemma-4-12B-it-GGUF"], r"^gemma.*12b.*Q4_K_M\.gguf$")]
n, repoer, m = MOD[NR]
try:
    if not repoer: kjor(n, os.path.join(rot, "modeller/gemma-4-E4B-it-Q4_K_M.gguf"))
    for repo in repoer or []:
        try: f = hent(repo, m)
        except Exception as e: ut(modell=n, repo=repo, feil=type(e).__name__); continue
        kjor(n, f); break
finally:
    os.makedirs("ut", exist_ok=True); json.dump(UT, open(f"ut/epost-mac-{NR}-{RUNDE}.json", "w"), ensure_ascii=False, indent=1)
