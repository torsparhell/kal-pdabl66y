import { type ReactNode, useEffect, useState } from 'react';
import { Image, type ImageStyle } from 'expo-image';
import type { StyleProp } from 'react-native';
import { useHar, utfor } from './data';

/** Knappen finnes bare når appen kan gjøre det (koble.ts vet). Den kommer av seg selv når den kan. */
export function Kan({ navn, children }: { navn: string; children: ReactNode }) { return useHar(navn) ? <>{children}</> : null; }

const kjent = new Map<string, string>();
/** Et bilde appen har lagret selv (selfie, bilde på en beskjed). Fila hentes til skjermen første gang. */
export function Filbilde({ id, adresse, style }: { id: string; adresse?: string; style?: StyleProp<ImageStyle> }) {
  const [a, sett] = useState(kjent.get(id) ?? '');
  useEffect(() => {
    if (kjent.has(id)) { sett(kjent.get(id)!); return; }
    let her = true;
    utfor('fil.hent', { id }).then((k) => { const x = (k as { adresse?: string }).adresse; if (k.ok && x) { kjent.set(id, x); if (her) sett(x); } else if (her && adresse) sett(adresse); });
    return () => { her = false; };
  }, [id]);
  return a ? <Image source={{ uri: a }} style={style} contentFit="cover" /> : null;
}
