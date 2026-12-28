import type { Kilde } from '../fliser/data';
import type { FlisType } from '../fliser/typer';

// Oppdiktet innhold til forhåndsvisningen av post og penger når telefonen ikke får vise det ekte. Alt heter «Eksempel», og brukes aldri på en vegg.

const PRIVAT = /^(post|epost|penge|penger|formue|bilag)/;
export const privatKilde = (t: FlisType) => t.kilder.find((k) => PRIVAT.test(k));
export const erPrivat = (t: FlisType) => !!t.kunNaer || !!privatKilde(t);

const klar = (data: unknown): Kilde<unknown> => ({ status: 'klar', data });
export function eksempler(naa = Date.now()): Record<string, Kilde<unknown>> {
  const min = 60000, dag = 86400000;
  const post = [['Eksempel Butikk', 'Eksempel: pakken er på vei'], ['Eksempel Kino', 'Eksempel: billettene dine'], ['Kari Eksempel', 'Eksempel: middag på fredag?'], ['Eksempel Bibliotek', 'Eksempel: boka kan hentes']]
    .map(([fra, emne], i) => ({ id: `eksempel${i}`, fra, emne, utdrag: 'Dette er bare et eksempel', tid: naa - (i * 95 + 12) * min, konto: 'eksempel' }));
  const penger = [
    { id: 'e1', navn: 'Eksempelferie', naa: 6000, mal: 10000, slag: 'sparemal' }, { id: 'e2', navn: 'Eksempelsykkel', naa: 2000, mal: 8000, slag: 'sparemal' },
    { id: 'e3', navn: 'Eksempelmat', naa: 1500, mal: 4000, slag: 'budsjett' }, { id: 'e4', navn: 'Eksempelklær', naa: 700, mal: 1000, slag: 'budsjett' }, { id: 'e5', navn: 'Eksempelformue', naa: 100000, slag: 'formue' },
  ];
  const historikk = Array.from({ length: 13 }, (_, i) => { const d = new Date(naa - (12 - i) * 30 * dag); return { maned: d.toISOString().slice(0, 7) + '-01', sum: 80000 + i * 1700 + (i % 3) * 900 }; });
  return {
    post: klar(post), postantall: klar({ antall: post.length }), penger: klar(penger), pengeframdrift: klar(penger.map((p) => ({ ...p, naa: 0, mal: undefined, andel: p.mal ? p.naa / p.mal : undefined }))),
    formuehistorikk: klar(historikk), formueretning: klar(historikk.map((x) => ({ ...x, sum: x.sum / 110000 }))), bilag: klar([{ id: 'e', navn: 'Eksempelbilag', fra: 'Eksempel Butikk', belop: 100, dato: new Date(naa - dag).toISOString().slice(0, 10) }]), skjerm: klar({ profil: 'Tor', naer: true, besok: false, sistRort: naa, nett: true }),
  };
}
