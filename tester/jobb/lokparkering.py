# Fullt spor: kort som stikker ut til høyre hører til sporet, kort for seg selv er ikke planlagt (Tor 24.12.2026). Oppdiktede lok.
# Kjør: python3 tester/jobb/lokparkering.py (trenger playwright)
import asyncio,json
from playwright.async_api import async_playwright
js=open(__import__('pathlib').Path(__file__).resolve().parents[2]/'jobb-ios/Jobb/Scripts/lokparkering.js').read()
def k(no,x,y,rot=0): return f"<div style='position:absolute;left:{x}px;top:{y}px;width:62px;height:40px;background:#345;transform:rotate({rot}deg);font-size:11px;color:#fff'><div>{no}</div><div>1234-20:36</div></div>"
spor=''.join(f"<section style='position:absolute;left:0;top:{60+i*60}px;width:200px;height:50px'><span>{n}</span></section>" for i,n in enumerate(['R52','R53','R54','R55']))
K=(k('900-001',4,65)+k('900-002',70,65)+k('900-003',136,65)+   # inne
   k('900-004',190,65)+k('900-005',255,65)+                      # stikker ut + tett inntil
   k('900-006',4,125)+k('900-007',300,125)+                      # for seg selv: ikke planlagt
   k('900-008',180,185,4)+                                       # skraatt, midten utenfor
   k('900-009',210,245)+k('900-010',134,185))                                         # tomt spor, begynner utenfor rammen
html=f"<!doctype html><body style='margin:0'><main style='position:relative;height:600px'><button class='border-b'>Alnabru</button><button>Lodalen</button>{spor}<div class='absolute inset-0'>{K}</div></main></body>"
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(); pg=await b.new_page(viewport={'width':393,'height':852})
    pg.on('pageerror',lambda e:print('FEIL',e))
    async def r(route): await route.fulfill(body=html,content_type='text/html')
    await pg.route('**/*',r); await pg.goto('https://alnabru.cnlok.org/')
    await pg.evaluate('window.__jobbNativ=true;'+js); await pg.wait_for_timeout(900)
    res=await pg.evaluate('window.__jobbLokBoard()')
    d={g['spor']:[(c['lok'][-3:],c['ute']) for c in g['kort']] for g in res}; print(d)
    assert [x[0] for x in d['R52']]==['001','002','003','004','005']
    assert d['R53']==[('006',False)] and d['R54']==[('010',False),('008',True)] and d['R55']==[]
    assert sorted(x[0] for x in d['Parkering ikke planlagt'])==['007','009']; print('OK')
asyncio.run(main())
