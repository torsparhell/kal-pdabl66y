# Kjør: python3 tester/jobb/tog-topp.py [bilde.png] (trenger playwright). Oppdiktede data.
# Tog i iPhone-appen: Sanntid/Trafikk står fast øverst når lista rulles, og dra ned melder fra til appen
import asyncio,sys
from datetime import datetime,timedelta,timezone
from pathlib import Path
from playwright.async_api import async_playwright
S=Path(__file__).resolve().parents[2]/'jobb-ios/Jobb/Scripts'
n=datetime.now(timezone.utc).replace(microsecond=0,second=0)
i=lambda m:(n+timedelta(minutes=m)).strftime('%Y-%m-%dT%H:%M:%S.000Z')
dato=n.strftime('%Y-%m-%d')
dep={'trainId':'9901','trainCompany':'X','delayInMinutes':2,'stops':[{'stopId':str(k),'stopName':f'Stasjon {k}','scheduledDepartureTime':i(-40+4*k),'scheduledTrack':'1',**({'actualDepartureTime':i(-38+4*k),'departureDelay':2} if k<9 else {})} for k in range(40)]}
DRA='''(dy)=>{const m=[...document.querySelectorAll('*')].find(e=>e.shadowRoot).shadowRoot.querySelector('.main');
 const t=(y)=>[new Touch({identifier:1,target:m,clientX:150,clientY:y})], f=(k,y,s)=>m.dispatchEvent(new TouchEvent(k,{bubbles:true,composed:true,touches:s?[]:t(y),changedTouches:t(y)}));
 f('touchstart',200);f('touchmove',200+dy);f('touchend',200+dy,true);return m.scrollTop}'''
async def main():
  async with async_playwright() as p:
    b=await p.chromium.launch(); c=await b.new_context(viewport={'width':382,'height':560},has_touch=True,color_scheme='dark',device_scale_factor=2); pg=await c.new_page()
    pg.on('pageerror',lambda e:print('FEIL',e))
    async def r(route):
        u=route.request.url
        if '/api/departure' in u: await route.fulfill(json=dep)
        elif '/api/' in u: await route.fulfill(json={'curr':{'date':dato+'T00:00:00.000Z','dutyAggregates':[]}} if 'day-plan' in u else [])
        else: await route.fulfill(body='<!doctype html><meta name=viewport content="width=device-width"><body></body>',content_type='text/html')
    await pg.route('**/*',r)
    await pg.add_init_script("window.webkit={messageHandlers:{jobb:{postMessage(m){(window.__m=window.__m||[]).push(m)}}}};window.__jobbView='tog';window.__jobbNativ=true;")
    await pg.goto('https://tog.personell.vy.no/')
    for f in ('topas-skall','dra-ned'): await pg.evaluate((S/f'{f}.js').read_text())
    await pg.wait_for_timeout(800); await pg.evaluate(f"__jobbShowTrain('9901','{dato}')"); await pg.wait_for_timeout(1500)
    antall=lambda: pg.evaluate("(window.__m||[]).filter(x=>x.draNed).length")
    m=pg.locator('.main'); await m.evaluate("e=>e.scrollTop=0")
    await pg.evaluate(DRA,40); assert await antall()==0
    await pg.evaluate(DRA,150); assert await antall()==1
    if len(sys.argv)>1: await pg.screenshot(path=sys.argv[1])
    await m.evaluate("e=>e.scrollTop=300"); await pg.wait_for_timeout(200)
    await pg.evaluate(DRA,150); assert await antall()==1
    topp=(await m.bounding_box())['y']; s=await pg.locator('.tfast').bounding_box(); k=await pg.locator('.cols').bounding_box()
    print(topp,s,k); assert abs(s['y']-topp)<1 and abs(k['y']-(s['y']+s['height']))<1.5
    if len(sys.argv)>1: await pg.screenshot(path=sys.argv[1].replace('.png','-rullet.png'))
    await b.close(); print('OK')
asyncio.run(main())
