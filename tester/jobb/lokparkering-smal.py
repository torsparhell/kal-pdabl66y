# Smal skjerm (Tor 28.12.2026): kortene står i faste piksler, rammene krymper. Samme svar på ytre og indre skjerm. Oppdiktede lok.
# Kjør: python3 tester/jobb/lokparkering-smal.py (trenger playwright)
import asyncio
from pathlib import Path
from playwright.async_api import async_playwright
js=(Path(__file__).resolve().parents[2]/'jobb-ios/Jobb/Scripts/lokparkering.js').read_text()
def k(no,x,y,rot=0): return f"<div style='position:absolute;left:{x}px;top:{y}px;width:98px;height:58px;background:#345;transform:rotate({rot}deg);color:#fff'><div>{no}</div><div>1234-20:36</div></div>"
spor=''.join(f"<section style='position:absolute;left:30px;right:190px;top:{100+i*120}px;height:80px'><span>{n}</span></section>" for i,n in enumerate(['R52','R53','R54','R55']))
K=''.join(k(f'900-00{i+1}',x,110) for i,x in enumerate([183,281,386,488,595]))
K+=k('900-011',354,230,-7)+k('900-021',296,350)+k('900-022',413,350)+k('900-023',538,350)+k('900-024',637,350)+k('900-031',745,470)
html=f"<!doctype html><meta name=viewport content='width=device-width'><body style='margin:0'><main style='position:relative;height:800px'><button class='border-b'>Alnabru</button><button>Lodalen</button>{spor}<div class='absolute inset-0'>{K}</div></main></body>"
async def les(b,bredde):
    pg=await b.new_page(viewport={'width':bredde,'height':600}); pg.on('pageerror',lambda e:print('FEIL',e))
    async def r(route): await route.fulfill(body=html,content_type='text/html')
    await pg.route('**/*',r); await pg.goto('https://alnabru.cnlok.org/')
    await pg.evaluate('window.__jobbNativ=true;'+js); await pg.wait_for_timeout(700)
    res=await pg.evaluate('window.__jobbLokBoard()')
    assert await pg.evaluate("document.querySelector('main').getBoundingClientRect().width")==bredde
    return {g['spor']:[(c['lok'][-3:],c['ute']) for c in g['kort']] for g in res}
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(); smal,bred=await les(b,382),await les(b,859); print(smal)
    assert smal==bred
    assert smal['R53']==[('011',True)] and len(smal['R52'])==5 and len(smal['R54'])==4 and smal['R55']==[]
    assert [x[0] for x in smal['Parkering ikke planlagt']]==['031']; print('OK')
asyncio.run(main())
