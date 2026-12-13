// Slått av 13.12.2026 (feiljakt gk-edge-06). Dette var en midlertidig funksjon som fant doble avtaler i Google-kalenderne (2.12.2026).
// Jobben er gjort. Koden ligger i git-historikken hvis den trengs igjen. Funksjonen kan slettes i Supabase.
Deno.serve(() => new Response(JSON.stringify({ feil: "Funksjonen er slått av" }), { status: 410, headers: { "content-type": "application/json" } }));
