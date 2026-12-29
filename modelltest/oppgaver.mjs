// Trinn 1: ti små planta feil. Hver har ei fil med feil og en test.
export const smaa = [
 { id:'js-mva', sprak:'js', klage:'Summen uten rabatt blir feil: rabatten trekkes to ganger når den er oppgitt.', kode:`export function sum(linjer, rabatt = 0) {
  let s = 0;
  for (const l of linjer) s += l.antall * l.pris * (1 - rabatt);
  return Math.round(s * (1 - rabatt) * 100) / 100;
}`, test:`import {sum} from './k.mjs'; import a from 'node:assert';
a.equal(sum([{antall:2,pris:50}]),100); a.equal(sum([{antall:2,pris:50},{antall:1,pris:100}],0.1),180);` },
 { id:'js-dato', sprak:'js', klage:'Ukenummeret er feil rundt nyttår.', kode:`export function ukenr(iso) {
  const d = new Date(iso + 'T00:00:00Z');
  const start = new Date(Date.UTC(d.getUTCFullYear(), 0, 1));
  return Math.ceil(((d - start) / 86400000 + start.getUTCDay() + 1) / 7);
}`, test:`import {ukenr} from './k.mjs'; import a from 'node:assert';
a.equal(ukenr('2026-12-29'),53); a.equal(ukenr('2027-01-03'),53); a.equal(ukenr('2027-01-04'),1); a.equal(ukenr('2025-12-29'),1); a.equal(ukenr('2026-06-15'),25);` },
 { id:'js-ko', sprak:'js', klage:'Når en sending feiler, forsvinner den neste i køen uten å bli sendt.', kode:`export async function tom(ko, send) {
  const feilet = [];
  for (let i = 0; i < ko.length; i++) {
    const m = ko[i];
    try { await send(m); ko.splice(i, 1); }
    catch { feilet.push(m); ko.splice(i, 1); }
  }
  ko.push(...feilet);
  return ko;
}`, test:`import {tom} from './k.mjs'; import a from 'node:assert';
const sendt=[]; const r=await tom([1,2,3,4],async m=>{if(m===2)throw 1; sendt.push(m)}); a.deepEqual(sendt,[1,3,4]); a.deepEqual(r,[2]);` },
 { id:'js-debounce', sprak:'js', klage:'Kladden lagres for hvert eneste tastetrykk i stedet for én gang etter pausen.', kode:`export function utsatt(fn, ms) {
  return (...args) => {
    let t;
    clearTimeout(t);
    t = setTimeout(() => fn(...args), ms);
  };
}`, test:`import {utsatt} from './k.mjs'; import a from 'node:assert';
let n=0,s; const f=utsatt(x=>{n++;s=x},30); f(1);f(2);f(3); await new Promise(r=>setTimeout(r,90)); a.equal(n,1); a.equal(s,3);` },
 { id:'js-sorter', sprak:'js', klage:'Lista sorteres rart: 10 havner før 9, og den opprinnelige lista endres.', kode:`export function sorter(saker) {
  return saker.sort((x, y) => String(x.nr) > String(y.nr) ? 1 : -1);
}`, test:`import {sorter} from './k.mjs'; import a from 'node:assert';
const inn=[{nr:10},{nr:9},{nr:1}]; a.deepEqual(sorter(inn).map(s=>s.nr),[1,9,10]); a.equal(inn[0].nr,10);` },
 { id:'cs-side', sprak:'cs', klage:'Siste side med e-poster mangler når antallet ikke går opp.', kode:`public static class K {
  public static int Sider(int antall, int perSide) => antall / perSide;
}`, test:`Sjekk(K.Sider(101,50)==3); Sjekk(K.Sider(100,50)==2); Sjekk(K.Sider(0,50)==0);` },
 { id:'cs-adresse', sprak:'cs', klage:'Samme avsender dukker opp to ganger i forslagene når den skrives med store bokstaver.', kode:`using System.Collections.Generic;
using System.Linq;
public static class K {
  public static List<string> Unike(IEnumerable<string> a) => a.Select(x => x.Trim()).Where(x => x.Length > 0).Distinct().ToList();
}`, test:`var u=K.Unike(new[]{"A@x.no"," a@x.no ","b@x.no",""}); Sjekk(u.Count==2); Sjekk(u[0]=="A@x.no");` },
 { id:'cs-frist', sprak:'cs', klage:'En frist i dag vises som forfalt allerede om morgenen.', kode:`using System;
public static class K {
  public static bool Forfalt(DateTime frist, DateTime naa) => frist < naa;
}`, test:`var d=new DateTime(2026,12,29); Sjekk(!K.Forfalt(d,d.AddHours(8))); Sjekk(K.Forfalt(d,d.AddDays(1))); Sjekk(!K.Forfalt(d.AddDays(1),d));` },
 { id:'cs-las', sprak:'cs', klage:'Telleren over sendte blir noen ganger for lav når flere sendes samtidig.', kode:`public class K {
  private int _n;
  public void Ny() { var x = _n; System.Threading.Thread.Yield(); _n = x + 1; }
  public int Antall => _n;
}`, test:`var k=new K(); System.Threading.Tasks.Parallel.For(0,20000,_=>k.Ny()); Sjekk(k.Antall==20000);` },
 { id:'cs-kutt', sprak:'cs', klage:'Appen krasjer på korte emner, og lange emner kuttes midt i et ord.', kode:`public static class K {
  public static string Kort(string s, int maks) => s.Substring(0, maks);
}`, test:`Sjekk(K.Kort("Hei",10)=="Hei"); Sjekk(K.Kort("Møte om turnus i januar",14)=="Møte om turnus"); Sjekk(K.Kort("Møte om turnus i januar",12)=="Møte om");` },
];
// Trinn 2: planta feil i ekte Brev-kode (Brev.Core). Modellen får bare klagen og fillista.
export const brev = [
 { id:'sok-falske-treff', fil:'Sok.cs', fra:'?? false)) return false;', til:'?? true)) return false;', klage:'Når jeg søker i Brev etter et ord som ikke finnes noe sted, får jeg likevel treff.' },
 { id:'mappeko-rekkefolge', fil:'Mappeko.cs', fra:'if (_ko[0].Last is { } forst)\n            {\n                neste = forst.Value;\n                _ko[0].RemoveLast();', til:'if (_ko[0].First is { } forst)\n            {\n                neste = forst.Value;\n                _ko[0].RemoveFirst();', klage:'Trykker jeg på flere mapper raskt etter hverandre, må jeg vente på alle de gamle før den jeg trykket sist på åpnes.' },
 { id:'samtale-ulest', fil:'Samtaler.cs', fra:'IsRead = alle.All(m => m.IsRead)', til:'IsRead = alle.Any(m => m.IsRead)', klage:'En samtale ser lest ut i lista selv om et av svarene er ulest.' },
 { id:'samtale-gammel', fil:'Samtaler.cs', fra:'ny.Date - gammel.Date <= frist', til:'gammel.Date - ny.Date <= frist', klage:'Et nytt «SV:» blir slått sammen med en e-post med samme emne som er over et halvt år gammel.' },
 { id:'emne-forstavelse', fil:'Emne.cs', fra:'første ??= m.Groups', til:'første = m.Groups', klage:'Noen videresendte svar vises med «Sv:» der det skulle stått «Vs:», og omvendt.' },
 { id:'mappe-arkiv', fil:'Spesialmapper.cs', fra:'.OrderBy(f => Depth(f))', til:'.OrderByDescending(f => Depth(f))', klage:'Arkivering havner i en gammel undermappe som også heter Arkiv, ikke i hovedarkivet.' },
];
