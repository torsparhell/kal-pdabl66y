// Avbryter testen: laster ut de to testmodellene. Skriver bare statuskoder.
for (const id of ['qwen4-35b', 'gemma-4-12b', 'qwen-liten']) {
  const s = await fetch('http://127.0.0.1:9932/api/last-ut', { method: 'POST', headers: { 'X-LokalKI': '1', 'Content-Type': 'application/json' }, body: JSON.stringify({ id }) });
  console.log(id, s.status);
}
await new Promise((r) => setTimeout(r, 30000));
const t = await (await fetch('http://127.0.0.1:9932/api/tilstand', { headers: { 'X-LokalKI': '1' } })).json();
console.log('lastet:', (t.lastet ?? []).map((x) => x.id ?? x).join(', ') || 'ingen');
