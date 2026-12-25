# Kjør: python3 tester/jobb/delt-dagsverk.py (trenger playwright). Oppdiktede data.
# «Ut i dag, hjem i morgen» er ett delt dagsverk. «Hjem i går, ny tur i dag» er to (25.12.2026).
import asyncio
from datetime import datetime,timedelta,timezone
from pathlib import Path
from playwright.async_api import async_playwright
js=(Path(__file__).resolve().parents[2]/'jobb-ios/Jobb/Scripts/topas-skall.js').read_text()
n=datetime.now(timezone.utc).replace(minute=0,second=0,microsecond=0)
H,B='HJEM','BORTE'
def dag(d,nr,strekk):
    d0=(n+timedelta(days=d,hours=4 if strekk==[(H,B)] else 0)); s=lambda t:(d0+timedelta(hours=t)).strftime('%Y-%m-%dT%H:%M:%S.000Z')
    o=[{'type':'DRIVING.TRAIN','display':f'{nr}{i}','startTime':s(1+3*i),'endTime':s(3+3*i),'startStation':a,'endStation':b,'startStationName':a,'endStationName':b} for i,(a,b) in enumerate(strekk)]
    return {'date':d0.strftime('%Y-%m-%dT00:00:00.000Z'),'dutyAggregates':[{'dutyId':str(nr),'startTime':s(0),'endTime':s(4+3*(len(o)-1)),'startStationName':strekk[0][0],'taskAggregates':o}]}
ut,hjem,rundt=[(H,B)],[(B,H)],[(H,B),(B,H)]
async def topp(p,plan,laert=None):
    b=await p.chromium.launch(); pg=await b.new_page(viewport={'width':393,'height':852}); pg.on('pageerror',lambda e:print('FEIL',e))
    async def r(route):
        u=route.request.url
        if 'day-plan' in u: await route.fulfill(json=plan)
        elif '/api/departure' in u: await route.fulfill(status=404,body='')
        elif '/api/' in u: await route.fulfill(json=[])
        else: await route.fulfill(body='<!doctype html><body></body>',content_type='text/html')
    await pg.route('**/*',r)
    await pg.add_init_script("window.webkit={messageHandlers:{jobb:{postMessage(m){(window.__m=window.__m||[]).push(m)}}}};window.__jobbView='dag';window.__jobbNativ=true;"+(f"localStorage.setItem('jobb-hjemstasjon','{laert}');" if laert else ''))
    await pg.goto('https://tog.personell.vy.no/'); await pg.evaluate(js); await pg.wait_for_timeout(1500)
    m=[x for x in await pg.evaluate('window.__m||[]') if 'tittel' in str(x) and 'dagCache' not in x]; await b.close(); return str(m[-1])
async def main():
  async with async_playwright() as p:
    for navn,plan,laert,ventet in [
      ('hjem i går, rundtur i dag',(hjem,rundt,None),None,'Dagsverk 200'),
      ('ut i dag, hjem i morgen',(rundt,ut,hjem),None,'Dagsverk 200 → 300'),
      ('ut i går, hjem i dag, ny tur i morgen',(ut,hjem,ut),'{"2020-01-01":"HJEM"}','Dagsverk 100 → 200'),
      ('hjem i går, ut i dag',(hjem,ut,None),'{"2020-01-01":"HJEM"}','Dagsverk 200'),
      ('hjem i går, ut i dag, hjem i morgen',(hjem,ut,hjem),'{"2020-01-01":"HJEM"}','Dagsverk 200 → 300')]:
        t=await topp(p,{k:(dag(d,nr,s) if s else None) for k,d,nr,s in zip(('prev','curr','next'),(-1,0,1),(100,200,300),plan)},laert)
        ok=f"'{ventet}'" in t; print('OK ' if ok else 'FEIL',navn,'' if ok else t); assert ok
asyncio.run(main())
