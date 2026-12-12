// Ren logikk uten nettleseravhengigheter: tolke teksting, lage tekstlinjer, sammenligne ord. // balanse-ok (tegn i regulære uttrykk)
(function (root) {
  const MAX_CHARS = 70;
  const GAP_MS = 1300;

  function tokensWithTimes(items) {
    // items: [{text, t, end}] -> ord med tid
    const words = [];
    for (const it of items) {
      const parts = String(it.text).split(/\s+/).filter(Boolean);
      for (const w of parts) words.push({ w, t: it.t, end: it.end });
    }
    return words;
  }

  function segment(words) {
    const cues = [];
    let cur = null;
    const flush = () => {
      if (cur && cur.words.length) cues.push(cur);
      cur = null;
    };
    for (let k = 0; k < words.length; k++) {
      const wd = words[k];
      if (cur) {
        const lastWord = cur.words[cur.words.length - 1];
        const len = cur.words.join(' ').length;
        const gap = wd.t - cur.lastT;
        const sentenceEnd = /[.!?…]["')\]]?$/.test(lastWord) && len >= 25;
        if (len + 1 + wd.w.length > MAX_CHARS || gap > GAP_MS + 1500 || sentenceEnd || (gap > GAP_MS && len >= 20)) flush();
      }
      if (!cur) cur = { start: wd.t, words: [], lastT: wd.t, lastEnd: wd.end };
      cur.words.push(wd.w);
      cur.lastT = wd.t;
      cur.lastEnd = wd.end;
    }
    flush();
    return cues.map((c, i) => {
      const next = cues[i + 1];
      let end = Math.max(c.lastT + 1200, c.lastEnd || 0);
      if (next) end = Math.min(end + 600, next.start);
      end = Math.max(end, c.start + 700);
      return { start: c.start, end, text: c.words.join(' ') };
    });
  }

  function fromJson3(j, perEvent) {
    if (perEvent) {
      const cues = [];
      for (const ev of j.events || []) {
        if (!ev.segs) continue;
        const text = ev.segs.map((x) => x.utf8 || '').join('').replace(/\s*\n\s*/g, ' ').trim();
        if (!text) continue;
        const start = ev.tStartMs || 0;
        cues.push({ start, end: start + (ev.dDurationMs || 2000), text });
      }
      return cues.sort((a, b) => a.start - b.start);
    }
    const items = [];
    for (const ev of j.events || []) {
      if (!ev.segs) continue;
      const t0 = ev.tStartMs || 0;
      const evEnd = t0 + (ev.dDurationMs || 0);
      for (const s of ev.segs) {
        const raw = s.utf8 || '';
        if (!raw.trim()) continue;
        items.push({ text: raw.replace(/\n/g, ' '), t: t0 + (s.tOffsetMs || 0), end: evEnd });
      }
    }
    items.sort((a, b) => a.t - b.t);
    return segment(tokensWithTimes(items));
  }

  function decodeEntities(s) {
    return String(s)
      .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(+n))
      .replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
      .replace(/&quot;/g, '"')
      .replace(/&apos;/g, "'")
      .replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>')
      .replace(/&amp;/g, '&');
  }

  function fromXml(text, perEvent) {
    // Enkel tolking uten DOMParser (fungerer også i tester).
    const items = [];
    const pRe = /<p\b([^>]*)>([\s\S]*?)<\/p>/g;
    const attr = (a, name) => {
      const m = new RegExp('\\b' + name + '="([^"]*)"').exec(a);
      return m ? Number(m[1]) : NaN;
    };
    let m;
    while ((m = pRe.exec(text))) {
      const t0 = attr(m[1], 't') || 0;
      const d = attr(m[1], 'd') || 0;
      const inner = m[2];
      const sRe = /<s\b([^>]*)>([\s\S]*?)<\/s>/g;
      let s;
      let any = false;
      while ((s = sRe.exec(inner))) {
        any = true;
        const off = attr(s[1], 't') || 0;
        items.push({ text: decodeEntities(s[2].replace(/<[^>]+>/g, '')), t: t0 + off, end: t0 + d });
      }
      if (!any) {
        const plain = decodeEntities(inner.replace(/<[^>]+>/g, ''));
        if (plain.trim()) items.push({ text: plain, t: t0, end: t0 + d });
      }
    }
    if (!items.length) {
      const tRe = /<text\b([^>]*)>([\s\S]*?)<\/text>/g;
      while ((m = tRe.exec(text))) {
        const start = attr(m[1], 'start') * 1000 || 0;
        const dur = attr(m[1], 'dur') * 1000 || 0;
        const plain = decodeEntities(decodeEntities(m[2]));
        if (plain.trim()) items.push({ text: plain, t: start, end: start + dur });
      }
    }
    items.sort((a, b) => a.t - b.t);
    if (perEvent) {
      // én tekstlinje per avsnitt i originalen
      const byStart = new Map();
      for (const it of items) {
        const k = it.end + '|' + Math.floor(it.t);
        const key = [...byStart.keys()].find((x) => byStart.get(x).end === it.end && it.t <= byStart.get(x).end && it.t >= byStart.get(x).start);
        if (key !== undefined) byStart.get(key).text += ' ' + it.text;
        else byStart.set(k, { start: it.t, end: it.end, text: it.text });
      }
      return [...byStart.values()].map((c) => ({ ...c, text: c.text.replace(/\s+/g, ' ').trim() })).filter((c) => c.text);
    }
    return segment(tokensWithTimes(items));
  }

  // Fjerner lydbeskrivelser for hørselshemmede: [Music], (laughs), ♪ … ♪, >> osv.
  function stripSdh(text) {
    let t = String(text);
    t = t.replace(/♪[^♪]*♪/g, ' ').replace(/[♪♫]/g, ' ');
    t = t.replace(/\[[^\]]*\]/g, ' ');
    t = t.replace(/\(([^)]*)\)/g, (m, inner) => (inner.trim().split(/\s+/).length <= 4 ? ' ' : m));
    t = t.replace(/(^|\s)>>+/g, ' ');
    t = t.replace(/^\s*[-–]\s+/, '');
    t = t.replace(/^\s*[A-ZÆØÅ][A-ZÆØÅ .'-]{1,20}:\s+/, ''); // TALERNAVN:
    return t.replace(/\s+/g, ' ').trim();
  }

  function cleanCues(cues) {
    return cues.map((c) => ({ ...c, text: stripSdh(c.text) })).filter((c) => /[\p{L}\p{N}]/u.test(c.text));
  }

  function buildCues(text, perEvent = false) {
    const t = String(text || '').trim();
    if (!t) return [];
    if (t[0] === '{') {
      try {
        return cleanCues(fromJson3(JSON.parse(t), perEvent));
      } catch {
        return [];
      }
    }
    if (t[0] === '<') return cleanCues(fromXml(t, perEvent));
    return [];
  }

  function findCue(cues, ms) {
    let lo = 0;
    let hi = cues.length - 1;
    let ans = -1;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      if (cues[mid].start <= ms) {
        ans = mid;
        lo = mid + 1;
      } else hi = mid - 1;
    }
    return ans;
  }

  const norm = (w) => w.toLowerCase().replace(/[^\p{L}\p{N}']/gu, '');
  const tokens = (s) => String(s).split(/\s+/).filter(Boolean);

  // Ord-for-ord sammenligning (lengste felles delsekvens).
  function diff(a, b) {
    const n = a.length;
    const m = b.length;
    const dp = Array.from({ length: n + 1 }, () => new Uint16Array(m + 1));
    for (let i = n - 1; i >= 0; i--)
      for (let j = m - 1; j >= 0; j--)
        dp[i][j] = norm(a[i]) === norm(b[j]) ? dp[i + 1][j + 1] + 1 : Math.max(dp[i + 1][j], dp[i][j + 1]);
    const ops = [];
    let i = 0;
    let j = 0;
    while (i < n && j < m) {
      if (norm(a[i]) === norm(b[j])) {
        ops.push({ op: 'eq', a: a[i], b: b[j] });
        i++;
        j++;
      } else if (dp[i + 1][j] >= dp[i][j + 1]) ops.push({ op: 'del', a: a[i++] });
      else ops.push({ op: 'ins', b: b[j++] });
    }
    while (i < n) ops.push({ op: 'del', a: a[i++] });
    while (j < m) ops.push({ op: 'ins', b: b[j++] });
    return ops;
  }

  // Hvor likt to ordgrupper «høres» ut (0–1), grovt målt på bokstavene.
  function soundsAlike(a, b) {
    const sk = (x) =>
      x
        .toLowerCase()
        .normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '')
        .replace(/[^a-z\p{L}]/gu, '')
        .replace(/ph/g, 'f')
        .replace(/ck/g, 'k')
        .replace(/(.)\1+/g, '$1');
    const x = sk(a);
    const y = sk(b);
    if (!x || !y) return 0;
    const n = x.length;
    const m = y.length;
    const dp = Array.from({ length: n + 1 }, () => new Uint16Array(m + 1));
    for (let i = n - 1; i >= 0; i--)
      for (let j = m - 1; j >= 0; j--) dp[i][j] = x[i] === y[j] ? dp[i + 1][j + 1] + 1 : Math.max(dp[i + 1][j], dp[i][j + 1]);
    return (2 * dp[0][0]) / (n + m);
  }

  // Avgjør om en retting er rimelig (stopper KI-en fra å skrive om hele linjer).
  function analyzeFix(orig, fixed) {
    const a = tokens(orig);
    const b = tokens(fixed);
    if (!b.length) return null;
    const ops = diff(a, b);
    const dels = ops.filter((o) => o.op === 'del').length;
    const ins = ops.filter((o) => o.op === 'ins').length;
    if (!dels && !ins) return null;
    if (dels > Math.max(4, Math.ceil(a.length * 0.5))) return null;
    if (ins > Math.max(5, Math.ceil(a.length * 0.6))) return null;
    // Grupper endringene: «miss peregrine» -> «Mistborn»
    const changes = [];
    let from = [];
    let to = [];
    const push = () => {
      if (from.length || to.length) changes.push({ from: from.join(' '), to: to.join(' ') });
      from = [];
      to = [];
    };
    for (const o of ops) {
      if (o.op === 'eq') push();
      else if (o.op === 'del') from.push(o.a);
      else to.push(o.b);
    }
    push();
    // Hver endring må være en ekte «feilhøring»: noe ble byttet ut med noe som høres likt ut.
    for (const c of changes) {
      if (!c.from || !c.to) return null; // bare fjernet eller bare lagt til ord
      if (soundsAlike(c.from, c.to) < 0.45) return null;
    }
    // Ord i ny linje som er nye/endret, for markering
    const marked = [];
    for (const o of ops) if (o.op !== 'del') marked.push({ w: o.b, changed: o.op === 'ins' });
    return { changes, marked };
  }

  root.TekstCore = { soundsAlike, stripSdh, buildCues, findCue, analyzeFix, diff, tokens };
  if (typeof module !== 'undefined') module.exports = root.TekstCore;
})(typeof globalThis !== 'undefined' ? globalThis : this);
