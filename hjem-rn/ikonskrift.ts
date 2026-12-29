import type { SymbolViewProps } from 'expo-symbols';
type AndroidSymbolWeight = Exclude<Exclude<SymbolViewProps['weight'], undefined>, string>['android'];
/** Skriften med fylte ikoner finnes bare på Android og i nettleserprøvene (ikonskrift.android.ts, ikonskrift.web.ts) */
const fylt = undefined as unknown as AndroidSymbolWeight;
export default fylt;
