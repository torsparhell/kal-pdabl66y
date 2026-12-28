import { useEffect, useRef, useState } from 'react';
import { Keyboard, type KeyboardEvent, TextInput, useWindowDimensions } from 'react-native';

// Tastaturet på skjermen (Tor 28.12.2026: «UIet er ubrukelig med tastatur oppe»). Linja et eget tastatur viser nederst, regnes ikke.

/** Hvor tastaturet begynner, i punkter fra toppen av skjermen. null: det er nede. */
export function useTastatur(): number | null {
  const [topp, sett] = useState<number | null>(null);
  useEffect(() => {
    const ta = (e: KeyboardEvent) => sett(e.endCoordinates.height > 120 ? e.endCoordinates.screenY : null);
    const l = [Keyboard.addListener('keyboardWillShow', ta), Keyboard.addListener('keyboardWillChangeFrame', ta), Keyboard.addListener('keyboardWillHide', () => sett(null))];
    return () => l.forEach((x) => x.remove());
  }, []);
  return topp;
}

/** Veggen holder størrelsen når tastaturet kommer: ellers ble alle flisene trykket sammen i halve høyden */
export function useFastMaal<M extends { b: number; h: number }>(start: M): [M, (m: M) => void, number | null] {
  const tast = useTastatur(), [mal, settMal] = useState(start), n = useRef({ tast, mal }), ur = useRef<ReturnType<typeof setTimeout>>(undefined), siste = useRef(start);
  n.current = { tast, mal };
  useEffect(() => () => clearTimeout(ur.current), []);
  const ta = (m: M) => {
    siste.current = m; clearTimeout(ur.current);
    const f = n.current.mal;
    // Målet kan komme litt før beskjeden om tastaturet
    if (f.h > 0 && m.b === f.b && m.h < f.h - 40) { ur.current = setTimeout(() => { if (n.current.tast === null) settMal(siste.current); }, 350); return; }
    if (n.current.tast !== null && m.b === f.b && m.h < f.h) return;
    settMal(m);
  };
  // Nede igjen uten at målet kom på nytt
  useEffect(() => { if (tast !== null) return; const u = setTimeout(() => { if (JSON.stringify(siste.current) !== JSON.stringify(n.current.mal)) settMal(siste.current); }, 700); return () => clearTimeout(u); }, [tast]);
  return [mal, ta, tast];
}

/** Hvor mye veggen må løftes for at feltet han skriver i, skal synes over tastaturet */
export function useLoft(tast: number | null, paa: boolean, vegg: { b: number; h: number }): number {
  const [loft, sett] = useState(0), naa = useRef(0), w = useWindowDimensions();
  naa.current = loft;
  useEffect(() => {
    if (tast === null || !paa) { sett(0); return; }
    // På den indre skjermen er veggen krympet: feltet måles i veggens punkter, tastaturet i skjermens
    const skala = Math.min(1, w.width / Math.max(1, vegg.b), w.height / Math.max(1, vegg.h)), kant = tast - (skala < 1 ? Math.max(0, w.height - vegg.h * skala) / 2 : 0), maal = () => { const f = TextInput.State.currentlyFocusedInput() as { measureInWindow?: (f: (x: number, y: number, b: number, h: number) => void) => void } | null; f?.measureInWindow?.((_x, y, _b, h) => sett(Math.max(0, Math.round(y + naa.current + h + 28 - kant / skala)))); };
    maal();
    // Bytter han felt mens tastaturet er oppe, eller vokser flisa imens
    const u = setInterval(maal, 400);
    return () => clearInterval(u);
  }, [tast, paa, vegg.b, vegg.h, w.width, w.height]);
  return loft;
}
