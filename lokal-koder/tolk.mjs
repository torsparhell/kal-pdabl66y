// Leser handlingene i svaret linje for linje. En fil som mangler slutt, blir aldri skrevet.
const NY = /^(LES|SKRIV|ENDRE|PROTEST|FUNN): *\S|^(TEST|FERDIG)\s*$/;
export function tolk(tekst, kuttet = false) {
  const l = tekst.replace(/\r\n/g, '\n').split('\n'), ut = []; let i = 0;
  while (i < l.length) {
    const m = /^(LES|SKRIV|ENDRE|PROTEST|FUNN): *(.+?)\s*$|^(TEST|FERDIG)\s*$/.exec(l[i]); if (!m) { i++; continue; } i++; if (m[3]) { ut.push({ type: m[3] }); continue; } const fil = m[2].replace(/^`|`$/g, '');
    if (m[1] === 'LES') ut.push({ type: 'LES', fil }); else if (m[1] === 'PROTEST' || m[1] === 'FUNN') ut.push({ type: m[1], tekst: m[2] });
    else if (m[1] === 'SKRIV') {
      while (i < l.length && !l[i].trim()) i++; if (!/^```/.test(l[i] ?? '')) { ut.push({ type: 'FEIL', tekst: `SKRIV ${fil}: kodeblokken mangler` }); continue; } const a = i + 1; let s = -1, b = -1, j = a;
      for (; j < l.length; j++) if (/^SLUTT PÅ FILA\s*$/.test(l[j]) && /^```\s*$/.test(l[j - 1])) { s = j; break; } else if (/^SKRIV: *\S/.test(l[j]) && /^```\s*$/.test(l.slice(a, j).filter((x) => x.trim()).at(-1) ?? '')) break;
      if (s >= 0) { b = s - 1; i = s + 1; } else { let e = a; for (; e < l.length; e++) if (/^```\s*$/.test(l[e]) && (() => { const n = l.slice(e + 1).find((x) => x.trim()); return n === undefined ? !kuttet : NY.test(n); })()) { b = e; break; } i = b >= 0 ? b + 1 : l.length; }
      if (b < 0) ut.push({ type: 'FEIL', tekst: `SKRIV ${fil}: fila ble kuttet og er IKKE lagret. Skriv én fil per svar, eller bruk ENDRE` }); else ut.push({ type: 'SKRIV', fil, tekst: l.slice(a, b).join('\n') });
    } else { const par = []; for (;;) { let j = i; while (j < l.length && !l[j].trim()) j++; if (!/^<{5,} FINN/.test(l[j] ?? '')) break; let d = j + 1; while (d < l.length && !/^={5,}\s*$/.test(l[d])) d++; let s = d + 1; while (s < l.length && !/^>{5,} SLUTT/.test(l[s])) s++; if (s >= l.length) { ut.push({ type: 'FEIL', tekst: `ENDRE ${fil}: mangler slutten og er IKKE gjort` }); i = l.length; break; } par.push([l.slice(j + 1, d).join('\n'), l.slice(d + 1, s).join('\n')]); i = s + 1; }
      const gode = par.filter(([a]) => a.trim()); if (gode.length) ut.push({ type: 'ENDRE', fil, par: gode }); else if (i < l.length) ut.push({ type: 'FEIL', tekst: `ENDRE ${fil}: fant ingen FINN-blokk` }); }
  } return ut;
}
