// Vurderer hvilken modell som bør kjøre, og på hvilken maskin. Ren funksjon: laster ingenting selv.
// Regler: hele modellen må få plass på skjermkortet (ellers er den treg). Unntak: Qwen 4 35B går fint delt mellom skjermkort
// og minne, og kan velges når det er minst 13 GB ledig på kortet (Tor 29.12.2026). Det Tor selv har valgt, eller som svarer nå, tas aldri ut.
// Programmene hans lukkes aldri. En samtale i gang beholder modellen sin så lenge den dekker det han ber om.

const brukbar = m => m.status === 'nedlastet' && !m.bareInkognito && m.kategori !== 'usensurert';
const DELT = [{ navn: /qwen\W*4\b.*\b35b/i, gb: 13 }];
/** GB modellen må ha på skjermkortet */
const plass = m => DELT.find(d => d.navn.test(m.navn ?? '') || d.navn.test(m.id))?.gb ?? m.gb;
const serBilder = m => m.bilder === true && m.manglerBilder !== true;
const laast = l => l.holdLastet === true || l.valgtAvTor === true || l.status === 'svarer';

/** behov: {tale, bilde}. mac: {tekst, tale, bilde, begge} (hva MacBooken kan ta nå). nySamtale: lov å bytte til en bedre modell.
 *  Svar: {tekst:{hvor,id}, tale, bilde, last:[id], ut:[id], hvorfor} eller {mangler, id} når ingenting får plass. */
export function velg({ behov = {}, gpuLedig = 0, modeller = [], lastet = [], mac = {}, nySamtale = false }) {
  const med = new Map(modeller.map(m => [m.id, m]));
  const inne = lastet.filter(l => l.status !== 'laster-ut');
  const naa = inne.find(l => l.type !== 'tale' && med.has(l.id) && brukbar(med.get(l.id)));
  const lastTekst = inne.find(l => l.type !== 'tale' && laast(l) && med.has(l.id) && brukbar(med.get(l.id)));
  const taler = modeller.filter(m => m.type === 'tale' && brukbar(m));
  const tekster = modeller.filter(m => m.type !== 'tale' && brukbar(m)).map(m => ({ hvor: 'visning', id: m.id, rang: m.rang ?? m.gb, ser: serBilder(m), gb: plass(m) }));
  if (mac.tekst) tekster.push({ hvor: 'mac', id: 'gemma-4-e4b', rang: 3, ser: true, gb: 0 });

  let best = null, minst = null;
  for (const t of tekster) {
    if (lastTekst && t.id !== lastTekst.id) continue;
    const talevalg = !behov.tale ? [null] : [...(mac.tale ? [{ hvor: 'mac' }] : []), ...taler.map(m => ({ hvor: 'visning', id: m.id, gb: m.gb }))];
    const bildevalg = !behov.bilde ? [null] : t.ser ? [{ hvor: t.hvor, id: t.id }] : mac.bilde ? [{ hvor: 'mac' }] : [];
    for (const tale of talevalg) for (const bilde of bildevalg) {
      const gemmaPaaMac = t.hvor === 'mac' || bilde?.hvor === 'mac';
      if (gemmaPaaMac && tale?.hvor === 'mac' && !mac.begge) continue;
      const trengs = [t.hvor === 'visning' ? t.id : null, tale?.hvor === 'visning' ? tale.id : null].filter(Boolean);
      const last = trengs.filter(id => !inne.some(l => l.id === id));
      const krav = last.reduce((s, id) => s + plass(med.get(id)), 0);
      // Tar bare ut så mye som trengs, det største først
      const ut = []; let ledig = gpuLedig;
      for (const l of inne.filter(l => !trengs.includes(l.id) && !laast(l)).sort((a, b) => (b.gpuGb ?? 0) - (a.gpuGb ?? 0))) {
        if (ledig >= krav) break;
        ut.push(l.id); ledig += l.gpuGb ?? 0;
      }
      if (ledig < krav) { const m = krav - ledig; if (!minst || m < minst.mangler) minst = { mangler: Math.ceil(m * 10) / 10, id: t.id }; continue; }
      const bytter = naa && t.id !== naa.id;
      const poeng = [bytter && !nySamtale ? 0 : 1, t.rang, tale?.hvor === 'visning' && !last.includes(tale.id) ? 2 : tale?.hvor === 'mac' ? 1 : 0, -ut.length];
      if (!best || storre(poeng, best.poeng)) best = { poeng, tekst: { hvor: t.hvor, id: t.id }, tale, bilde, last, ut };
    }
  }
  if (!best) return minst ?? { mangler: 0, id: null };
  const { poeng: _, ...svar } = best;
  const hvor = svar.tekst.hvor === 'mac' ? 'MacBooken' : 'Visning';
  return { ...svar, hvorfor: naa?.id === svar.tekst.id ? `Beholder ${med.get(naa.id).navn}.` : `${med.get(svar.tekst.id)?.navn ?? 'Gemma 4 E4B'} på ${hvor} er den beste som får plass nå.` };
}
function storre(a, b) { for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return a[i] > b[i]; return false; }
