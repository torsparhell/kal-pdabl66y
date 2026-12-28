import qrcode from 'qrcode-generator';
import { useMemo } from 'react';
import { View } from 'react-native';
import Svg, { Path } from 'react-native-svg';

/** QR-kode til et wifi-nett, på hvit bunn så alle telefoner leser den */
export function WifiKode({ nett, passord, str }: { nett: string; passord?: string; str: number }) {
  const sti = useMemo(() => {
    const e = (t: string) => t.replace(/([\\;,":])/g, '\\$1');
    const q = qrcode(0, 'M');
    // Biblioteket tar bare latinske tegn: æøå må gjøres om til UTF-8 først
    const utf8 = (x: string) => encodeURIComponent(x).replace(/%(..)/g, (_, k) => String.fromCharCode(parseInt(k, 16)));
    q.addData(utf8(passord ? `WIFI:T:WPA;S:${e(nett)};P:${e(passord)};;` : `WIFI:T:nopass;S:${e(nett)};;`));
    q.make();
    const n = q.getModuleCount();
    let d = '';
    for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) if (q.isDark(y, x)) d += `M${x} ${y}h1v1h-1z`;
    return { d, n };
  }, [nett, passord]);
  const luft = Math.max(8, str * 0.05);
  return <View style={{ backgroundColor: '#fff', padding: luft, borderRadius: Math.max(12, str * 0.06), borderCurve: 'continuous' }} accessibilityLabel={`QR-kode til ${nett}`}><Svg width={str - luft * 2} height={str - luft * 2} viewBox={`0 0 ${sti.n} ${sti.n}`}><Path d={sti.d} fill="#000" /></Svg></View>;
}
