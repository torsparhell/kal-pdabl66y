# Kjør: python3 tester/jobb/forsinket-okt.py (trenger playwright). Oppdiktede data.
# Forsinket siste tog: økta som sendes appen, skal vare til toget er ventet framme
import asyncio,json
from datetime import datetime,timedelta,timezone
from playwright.async_api import async_playwright
js=open(__import__('pathlib').Path(__file__).resolve().parents[2]/'jobb-ios/Jobb/Scripts/topas-skall.js').read()
n=datetime.now(timezone.utc).replace(microsecond=0,second=0)
i=lambda m:(n+timedelta(minutes=m)).strftime('%Y-%m-%dT%H:%M:%S.000Z')
dato=n.strftime('%Y-%m-%d')
def plan(): return {'curr':{'date':dato+'T00:00:00.000Z','dutyAggregates':[{'dutyId':'1','startTime':i(-240),'endTime':i(-10),'startStationName':'A','taskAggregates':[{'type':'DRIVING.TRAIN','display':'9901','startTime':i(-200),'endTime':i(-20),'startStation':'A','endStation':'B','startStationName':'A','endStationName':'B'}]}]}}
def dep(sen): return {'trainId':'9901','delayInMinutes':sen,'stops':[{'stopId':'A','stopName':'A','scheduledDepartureTime':i(-200),'actualDepartureTime':i(-200)},{'stopId':'B','stopName':'B','scheduledArrivalTime':i(-20),'estimatedArrivalTime':i(-20+sen)}]}
async def kjor(p,sen):
    b=await p.chromium.launch(); pg=await b.new_page(viewport={'width':393,'height':852})
    pg.on('pageerror',lambda e:print('FEIL',e))
    async def r(route):
        u=route.request.url
        if 'day-plan' in u: await route.fulfill(json=plan())
        elif '/api/departure' in u: await route.fulfill(json=dep(sen))
        elif '/api/' in u: await route.fulfill(json=[])
        else: await route.fulfill(body='<!doctype html><body></body>',content_type='text/html')
    await pg.route('**/*',r)
    await pg.add_init_script("window.webkit={messageHandlers:{jobb:{postMessage(m){(window.__m=window.__m||[]).push(m)}}}};window.__jobbView='dag';window.__jobbNativ=true;")
    await pg.goto('https://tog.personell.vy.no/'); await pg.evaluate(js); await pg.wait_for_timeout(2500)
    m=[x['okt'] for x in await pg.evaluate('window.__m||[]') if 'okt' in x]; await b.close(); return m
async def main():
  async with async_playwright() as p:
    m=await kjor(p,60); print(m); assert m and m[-1] and m[-1]['slutt']==i(50) and m[-1]['oppg'][0]['slutt']==i(40)
    m=await kjor(p,0); print(m); assert m and not m[-1]; print('OK')
asyncio.run(main())
