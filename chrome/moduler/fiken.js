// Fiken: varsler HELE TIDEN i store bokstaver når Fiken er åpen på en annen bedrift enn Oslo (Tor 21.12.2026:
// «99.99 % alltid Oslos regnskap … hvis Fiken er åpen på en annen bedrift må den varsle i store bokstaver hele tiden»).
// Bedriften står i adressen: /foretak/<navn>/… (også etter # i tilfelle siden bytter side uten å laste på nytt).
// Står ikke bedriften i adressen (innlogging, bedriftsvelger), vises ingenting.
// Bryter: tv.fiken.oslo (Innstillinger → Mas). Oransje, aldri rødt (Tors regel); sperrer ingen klikk.
(() => {
  if (window !== window.top || !globalThis.TV) return;
  const OSLO = 'lokomotivpersonalets-forening-oslo';
  let paa = true, vert = null, banner = null, sist = null, tittel0 = null;

  const bedrift = () => {
    const m = /\/foretak\/([^/?#]+)/i.exec(location.pathname + location.hash);
    return m ? decodeURIComponent(m[1]).toLowerCase() : null;
  };
  const navn = (slug) => slug.replace(/-/g, ' ').toLocaleUpperCase('nb');

  function lag() {
    vert = document.createElement('div');
    vert.dataset.tvBoble = '1';
    const s = vert.attachShadow({ mode: 'closed' });
    s.innerHTML = '<style>' +
      ':host{all:initial}' +
      '.ramme{position:fixed;inset:0;z-index:2147483647;pointer-events:none;box-shadow:inset 0 0 0 8px #ff9500}' +
      '.b{position:fixed;top:0;left:0;right:0;box-sizing:border-box;padding:10px 16px;text-align:center;' +
      'background:#ff9500;color:#000;font:800 clamp(18px,2.6vw,32px)/1.15 -apple-system,system-ui,"Segoe UI",sans-serif;' +
      'text-transform:uppercase;letter-spacing:.03em;pointer-events:none;box-shadow:0 4px 18px rgba(0,0,0,.35)}' +
      '.b small{display:block;font-weight:700;font-size:.55em;letter-spacing:.06em;margin-top:2px}' +
      '</style><div class="ramme"></div><div class="b"><span class="h"></span><small class="u"></small></div>';
    banner = s;
    (document.documentElement).appendChild(vert);
  }
  function fjern() {
    if (vert) { vert.remove(); vert = null; banner = null; }
    if (tittel0 !== null && document.title.startsWith('⚠ ')) document.title = tittel0;
    tittel0 = null; sist = null;
  }
  function sjekk() {
    const slug = bedrift();
    if (!paa || !slug || slug === OSLO) { fjern(); return; }
    if (!vert || !vert.isConnected) { vert = null; lag(); sist = null; }
    if (sist !== slug) {
      sist = slug;
      banner.querySelector('.h').textContent = 'Ikke Oslo! Du er i ' + navn(slug);
      banner.querySelector('.u').textContent = 'Fiken er åpen på en annen bedrift enn Lokomotivpersonalets Forening Oslo';
    }
    if (!document.title.startsWith('⚠ ')) { tittel0 = document.title; document.title = '⚠ IKKE OSLO – ' + document.title; }
  }

  async function oppdater() {
    paa = !!(await TV.hent('tv.fiken.oslo'));
    sjekk();
  }
  oppdater();
  TV.lytt((n) => { if (n === 'tv.fiken.oslo') oppdater(); });
  // Fiken bytter side uten å laste på nytt, så adressen følges hvert sekund (billig: én regex).
  setInterval(sjekk, 1000);
  addEventListener('popstate', sjekk);
  addEventListener('hashchange', sjekk);
})();
