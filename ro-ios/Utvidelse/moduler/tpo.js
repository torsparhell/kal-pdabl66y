// TPO (Tor 23.12.2026): Safari zoomet inn på en del av siden av og til, «helst selv». Mest sannsynlig dobbelttrykk-zoomen
// (to raske trykk). Den slås av her, også i rammer inne på siden. Knip med to fingre og zoom i tekstfelt virker som før.
(() => {
  if (!(document.documentElement instanceof HTMLHtmlElement)) return;
  const vert = location.hostname || (() => { try { return parent.location.hostname; } catch { return ''; } })();
  if (vert !== 'tpowebservice.nsb.no') return;
  const stil = document.createElement('style');
  stil.id = 'ro-tpo';
  stil.textContent = 'html, body, a, button, input, select, label, div, span, td, th, li { touch-action: manipulation; }';
  document.documentElement.appendChild(stil);
})();
