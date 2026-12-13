// Slått av 13.12.2026 (feiljakt gk-edge-06). Dette var en midlertidig funksjon som hentet kalenderhistorikken én gang (7.12.2026, 2082 rader i kalender_historikk).
// Jobben er gjort. Koden ligger i git-historikken hvis den trengs igjen. Funksjonen kan slettes i Supabase.
Deno.serve(() => new Response(JSON.stringify({ feil: "Funksjonen er slått av" }), { status: 410, headers: { "content-type": "application/json" } }));
