// Henter et øyeblikksbilde fra TPO (SISCOG) mens du er innlogget, så appen kan vise det
// senere uten ny innlogging. Kjøres av appen i TPO-fanen med callAsyncJavaScript.
// Leser bare (GET) – sender aldri inn noe.
// Returnerer JSON-tekst: { hentet, bruker, base, mine[], dagsliste{dato: []}, ledige[], varsler }
return (async () => {
  const user = localStorage.getItem('username');
  if (!user) throw new Error('Ikke innlogget i TPO');
  const pad = (n) => String(n).padStart(2, '0');
  const ymd = (d) => d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate());
  const addDays = (d, n) => { const x = new Date(d); x.setDate(x.getDate() + n); return x; };
  const today = new Date();

  const svc = async (name, params) => {
    const r = await fetch('/crews/services?name=' + name + '&parameters=' + encodeURIComponent(JSON.stringify({ ...params, user_name: user })), { signal: AbortSignal.timeout(20000) });
    if (r.status === 401 || r.status === 403) throw new Error('Ikke innlogget i TPO');
    if (!r.ok) throw new Error(name + ': ' + r.status);
    return new DOMParser().parseFromString(await r.text(), 'text/xml');
  };
  const txt = (el, tag) => { const n = el.getElementsByTagName(tag)[0]; return n ? n.textContent.trim() : ''; };
  const duty = (d) => ({
    id: txt(d, 'duty_display_1') || txt(d, 'duty_company_id'),
    start: txt(d, 'duty_start_date_time'), slutt: txt(d, 'duty_end_date_time'),
    fra: txt(d, 'duty_start_station_id'), til: txt(d, 'duty_end_station_id'),
    varighet: txt(d, 'duty_duration'),
    oppgaver: [...d.getElementsByTagName('task')].map((t) => txt(t, 'task_display')).filter(Boolean),
    // Hver oppgave med klokkeslett, type og stedet den ender (Tor 7.12.2026: vises på klokka i Almanakk).
    // Feltnavnene i TPO er ikke dokumentert, så vi leter etter dem i stedet for å anta eksakte navn.
    oppgaveTider: [...d.getElementsByTagName('task')].map(oppgave).filter((o) => o.tekst),
  });
  function oppgave(t) {
    const felt = {};
    for (const c of t.children) if (!c.children.length) felt[c.tagName] = c.textContent.trim();
    const finn = (...re) => { for (const r of re) { const k = Object.keys(felt).find((x) => r.test(x) && felt[x]); if (k) return felt[k]; } return ''; };
    return {
      tekst: felt.task_display || '',
      start: finn(/^task_start_date_time$/, /start.*date.*time/, /start.*time/),
      slutt: finn(/^task_end_date_time$/, /end.*date.*time/, /end.*time/),
      til: finn(/^task_end_station_id$/, /end_station/, /to_station/),
      type: finn(/^task_type$/, /type/, /kind/, /category/),
    };
  }

  // Mine dagsverk: i går og 60 dager fram
  const mineDoc = await svc('get-worker-operational-duties-for-date', {
    start_date: ymd(addDays(today, -1)), end_date: ymd(addDays(today, 60)),
    worker_id: user, include_tasks_p: 'true',
  });
  const mine = [...mineDoc.getElementsByTagName('day')].map((day) => ({
    dato: txt(day, 'date'), type: txt(day, 'day_type_description'), kode: txt(day, 'day_abbreviation'),
    fri: txt(day, 'day_off_p') === 'true',
    dagsverk: [...day.getElementsByTagName('duty')].map(duty),
  }));

  // Stasjoneringssted: der dagsverkene dine starter oftest (ALB som standard)
  const cnt = {};
  for (const d of mine) for (const v of d.dagsverk) if (v.fra) cnt[v.fra] = (cnt[v.fra] || 0) + 1;
  const base = Object.keys(cnt).sort((a, b) => cnt[b] - cnt[a])[0] || 'ALB';

  // Deler som feilet: appen beholder da det forrige gode bildet av dem i stedet for å vise tomt
  const feilet = [];
  // Dagslistene, ledige tjenester og varsler hentes SAMTIDIG (feiljakt 22.12.2026): før ventet hvert kall på det
  // forrige, og på dårlig dekning gikk de fire over appens 20 sekunder selv om TPO svarte på alt. Samme data som før.

  // Dagsliste (alle på jobb) for i dag og i morgen
  const hentDagsliste = async (dato) => {
    const p = new URLSearchParams({
      user_name: user, worker_id: user, language: 'nb-NO',
      'variables[0][id]': 'reality', 'variables[0][value]': 'D',
      'variables[1][id]': 'date', 'variables[1][value]': dato,
      'variables[2][id]': 'bases', 'variables[2][value][0]': base,
    });
    try {
      const r = await fetch('/scsx/daily_duty_list.json?' + p, { signal: AbortSignal.timeout(20000) });
      if (!r.ok) return null;
      const j = await r.json();
      const rows = [];
      for (const pb of (j.daily_duty_list_report && j.daily_duty_list_report.personnel_bases) || []) {
        for (const d of (pb.personnel_base && pb.personnel_base.duties) || []) {
          const x = d.duty || {};
          rows.push({ dv: x.company_id || '', navn: x.employee_name || '', start: x.start_time || '', slutt: x.end_time || '', oppgaver: x.tasks || '', materiell: x.materials || '' });
        }
      }
      return rows;
    } catch (e) { return null; /* datoen er ikke tilgjengelig */ }
  };

  // Ledige tjenester på stasjoneringsstedet neste 31 dager (samme periode som kalenderen)
  const hentLedige = async () => {
    try {
      const pubDoc = await svc('get-duty-publications-data-for-period', {
        worker_id: user, include_tasks_p: 'true',
        predicates: [{ predicate: { type: 'filter', groups: [{ group: { values: [
          { value: { operator: 'between', internal_name: 'duty_date', options: [{ option: ymd(today) }, { option: ymd(addDays(today, 31)) }] } },
          { value: { operator: '=', internal_name: 'personnel_type', options: [{ option: 'Drivers' }] } },
          { value: { operator: 'in', internal_name: 'personnel_base_id', options: [{ option: base }] } },
        ] } }] } }],
      });
      return [...pubDoc.getElementsByTagName('duty')].map(duty);
    } catch (e) { return null; /* ikke kritisk */ }
  };

  // Varsler (bl.a. svar på henvendelser: innvilget/avslått). Leser alle feltene i hvert varsel.
  const hentVarsler = async () => {
    try {
      const nd = await svc('get-user-web-notifications', { start_idx: '1', end_idx: '50' });
      return [...nd.getElementsByTagName('notification')].map((n) => {
        const o = {};
        for (const c of n.getElementsByTagName('*')) if (!c.children.length && c.textContent.trim()) o[c.tagName] = c.textContent.trim();
        return o;
      });
    } catch (e) { return null; }
  };

  const datoer = [0, 1].map((off) => ymd(addDays(today, off)));
  const [dag0, dag1, led, vars] = await Promise.all([hentDagsliste(datoer[0]), hentDagsliste(datoer[1]), hentLedige(), hentVarsler()]);
  // Samme rekkefølge og samme merker i «feilet» som da kallene gikk etter hverandre
  const dagsliste = {};
  [dag0, dag1].forEach((rows, i) => { if (rows) dagsliste[datoer[i]] = rows; else feilet.push('dagsliste:' + datoer[i]); });
  const ledige = led || [];
  if (!led) feilet.push('ledige');
  const varselListe = vars || [], varsler = varselListe.length;
  if (!vars) feilet.push('varselListe');

  return JSON.stringify({ hentet: new Date().toISOString(), bruker: user, base, mine, dagsliste, ledige, varsler, varselListe, feilet });
})();
