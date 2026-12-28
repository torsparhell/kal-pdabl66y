import { les } from '../bro';

const STED: Record<string, string> = { gang: 'i gangen', gangen: 'i gangen', kjøkken: 'på kjøkkenet', kjøkkenet: 'på kjøkkenet', stue: 'i stua', stua: 'i stua', soverom: 'på soverommet', soverommet: 'på soverommet', bad: 'på badet', badet: 'på badet', kontor: 'på kontoret', kontoret: 'på kontoret' };
export const vegger = () => { const v = les().vegger ?? []; return v.length ? v : [{ id: les().vegg ?? 'gang', navn: les().veggNavn ?? 'Gang', vist: true }]; };
export const veggnavn = (id: string) => vegger().find((v) => v.id === id)?.navn || 'iPaden';
/** «iPaden i gangen» */
export const stedord = (id: string) => { const n = veggnavn(id), s = STED[n.toLowerCase()]; return s ? `iPaden ${s}` : n === 'iPaden' ? n : `iPaden «${n}»`; };
