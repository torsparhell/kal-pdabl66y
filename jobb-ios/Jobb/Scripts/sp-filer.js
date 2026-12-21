// Kjøres av appen i SharePoint-fanen (innlogget). Argumenter: tog (tognummer), dato (ÅÅÅÅ-MM-DD),
// start (når du tar toget, ISO; kan være tom).
// Henter vognopptaket for toget (nyeste fil som starter med tognummeret) og dagens
// vendingslister. Returnerer PDF-ene som base64, så appen kan lese dem med PDFKit/Vision.
const SITE = (window.__jobbOppsett || {}).sp || '';
const VO = (window.__jobbOppsett || {}).vo || '';
if (!SITE || !VO) throw new Error('Legg inn SharePoint-område og vognopptak-mappe under Innstillinger → Interne adresser');
const H = { headers: { Accept: 'application/json;odata=nometadata' } };
// Tidsgrense 20 s på hvert kall (feiljakt 12.12): dårlig dekning skal gi feil, ikke heng
const hent = async (url, opt) => {
  const ac = new AbortController();
  const t = setTimeout(() => ac.abort(), 20000);
  try { return await fetch(url, { ...(opt || {}), signal: ac.signal }); }
  catch (e) { throw new Error(e && e.name === 'AbortError' ? 'SharePoint svarte ikke på 20 sekunder' : 'Fikk ikke kontakt med SharePoint'); }
  finally { clearTimeout(t); }
};
// Kode hvert ledd i stien, så også # og ? i filnavn hentes riktig
const kodSti = (sti) => String(sti).split('/').map((del) => encodeURIComponent(del)).join('/');
const [y, m, d] = String(dato).split('-');
const dd = d + '.' + m + '.' + y;
const files = async (folder) => {
  const u = SITE + "/_api/web/GetFolderByServerRelativeUrl('" + folder.replace(/'/g, "''").replace(/#/g, '%23') + "')/Files?$select=Name,ServerRelativeUrl,TimeLastModified";
  const r = await hent(u, H);
  if (r.status === 404) return [];
  if (!r.ok) throw new Error('SharePoint svarte ' + r.status);
  return (await r.json()).value || [];
};
const b64 = async (url) => {
  const r = await hent(kodSti(url));
  if (!r.ok) throw new Error('Klarte ikke laste ned fila fra SharePoint (' + r.status + ')');
  const blob = await r.blob();
  return await new Promise((res, rej) => { const fr = new FileReader(); fr.onload = () => res(String(fr.result).split(',')[1]); fr.onerror = rej; fr.readAsDataURL(blob); });
};
const out = { vognopptak: null, vending: [] };
if (tog) {
  // Filnavnet starter med tognummeret («1234 …», «1234-…», «1234_…»). Nyeste fil vinner (et nytt opptak
  // erstatter det gamle).
  // Feiljakt 2026-12-12-gk-jobb-10: samme tognummer går hver dag, så et opptak fra en tidligere avgang
  // skal aldri vises som dagens. `start` er når du tar toget (ISO). Et opptak lagt ut mer enn 18 t før det
  // er fra en tidligere avgang og hoppes over. Mappen for dagen før brukes bare når vi vet når du tar toget
  // (tog som startet før midnatt), og da med samme grense – gårsdagens opptak for samme tid er ~24 t gammelt.
  const re = new RegExp('^' + String(tog) + '(\\D|$)');
  const startMs = Date.parse(typeof start === 'string' ? start : '');
  const fersk = (f) => {
    if (isNaN(startMs)) return true;
    const endret = Date.parse(String(f.TimeLastModified || ''));
    return !isNaN(endret) && endret >= startMs - 18 * 3600e3;
  };
  const dagFør = new Date(Date.UTC(+y, +m - 1, +d) - 864e5);
  const ddFør = String(dagFør.getUTCDate()).padStart(2, '0') + '.' + String(dagFør.getUTCMonth() + 1).padStart(2, '0') + '.' + dagFør.getUTCFullYear();
  let vo = [];
  for (const mappe of isNaN(startMs) ? [dd] : [dd, ddFør]) {
    vo = (await files(SITE + '/Delte dokumenter/' + VO + '/' + mappe))
      .filter((f) => re.test(f.Name) && /\.pdf$/i.test(f.Name) && fersk(f))
      .sort((a, b) => String(b.TimeLastModified).localeCompare(String(a.TimeLastModified)));
    if (vo.length) break;
  }
  if (vo.length) out.vognopptak = { navn: vo[0].Name, endret: vo[0].TimeLastModified, data: await b64(vo[0].ServerRelativeUrl) };
}
if (medVending) {
  const order = ['alnabru', 'utestasjoner', 'diesel', 'are'];
  const vl = (await files(SITE + '/Delte dokumenter/Vendingslister/' + dd)).filter((f) => /\.pdf$/i.test(f.Name))
    .sort((a, b) => { const ia = order.findIndex((o) => a.Name.toLowerCase().startsWith(o)), ib = order.findIndex((o) => b.Name.toLowerCase().startsWith(o)); return (ia < 0 ? 9 : ia) - (ib < 0 ? 9 : ib); });
  // Alle listene hentes samtidig, ikke etter hverandre (kodegjennomgang 21.12.2026). En som feiler, hoppes over.
  const hentet = await Promise.all(vl.map((f) => b64(f.ServerRelativeUrl).then((data) => ({ navn: f.Name, data })).catch(() => null)));
  for (const v of hentet) if (v) out.vending.push(v);
}
return out;
