// node --experimental-strip-types supabase/tester/hjem-ute/ute_test.ts
import { avganger, priser, togdag } from '../../functions/hjem-ute/ute.ts';
let feil=0; const lik=(n:string,a:unknown,b:unknown)=>{ if(JSON.stringify(a)!==JSON.stringify(b)){feil++;console.log('FEIL',n,JSON.stringify(a),JSON.stringify(b));} };
const r={fra:'A',til:'B',gaa:10,fram:15,regler:[{hvem:'Tor',kalender:'K',ikke:'digital|zoom'},{hvem:'E',kalender:'D',ord:'styremøte'}]};
const t=(s:string)=>Date.parse(s), a=(tittel:string,k:string,s:string)=>({tittel,kalender_navn:k,start_tekst:s});
lik('kontordag i morgen', togdag([a('Møte','K','2027-01-07T09:00:00+01:00')],r,t('2027-01-06T20:00:00+01:00')), {dato:'2027-01-07',hvem:'Tor',hva:'Møte',start:t('2027-01-07T09:00:00+01:00')});
lik('digitalt og kveld er ikke tog', [togdag([a('Digitalt møte','K','2027-01-07T09:00:00+01:00')],r,t('2027-01-07T06:00:00+01:00')), togdag([a('Møte','K','2027-01-07T18:00:00+01:00')],r,t('2027-01-07T06:00:00+01:00'))],[null,null]);
lik('hele dagen til kl. 10', [6,11].map(h=>togdag([a('Styremøte BF','D','2027-01-07')],r,t(`2027-01-07T${String(h).padStart(2,'0')}:00:00+01:00`))?.hvem??null),['E',null]);
lik('startet er ferdig', togdag([a('Møte','K','2027-01-07T09:00:00+01:00')],r,t('2027-01-07T09:30:00+01:00')), null);
lik('andre avtaler i den delte', togdag([a('Middag','D','2027-01-07T12:00:00+01:00')],r,t('2027-01-07T06:00:00+01:00')), null);
lik('avganger', avganger({data:{trip:{tripPatterns:[{expectedEndTime:'2027-01-07T08:00:00+01:00',legs:[{mode:'foot'},{mode:'rail',aimedStartTime:'2027-01-07T07:26:00+01:00',expectedStartTime:'2027-01-07T07:30:00+01:00',line:{publicCode:'R14'}}]},{legs:[{mode:'bus'}]}]}}}).map(x=>[x.linje,(x.avgang-x.planlagt)/60000]),[['R14',4]]);
lik('tull fra Entur', [avganger(null),avganger({errors:[]})],[[],[]]);
lik('kvarter blir timer med moms', priser([0,15,30,45].map((m,i)=>({NOK_per_kWh:i,time_start:`2027-01-07T00:${String(m).padStart(2,'0')}:00+01:00`}))).map(x=>x.ore),[187.5]);
if (feil) throw new Error(`${feil} feil`); console.log('hjem-ute: alt riktig');
