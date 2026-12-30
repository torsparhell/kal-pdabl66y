/** Kravene (aal, amr, session_id) i en innlogging som /auth/v1/user ALT har godtatt. is_owner() trenger dem for å se om
 *  innloggingen er bekreftet med kode eller passkey (tofaktor, Tor 29.12.2026). Bruk den aldri på en nøkkel som ikke er sjekket. */
export function tokenKrav(jwt: string): Record<string, unknown> {
  const del = (jwt.split(".")[1] ?? "").replace(/-/g, "+").replace(/_/g, "/");
  try {
    const k = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(del), (c) => c.charCodeAt(0))));
    return { aal: k.aal, amr: k.amr, session_id: k.session_id };
  } catch { return {}; }
}
